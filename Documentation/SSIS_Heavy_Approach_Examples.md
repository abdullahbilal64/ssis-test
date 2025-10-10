# SSIS-Heavy Approach - Transformation Examples

## Overview

In the SSIS-heavy approach, most transformation logic happens **inside SSIS Data Flow components** rather than in stored procedures. This document shows the SQL and transformation logic that would go into actual SSIS packages.

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│  SSIS Package: Silver_Customer_Transform.dtsx          │
├─────────────────────────────────────────────────────────┤
│                                                         │
│  ┌────────────────────────────────────────────────┐    │
│  │ 1. OLE DB Source (Read from Bronze)            │    │
│  │    - SELECT * FROM bronze.customers             │    │
│  └──────────────────┬──────────────────────────────┘    │
│                     │                                    │
│                     ▼                                    │
│  ┌────────────────────────────────────────────────┐    │
│  │ 2. Derived Column Transformation               │    │
│  │    - Clean names, trim spaces                   │    │
│  │    - Calculate data quality scores              │    │
│  │    - Derive email addresses                     │    │
│  └──────────────────┬──────────────────────────────┘    │
│                     │                                    │
│                     ▼                                    │
│  ┌────────────────────────────────────────────────┐    │
│  │ 3. Lookup Transformation                       │    │
│  │    - Lookup country codes                       │    │
│  │    - Lookup customer segments                   │    │
│  └──────────────────┬──────────────────────────────┘    │
│                     │                                    │
│                     ▼                                    │
│  ┌────────────────────────────────────────────────┐    │
│  │ 4. Conditional Split                           │    │
│  │    - Route good vs. bad data                    │    │
│  └──────────────────┬──────────────────────────────┘    │
│                     │                                    │
│           ┌─────────┴─────────┐                         │
│           ▼                   ▼                         │
│  ┌──────────────┐    ┌──────────────────┐             │
│  │ 5a. Good Data│    │ 5b. Error Output │             │
│  │  OLE DB Dest │    │  Flat File Dest  │             │
│  │  (Silver)    │    │  (Quarantine)    │             │
│  └──────────────┘    └──────────────────┘             │
└─────────────────────────────────────────────────────────┘
```

## Component 1: OLE DB Source - Bronze to Silver

### Source Query (Inside SSIS OLE DB Source Component)

```sql
-- This SQL goes in the SSIS OLE DB Source component
-- It reads data from Bronze layer
SELECT 
    customer_id,
    company_name,
    contact_name,
    contact_title,
    address,
    city,
    region,
    postal_code,
    country,
    phone,
    fax,
    source_system,
    batch_id,
    load_timestamp
FROM bronze.customers
WHERE batch_id = ?  -- SSIS parameter
  AND load_timestamp >= ?  -- Incremental load filter
```

## Component 2: Derived Column Transformation

### Transformation Expressions (Inside SSIS Derived Column Component)

These expressions are configured in the SSIS Derived Column Transformation editor:

```csharp
// New Column: clean_customer_id
UPPER(TRIM(ISNULL(customer_id) ? "UNK" + (DT_WSTR,5)NEWID() : customer_id))

// New Column: clean_company_name
ISNULL(company_name) || TRIM(company_name) == "" ? "Unknown Company" : TRIM(company_name)

// New Column: clean_contact_name
ISNULL(contact_name) ? NULL(DT_WSTR,100) : TRIM(contact_name)

// New Column: clean_city
ISNULL(city) ? "Unknown" : UPPER(SUBSTRING(city,1,1)) + LOWER(SUBSTRING(city,2,LEN(city)))

// New Column: clean_region
UPPER(TRIM(region))

// New Column: clean_postal_code
REPLACE(TRIM(postal_code)," ","")

// New Column: clean_country
ISNULL(country) ? "Unknown" : UPPER(SUBSTRING(country,1,1)) + LOWER(SUBSTRING(country,2,LEN(country)))

// New Column: derived_email
ISNULL(company_name) ? NULL(DT_WSTR,255) : LOWER(REPLACE(REPLACE(company_name," ",""),".","")) + "@company.com"

