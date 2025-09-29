-- =============================================
-- Gold Layer DDL - Business Ready Data Models
-- Purpose: Create optimized star schema and aggregated tables for reporting and analytics
-- Author: SSIS ETL Pipeline
-- Date: 2025-09-29
-- =============================================

USE [DataWarehouse_Gold]
GO

-- Create Gold schema if it doesn't exist
IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'gold')
BEGIN
    EXEC('CREATE SCHEMA gold')
END
GO

-- =============================================
-- Time Dimension (Standard Date Dimension)
-- =============================================

-- Gold Time Dimension
CREATE TABLE gold.dim_time (
    time_key INT PRIMARY KEY, -- Format: YYYYMMDD
    full_date DATE NOT NULL,
    day_of_week INT NOT NULL, -- 1=Sunday, 7=Saturday
    day_name NVARCHAR(10) NOT NULL,
    day_name_short NCHAR(3) NOT NULL,
    day_of_month INT NOT NULL,
    day_of_year INT NOT NULL,
    weekday_flag BIT NOT NULL, -- 1=Weekday, 0=Weekend
    
    week_of_year INT NOT NULL,
    week_of_month INT NOT NULL,
    week_start_date DATE NOT NULL,
    week_end_date DATE NOT NULL,
    
    month_number INT NOT NULL,
    month_name NVARCHAR(10) NOT NULL,
    month_name_short NCHAR(3) NOT NULL,
    month_start_date DATE NOT NULL,
    month_end_date DATE NOT NULL,
    days_in_month INT NOT NULL,
    
    quarter_number INT NOT NULL,
    quarter_name NCHAR(2) NOT NULL, -- Q1, Q2, Q3, Q4
    quarter_start_date DATE NOT NULL,
    quarter_end_date DATE NOT NULL,
    
    year_number INT NOT NULL,
    year_start_date DATE NOT NULL,
    year_end_date DATE NOT NULL,
    is_leap_year BIT NOT NULL,
    
    -- Business calendar fields
    fiscal_year INT NULL,
    fiscal_quarter INT NULL,
    fiscal_month INT NULL,
    is_holiday BIT NOT NULL DEFAULT 0,
    holiday_name NVARCHAR(50) NULL,
    
    -- Relative date calculations
    is_current_day BIT NOT NULL DEFAULT 0,
    is_current_week BIT NOT NULL DEFAULT 0,
    is_current_month BIT NOT NULL DEFAULT 0,
    is_current_quarter BIT NOT NULL DEFAULT 0,
    is_current_year BIT NOT NULL DEFAULT 0,
    
    days_ago INT NULL, -- Days from current date
    weeks_ago INT NULL,
    months_ago INT NULL,
    quarters_ago INT NULL,
    years_ago INT NULL
)
GO

-- =============================================
-- Gold Layer Dimension Tables (Conformed Dimensions)
-- =============================================

-- Gold Customer Dimension (Conformed from Silver)
CREATE TABLE gold.dim_customer (
    customer_key BIGINT PRIMARY KEY,
    customer_id NCHAR(5) NOT NULL,
    company_name NVARCHAR(100) NULL,
    contact_name NVARCHAR(100) NULL,
    contact_title NVARCHAR(100) NULL,
    
    -- Geographic information
    city NVARCHAR(50) NULL,
    region NVARCHAR(50) NULL,
    country NVARCHAR(50) NULL,
    country_code CHAR(2) NULL,
    continent NVARCHAR(30) NULL,
    
    -- Business attributes
    customer_segment NVARCHAR(20) NULL,
    customer_tier NVARCHAR(20) NULL,
    credit_rating NVARCHAR(10) NULL,
    
    -- Calculated metrics
    first_order_date DATE NULL,
    last_order_date DATE NULL,
    total_orders INT NULL DEFAULT 0,
    total_order_value DECIMAL(15,2) NULL DEFAULT 0.00,
    average_order_value DECIMAL(10,2) NULL DEFAULT 0.00,
    customer_lifetime_value DECIMAL(15,2) NULL DEFAULT 0.00,
    
    -- Customer status
    customer_status NVARCHAR(20) NULL, -- 'ACTIVE', 'AT_RISK', 'DORMANT', 'INACTIVE'
    days_since_last_order INT NULL,
    
    -- SCD tracking
    effective_start_date DATETIME2(7) NOT NULL,
    effective_end_date DATETIME2(7) NULL,
    is_current BIT NOT NULL DEFAULT 1,
    
    -- Audit
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL
)
GO

