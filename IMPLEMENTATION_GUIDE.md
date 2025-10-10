# ETL Implementation Guide - SQL-Heavy & SSIS-Heavy Approaches

## What Was Implemented

This project now contains **two complete implementations** of the Medallion Architecture ETL pipeline:

### 1. SQL-Heavy Approach ✅ (Fully Implemented)
All transformation logic in stored procedures, SSIS just orchestrates.

### 2. SSIS-Heavy Approach ✅ (Documented with Examples)
All transformation logic would go in SSIS components (documentation shows how).

---

## 📁 New Files Created

### Stored Procedures (SQL-Heavy Implementation)

```
SQL_Scripts/Stored_Procedures/
├── 00_Master_Orchestration.sql      ← Master ETL pipeline orchestration
├── 01_Bronze_Layer_Procedures.sql   ← Existing (batch tracking, validation)
├── 02_Silver_Layer_Procedures.sql   ← NEW: Silver transformations
└── 03_Gold_Layer_Procedures.sql     ← NEW: Gold aggregations
```

### Documentation

```
Documentation/
├── SSIS_Heavy_Approach_Examples.md  ← NEW: SSIS component examples
└── Implementation_Comparison.md     ← NEW: Detailed comparison
```

---

## 🚀 Quick Start - SQL-Heavy Approach

### Prerequisites

1. SQL Server 2019 or later
2. Three databases created:
   - `DataWarehouse_Bronze`
   - `DataWarehouse_Silver`
   - `DataWarehouse_Gold`

### Step 1: Deploy Table Structures

Execute in order:

```sql
-- 1. Create Bronze tables
:r SQL_Scripts/DDL/01_Bronze_Layer_Tables.sql

-- 2. Create Silver tables
:r SQL_Scripts/DDL/02_Silver_Layer_Tables.sql

-- 3. Create Gold tables
:r SQL_Scripts/DDL/03_Gold_Layer_Tables.sql
```

### Step 2: Deploy Stored Procedures

Execute in order:

```sql
-- 1. Bronze utilities (already exists)
:r SQL_Scripts/Stored_Procedures/01_Bronze_Layer_Procedures.sql

-- 2. Silver transformations (NEW)
:r SQL_Scripts/Stored_Procedures/02_Silver_Layer_Procedures.sql

-- 3. Gold transformations (NEW)
:r SQL_Scripts/Stored_Procedures/03_Gold_Layer_Procedures.sql

-- 4. Master orchestration (NEW)
:r SQL_Scripts/Stored_Procedures/00_Master_Orchestration.sql
```

### Step 3: Load Sample Data (Bronze Layer)

```sql
-- Load test data into Bronze (simulate source system)
-- In production, SSIS would load from Northwind

USE DataWarehouse_Bronze
GO

-- Initialize batch
DECLARE @batch_id BIGINT
EXEC bronze.sp_initialize_batch
    @batch_name = 'Test_Load_20250111',
    @source_system = 'NORTHWIND',
    @package_name = 'Manual_Test',
    @batch_id = @batch_id OUTPUT

-- Sample customer data
INSERT INTO bronze.customers (
    customer_id, company_name, contact_name, city, country, 
    phone, source_system, batch_id
)
VALUES
    ('ALFKI', 'Alfreds Futterkiste', 'Maria Anders', 'Berlin', 'Germany', '030-0074321', 'NORTHWIND', @batch_id),
    ('BONAP', 'Bon app''', 'Laurence Lebihan', 'Marseille', 'France', '91.24.45.40', 'NORTHWIND', @batch_id),
    ('QUEEN', 'Queen Cozinha', 'Lúcia Carvalho', 'São Paulo', 'Brazil', '(11) 555-1189', 'NORTHWIND', @batch_id)

-- Complete batch
EXEC bronze.sp_complete_batch
    @batch_id = @batch_id,
    @status = 'COMPLETED',
    @records_processed = 3,
    @records_failed = 0

SELECT @batch_id AS BatchID
```

### Step 4: Run the Complete Pipeline

```sql
-- Execute master ETL pipeline
EXEC dbo.sp_master_etl_pipeline 
    @load_type = 'FULL',
    @source_system = 'NORTHWIND'
```

