-- =============================================
-- Silver Layer DDL - Cleansed & Enriched Data
-- Purpose: Create tables for cleansed, validated, and business-rule applied data
-- Author: SSIS ETL Pipeline
-- Date: 2025-09-29
-- =============================================

USE [DataWarehouse_Silver]
GO

-- Create Silver schema if it doesn't exist
IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'silver')
BEGIN
    EXEC('CREATE SCHEMA silver')
END
GO

-- =============================================
-- Reference and Lookup Tables
-- =============================================

-- Data Quality Rules Configuration
CREATE TABLE silver.data_quality_rules (
    rule_id INT IDENTITY(1,1) PRIMARY KEY,
    table_name NVARCHAR(100) NOT NULL,
    column_name NVARCHAR(100) NOT NULL,
    rule_type NVARCHAR(50) NOT NULL, -- 'NOT_NULL', 'RANGE', 'FORMAT', 'LOOKUP', 'CUSTOM'
    rule_expression NVARCHAR(500) NOT NULL,
    severity NVARCHAR(20) NOT NULL DEFAULT 'WARNING',
    is_active BIT NOT NULL DEFAULT 1,
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    CONSTRAINT CK_dqr_severity CHECK (severity IN ('INFO', 'WARNING', 'ERROR', 'CRITICAL'))
)
GO

-- Business Rule Configurations
CREATE TABLE silver.business_rules (
    rule_id INT IDENTITY(1,1) PRIMARY KEY,
    rule_name NVARCHAR(100) NOT NULL,
    rule_description NVARCHAR(500) NOT NULL,
    rule_category NVARCHAR(50) NOT NULL, -- 'CUSTOMER', 'PRODUCT', 'ORDER', 'FINANCIAL'
    rule_logic NVARCHAR(MAX) NOT NULL, -- SQL expression or stored procedure name
    priority INT NOT NULL DEFAULT 1, -- 1=High, 2=Medium, 3=Low
    is_active BIT NOT NULL DEFAULT 1,
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE()
)
GO

-- Customer Segmentation Lookup
CREATE TABLE silver.customer_segments (
    segment_id INT IDENTITY(1,1) PRIMARY KEY,
    segment_code NVARCHAR(20) NOT NULL UNIQUE,
    segment_name NVARCHAR(100) NOT NULL,
    segment_description NVARCHAR(500) NULL,
    min_order_value DECIMAL(10,2) NULL,
    max_order_value DECIMAL(10,2) NULL,
    min_order_frequency INT NULL,
    is_active BIT NOT NULL DEFAULT 1
)
GO

-- Insert default customer segments
INSERT INTO silver.customer_segments (segment_code, segment_name, segment_description, min_order_value, max_order_value, min_order_frequency)
VALUES 
    ('VIP', 'VIP Customer', 'High-value customers with frequent orders', 5000.00, NULL, 10),
    ('REGULAR', 'Regular Customer', 'Standard customers with moderate activity', 500.00, 4999.99, 3),
    ('NEW', 'New Customer', 'Recently acquired customers', 0.00, 499.99, 1),
    ('INACTIVE', 'Inactive Customer', 'Customers with no recent activity', NULL, NULL, 0),
    ('UNKNOWN', 'Unknown Segment', 'Default segment for unclassified customers', NULL, NULL, NULL)
GO

-- =============================================
-- Silver Layer Dimension Tables
-- =============================================