-- Gold Product Dimension (Conformed from Silver)
CREATE TABLE gold.dim_product (
    product_key BIGINT PRIMARY KEY,
    product_id INT NOT NULL,
    product_name NVARCHAR(100) NULL,
    product_description NVARCHAR(500) NULL,
    
    -- Category hierarchy
    category_id INT NULL,
    category_name NVARCHAR(50) NULL,
    product_category NVARCHAR(50) NULL,
    product_subcategory NVARCHAR(50) NULL,
    
    -- Supplier information
    supplier_id INT NULL,
    supplier_name NVARCHAR(100) NULL,
    supplier_country NVARCHAR(50) NULL,
    
    -- Product attributes
    quantity_per_unit NVARCHAR(50) NULL,
    unit_price DECIMAL(10,2) NULL,
    standard_cost DECIMAL(10,2) NULL,
    price_tier NVARCHAR(20) NULL,
    
    -- Inventory information
    units_in_stock INT NULL,
    reorder_level INT NULL,
    discontinued BIT NOT NULL DEFAULT 0,
    discontinue_date DATE NULL,
    
    -- Business classifications
    is_seasonal BIT NOT NULL DEFAULT 0,
    is_perishable BIT NOT NULL DEFAULT 0,
    profit_margin DECIMAL(5,2) NULL,
    
    -- Performance metrics
    total_sales_quantity BIGINT NULL DEFAULT 0,
    total_sales_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    inventory_turnover_ratio DECIMAL(10,2) NULL,
    
    -- Audit
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    is_current BIT NOT NULL DEFAULT 1
)
GO

-- Gold Employee Dimension (Conformed from Silver)
CREATE TABLE gold.dim_employee (
    employee_key BIGINT PRIMARY KEY,
    employee_id INT NOT NULL,
    full_name NVARCHAR(100) NULL,
    first_name NVARCHAR(50) NULL,
    last_name NVARCHAR(50) NULL,
    title NVARCHAR(100) NULL,
    
    -- Organizational hierarchy
    reports_to_employee_id INT NULL,
    reports_to_name NVARCHAR(100) NULL,
    department NVARCHAR(50) NULL,
    job_level INT NULL,
    
    -- Geographic information
    city NVARCHAR(50) NULL,
    region NVARCHAR(50) NULL,
    country NVARCHAR(50) NULL,
    
    -- Employment details
    hire_date DATE NULL,
    termination_date DATE NULL,
    years_of_service DECIMAL(5,2) NULL,
    is_active BIT NOT NULL DEFAULT 1,
    
    -- Performance metrics
    total_sales_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    total_orders_handled INT NULL DEFAULT 0,
    performance_rating NVARCHAR(20) NULL,
    
    -- Audit
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    is_current BIT NOT NULL DEFAULT 1
)
GO

-- Gold Geography Dimension (Conformed from Silver)
CREATE TABLE gold.dim_geography (
    geography_key BIGINT PRIMARY KEY,
    country NVARCHAR(50) NOT NULL,
    country_code CHAR(2) NULL,
    region NVARCHAR(50) NULL,
    city NVARCHAR(50) NULL,
    postal_code NVARCHAR(20) NULL,
    
    -- Geographic hierarchy
    continent NVARCHAR(30) NULL,
    time_zone NVARCHAR(50) NULL,
    currency_code CHAR(3) NULL,
    language_code CHAR(2) NULL,
    
    -- Business metrics
    customer_count INT NULL DEFAULT 0,
    supplier_count INT NULL DEFAULT 0,
    total_sales_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    
    -- Audit
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    modified_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    is_current BIT NOT NULL DEFAULT 1
)
GO

-- =============================================
-- Gold Layer Fact Tables (Star Schema)
-- =============================================