You should see output like:

```
╔════════════════════════════════════════════════════════════════╗
║       MASTER ETL PIPELINE - SQL-HEAVY APPROACH                ║
╚════════════════════════════════════════════════════════════════╝

Pipeline Start Time: 2025-01-11 00:22:00.000
Load Type: FULL
Source System: NORTHWIND

┌────────────────────────────────────────────────────────────────┐
│ PHASE 1: BRONZE LAYER - Raw Data Ingestion                    │
└────────────────────────────────────────────────────────────────┘
Batch ID: 12345
...
✓ Bronze layer phase completed

┌────────────────────────────────────────────────────────────────┐
│ PHASE 2: SILVER LAYER - Data Cleansing & Enrichment           │
└────────────────────────────────────────────────────────────────┘
...
✓ Silver layer phase completed

┌────────────────────────────────────────────────────────────────┐
│ PHASE 3: GOLD LAYER - Star Schema & Aggregations              │
└────────────────────────────────────────────────────────────────┘
...
✓ Gold layer phase completed

╔════════════════════════════════════════════════════════════════╗
║                    PIPELINE COMPLETED                          ║
╚════════════════════════════════════════════════════════════════╝

Status: SUCCESS
```

### Step 5: Query Results

```sql
-- View transformed customers in Silver
SELECT TOP 10 * 
FROM DataWarehouse_Silver.silver.dim_customers
ORDER BY created_date DESC

-- View Gold customer dimension
SELECT TOP 10 * 
FROM DataWarehouse_Gold.gold.dim_customer
ORDER BY total_order_value DESC

-- Use business views
SELECT * FROM DataWarehouse_Gold.gold.vw_top_customers
SELECT * FROM DataWarehouse_Gold.gold.vw_sales_dashboard
```

---

## 📋 Individual Component Usage

### Run Only Silver Transformations

```sql
-- If you already have Bronze data and just want to refresh Silver
EXEC dbo.sp_run_silver_only @batch_id = 12345
```

### Run Only Gold Transformations

```sql
-- If Silver is ready and you just want to refresh Gold
EXEC dbo.sp_run_gold_only @batch_id = 12345
```

### Rebuild Entire Gold Layer

```sql
-- Nuclear option: rebuild Gold from all Silver data
EXEC dbo.sp_rebuild_gold_layer
```

### Check Pipeline Status

```sql
-- View batch execution history
SELECT 
    batch_id,
    batch_name,
    start_time,
    end_time,
    status,
    DATEDIFF(MINUTE, start_time, end_time) AS duration_minutes,
    records_processed,
    records_failed
FROM DataWarehouse_Bronze.bronze.etl_batch_control
ORDER BY start_time DESC

-- View data quality issues
SELECT 
    log_id,
    table_name,
    quality_rule,
    violation_count,
    severity,
    log_timestamp
FROM DataWarehouse_Bronze.bronze.data_quality_log
WHERE batch_id = 12345
ORDER BY severity DESC, violation_count DESC
```

---

## 🔧 What Each Procedure Does

### Silver Layer Procedures

**`silver.sp_transform_customers`**
- Reads from `bronze.customers`
- Cleans names, trims spaces, standardizes formats
- Derives email addresses
- Maps country codes
- Calculates data quality scores
- Handles SCD Type 2
- Writes to `silver.dim_customers`

**`silver.sp_transform_products`**
- Reads from `bronze.products`
- Validates pricing
- Calculates profit margins
- Classifies price tiers
- Determines stock status
- Writes to `silver.dim_products`

**`silver.sp_transform_orders`**
- Reads from `bronze.orders` and `bronze.order_details`
- Calculates line totals, profits
- Flags late shipments
- Determines order priority
- Writes to `silver.fact_order_details`

**`silver.sp_run_silver_transformations`** (Master)
- Orchestrates all Silver transformations
- Runs in correct order
- Handles errors
- Provides progress updates

### Gold Layer Procedures

**`gold.sp_build_dim_customer`**
- Reads from `silver.dim_customers`
- Enriches with order metrics
- Calculates customer lifetime value
- Determines customer status (ACTIVE, AT_RISK, DORMANT)
- Assigns credit ratings
- Maps continents
- Writes to `gold.dim_customer`