-- Silver Customer Dimension (SCD Type 2)
CREATE TABLE silver.dim_customers (
    customer_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    customer_id NCHAR(5) NOT NULL, -- Business key
    company_name NVARCHAR(100) NULL, -- Increased size for cleansed data
    contact_name NVARCHAR(100) NULL,
    contact_title NVARCHAR(100) NULL,
    
    -- Cleansed and standardized address fields
    address_line1 NVARCHAR(100) NULL,
    address_line2 NVARCHAR(100) NULL,
    city NVARCHAR(50) NULL,
    region NVARCHAR(50) NULL,
    postal_code NVARCHAR(20) NULL,
    country NVARCHAR(50) NULL,
    country_code CHAR(2) NULL, -- ISO country code
    
    -- Cleansed contact information
    phone_number NVARCHAR(50) NULL,
    phone_country_code NVARCHAR(10) NULL,
    fax_number NVARCHAR(50) NULL,
    email_address NVARCHAR(255) NULL, -- Derived/enriched field
    
    -- Business enrichment fields
    customer_segment_code NVARCHAR(20) NULL,
    customer_tier NVARCHAR(20) NULL, -- 'PLATINUM', 'GOLD', 'SILVER', 'BRONZE'
    credit_rating NVARCHAR(10) NULL, -- 'EXCELLENT', 'GOOD', 'FAIR', 'POOR'
    preferred_language NVARCHAR(10) NULL,
    time_zone NVARCHAR(50) NULL,
    
    -- Calculated fields
    first_order_date DATE NULL,
    last_order_date DATE NULL,
    total_orders INT NULL DEFAULT 0,
    total_order_value DECIMAL(15,2) NULL DEFAULT 0.00,
    average_order_value DECIMAL(10,2) NULL DEFAULT 0.00,
    customer_lifetime_value DECIMAL(15,2) NULL DEFAULT 0.00,
    
    -- Data quality indicators
    data_quality_score DECIMAL(5,2) NULL,
    completeness_score DECIMAL(5,2) NULL,
    accuracy_score DECIMAL(5,2) NULL,
    
    -- SCD Type 2 fields
    effective_start_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    effective_end_date DATETIME2(7) NULL,
    is_current BIT NOT NULL DEFAULT 1,
    change_reason NVARCHAR(100) NULL,
    
    -- Audit fields
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    created_by NVARCHAR(100) NOT NULL DEFAULT SYSTEM_USER,
    batch_id BIGINT NOT NULL,
    
    CONSTRAINT FK_silver_dim_customers_segment FOREIGN KEY (customer_segment_code) 
        REFERENCES silver.customer_segments(segment_code)
)
GO

-- Silver Product Dimension
CREATE TABLE silver.dim_products (
    product_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    product_id INT NOT NULL, -- Business key
    product_name NVARCHAR(100) NULL,
    product_description NVARCHAR(500) NULL, -- Enhanced description
    
    -- Supplier information (denormalized for performance)
    supplier_id INT NULL,
    supplier_name NVARCHAR(100) NULL,
    supplier_country NVARCHAR(50) NULL,
    
    -- Category information (denormalized)
    category_id INT NULL,
    category_name NVARCHAR(50) NULL,
    category_description NVARCHAR(500) NULL,
    
    -- Product details
    quantity_per_unit NVARCHAR(50) NULL,
    unit_price DECIMAL(10,2) NULL,
    standard_cost DECIMAL(10,2) NULL, -- Calculated field
    units_in_stock INT NULL,
    units_on_order INT NULL,
    reorder_level INT NULL,
    discontinued BIT NOT NULL DEFAULT 0,
    discontinue_date DATE NULL,
    
    -- Business classifications
    product_category NVARCHAR(50) NULL, -- 'BEVERAGE', 'DAIRY', 'MEAT', etc.
    product_subcategory NVARCHAR(50) NULL,
    price_tier NVARCHAR(20) NULL, -- 'PREMIUM', 'STANDARD', 'ECONOMY'
    is_seasonal BIT NOT NULL DEFAULT 0,
    is_perishable BIT NOT NULL DEFAULT 0,
    
    -- Calculated business metrics
    profit_margin DECIMAL(5,2) NULL,
    inventory_turnover_ratio DECIMAL(10,2) NULL,
    days_in_inventory INT NULL,
    total_sales_quantity BIGINT NULL DEFAULT 0,
    total_sales_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    
    -- Data quality indicators
    data_quality_score DECIMAL(5,2) NULL,
    
    -- Audit fields
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    is_current BIT NOT NULL DEFAULT 1
)
GO