// New Column: data_quality_score
(ISNULL(customer_id) ? 0 : 25) + 
(ISNULL(company_name) ? 0 : 25) + 
(ISNULL(country) ? 0 : 25) + 
(ISNULL(phone) ? 0 : 25)

// New Column: country_code (simplified mapping)
country == "USA" || country == "United States" ? "US" :
country == "UK" || country == "United Kingdom" ? "GB" :
country == "Germany" ? "DE" :
country == "France" ? "FR" :
country == "Canada" ? "CA" :
country == "Mexico" ? "MX" : 
NULL(DT_STR,2)

// New Column: effective_start_date
GETDATE()

// New Column: is_current
(DT_BOOL)1

// New Column: customer_tier
"BRONZE"  // Default, will be updated by lookup
```

## Component 3: Lookup Transformation

### Lookup Query for Customer Segments

```sql
-- This query goes in the SSIS Lookup Transformation component
-- It looks up customer segment based on order history
SELECT 
    c.customer_id,
    seg.segment_code,
    CASE 
        WHEN seg.segment_code = 'VIP' THEN 'PLATINUM'
        WHEN seg.segment_code = 'REGULAR' THEN 'GOLD'
        WHEN seg.segment_code = 'NEW' THEN 'SILVER'
        ELSE 'BRONZE'
    END AS customer_tier
FROM silver.dim_customers c
LEFT JOIN (
    SELECT 
        customer_id,
        SUM(line_total) AS total_value,
        COUNT(DISTINCT order_id) AS order_count
    FROM silver.fact_order_details
    GROUP BY customer_id
) orders ON c.customer_id = orders.customer_id
CROSS APPLY (
    SELECT TOP 1 
        segment_code
    FROM silver.customer_segments
    WHERE 
        (min_order_value IS NULL OR orders.total_value >= min_order_value) AND
        (max_order_value IS NULL OR orders.total_value <= max_order_value) AND
        (min_order_frequency IS NULL OR orders.order_count >= min_order_frequency) AND
        is_active = 1
    ORDER BY segment_id
) seg
```

**Lookup Configuration:**
- Input: `clean_customer_id`
- Lookup Column: `customer_id`
- Return Columns: `segment_code`, `customer_tier`

## Component 4: Conditional Split

### Split Conditions (Inside SSIS Conditional Split Component)

```csharp
// Output 1: Good Data (goes to Silver database)
data_quality_score >= 50 && !ISNULL(clean_customer_id)

// Output 2: Warning Data (goes to Silver but flagged)
data_quality_score >= 25 && data_quality_score < 50