-- Gold Sales Fact Table (Primary fact table)
CREATE TABLE gold.fact_sales (
    sales_fact_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    
    -- Dimension foreign keys
    customer_key BIGINT NOT NULL,
    product_key BIGINT NOT NULL,
    employee_key BIGINT NOT NULL,
    geography_key BIGINT NOT NULL,
    order_date_key INT NOT NULL,
    shipped_date_key INT NULL,
    
    -- Degenerate dimensions (transaction identifiers)
    order_id INT NOT NULL,
    order_line_number INT NOT NULL,
    
    -- Measures (Additive)
    quantity_sold INT NOT NULL DEFAULT 0,
    unit_price DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    unit_cost DECIMAL(10,2) NULL DEFAULT 0.00,
    discount_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    line_total_amount DECIMAL(15,2) NOT NULL DEFAULT 0.00,
    line_cost_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    line_profit_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    freight_amount DECIMAL(10,2) NULL DEFAULT 0.00,
    
    -- Semi-additive measures
    discount_rate DECIMAL(5,4) NOT NULL DEFAULT 0.0000,
    profit_margin DECIMAL(5,2) NULL DEFAULT 0.00,
    
    -- Non-additive measures (flags and indicators)
    is_rush_order BIT NOT NULL DEFAULT 0,
    is_international_order BIT NOT NULL DEFAULT 0,
    is_large_order BIT NOT NULL DEFAULT 0,
    is_discounted BIT NOT NULL DEFAULT 0,
    
    -- Business classifications
    quantity_tier NVARCHAR(20) NULL,
    discount_tier NVARCHAR(20) NULL,
    order_priority NVARCHAR(20) NULL,
    
    -- Calculated fields
    days_to_ship INT NULL,
    shipping_delay_days INT NULL,
    
    -- Audit fields
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    
    -- Foreign key constraints
    CONSTRAINT FK_gold_fact_sales_customer FOREIGN KEY (customer_key) 
        REFERENCES gold.dim_customer(customer_key),
    CONSTRAINT FK_gold_fact_sales_product FOREIGN KEY (product_key) 
        REFERENCES gold.dim_product(product_key),
    CONSTRAINT FK_gold_fact_sales_employee FOREIGN KEY (employee_key) 
        REFERENCES gold.dim_employee(employee_key),
    CONSTRAINT FK_gold_fact_sales_geography FOREIGN KEY (geography_key) 
        REFERENCES gold.dim_geography(geography_key),
    CONSTRAINT FK_gold_fact_sales_order_date FOREIGN KEY (order_date_key) 
        REFERENCES gold.dim_time(time_key),
    CONSTRAINT FK_gold_fact_sales_shipped_date FOREIGN KEY (shipped_date_key) 
        REFERENCES gold.dim_time(time_key)
)
GO

-- Gold Inventory Fact Table (Snapshot fact table)
CREATE TABLE gold.fact_inventory (
    inventory_fact_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    
    -- Dimension foreign keys
    product_key BIGINT NOT NULL,
    snapshot_date_key INT NOT NULL,
    
    -- Snapshot measures
    units_in_stock INT NOT NULL DEFAULT 0,
    units_on_order INT NOT NULL DEFAULT 0,
    reorder_level INT NOT NULL DEFAULT 0,
    units_allocated INT NOT NULL DEFAULT 0, -- Reserved for orders
    units_available INT NOT NULL DEFAULT 0, -- Available for sale
    
    -- Calculated measures
    days_of_inventory INT NULL,
    inventory_value DECIMAL(15,2) NULL DEFAULT 0.00,
    inventory_turnover_ratio DECIMAL(10,2) NULL,
    
    -- Inventory status flags
    is_out_of_stock BIT NOT NULL DEFAULT 0,
    is_low_stock BIT NOT NULL DEFAULT 0,
    is_overstock BIT NOT NULL DEFAULT 0,
    needs_reorder BIT NOT NULL DEFAULT 0,
    
    -- Audit fields
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    
    CONSTRAINT FK_gold_fact_inventory_product FOREIGN KEY (product_key) 
        REFERENCES gold.dim_product(product_key),
    CONSTRAINT FK_gold_fact_inventory_date FOREIGN KEY (snapshot_date_key) 
        REFERENCES gold.dim_time(time_key)
)
GO

-- =============================================
-- Gold Layer Aggregated Tables (OLAP Cubes)
-- =============================================

-- Monthly Sales Summary
CREATE TABLE gold.agg_monthly_sales (
    monthly_sales_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    
    -- Dimension keys
    customer_key BIGINT NOT NULL,
    product_key BIGINT NOT NULL,
    geography_key BIGINT NOT NULL,
    year_month INT NOT NULL, -- Format: YYYYMM
    
    -- Aggregated measures
    total_quantity_sold BIGINT NOT NULL DEFAULT 0,
    total_sales_amount DECIMAL(15,2) NOT NULL DEFAULT 0.00,
    total_cost_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    total_profit_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    total_discount_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    total_freight_amount DECIMAL(10,2) NULL DEFAULT 0.00,
    
    -- Count measures
    order_count INT NOT NULL DEFAULT 0,
    order_line_count INT NOT NULL DEFAULT 0,
    unique_customers INT NOT NULL DEFAULT 0,
    unique_products INT NOT NULL DEFAULT 0,
    
    -- Calculated measures
    average_order_value DECIMAL(10,2) NULL DEFAULT 0.00,
    average_line_value DECIMAL(10,2) NULL DEFAULT 0.00,
    profit_margin_percent DECIMAL(5,2) NULL DEFAULT 0.00,
    
    -- Audit fields
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    
    CONSTRAINT FK_gold_agg_monthly_customer FOREIGN KEY (customer_key) 
        REFERENCES gold.dim_customer(customer_key),
    CONSTRAINT FK_gold_agg_monthly_product FOREIGN KEY (product_key) 
        REFERENCES gold.dim_product(product_key),
    CONSTRAINT FK_gold_agg_monthly_geography FOREIGN KEY (geography_key) 
        REFERENCES gold.dim_geography(geography_key)
)
GO