-- Silver Employee Dimension
CREATE TABLE silver.dim_employees (
    employee_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    employee_id INT NOT NULL, -- Business key
    
    -- Personal information (cleansed)
    first_name NVARCHAR(50) NULL,
    last_name NVARCHAR(50) NULL,
    full_name NVARCHAR(100) NULL, -- Calculated field
    title NVARCHAR(100) NULL,
    title_of_courtesy NVARCHAR(50) NULL,
    
    -- Dates with validation
    birth_date DATE NULL,
    hire_date DATE NULL,
    termination_date DATE NULL,
    
    -- Address information (standardized)
    address_line1 NVARCHAR(100) NULL,
    city NVARCHAR(50) NULL,
    region NVARCHAR(50) NULL,
    postal_code NVARCHAR(20) NULL,
    country NVARCHAR(50) NULL,
    
    -- Contact information
    home_phone NVARCHAR(50) NULL,
    extension NVARCHAR(10) NULL,
    email_address NVARCHAR(255) NULL, -- Derived field
    
    -- Organizational hierarchy
    reports_to_employee_id INT NULL,
    reports_to_name NVARCHAR(100) NULL,
    department NVARCHAR(50) NULL, -- Derived from title
    job_level INT NULL, -- 1=Executive, 2=Manager, 3=Representative
    
    -- Calculated fields
    age_at_hire INT NULL,
    current_age INT NULL,
    years_of_service DECIMAL(5,2) NULL,
    total_sales_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    total_orders_handled INT NULL DEFAULT 0,
    
    -- Performance indicators
    performance_rating NVARCHAR(20) NULL, -- 'EXCELLENT', 'GOOD', 'SATISFACTORY', 'NEEDS_IMPROVEMENT'
    is_active BIT NOT NULL DEFAULT 1,
    
    -- Data quality
    data_quality_score DECIMAL(5,2) NULL,
    
    -- Audit fields
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    is_current BIT NOT NULL DEFAULT 1
)
GO

-- Silver Geography Dimension (Derived from customer/employee data)
CREATE TABLE silver.dim_geography (
    geography_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    
    -- Geographic hierarchy
    country NVARCHAR(50) NOT NULL,
    country_code CHAR(2) NULL,
    region NVARCHAR(50) NULL,
    state_province NVARCHAR(50) NULL,
    city NVARCHAR(50) NULL,
    postal_code NVARCHAR(20) NULL,
    
    -- Geographic attributes
    continent NVARCHAR(30) NULL,
    time_zone NVARCHAR(50) NULL,
    currency_code CHAR(3) NULL,
    language_code CHAR(2) NULL,
    
    -- Calculated fields
    customer_count INT NULL DEFAULT 0,
    supplier_count INT NULL DEFAULT 0,
    total_sales_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    
    -- Audit fields
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    is_current BIT NOT NULL DEFAULT 1,
    
    CONSTRAINT UQ_geography_composite UNIQUE (country, region, city, postal_code)
)
GO

-- =============================================
-- Silver Layer Fact Tables
-- =============================================

-- Silver Orders Fact Table
CREATE TABLE silver.fact_orders (
    order_fact_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    
    -- Business keys
    order_id INT NOT NULL,
    
    -- Foreign keys to dimensions
    customer_key BIGINT NULL,
    employee_key BIGINT NULL,
    ship_geography_key BIGINT NULL,
    order_date_key INT NULL, -- Reference to date dimension
    required_date_key INT NULL,
    shipped_date_key INT NULL,
    
    -- Order attributes
    order_date DATE NULL,
    required_date DATE NULL,
    shipped_date DATE NULL,
    ship_via_shipper_id INT NULL,
    
    -- Shipping information (cleansed)
    ship_name NVARCHAR(100) NULL,
    ship_address_line1 NVARCHAR(100) NULL,
    ship_city NVARCHAR(50) NULL,
    ship_region NVARCHAR(50) NULL,
    ship_postal_code NVARCHAR(20) NULL,
    ship_country NVARCHAR(50) NULL,
    
    -- Measures
    freight_amount DECIMAL(10,2) NULL DEFAULT 0.00,
    order_total_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    order_total_quantity INT NULL DEFAULT 0,
    order_line_count INT NULL DEFAULT 0,
    order_discount_amount DECIMAL(10,2) NULL DEFAULT 0.00,
    
    -- Calculated measures
    days_to_ship INT NULL,
    days_to_require INT NULL,
    shipping_delay_days INT NULL, -- Negative if early, positive if late
    order_priority NVARCHAR(20) NULL, -- 'HIGH', 'MEDIUM', 'LOW'
    
    -- Business flags
    is_rush_order BIT NOT NULL DEFAULT 0,
    is_international_order BIT NOT NULL DEFAULT 0,
    is_large_order BIT NOT NULL DEFAULT 0, -- Based on amount threshold
    order_status NVARCHAR(20) NULL, -- 'PENDING', 'SHIPPED', 'DELIVERED', 'CANCELLED'
    
    -- Data quality
    data_quality_score DECIMAL(5,2) NULL,
    
    -- Audit fields
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    
    CONSTRAINT FK_silver_fact_orders_customer FOREIGN KEY (customer_key) 
        REFERENCES silver.dim_customers(customer_key),
    CONSTRAINT FK_silver_fact_orders_employee FOREIGN KEY (employee_key) 
        REFERENCES silver.dim_employees(employee_key),
    CONSTRAINT FK_silver_fact_orders_geography FOREIGN KEY (ship_geography_key) 
        REFERENCES silver.dim_geography(geography_key)
)
GO

