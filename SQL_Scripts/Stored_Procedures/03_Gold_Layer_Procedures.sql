-- =============================================
-- Gold Layer Stored Procedures (SQL-Heavy Approach)
-- Purpose: Transform Silver data to Gold with aggregations and star schema
-- Author: SSIS ETL Pipeline
-- Date: 2025-10-11
-- =============================================

USE [DataWarehouse_Gold]
GO

-- =============================================
-- Dimension Build Procedures
-- =============================================

/**
 * Build Gold customer dimension from Silver layer.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier for tracking
 * 
 * Returns:
 *     INT: Number of records processed
 * 
 * Example:
 *     DECLARE @processed_count INT
 *     EXEC @processed_count = gold.sp_build_dim_customer @batch_id = 12345
 */
CREATE PROCEDURE gold.sp_build_dim_customer
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @processed_count INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Build Gold customer dimension with enriched metrics
        INSERT INTO gold.dim_customer (
            customer_id,
            company_name,
            contact_name,
            contact_title,
            city,
            region,
            country,
            country_code,
            continent,
            customer_segment,
            customer_tier,
            credit_rating,
            first_order_date,
            last_order_date,
            total_orders,
            total_order_value,
            average_order_value,
            customer_lifetime_value,
            customer_status,
            days_since_last_order,
            effective_start_date,
            effective_end_date,
            is_current,
            created_date,
            modified_date,
            batch_id
        )
        SELECT 
            sc.customer_id,
            sc.company_name,
            sc.contact_name,
            sc.contact_title,
            sc.city,
            sc.region,
            sc.country,
            sc.country_code,
            
            -- Continent mapping
            CASE 
                WHEN sc.country_code IN ('US', 'CA', 'MX') THEN 'North America'
                WHEN sc.country_code IN ('GB', 'FR', 'DE', 'ES', 'IT') THEN 'Europe'
                WHEN sc.country_code IN ('JP', 'CN', 'KR', 'IN') THEN 'Asia'
                WHEN sc.country_code IN ('AU', 'NZ') THEN 'Oceania'
                WHEN sc.country_code IN ('BR', 'AR', 'CL') THEN 'South America'
                ELSE 'Other'
            END AS continent,
            
            -- Customer segment from Silver
            ISNULL(sc.customer_segment_code, 'UNKNOWN') AS customer_segment,
            ISNULL(sc.customer_tier, 'BRONZE') AS customer_tier,
            
            -- Credit rating based on order history
            CASE 
                WHEN order_metrics.total_order_value >= 10000 THEN 'EXCELLENT'
                WHEN order_metrics.total_order_value >= 5000 THEN 'GOOD'
                WHEN order_metrics.total_order_value >= 1000 THEN 'FAIR'
                ELSE 'POOR'
            END AS credit_rating,
            
            -- Order metrics from Silver fact table
            order_metrics.first_order_date,
            order_metrics.last_order_date,
            ISNULL(order_metrics.order_count, 0) AS total_orders,
            ISNULL(order_metrics.total_order_value, 0.00) AS total_order_value,
            ISNULL(order_metrics.avg_order_value, 0.00) AS average_order_value,
            ISNULL(order_metrics.total_order_value, 0.00) AS customer_lifetime_value,
            
            -- Customer status classification
            CASE 
                WHEN order_metrics.last_order_date IS NULL THEN 'INACTIVE'
                WHEN DATEDIFF(DAY, order_metrics.last_order_date, GETDATE()) > 365 THEN 'DORMANT'
                WHEN DATEDIFF(DAY, order_metrics.last_order_date, GETDATE()) > 180 THEN 'AT_RISK'
                ELSE 'ACTIVE'
            END AS customer_status,
            
            -- Days since last order
            CASE 
                WHEN order_metrics.last_order_date IS NOT NULL
                THEN DATEDIFF(DAY, order_metrics.last_order_date, GETDATE())
                ELSE NULL
            END AS days_since_last_order,
            
            -- SCD fields
            sc.effective_start_date,
            sc.effective_end_date,
            sc.is_current,
            
            -- Audit fields
            GETDATE() AS created_date,
            GETDATE() AS modified_date,
            @batch_id AS batch_id
            
        FROM [DataWarehouse_Silver].silver.dim_customers sc
        LEFT JOIN (
            -- Calculate order metrics from Silver fact table
            SELECT 
                customer_id,
                MIN(order_date) AS first_order_date,
                MAX(order_date) AS last_order_date,
                COUNT(DISTINCT order_id) AS order_count,
                SUM(line_total) AS total_order_value,
                AVG(line_total) AS avg_order_value
            FROM [DataWarehouse_Silver].silver.fact_order_details
            GROUP BY customer_id
        ) order_metrics ON sc.customer_id = order_metrics.customer_id
        WHERE sc.batch_id = @batch_id
          AND sc.is_current = 1
          AND NOT EXISTS (
              SELECT 1 
              FROM gold.dim_customer gc
              WHERE gc.customer_id = sc.customer_id
                AND gc.is_current = 1
          );
        
        SET @processed_count = @@ROWCOUNT;
        
        COMMIT TRANSACTION;
        
        PRINT 'Gold customer dimension built. Records: ' + CAST(@processed_count AS NVARCHAR(20));
        RETURN @processed_count;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/**
 * Build Gold product dimension from Silver layer.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier for tracking
 * 
 * Returns:
 *     INT: Number of records processed
 * 
 * Example:
 *     DECLARE @processed_count INT
 *     EXEC @processed_count = gold.sp_build_dim_product @batch_id = 12345
 */
