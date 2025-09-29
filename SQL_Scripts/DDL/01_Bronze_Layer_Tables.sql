-- =============================================
-- Bronze Layer DDL - Raw Data Ingestion
-- Purpose: Create tables for raw data from Northwind with minimal transformation
-- Author: SSIS ETL Pipeline
-- Date: 2025-09-29
-- =============================================

USE [DataWarehouse_Bronze]
GO

-- Create Bronze schema if it doesn't exist
IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'bronze')
BEGIN
    EXEC('CREATE SCHEMA bronze')
END
GO

-- =============================================
-- Audit and Control Tables
-- =============================================

-- ETL Batch Control Table
CREATE TABLE bronze.etl_batch_control (
    batch_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_name NVARCHAR(100) NOT NULL,
    start_time DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    end_time DATETIME2(7) NULL,
    status NVARCHAR(20) NOT NULL DEFAULT 'RUNNING',
    records_processed BIGINT DEFAULT 0,
    records_failed BIGINT DEFAULT 0,
    source_system NVARCHAR(50) NOT NULL,
    package_name NVARCHAR(100) NOT NULL,
    created_by NVARCHAR(100) NOT NULL DEFAULT SYSTEM_USER,
    CONSTRAINT CK_batch_status CHECK (status IN ('RUNNING', 'COMPLETED', 'FAILED', 'CANCELLED'))
)
GO

-- Data Quality Log Table
CREATE TABLE bronze.data_quality_log (
    log_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    table_name NVARCHAR(100) NOT NULL,
    column_name NVARCHAR(100) NULL,
    quality_rule NVARCHAR(200) NOT NULL,
    violation_count BIGINT NOT NULL,
    sample_values NVARCHAR(MAX) NULL,
    severity NVARCHAR(20) NOT NULL DEFAULT 'WARNING',
    log_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    CONSTRAINT FK_dq_log_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id),
    CONSTRAINT CK_dq_severity CHECK (severity IN ('INFO', 'WARNING', 'ERROR', 'CRITICAL'))
)
GO

-- =============================================
-- Bronze Layer Tables - Northwind Entities
-- =============================================