**`gold.sp_build_dim_product`**
- Reads from `silver.dim_products`
- Calculates sales metrics
- Determines seasonal/perishable flags
- Computes inventory turnover
- Writes to `gold.dim_product`

**`gold.sp_build_dim_time`**
- Generates complete date dimension
- Calculates week/month/quarter/year attributes
- Handles fiscal calendar
- Computes relative date flags
- Writes to `gold.dim_time`

**`gold.sp_build_fact_sales`**
- Reads from `silver.fact_order_details`
- Looks up dimension keys (customer, product, time, geography)
- Calculates measures (profit, margin)
- Flags special orders (international, large, rush)
- Writes to `gold.fact_sales`

**`gold.sp_build_agg_monthly_sales`**
- Aggregates fact table by month
- Pre-calculates totals and averages
- Creates OLAP cube tables
- Writes to `gold.agg_monthly_sales`

**`gold.sp_run_gold_transformations`** (Master)
- Orchestrates all Gold transformations
- Builds dimensions first
- Then builds facts
- Finally builds aggregations
- Handles errors

---

## 🎯 SSIS-Heavy Approach (How It Would Work)

The SSIS-Heavy approach is **documented but not implemented** (because `.dtsx` files require Visual Studio).

See `Documentation/SSIS_Heavy_Approach_Examples.md` for:
- Exact SSIS component configurations
- Derived Column transformation expressions
- Lookup transformation queries
- Conditional Split conditions
- Data flow mappings

### What You'd Need to Create:

1. **SSIS Project in Visual Studio**
2. **Data Flow Tasks** with transformations (instead of stored procedures)
3. **Connection Managers** for Bronze/Silver/Gold databases
4. **Package Parameters** for batch_id, dates, etc.

### Example SSIS Package Structure:

```
Silver_Customer_Transform.dtsx
├── OLE DB Source (Bronze)
├── Derived Column (Clean & Calculate)
├── Lookup (Country Codes)
├── Conditional Split (Data Quality)
└── OLE DB Destination (Silver)
```

See the documentation for complete SQL queries and expressions to use in each component.

---

## 📊 Architecture Diagram

```
┌──────────────────┐
│    Northwind     │
│  Source System   │
└────────┬─────────┘
         │
         │ SSIS Load (or manual INSERT)
         ▼
┌──────────────────┐
│  BRONZE LAYER    │
│  Raw Data        │
└────────┬─────────┘
         │
         │ silver.sp_transform_* procedures
         ▼
┌──────────────────┐
│  SILVER LAYER    │
│  Cleansed Data   │
└────────┬─────────┘
         │
         │ gold.sp_build_* procedures
         ▼
┌──────────────────┐
│   GOLD LAYER     │
│ Star Schema      │
└────────┬─────────┘
         │
         │ Query
         ▼
┌──────────────────┐
│   BI Tools       │
│ Power BI/Tableau │
└──────────────────┘
```

---

## 🧪 Testing the Implementation

### 1. Test Silver Transformations

```sql
-- Load test data to Bronze
USE DataWarehouse_Bronze
DECLARE @batch_id BIGINT = 1

-- Insert test customer with data quality issues
INSERT INTO bronze.customers VALUES (
    'TEST1', '  Test Company  ', NULL, NULL, 
    '123 Main St', NULL, NULL, NULL, 'usa', 
    '  555-1234  ', NULL, 'NORTHWIND', @batch_id, GETDATE()
)

-- Run Silver transform
EXEC DataWarehouse_Silver.silver.sp_transform_customers @batch_id = 1

-- Verify cleansing
SELECT 
    customer_id,           -- Should be 'TEST1' (uppercase, trimmed)
    company_name,          -- Should be 'Test Company' (trimmed)
    contact_name,          -- Should be NULL (preserved)
    country,               -- Should be 'Usa' (proper case)
    country_code,          -- Should be 'US' (mapped)
    phone_number,          -- Should be '555-1234' (trimmed)
    email_address,         -- Should be derived
    data_quality_score     -- Should be calculated
FROM DataWarehouse_Silver.silver.dim_customers
WHERE customer_id = 'TEST1'
```