CREATE PROCEDURE gold.sp_build_dim_product
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @processed_count INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        INSERT INTO gold.dim_product (
            product_id,
            product_name,
            product_description,
            category_id,
            category_name,
            product_category,
            product_subcategory,
            supplier_id,
            supplier_name,
            supplier_country,
            quantity_per_unit,
            unit_price,
            standard_cost,
            price_tier,
            units_in_stock,
            reorder_level,
            discontinued,
            discontinue_date,
            is_seasonal,
            is_perishable,
            profit_margin,
            total_sales_quantity,
            total_sales_amount,
            inventory_turnover_ratio,
            created_date,
            modified_date,
            batch_id,
            is_current
        )
        SELECT 
            sp.product_id,
            sp.product_name,
            sp.product_name AS product_description, -- Could be enriched further
            sp.category_id,
            sp.category_name,
            sp.category_name AS product_category,
            NULL AS product_subcategory, -- Could be derived from naming
            sp.supplier_id,
            sp.supplier_name,
            NULL AS supplier_country, -- Would need supplier dimension
            sp.quantity_per_unit,
            sp.unit_price,
            sp.standard_cost,
            sp.price_tier,
            sp.units_in_stock,
            sp.reorder_level,
            sp.discontinued,
            CASE WHEN sp.discontinued = 1 THEN GETDATE() ELSE NULL END AS discontinue_date,
            
            -- Seasonal classification (example: beverages are seasonal)
            CASE 
                WHEN sp.category_name LIKE '%Beverage%' THEN 1
                WHEN sp.category_name LIKE '%Produce%' THEN 1
                ELSE 0
            END AS is_seasonal,
            
            -- Perishable classification
            CASE 
                WHEN sp.category_name LIKE '%Produce%' THEN 1
                WHEN sp.category_name LIKE '%Dairy%' THEN 1
                WHEN sp.category_name LIKE '%Meat%' THEN 1
                ELSE 0
            END AS is_perishable,
            
            sp.profit_margin_percent AS profit_margin,
            
            -- Calculate sales metrics from fact table
            ISNULL(sales_metrics.total_quantity, 0) AS total_sales_quantity,
            ISNULL(sales_metrics.total_sales, 0.00) AS total_sales_amount,
            
            -- Inventory turnover (sales / average inventory)
            CASE 
                WHEN sp.units_in_stock > 0 
                THEN CAST(ISNULL(sales_metrics.total_quantity, 0) / 
                     NULLIF(sp.units_in_stock, 0) AS DECIMAL(10,2))
                ELSE 0.00
            END AS inventory_turnover_ratio,
            
            GETDATE() AS created_date,
            GETDATE() AS modified_date,
            @batch_id AS batch_id,
            sp.is_current
            
        FROM [DataWarehouse_Silver].silver.dim_products sp
        LEFT JOIN (
            -- Calculate product sales metrics
            SELECT 
                product_id,
                SUM(quantity) AS total_quantity,
                SUM(line_total) AS total_sales
            FROM [DataWarehouse_Silver].silver.fact_order_details
            GROUP BY product_id
        ) sales_metrics ON sp.product_id = sales_metrics.product_id
        WHERE sp.batch_id = @batch_id
          AND sp.is_current = 1
          AND NOT EXISTS (
              SELECT 1 
              FROM gold.dim_product gp
              WHERE gp.product_id = sp.product_id
                AND gp.is_current = 1
          );
        
        SET @processed_count = @@ROWCOUNT;
        
        COMMIT TRANSACTION;
        
        PRINT 'Gold product dimension built. Records: ' + CAST(@processed_count AS NVARCHAR(20));
        RETURN @processed_count;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/**
 * Build Gold time dimension (date dimension table).
 * 
 * Args:
 *     @start_date (DATE): Start date for dimension
 *     @end_date (DATE): End date for dimension
 * 
 * Returns:
 *     INT: Number of records processed
 * 
 * Example:
 *     DECLARE @count INT
 *     EXEC @count = gold.sp_build_dim_time 
 *         @start_date = '2020-01-01', 
 *         @end_date = '2025-12-31'
 */