-- Silver Order Details Fact Table
CREATE TABLE silver.fact_order_details (
    order_detail_fact_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    
    -- Business keys
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    
    -- Foreign keys
    order_fact_key BIGINT NULL,
    product_key BIGINT NULL,
    customer_key BIGINT NULL, -- Denormalized from order
    
    -- Line item attributes
    unit_price DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    quantity INT NOT NULL DEFAULT 1,
    discount_rate DECIMAL(5,4) NOT NULL DEFAULT 0.0000,
    
    -- Calculated measures
    line_total_amount DECIMAL(15,2) NOT NULL DEFAULT 0.00,
    discount_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    net_amount DECIMAL(15,2) NOT NULL DEFAULT 0.00,
    unit_cost DECIMAL(10,2) NULL DEFAULT 0.00, -- From product dimension
    line_profit DECIMAL(15,2) NULL DEFAULT 0.00,
    profit_margin DECIMAL(5,2) NULL DEFAULT 0.00,
    
    -- Business classifications
    price_variance_percent DECIMAL(5,2) NULL, -- Variance from standard price
    quantity_tier NVARCHAR(20) NULL, -- 'SMALL', 'MEDIUM', 'LARGE', 'BULK'
    discount_tier NVARCHAR(20) NULL, -- 'NONE', 'STANDARD', 'HIGH', 'PROMOTIONAL'
    
    -- Data quality
    data_quality_score DECIMAL(5,2) NULL,
    
    -- Audit fields
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    
    CONSTRAINT FK_silver_fact_order_details_order FOREIGN KEY (order_fact_key) 
        REFERENCES silver.fact_orders(order_fact_key),
    CONSTRAINT FK_silver_fact_order_details_product FOREIGN KEY (product_key) 
        REFERENCES silver.dim_products(product_key),
    CONSTRAINT FK_silver_fact_order_details_customer FOREIGN KEY (customer_key) 
        REFERENCES silver.dim_customers(customer_key)
)
GO

-- =============================================
-- Data Quality and Monitoring Tables
-- =============================================

-- Silver Layer Data Quality Summary
CREATE TABLE silver.data_quality_summary (
    summary_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    table_name NVARCHAR(100) NOT NULL,
    total_records BIGINT NOT NULL,
    valid_records BIGINT NOT NULL,
    invalid_records BIGINT NOT NULL,
    duplicate_records BIGINT NOT NULL,
    null_key_records BIGINT NOT NULL,
    quality_score DECIMAL(5,2) NOT NULL,
    completeness_score DECIMAL(5,2) NOT NULL,
    accuracy_score DECIMAL(5,2) NOT NULL,
    consistency_score DECIMAL(5,2) NOT NULL,
    summary_date DATETIME2(7) NOT NULL DEFAULT GETDATE()
)
GO

-- Business Rule Violations Log
CREATE TABLE silver.business_rule_violations (
    violation_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    rule_id INT NOT NULL,
    table_name NVARCHAR(100) NOT NULL,
    record_key NVARCHAR(100) NOT NULL,
    violation_description NVARCHAR(500) NOT NULL,
    violation_severity NVARCHAR(20) NOT NULL,
    violation_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    resolved BIT NOT NULL DEFAULT 0,
    resolution_action NVARCHAR(200) NULL,
    
    CONSTRAINT FK_silver_violations_rule FOREIGN KEY (rule_id) 
        REFERENCES silver.business_rules(rule_id)
)
GO

-- =============================================
-- Indexes for Performance
-- =============================================