// Output 3: Bad Data (goes to error quarantine)
data_quality_score < 25 || ISNULL(clean_customer_id)
```

## Component 5: OLE DB Destination

### Destination Table Mapping

```
SSIS Data Flow Column          → Silver Table Column
───────────────────────────────────────────────────────
clean_customer_id              → customer_id
clean_company_name             → company_name
clean_contact_name             → contact_name
contact_title                  → contact_title
address                        → address_line1
clean_city                     → city
clean_region                   → region
clean_postal_code              → postal_code
clean_country                  → country
country_code                   → country_code
phone                          → phone_number
fax                            → fax_number
derived_email                  → email_address
segment_code                   → customer_segment_code
customer_tier                  → customer_tier
data_quality_score             → data_quality_score
effective_start_date           → effective_start_date
is_current                     → is_current
source_system                  → source_system
batch_id                       → batch_id
GETDATE()                      → created_date
GETDATE()                      → modified_date
```

---

## Gold Layer: SSIS Sales Fact Building

### Package: Gold_Sales_Fact.dtsx

```
┌─────────────────────────────────────────────────────────┐
│  SSIS Package: Gold_Sales_Fact.dtsx                    │
├─────────────────────────────────────────────────────────┤
│                                                         │
│  ┌────────────────────────────────────────────────┐    │
│  │ 1. OLE DB Source (Read from Silver Facts)      │    │
│  └──────────────────┬──────────────────────────────┘    │
│                     │                                    │
│                     ▼                                    │
│  ┌────────────────────────────────────────────────┐    │
│  │ 2. Lookup: Customer Dimension (get key)        │    │
│  └──────────────────┬──────────────────────────────┘    │
│                     │                                    │
│                     ▼                                    │
│  ┌────────────────────────────────────────────────┐    │
│  │ 3. Lookup: Product Dimension (get key)         │    │
│  └──────────────────┬──────────────────────────────┘    │
│                     │                                    │
│                     ▼                                    │
│  ┌────────────────────────────────────────────────┐    │
│  │ 4. Lookup: Time Dimension (get date key)       │    │
│  └──────────────────┬──────────────────────────────┘    │
│                     │                                    │
│                     ▼                                    │
│  ┌────────────────────────────────────────────────┐    │
│  │ 5. Derived Column (calculate measures)         │    │
│  └──────────────────┬──────────────────────────────┘    │
│                     │                                    │
│                     ▼                                    │
│  ┌────────────────────────────────────────────────┐    │
│  │ 6. OLE DB Destination (Gold fact_sales)        │    │
│  └────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────┘
```

### Source Query for Sales Facts

```sql
-- OLE DB Source: Read Silver order details
SELECT 
    sod.order_id,
    sod.product_id,
    sod.customer_id,
    sod.employee_id,
    sod.order_date,
    sod.shipped_date,
    sod.quantity,
    sod.unit_price,
    sod.discount_percent,
    sod.line_total,
    sod.line_cost,
    sod.line_profit,
    sod.discount_amount,
    sod.days_to_ship,
    sod.is_late_shipment,
    sod.order_priority,
    sod.batch_id
FROM silver.fact_order_details sod
WHERE sod.batch_id = ?  -- SSIS parameter
  AND NOT EXISTS (
      -- Avoid duplicates
      SELECT 1 FROM gold.fact_sales fs
      WHERE fs.order_id = sod.order_id
        AND fs.product_key = (
            SELECT product_key FROM gold.dim_product 
            WHERE product_id = sod.product_id AND is_current = 1
        )
  )
```

### Lookup Transformations

**Lookup 1: Customer Dimension**
```sql
SELECT customer_key, customer_id, country
FROM gold.dim_customer
WHERE is_current = 1
```

**Lookup 2: Product Dimension**
```sql
SELECT product_key, product_id
FROM gold.dim_product
WHERE is_current = 1
```

**Lookup 3: Time Dimension (Order Date)**
```sql
SELECT time_key, full_date
FROM gold.dim_time
```

**Lookup 4: Time Dimension (Shipped Date)**
```sql
SELECT time_key, full_date
FROM gold.dim_time
```

### Derived Column Expressions

```csharp
// order_date_key: Convert date to integer key
(DT_I4)(YEAR(order_date) * 10000 + MONTH(order_date) * 100 + DAY(order_date))

// shipped_date_key: Convert shipped date to integer key
ISNULL(shipped_date) ? NULL(DT_I4) : 
    (DT_I4)(YEAR(shipped_date) * 10000 + MONTH(shipped_date) * 100 + DAY(shipped_date))

// discount_rate: Convert percent to decimal
discount_percent / 100.0

// profit_margin: Calculate profit margin percentage
line_total > 0 ? (line_profit / line_total * 100) : 0.00

// is_international_order: Check if customer country is not USA
customer_country != "USA" ? (DT_BOOL)1 : (DT_BOOL)0

// is_large_order: Flag orders with high quantity
quantity >= 50 ? (DT_BOOL)1 : (DT_BOOL)0

// is_discounted: Check if discount applied
discount_percent > 0 ? (DT_BOOL)1 : (DT_BOOL)0

// quantity_tier: Classify order size
quantity >= 100 ? "HIGH" : 
quantity >= 50 ? "MEDIUM" : 
"LOW"

// discount_tier: Classify discount level
discount_percent >= 20 ? "HIGH" :
discount_percent >= 10 ? "MEDIUM" :
discount_percent > 0 ? "LOW" :
"NONE"