CREATE PROCEDURE gold.sp_build_dim_time
    @start_date DATE,
    @end_date DATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @current_date DATE = @start_date;
    DECLARE @processed_count INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        WHILE @current_date <= @end_date
        BEGIN
            -- Only insert if not exists
            IF NOT EXISTS (
                SELECT 1 FROM gold.dim_time 
                WHERE time_key = CAST(FORMAT(@current_date, 'yyyyMMdd') AS INT)
            )
            BEGIN
                INSERT INTO gold.dim_time (
                    time_key,
                    full_date,
                    day_of_week,
                    day_name,
                    day_name_short,
                    day_of_month,
                    day_of_year,
                    weekday_flag,
                    week_of_year,
                    week_of_month,
                    week_start_date,
                    week_end_date,
                    month_number,
                    month_name,
                    month_name_short,
                    month_start_date,
                    month_end_date,
                    days_in_month,
                    quarter_number,
                    quarter_name,
                    quarter_start_date,
                    quarter_end_date,
                    year_number,
                    year_start_date,
                    year_end_date,
                    is_leap_year,
                    fiscal_year,
                    fiscal_quarter,
                    fiscal_month,
                    is_holiday,
                    holiday_name,
                    is_current_day,
                    is_current_week,
                    is_current_month,
                    is_current_quarter,
                    is_current_year,
                    days_ago,
                    weeks_ago,
                    months_ago,
                    quarters_ago,
                    years_ago
                )
                VALUES (
                    CAST(FORMAT(@current_date, 'yyyyMMdd') AS INT),
                    @current_date,
                    DATEPART(WEEKDAY, @current_date),
                    DATENAME(WEEKDAY, @current_date),
                    LEFT(DATENAME(WEEKDAY, @current_date), 3),
                    DAY(@current_date),
                    DATEPART(DAYOFYEAR, @current_date),
                    CASE WHEN DATEPART(WEEKDAY, @current_date) BETWEEN 2 AND 6 THEN 1 ELSE 0 END,
                    DATEPART(WEEK, @current_date),
                    CEILING(DAY(@current_date) / 7.0),
                    DATEADD(DAY, 1 - DATEPART(WEEKDAY, @current_date), @current_date),
                    DATEADD(DAY, 7 - DATEPART(WEEKDAY, @current_date), @current_date),
                    MONTH(@current_date),
                    DATENAME(MONTH, @current_date),
                    LEFT(DATENAME(MONTH, @current_date), 3),
                    DATEFROMPARTS(YEAR(@current_date), MONTH(@current_date), 1),
                    EOMONTH(@current_date),
                    DAY(EOMONTH(@current_date)),
                    DATEPART(QUARTER, @current_date),
                    'Q' + CAST(DATEPART(QUARTER, @current_date) AS NCHAR(1)),
                    DATEFROMPARTS(YEAR(@current_date), (DATEPART(QUARTER, @current_date) - 1) * 3 + 1, 1),
                    EOMONTH(DATEFROMPARTS(YEAR(@current_date), DATEPART(QUARTER, @current_date) * 3, 1)),
                    YEAR(@current_date),
                    DATEFROMPARTS(YEAR(@current_date), 1, 1),
                    DATEFROMPARTS(YEAR(@current_date), 12, 31),
                    CASE WHEN YEAR(@current_date) % 4 = 0 AND (YEAR(@current_date) % 100 != 0 OR YEAR(@current_date) % 400 = 0) THEN 1 ELSE 0 END,
                    YEAR(@current_date), -- Simplified fiscal year
                    DATEPART(QUARTER, @current_date),
                    MONTH(@current_date),
                    0, -- Holiday flag (would need holiday table)
                    NULL,
                    CASE WHEN @current_date = CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END,
                    CASE WHEN DATEPART(WEEK, @current_date) = DATEPART(WEEK, GETDATE()) THEN 1 ELSE 0 END,
                    CASE WHEN YEAR(@current_date) = YEAR(GETDATE()) AND MONTH(@current_date) = MONTH(GETDATE()) THEN 1 ELSE 0 END,
                    CASE WHEN YEAR(@current_date) = YEAR(GETDATE()) AND DATEPART(QUARTER, @current_date) = DATEPART(QUARTER, GETDATE()) THEN 1 ELSE 0 END,
                    CASE WHEN YEAR(@current_date) = YEAR(GETDATE()) THEN 1 ELSE 0 END,
                    DATEDIFF(DAY, @current_date, GETDATE()),
                    DATEDIFF(WEEK, @current_date, GETDATE()),
                    DATEDIFF(MONTH, @current_date, GETDATE()),
                    DATEDIFF(QUARTER, @current_date, GETDATE()),
                    DATEDIFF(YEAR, @current_date, GETDATE())
                );
                
                SET @processed_count = @processed_count + 1;
            END
            
            SET @current_date = DATEADD(DAY, 1, @current_date);
        END
        
        COMMIT TRANSACTION;
        
        PRINT 'Time dimension built. Records: ' + CAST(@processed_count AS NVARCHAR(20));
        RETURN @processed_count;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- =============================================