-- Customer Lifetime Value Summary
CREATE TABLE gold.agg_customer_lifetime_value (
    clv_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    
    customer_key BIGINT NOT NULL,
    
    -- Lifetime metrics
    first_order_date DATE NULL,
    last_order_date DATE NULL,
    customer_lifespan_days INT NULL,
    total_orders INT NOT NULL DEFAULT 0,
    total_order_lines INT NOT NULL DEFAULT 0,
    
    -- Financial metrics
    total_sales_amount DECIMAL(15,2) NOT NULL DEFAULT 0.00,
    total_profit_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    total_discount_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    average_order_value DECIMAL(10,2) NULL DEFAULT 0.00,
    
    -- Behavioral metrics
    order_frequency DECIMAL(10,2) NULL, -- Orders per month
    average_days_between_orders DECIMAL(10,2) NULL,
    preferred_product_category NVARCHAR(50) NULL,
    preferred_order_day NVARCHAR(10) NULL,
    
    -- Predictive metrics
    predicted_clv DECIMAL(15,2) NULL,
    churn_probability DECIMAL(5,2) NULL,
    next_order_prediction_date DATE NULL,
    
    -- Customer segmentation
    rfm_recency_score INT NULL, -- 1-5 scale
    rfm_frequency_score INT NULL, -- 1-5 scale
    rfm_monetary_score INT NULL, -- 1-5 scale
    rfm_segment NVARCHAR(20) NULL,
    
    -- Audit fields
    calculation_date DATE NOT NULL DEFAULT GETDATE(),
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    
    CONSTRAINT FK_gold_agg_clv_customer FOREIGN KEY (customer_key) 
        REFERENCES gold.dim_customer(customer_key)
)
GO

-- Product Performance Summary
CREATE TABLE gold.agg_product_performance (
    product_performance_key BIGINT IDENTITY(1,1) PRIMARY KEY,
    
    product_key BIGINT NOT NULL,
    analysis_period NVARCHAR(20) NOT NULL, -- 'MONTHLY', 'QUARTERLY', 'YEARLY'
    period_start_date DATE NOT NULL,
    period_end_date DATE NOT NULL,
    
    -- Sales metrics
    total_quantity_sold BIGINT NOT NULL DEFAULT 0,
    total_sales_amount DECIMAL(15,2) NOT NULL DEFAULT 0.00,
    total_profit_amount DECIMAL(15,2) NULL DEFAULT 0.00,
    unique_customers INT NOT NULL DEFAULT 0,
    
    -- Performance indicators
    sales_rank INT NULL,
    profit_rank INT NULL,
    quantity_rank INT NULL,
    growth_rate_percent DECIMAL(5,2) NULL,
    
    -- Inventory metrics
    average_inventory_level DECIMAL(10,2) NULL,
    inventory_turnover_ratio DECIMAL(10,2) NULL,
    stockout_days INT NULL DEFAULT 0,
    
    -- Market analysis
    market_share_percent DECIMAL(5,2) NULL,
    price_elasticity DECIMAL(10,4) NULL,
    seasonal_index DECIMAL(5,2) NULL,
    
    -- Classification
    abc_classification CHAR(1) NULL, -- A, B, or C
    xyz_classification CHAR(1) NULL, -- X, Y, or Z (demand variability)
    product_lifecycle_stage NVARCHAR(20) NULL, -- 'INTRODUCTION', 'GROWTH', 'MATURITY', 'DECLINE'
    
    -- Audit fields
    created_date DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    batch_id BIGINT NOT NULL,
    
    CONSTRAINT FK_gold_agg_product_perf FOREIGN KEY (product_key) 
        REFERENCES gold.dim_product(product_key)
)
GO

-- =============================================
-- Performance Indexes
-- =============================================

-- Time dimension indexes
CREATE NONCLUSTERED INDEX IX_gold_dim_time_date_components 
ON gold.dim_time (year_number, quarter_number, month_number)
GO

CREATE NONCLUSTERED INDEX IX_gold_dim_time_relative_flags 
ON gold.dim_time (is_current_month, is_current_quarter, is_current_year)
GO