-- Bronze Customers Table
CREATE TABLE bronze.customers (
    -- Source columns (exact copy from Northwind)
    customer_id NCHAR(5) NOT NULL,
    company_name NVARCHAR(40) NULL,
    contact_name NVARCHAR(30) NULL,
    contact_title NVARCHAR(30) NULL,
    address NVARCHAR(60) NULL,
    city NVARCHAR(15) NULL,
    region NVARCHAR(15) NULL,
    postal_code NVARCHAR(10) NULL,
    country NVARCHAR(15) NULL,
    phone NVARCHAR(24) NULL,
    fax NVARCHAR(24) NULL,
    
    -- Audit columns
    bronze_record_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    load_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    source_row_hash VARBINARY(32) NULL, -- For change detection
    is_deleted BIT NOT NULL DEFAULT 0,
    data_quality_score DECIMAL(5,2) NULL, -- 0-100 quality score
    
    -- Constraints
    CONSTRAINT FK_bronze_customers_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- Bronze Categories Table
CREATE TABLE bronze.categories (
    -- Source columns
    category_id INT NOT NULL,
    category_name NVARCHAR(15) NULL,
    description NTEXT NULL,
    picture IMAGE NULL,
    
    -- Audit columns
    bronze_record_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    load_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    source_row_hash VARBINARY(32) NULL,
    is_deleted BIT NOT NULL DEFAULT 0,
    data_quality_score DECIMAL(5,2) NULL,
    
    CONSTRAINT FK_bronze_categories_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- Bronze Suppliers Table
CREATE TABLE bronze.suppliers (
    -- Source columns
    supplier_id INT NOT NULL,
    company_name NVARCHAR(40) NULL,
    contact_name NVARCHAR(30) NULL,
    contact_title NVARCHAR(30) NULL,
    address NVARCHAR(60) NULL,
    city NVARCHAR(15) NULL,
    region NVARCHAR(15) NULL,
    postal_code NVARCHAR(10) NULL,
    country NVARCHAR(15) NULL,
    phone NVARCHAR(24) NULL,
    fax NVARCHAR(24) NULL,
    home_page NTEXT NULL,
    
    -- Audit columns
    bronze_record_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    load_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    source_row_hash VARBINARY(32) NULL,
    is_deleted BIT NOT NULL DEFAULT 0,
    data_quality_score DECIMAL(5,2) NULL,
    
    CONSTRAINT FK_bronze_suppliers_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- Bronze Products Table
CREATE TABLE bronze.products (
    -- Source columns
    product_id INT NOT NULL,
    product_name NVARCHAR(40) NULL,
    supplier_id INT NULL,
    category_id INT NULL,
    quantity_per_unit NVARCHAR(20) NULL,
    unit_price MONEY NULL,
    units_in_stock SMALLINT NULL,
    units_on_order SMALLINT NULL,
    reorder_level SMALLINT NULL,
    discontinued BIT NOT NULL DEFAULT 0,
    
    -- Audit columns
    bronze_record_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    load_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    source_row_hash VARBINARY(32) NULL,
    is_deleted BIT NOT NULL DEFAULT 0,
    data_quality_score DECIMAL(5,2) NULL,
    
    CONSTRAINT FK_bronze_products_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- Bronze Employees Table
CREATE TABLE bronze.employees (
    -- Source columns
    employee_id INT NOT NULL,
    last_name NVARCHAR(20) NULL,
    first_name NVARCHAR(10) NULL,
    title NVARCHAR(30) NULL,
    title_of_courtesy NVARCHAR(25) NULL,
    birth_date DATETIME NULL,
    hire_date DATETIME NULL,
    address NVARCHAR(60) NULL,
    city NVARCHAR(15) NULL,
    region NVARCHAR(15) NULL,
    postal_code NVARCHAR(10) NULL,
    country NVARCHAR(15) NULL,
    home_phone NVARCHAR(24) NULL,
    extension NVARCHAR(4) NULL,
    photo IMAGE NULL,
    notes NTEXT NULL,
    reports_to INT NULL,
    photo_path NVARCHAR(255) NULL,
    
    -- Audit columns
    bronze_record_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    load_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    source_row_hash VARBINARY(32) NULL,
    is_deleted BIT NOT NULL DEFAULT 0,
    data_quality_score DECIMAL(5,2) NULL,
    
    CONSTRAINT FK_bronze_employees_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- Bronze Shippers Table
CREATE TABLE bronze.shippers (
    -- Source columns
    shipper_id INT NOT NULL,
    company_name NVARCHAR(40) NULL,
    phone NVARCHAR(24) NULL,
    
    -- Audit columns
    bronze_record_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    load_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    source_row_hash VARBINARY(32) NULL,
    is_deleted BIT NOT NULL DEFAULT 0,
    data_quality_score DECIMAL(5,2) NULL,
    
    CONSTRAINT FK_bronze_shippers_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- Bronze Orders Table
CREATE TABLE bronze.orders (
    -- Source columns
    order_id INT NOT NULL,
    customer_id NCHAR(5) NULL,
    employee_id INT NULL,
    order_date DATETIME NULL,
    required_date DATETIME NULL,
    shipped_date DATETIME NULL,
    ship_via INT NULL,
    freight MONEY NULL DEFAULT 0,
    ship_name NVARCHAR(40) NULL,
    ship_address NVARCHAR(60) NULL,
    ship_city NVARCHAR(15) NULL,
    ship_region NVARCHAR(15) NULL,
    ship_postal_code NVARCHAR(10) NULL,
    ship_country NVARCHAR(15) NULL,
    
    -- Audit columns
    bronze_record_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    load_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    source_row_hash VARBINARY(32) NULL,
    is_deleted BIT NOT NULL DEFAULT 0,
    data_quality_score DECIMAL(5,2) NULL,
    
    CONSTRAINT FK_bronze_orders_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- Bronze Order Details Table
CREATE TABLE bronze.order_details (
    -- Source columns
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    unit_price MONEY NOT NULL DEFAULT 0,
    quantity SMALLINT NOT NULL DEFAULT 1,
    discount REAL NOT NULL DEFAULT 0,
    
    -- Audit columns
    bronze_record_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    source_system NVARCHAR(50) NOT NULL DEFAULT 'NORTHWIND',
    load_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    source_row_hash VARBINARY(32) NULL,
    is_deleted BIT NOT NULL DEFAULT 0,
    data_quality_score DECIMAL(5,2) NULL,
    
    CONSTRAINT FK_bronze_order_details_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- =============================================
-- Edge Case Handling Tables
-- =============================================

-- Error Records Table - For records that fail validation
CREATE TABLE bronze.error_records (
    error_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    source_table NVARCHAR(100) NOT NULL,
    error_type NVARCHAR(50) NOT NULL,
    error_description NVARCHAR(500) NOT NULL,
    raw_data NVARCHAR(MAX) NULL, -- JSON representation of failed record
    error_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    resolved BIT NOT NULL DEFAULT 0,
    resolution_notes NVARCHAR(500) NULL,
    
    CONSTRAINT FK_error_records_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- Duplicate Records Table - For tracking and resolving duplicates
CREATE TABLE bronze.duplicate_records (
    duplicate_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    table_name NVARCHAR(100) NOT NULL,
    source_key_values NVARCHAR(200) NOT NULL,
    duplicate_count INT NOT NULL,
    resolution_strategy NVARCHAR(50) NULL, -- 'KEEP_FIRST', 'KEEP_LAST', 'MANUAL_REVIEW'
    resolved BIT NOT NULL DEFAULT 0,
    created_timestamp DATETIME2(7) NOT NULL DEFAULT GETDATE(),
    
    CONSTRAINT FK_duplicate_records_batch FOREIGN KEY (batch_id) REFERENCES bronze.etl_batch_control(batch_id)
)
GO

-- =============================================
-- Indexes for Performance
-- =============================================

-- Batch control indexes
CREATE NONCLUSTERED INDEX IX_batch_control_status_date 
ON bronze.etl_batch_control (status, start_time)
GO

-- Customer indexes
CREATE NONCLUSTERED INDEX IX_bronze_customers_batch_load 
ON bronze.customers (batch_id, load_timestamp)
GO

CREATE NONCLUSTERED INDEX IX_bronze_customers_source_id 
ON bronze.customers (customer_id, batch_id)
GO

-- Product indexes
CREATE NONCLUSTERED INDEX IX_bronze_products_batch_load 
ON bronze.products (batch_id, load_timestamp)
GO

CREATE NONCLUSTERED INDEX IX_bronze_products_source_id 
ON bronze.products (product_id, batch_id)
GO

-- Order indexes
CREATE NONCLUSTERED INDEX IX_bronze_orders_batch_load 
ON bronze.orders (batch_id, load_timestamp)
GO

CREATE NONCLUSTERED INDEX IX_bronze_orders_source_id 
ON bronze.orders (order_id, batch_id)
GO

CREATE NONCLUSTERED INDEX IX_bronze_orders_customer_date 
ON bronze.orders (customer_id, order_date, batch_id)
GO

-- Order details indexes
CREATE NONCLUSTERED INDEX IX_bronze_order_details_batch_load 
ON bronze.order_details (batch_id, load_timestamp)
GO

CREATE NONCLUSTERED INDEX IX_bronze_order_details_composite 
ON bronze.order_details (order_id, product_id, batch_id)
GO

-- =============================================
-- Data Quality Views
-- =============================================

-- View for data quality summary by batch
CREATE VIEW bronze.vw_data_quality_summary
AS
SELECT 
    b.batch_id,
    b.batch_name,
    b.start_time,
    b.end_time,
    b.status,
    b.records_processed,
    b.records_failed,
    CASE 
        WHEN b.records_processed > 0 
        THEN CAST((b.records_processed - b.records_failed) AS DECIMAL(10,2)) / b.records_processed * 100
        ELSE 0 
    END AS success_rate_percent,
    COUNT(dql.log_id) AS quality_violations,
    SUM(CASE WHEN dql.severity = 'CRITICAL' THEN 1 ELSE 0 END) AS critical_violations,
    SUM(CASE WHEN dql.severity = 'ERROR' THEN 1 ELSE 0 END) AS error_violations,
    SUM(CASE WHEN dql.severity = 'WARNING' THEN 1 ELSE 0 END) AS warning_violations
FROM bronze.etl_batch_control b
LEFT JOIN bronze.data_quality_log dql ON b.batch_id = dql.batch_id
GROUP BY b.batch_id, b.batch_name, b.start_time, b.end_time, b.status, 
         b.records_processed, b.records_failed
GO

-- View for latest records by source entity
CREATE VIEW bronze.vw_latest_customers
AS
SELECT c.*
FROM bronze.customers c
INNER JOIN (
    SELECT customer_id, MAX(load_timestamp) AS max_load_timestamp
    FROM bronze.customers
    WHERE is_deleted = 0
    GROUP BY customer_id
) latest ON c.customer_id = latest.customer_id 
    AND c.load_timestamp = latest.max_load_timestamp
WHERE c.is_deleted = 0
GO

PRINT 'Bronze layer DDL script completed successfully'
GO