-- Fact Table Build Procedures
-- =============================================

/**
 * Build Gold sales fact table from Silver layer.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier for tracking
 * 
 * Returns:
 *     INT: Number of records processed
 * 
 * Example:
 *     DECLARE @processed_count INT
 *     EXEC @processed_count = gold.sp_build_fact_sales @batch_id = 12345
 */
CREATE PROCEDURE gold.sp_build_fact_sales
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @processed_count INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        INSERT INTO gold.fact_sales (
            customer_key,
            product_key,
            employee_key,
            geography_key,
            order_date_key,
            shipped_date_key,
            order_id,
            order_line_number,
            quantity_sold,
            unit_price,
            unit_cost,
            discount_amount,
            line_total_amount,
            line_cost_amount,
            line_profit_amount,
            freight_amount,
            discount_rate,
            profit_margin,
            is_rush_order,
            is_international_order,
            is_large_order,
            is_discounted,
            quantity_tier,
            discount_tier,
            order_priority,
            days_to_ship,
            shipping_delay_days,
            created_date,
            batch_id
        )
        SELECT 
            gc.customer_key,
            gp.product_key,
            ISNULL(ge.employee_key, -1) AS employee_key, -- Unknown employee
            ISNULL(gg.geography_key, -1) AS geography_key, -- Unknown geography
            CAST(FORMAT(sod.order_date, 'yyyyMMdd') AS INT) AS order_date_key,
            CASE 
                WHEN sod.shipped_date IS NOT NULL 
                THEN CAST(FORMAT(sod.shipped_date, 'yyyyMMdd') AS INT)
                ELSE NULL
            END AS shipped_date_key,
            sod.order_id,
            ROW_NUMBER() OVER (PARTITION BY sod.order_id ORDER BY sod.product_id) AS order_line_number,
            sod.quantity AS quantity_sold,
            sod.unit_price,
            sod.line_cost / NULLIF(sod.quantity, 0) AS unit_cost,
            sod.discount_amount,
            sod.line_total,
            sod.line_cost,
            sod.line_profit,
            0.00 AS freight_amount, -- Would need from order header
            sod.discount_percent / 100.0 AS discount_rate,
            CASE 
                WHEN sod.line_total > 0 
                THEN CAST((sod.line_profit / sod.line_total * 100) AS DECIMAL(5,2))
                ELSE 0.00
            END AS profit_margin,
            sod.is_late_shipment AS is_rush_order,
            CASE WHEN gc.country != 'USA' THEN 1 ELSE 0 END AS is_international_order,
            CASE WHEN sod.quantity >= 50 THEN 1 ELSE 0 END AS is_large_order,
            CASE WHEN sod.discount_percent > 0 THEN 1 ELSE 0 END AS is_discounted,
            CASE 
                WHEN sod.quantity >= 100 THEN 'HIGH'
                WHEN sod.quantity >= 50 THEN 'MEDIUM'
                ELSE 'LOW'
            END AS quantity_tier,
            CASE 
                WHEN sod.discount_percent >= 20 THEN 'HIGH'
                WHEN sod.discount_percent >= 10 THEN 'MEDIUM'
                WHEN sod.discount_percent > 0 THEN 'LOW'
                ELSE 'NONE'
            END AS discount_tier,
            sod.order_priority,
            sod.days_to_ship,
            CASE 
                WHEN sod.is_late_shipment = 1 AND sod.days_to_ship IS NOT NULL
                THEN sod.days_to_ship - 7 -- Assuming 7 day standard
                ELSE 0
            END AS shipping_delay_days,
            GETDATE() AS created_date,
            @batch_id AS batch_id
            
        FROM [DataWarehouse_Silver].silver.fact_order_details sod
        INNER JOIN gold.dim_customer gc 
            ON sod.customer_id = gc.customer_id 
            AND gc.is_current = 1
        INNER JOIN gold.dim_product gp 
            ON sod.product_id = gp.product_id 
            AND gp.is_current = 1
        LEFT JOIN gold.dim_employee ge 
            ON sod.employee_id = ge.employee_id 
            AND ge.is_current = 1
        LEFT JOIN gold.dim_geography gg 
            ON gc.country = gg.country 
            AND gg.is_current = 1
        WHERE sod.batch_id = @batch_id
          AND NOT EXISTS (
              SELECT 1 
              FROM gold.fact_sales fs
              WHERE fs.order_id = sod.order_id
                AND fs.product_key = gp.product_key
          );
        
        SET @processed_count = @@ROWCOUNT;
        
        COMMIT TRANSACTION;
        
        PRINT 'Gold sales fact built. Records: ' + CAST(@processed_count AS NVARCHAR(20));
        RETURN @processed_count;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- =============================================