### 2. Test Gold Aggregations

```sql
-- Verify fact table
SELECT COUNT(*) AS fact_count
FROM DataWarehouse_Gold.gold.fact_sales

-- Verify dimensions
SELECT COUNT(*) AS customer_count
FROM DataWarehouse_Gold.gold.dim_customer
WHERE is_current = 1

-- Test monthly aggregation
DECLARE @current_month INT = YEAR(GETDATE()) * 100 + MONTH(GETDATE())
EXEC DataWarehouse_Gold.gold.sp_build_agg_monthly_sales 
    @year_month = @current_month

SELECT * FROM DataWarehouse_Gold.gold.agg_monthly_sales
WHERE year_month = @current_month
```

---

## 🔍 Troubleshooting

### Error: "Database does not exist"

**Solution**: Create databases first
```sql
CREATE DATABASE DataWarehouse_Bronze
CREATE DATABASE DataWarehouse_Silver
CREATE DATABASE DataWarehouse_Gold
```

### Error: "Stored procedure not found"

**Solution**: Deploy procedures in correct order (Bronze → Silver → Gold → Master)

### Error: "Cannot insert duplicate key"

**Solution**: Check for existing data, procedures have duplicate protection

### No Data in Gold Layer

**Check**:
1. Is there data in Bronze? `SELECT * FROM bronze.customers`
2. Did Silver transform run? `SELECT * FROM silver.dim_customers`
3. Check batch status: `SELECT * FROM bronze.etl_batch_control`

### Performance Issues

**Optimize**:
1. Add indexes on join columns
2. Update statistics: `EXEC sp_updatestats`
3. Check execution plans
4. Increase batch size for large datasets

---

## 📚 Documentation Reference

- **Architecture Overview**: `Documentation/Architecture.md`
- **SSIS Examples**: `Documentation/SSIS_Heavy_Approach_Examples.md`
- **Comparison**: `Documentation/Implementation_Comparison.md`
- **Edge Cases**: `Documentation/EdgeCases.md`

---

## 🎓 Learning Path

### Beginner
1. Read `README.md` - Understand medallion architecture
2. Execute DDL scripts - Create tables
3. Run Step 3 - Load sample data
4. Run Step 4 - Execute pipeline
5. Run Step 5 - Query results

### Intermediate
1. Read individual stored procedures
2. Modify transformation logic
3. Add new calculated fields
4. Create custom aggregations
5. Add validation rules

### Advanced
1. Read SSIS examples documentation
2. Implement hybrid approach
3. Add incremental loading
4. Implement CDC
5. Optimize performance

---

## 🚦 Production Deployment Checklist

- [ ] Create three databases (Bronze, Silver, Gold)
- [ ] Deploy DDL scripts in order
- [ ] Deploy stored procedures in order
- [ ] Test with sample data
- [ ] Configure SQL Server Agent jobs
- [ ] Set up monitoring and alerting
- [ ] Create backup strategy
- [ ] Document connection strings
- [ ] Train operations team
- [ ] Create runbook for failures

---

## 🤝 Support

For questions or issues:
1. Check `Documentation/` folder
2. Review stored procedure comments
3. Check execution logs in `bronze.etl_batch_control`
4. Review data quality logs

---

## 📝 Summary

**What you have now:**
- ✅ Complete SQL-Heavy implementation (ready to use)
- ✅ SSIS-Heavy implementation guide (documented)
- ✅ Master orchestration procedures
- ✅ Full Bronze → Silver → Gold pipeline
- ✅ Data quality validation
- ✅ SCD Type 2 handling
- ✅ Batch tracking and auditing
- ✅ Pre-built aggregations
- ✅ Business intelligence views

**What you can do:**
- Run complete ETL pipeline with one command
- Transform raw data into business-ready analytics
- Track data lineage and quality
- Choose between SQL-heavy or SSIS-heavy approach
- Build upon this foundation for production systems

**Next steps:**
1. Test the SQL-Heavy implementation
2. Load real Northwind data
3. Customize transformations for your needs
4. Consider hybrid approach for production
5. Add scheduling and monitoring

Enjoy your fully functional ETL pipeline! 🎉