-- Sales fact table indexes
CREATE NONCLUSTERED INDEX IX_gold_fact_sales_customer_date 
ON gold.fact_sales (customer_key, order_date_key)
GO

CREATE NONCLUSTERED INDEX IX_gold_fact_sales_product_date 
ON gold.fact_sales (product_key, order_date_key)
GO

CREATE NONCLUSTERED INDEX IX_gold_fact_sales_employee_date 
ON gold.fact_sales (employee_key, order_date_key)
GO

CREATE NONCLUSTERED INDEX IX_gold_fact_sales_geography_date 
ON gold.fact_sales (geography_key, order_date_key)
GO

CREATE NONCLUSTERED INDEX IX_gold_fact_sales_order_id 
ON gold.fact_sales (order_id, order_line_number)
GO

-- Inventory fact table indexes
CREATE NONCLUSTERED INDEX IX_gold_fact_inventory_product_date 
ON gold.fact_inventory (product_key, snapshot_date_key)
GO

-- Aggregated table indexes
CREATE NONCLUSTERED INDEX IX_gold_agg_monthly_sales_period 
ON gold.agg_monthly_sales (year_month, customer_key, product_key)
GO

CREATE NONCLUSTERED INDEX IX_gold_agg_clv_customer_metrics 
ON gold.agg_customer_lifetime_value (customer_key, total_sales_amount DESC)
GO

-- =============================================
-- Business Intelligence Views
-- =============================================

-- Sales Dashboard View
CREATE VIEW gold.vw_sales_dashboard
AS
SELECT 
    t.year_number,
    t.quarter_number,
    t.month_number,
    t.month_name,
    c.customer_segment,
    c.country,
    p.category_name,
    p.product_category,
    e.department,
    
    -- Measures
    SUM(f.quantity_sold) AS total_quantity,
    SUM(f.line_total_amount) AS total_sales,
    SUM(f.line_profit_amount) AS total_profit,
    SUM(f.discount_amount) AS total_discount,
    COUNT(DISTINCT f.order_id) AS order_count,
    COUNT(DISTINCT f.customer_key) AS unique_customers,
    
    -- Calculated measures
    AVG(f.line_total_amount) AS avg_line_value,
    SUM(f.line_profit_amount) / NULLIF(SUM(f.line_total_amount), 0) * 100 AS profit_margin_percent
    
FROM gold.fact_sales f
INNER JOIN gold.dim_time t ON f.order_date_key = t.time_key
INNER JOIN gold.dim_customer c ON f.customer_key = c.customer_key
INNER JOIN gold.dim_product p ON f.product_key = p.product_key
INNER JOIN gold.dim_employee e ON f.employee_key = e.employee_key
WHERE c.is_current = 1 
  AND p.is_current = 1 
  AND e.is_current = 1
GROUP BY t.year_number, t.quarter_number, t.month_number, t.month_name,
         c.customer_segment, c.country, p.category_name, p.product_category, e.department
GO

-- Top Customers View
CREATE VIEW gold.vw_top_customers
AS
SELECT TOP 100
    c.customer_id,
    c.company_name,
    c.country,
    c.customer_segment,
    c.customer_tier,
    clv.total_orders,
    clv.total_sales_amount,
    clv.average_order_value,
    clv.customer_lifespan_days,
    clv.rfm_segment,
    c.customer_status,
    c.days_since_last_order
FROM gold.dim_customer c
INNER JOIN gold.agg_customer_lifetime_value clv ON c.customer_key = clv.customer_key
WHERE c.is_current = 1
ORDER BY clv.total_sales_amount DESC
GO

-- Product Performance View
CREATE VIEW gold.vw_product_performance
AS
SELECT 
    p.product_id,
    p.product_name,
    p.category_name,
    p.supplier_name,
    pp.total_quantity_sold,
    pp.total_sales_amount,
    pp.total_profit_amount,
    pp.sales_rank,
    pp.profit_rank,
    pp.growth_rate_percent,
    pp.abc_classification,
    pp.product_lifecycle_stage,
    p.discontinued,
    p.units_in_stock
FROM gold.dim_product p
INNER JOIN gold.agg_product_performance pp ON p.product_key = pp.product_key
WHERE p.is_current = 1
  AND pp.analysis_period = 'YEARLY'
  AND pp.period_end_date = (
      SELECT MAX(period_end_date) 
      FROM gold.agg_product_performance 
      WHERE analysis_period = 'YEARLY'
  )
GO

PRINT 'Gold layer DDL script completed successfully'
GO