-- Aggregation Build Procedures
-- =============================================

/**
 * Build monthly sales aggregation table.
 * 
 * Args:
 *     @year_month (INT): Year-month in YYYYMM format
 * 
 * Returns:
 *     INT: Number of records processed
 * 
 * Example:
 *     DECLARE @count INT
 *     EXEC @count = gold.sp_build_agg_monthly_sales @year_month = 202501
 */
CREATE PROCEDURE gold.sp_build_agg_monthly_sales
    @year_month INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @processed_count INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Delete existing records for this month
        DELETE FROM gold.agg_monthly_sales WHERE year_month = @year_month;
        
        INSERT INTO gold.agg_monthly_sales (
            customer_key,
            product_key,
            geography_key,
            year_month,
            total_quantity_sold,
            total_sales_amount,
            total_cost_amount,
            total_profit_amount,
            total_discount_amount,
            total_freight_amount,
            order_count,
            order_line_count,
            unique_customers,
            unique_products,
            average_order_value,
            average_line_value,
            profit_margin_percent,
            created_date,
            batch_id
        )
        SELECT 
            fs.customer_key,
            fs.product_key,
            fs.geography_key,
            @year_month AS year_month,
            SUM(fs.quantity_sold) AS total_quantity_sold,
            SUM(fs.line_total_amount) AS total_sales_amount,
            SUM(fs.line_cost_amount) AS total_cost_amount,
            SUM(fs.line_profit_amount) AS total_profit_amount,
            SUM(fs.discount_amount) AS total_discount_amount,
            SUM(fs.freight_amount) AS total_freight_amount,
            COUNT(DISTINCT fs.order_id) AS order_count,
            COUNT(*) AS order_line_count,
            COUNT(DISTINCT fs.customer_key) AS unique_customers,
            COUNT(DISTINCT fs.product_key) AS unique_products,
            AVG(fs.line_total_amount) AS average_order_value,
            AVG(fs.line_total_amount) AS average_line_value,
            CASE 
                WHEN SUM(fs.line_total_amount) > 0 
                THEN CAST((SUM(fs.line_profit_amount) / SUM(fs.line_total_amount) * 100) AS DECIMAL(5,2))
                ELSE 0.00
            END AS profit_margin_percent,
            GETDATE() AS created_date,
            MAX(fs.batch_id) AS batch_id
            
        FROM gold.fact_sales fs
        INNER JOIN gold.dim_time dt ON fs.order_date_key = dt.time_key
        WHERE dt.year_number * 100 + dt.month_number = @year_month
        GROUP BY fs.customer_key, fs.product_key, fs.geography_key;
        
        SET @processed_count = @@ROWCOUNT;
        
        COMMIT TRANSACTION;
        
        PRINT 'Monthly sales aggregation built. Records: ' + CAST(@processed_count AS NVARCHAR(20));
        RETURN @processed_count;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- =============================================