-- Customer dimension indexes
CREATE NONCLUSTERED INDEX IX_silver_dim_customers_business_key 
ON silver.dim_customers (customer_id, is_current)
GO

CREATE NONCLUSTERED INDEX IX_silver_dim_customers_segment 
ON silver.dim_customers (customer_segment_code, is_current)
GO

CREATE NONCLUSTERED INDEX IX_silver_dim_customers_scd 
ON silver.dim_customers (effective_start_date, effective_end_date, is_current)
GO

-- Product dimension indexes
CREATE NONCLUSTERED INDEX IX_silver_dim_products_business_key 
ON silver.dim_products (product_id, is_current)
GO

CREATE NONCLUSTERED INDEX IX_silver_dim_products_category 
ON silver.dim_products (category_id, is_current)
GO

-- Employee dimension indexes
CREATE NONCLUSTERED INDEX IX_silver_dim_employees_business_key 
ON silver.dim_employees (employee_id, is_current)
GO

-- Geography dimension indexes
CREATE NONCLUSTERED INDEX IX_silver_dim_geography_country_region 
ON silver.dim_geography (country, region, is_current)
GO

-- Orders fact indexes
CREATE NONCLUSTERED INDEX IX_silver_fact_orders_customer_date 
ON silver.fact_orders (customer_key, order_date)
GO

CREATE NONCLUSTERED INDEX IX_silver_fact_orders_employee_date 
ON silver.fact_orders (employee_key, order_date)
GO

CREATE NONCLUSTERED INDEX IX_silver_fact_orders_date_range 
ON silver.fact_orders (order_date, shipped_date)
GO

-- Order details fact indexes
CREATE NONCLUSTERED INDEX IX_silver_fact_order_details_product 
ON silver.fact_order_details (product_key, order_id)
GO

CREATE NONCLUSTERED INDEX IX_silver_fact_order_details_customer 
ON silver.fact_order_details (customer_key, product_key)
GO

-- =============================================
-- Views for Data Quality and Business Logic
-- =============================================

-- View for current customer records (SCD Type 2)
CREATE VIEW silver.vw_current_customers
AS
SELECT *
FROM silver.dim_customers
WHERE is_current = 1
GO

-- View for data quality dashboard
CREATE VIEW silver.vw_data_quality_dashboard
AS
SELECT 
    dqs.batch_id,
    dqs.table_name,
    dqs.total_records,
    dqs.valid_records,
    dqs.invalid_records,
    dqs.quality_score,
    COUNT(brv.violation_id) AS total_violations,
    SUM(CASE WHEN brv.violation_severity = 'CRITICAL' THEN 1 ELSE 0 END) AS critical_violations,
    SUM(CASE WHEN brv.violation_severity = 'ERROR' THEN 1 ELSE 0 END) AS error_violations,
    MAX(dqs.summary_date) AS last_updated
FROM silver.data_quality_summary dqs
LEFT JOIN silver.business_rule_violations brv ON dqs.batch_id = brv.batch_id 
    AND dqs.table_name = brv.table_name
GROUP BY dqs.batch_id, dqs.table_name, dqs.total_records, dqs.valid_records, 
         dqs.invalid_records, dqs.quality_score
GO

-- View for customer analytics
CREATE VIEW silver.vw_customer_analytics
AS
SELECT 
    c.customer_key,
    c.customer_id,
    c.company_name,
    c.customer_segment_code,
    c.customer_tier,
    c.total_orders,
    c.total_order_value,
    c.average_order_value,
    c.customer_lifetime_value,
    c.first_order_date,
    c.last_order_date,
    DATEDIFF(DAY, c.last_order_date, GETDATE()) AS days_since_last_order,
    CASE 
        WHEN DATEDIFF(DAY, c.last_order_date, GETDATE()) <= 30 THEN 'ACTIVE'
        WHEN DATEDIFF(DAY, c.last_order_date, GETDATE()) <= 90 THEN 'AT_RISK'
        WHEN DATEDIFF(DAY, c.last_order_date, GETDATE()) <= 365 THEN 'DORMANT'
        ELSE 'INACTIVE'
    END AS customer_status,
    c.data_quality_score
FROM silver.dim_customers c
WHERE c.is_current = 1
GO

PRINT 'Silver layer DDL script completed successfully'
GO