// shipping_delay_days: Calculate delay beyond standard
is_late_shipment && !ISNULL(days_to_ship) ? days_to_ship - 7 : 0

// order_line_number: Generate line sequence
ROW_NUMBER() based on order_id partition
```

---

## Gold Layer: Aggregation with SSIS

### Package: Gold_Monthly_Aggregation.dtsx

### Aggregate Transformation

```sql
-- OLE DB Source
SELECT 
    fs.customer_key,
    fs.product_key,
    fs.geography_key,
    dt.year_number,
    dt.month_number,
    fs.quantity_sold,
    fs.line_total_amount,
    fs.line_cost_amount,
    fs.line_profit_amount,
    fs.discount_amount,
    fs.freight_amount,
    fs.order_id
FROM gold.fact_sales fs
INNER JOIN gold.dim_time dt ON fs.order_date_key = dt.time_key
WHERE dt.year_number = ?  -- SSIS parameter
  AND dt.month_number = ?  -- SSIS parameter
```

**SSIS Aggregate Transformation Configuration:**
- Group By: `customer_key`, `product_key`, `geography_key`, `year_number`, `month_number`
- Aggregations:
  - `SUM(quantity_sold)` → `total_quantity_sold`
  - `SUM(line_total_amount)` → `total_sales_amount`
  - `SUM(line_cost_amount)` → `total_cost_amount`
  - `SUM(line_profit_amount)` → `total_profit_amount`
  - `SUM(discount_amount)` → `total_discount_amount`
  - `COUNT(DISTINCT order_id)` → `order_count`
  - `COUNT(*)` → `order_line_count`
  - `AVG(line_total_amount)` → `average_line_value`

**Derived Column After Aggregate:**
```csharp
// year_month: Combine year and month
year_number * 100 + month_number

// profit_margin_percent: Calculate margin
total_sales_amount > 0 ? (total_profit_amount / total_sales_amount * 100) : 0.00

// average_order_value: Calculate per order
order_count > 0 ? total_sales_amount / order_count : 0.00
```

---

## Key Differences: SSIS-Heavy vs SQL-Heavy

| Aspect | SSIS-Heavy Approach | SQL-Heavy Approach |
|--------|--------------------|--------------------|
| **Logic Location** | Inside SSIS components | Inside stored procedures |
| **Debugging** | Visual debuggers, data viewers | T-SQL debugging, PRINT statements |
| **Performance** | In-memory transformations | Set-based SQL operations |
| **Maintenance** | Visual Studio/SSDT required | Any SQL editor works |
| **Version Control** | XML files (.dtsx) harder to diff | SQL scripts easy to diff |
| **Reusability** | Package templates, components | Stored procedures callable anywhere |
| **Complexity** | Visual, drag-and-drop | Code-based |
| **Error Handling** | Event handlers, error outputs | TRY/CATCH blocks |
| **Testing** | Data viewers, row counts | Direct SQL queries |
| **Deployment** | SSIS catalog deployment | SQL script execution |

## When to Use Each Approach

### Use SSIS-Heavy When:
- Complex transformations need visual debugging
- Need to connect to multiple heterogeneous sources
- Performance requires in-memory processing
- Team has strong SSIS skills
- Need built-in change data capture (CDC)

### Use SQL-Heavy When:
- Simple set-based transformations
- All sources are SQL Server databases
- Team is stronger in T-SQL than SSIS
- Need easy version control and code reviews
- Want database-resident logic for reusability

## Best Practice: Hybrid Approach

Many production systems use a **hybrid approach**:

1. **SSIS handles**: Orchestration, connectivity, file handling, CDC
2. **SQL handles**: Complex business logic, aggregations, set operations

Example:
```
SSIS Package (Control Flow):
  1. Execute SQL Task: EXEC bronze.sp_initialize_batch
  2. Data Flow Task: Extract from source → Load to Bronze
  3. Execute SQL Task: EXEC silver.sp_transform_customers
  4. Execute SQL Task: EXEC gold.sp_build_fact_sales
  5. Execute SQL Task: EXEC bronze.sp_complete_batch
```

This gives you the best of both worlds!