-- Master Orchestration Procedure
-- =============================================

/**
 * Master procedure to orchestrate all Gold layer transformations.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier from Silver layer
 * 
 * Returns:
 *     None
 * 
 * Example:
 *     EXEC gold.sp_run_gold_transformations @batch_id = 12345
 */
CREATE PROCEDURE gold.sp_run_gold_transformations
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @start_time DATETIME2(7) = GETDATE();
    DECLARE @customer_count INT;
    DECLARE @product_count INT;
    DECLARE @sales_count INT;
    DECLARE @current_year_month INT;
    
    BEGIN TRY
        PRINT '========================================';
        PRINT 'Starting Gold Layer Transformations';
        PRINT 'Batch ID: ' + CAST(@batch_id AS NVARCHAR(20));
        PRINT 'Start Time: ' + CONVERT(NVARCHAR(30), @start_time, 121);
        PRINT '========================================';
        
        -- Step 1: Build dimensions
        PRINT 'Step 1: Building customer dimension...';
        EXEC @customer_count = gold.sp_build_dim_customer @batch_id = @batch_id;
        
        PRINT 'Step 2: Building product dimension...';
        EXEC @product_count = gold.sp_build_dim_product @batch_id = @batch_id;
        
        -- Step 3: Ensure time dimension is populated
        PRINT 'Step 3: Ensuring time dimension is populated...';
        EXEC gold.sp_build_dim_time 
            @start_date = '2020-01-01', 
            @end_date = '2025-12-31';
        
        -- Step 4: Build fact table
        PRINT 'Step 4: Building sales fact table...';
        EXEC @sales_count = gold.sp_build_fact_sales @batch_id = @batch_id;
        
        -- Step 5: Build aggregations for current month
        PRINT 'Step 5: Building monthly aggregations...';
        SET @current_year_month = YEAR(GETDATE()) * 100 + MONTH(GETDATE());
        EXEC gold.sp_build_agg_monthly_sales @year_month = @current_year_month;
        
        -- Summary
        DECLARE @end_time DATETIME2(7) = GETDATE();
        DECLARE @duration_seconds INT = DATEDIFF(SECOND, @start_time, @end_time);
        
        PRINT '========================================';
        PRINT 'Gold Layer Transformations Completed';
        PRINT 'Duration: ' + CAST(@duration_seconds AS NVARCHAR(20)) + ' seconds';
        PRINT 'Customers: ' + CAST(@customer_count AS NVARCHAR(20));
        PRINT 'Products: ' + CAST(@product_count AS NVARCHAR(20));
        PRINT 'Sales transactions: ' + CAST(@sales_count AS NVARCHAR(20));
        PRINT '========================================';
        
    END TRY
    BEGIN CATCH
        PRINT '========================================';
        PRINT 'ERROR in Gold Layer Transformations';
        PRINT 'Error Message: ' + ERROR_MESSAGE();
        PRINT '========================================';
        THROW;
    END CATCH
END
GO

PRINT 'Gold layer stored procedures created successfully'
GO
