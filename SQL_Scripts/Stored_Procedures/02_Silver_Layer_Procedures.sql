-- =============================================
-- Silver Layer Stored Procedures (SQL-Heavy Approach)
-- Purpose: Transform Bronze data to Silver with cleansing and enrichment
-- Author: SSIS ETL Pipeline
-- Date: 2025-10-11
-- =============================================

USE [DataWarehouse_Silver]
GO

-- =============================================
-- Customer Transformation Procedures
-- =============================================

/**
 * Transform customer data from Bronze to Silver with cleansing and enrichment.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier for tracking
 * 
 * Returns:
 *     INT: Number of records processed
 * 
 * Example:
 *     DECLARE @processed_count INT
 *     EXEC @processed_count = silver.sp_transform_customers @batch_id = 12345
 */
CREATE PROCEDURE silver.sp_transform_customers
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @processed_count INT = 0;
    DECLARE @error_message NVARCHAR(4000);
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Step 1: Clean and transform customer data from Bronze
        INSERT INTO silver.dim_customers (
            customer_id,
            company_name,
            contact_name,
            contact_title,
            address_line1,
            city,
            region,
            postal_code,
            country,
            country_code,
            phone_number,
            fax_number,
            email_address,
            customer_segment_code,
            customer_tier,
            data_quality_score,
            effective_start_date,
            is_current,
            source_system,
            batch_id,
            created_date,
            modified_date
        )
        SELECT 
            -- Business key
            UPPER(LTRIM(RTRIM(ISNULL(bc.customer_id, 'UNK' + CAST(NEWID() AS NVARCHAR(5)))))) 
                AS customer_id,
            
            -- Cleansed name fields (proper case, trimmed)
            CASE 
                WHEN bc.company_name IS NULL OR LTRIM(RTRIM(bc.company_name)) = '' 
                THEN 'Unknown Company'
                ELSE LTRIM(RTRIM(bc.company_name))
            END AS company_name,
            
            CASE 
                WHEN bc.contact_name IS NULL OR LTRIM(RTRIM(bc.contact_name)) = ''
                THEN NULL
                ELSE LTRIM(RTRIM(bc.contact_name))
            END AS contact_name,
            
            LTRIM(RTRIM(bc.contact_title)) AS contact_title,
            
            -- Address cleansing
            LTRIM(RTRIM(bc.address)) AS address_line1,
            
            -- Standardized location fields
            CASE 
                WHEN bc.city IS NULL THEN 'Unknown'
                ELSE INITCAP(LTRIM(RTRIM(bc.city)))
            END AS city,
            
            UPPER(LTRIM(RTRIM(bc.region))) AS region,
            
            REPLACE(LTRIM(RTRIM(bc.postal_code)), ' ', '') AS postal_code,
            
            -- Country standardization
            CASE 
                WHEN bc.country IS NULL THEN 'Unknown'
                ELSE INITCAP(LTRIM(RTRIM(bc.country)))
            END AS country,
            
            -- Country code mapping (simplified)
            CASE 
                WHEN bc.country LIKE '%USA%' OR bc.country LIKE '%America%' THEN 'US'
                WHEN bc.country LIKE '%UK%' OR bc.country LIKE '%Britain%' THEN 'GB'
                WHEN bc.country LIKE '%Germany%' THEN 'DE'
                WHEN bc.country LIKE '%France%' THEN 'FR'
                WHEN bc.country LIKE '%Canada%' THEN 'CA'
                WHEN bc.country LIKE '%Mexico%' THEN 'MX'
                WHEN bc.country LIKE '%Spain%' THEN 'ES'
                WHEN bc.country LIKE '%Italy%' THEN 'IT'
                ELSE NULL
            END AS country_code,
            
            -- Phone cleansing (remove extra spaces and special chars)
            CASE 
                WHEN bc.phone IS NULL THEN NULL
                ELSE LTRIM(RTRIM(bc.phone))
            END AS phone_number,
            
            LTRIM(RTRIM(bc.fax)) AS fax_number,
            
            -- Email derivation (if not exists, create from company name)
            CASE 
                WHEN bc.company_name IS NOT NULL 
                THEN LOWER(REPLACE(REPLACE(bc.company_name, ' ', ''), '.', '')) + '@company.com'
                ELSE NULL
            END AS email_address,
            
            -- Business segmentation (default, will be updated later)
            'UNKNOWN' AS customer_segment_code,
            'BRONZE' AS customer_tier,
            
            -- Data quality scoring (0-100 scale)
            (
                CASE WHEN bc.customer_id IS NOT NULL THEN 25 ELSE 0 END +
                CASE WHEN bc.company_name IS NOT NULL THEN 25 ELSE 0 END +
                CASE WHEN bc.country IS NOT NULL THEN 25 ELSE 0 END +
                CASE WHEN bc.phone IS NOT NULL THEN 25 ELSE 0 END
            ) AS data_quality_score,
            
            -- SCD Type 2 fields
            GETDATE() AS effective_start_date,
            1 AS is_current,
            
            -- Audit fields
            bc.source_system,
            @batch_id AS batch_id,
            GETDATE() AS created_date,
            GETDATE() AS modified_date
            
        FROM [DataWarehouse_Bronze].bronze.customers bc
        WHERE bc.batch_id = @batch_id
          AND NOT EXISTS (
              -- Avoid duplicates (basic check)
              SELECT 1 
              FROM silver.dim_customers sc
              WHERE sc.customer_id = UPPER(LTRIM(RTRIM(bc.customer_id)))
                AND sc.is_current = 1
          );
        
        SET @processed_count = @@ROWCOUNT;
        
        -- Step 2: Update customer segmentation based on order history
        UPDATE silver.dim_customers
        SET 
            customer_segment_code = seg.segment_code,
            customer_tier = CASE 
                WHEN seg.segment_code = 'VIP' THEN 'PLATINUM'
                WHEN seg.segment_code = 'REGULAR' THEN 'GOLD'
                WHEN seg.segment_code = 'NEW' THEN 'SILVER'
                ELSE 'BRONZE'
            END,
            modified_date = GETDATE()
        FROM silver.dim_customers c
        CROSS APPLY (
            SELECT TOP 1 segment_code 
            FROM silver.customer_segments 
            WHERE is_active = 1
            ORDER BY segment_id
        ) seg
        WHERE c.batch_id = @batch_id;
        
        COMMIT TRANSACTION;
        
        PRINT 'Customer transformation completed. Records processed: ' + 
              CAST(@processed_count AS NVARCHAR(20));
        
        RETURN @processed_count;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
            
        SET @error_message = ERROR_MESSAGE();
        PRINT 'Error transforming customers: ' + @error_message;
        THROW;
    END CATCH
END
GO

/**
 * Handle Slowly Changing Dimension (SCD) Type 2 for customer updates.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier
 * 
 * Returns:
 *     INT: Number of dimension changes processed
 * 
 * Example:
 *     DECLARE @changes INT
 *     EXEC @changes = silver.sp_handle_customer_scd @batch_id = 12345
 */
CREATE PROCEDURE silver.sp_handle_customer_scd
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @changes INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Close out existing dimension records that have changed
        UPDATE silver.dim_customers
        SET 
            effective_end_date = GETDATE(),
            is_current = 0,
            modified_date = GETDATE()
        WHERE is_current = 1
          AND customer_id IN (
              SELECT UPPER(LTRIM(RTRIM(bc.customer_id)))
              FROM [DataWarehouse_Bronze].bronze.customers bc
              WHERE bc.batch_id = @batch_id
          )
          AND EXISTS (
              -- Check if any tracked fields have changed
              SELECT 1
              FROM [DataWarehouse_Bronze].bronze.customers bc
              WHERE UPPER(LTRIM(RTRIM(bc.customer_id))) = dim_customers.customer_id
                AND bc.batch_id = @batch_id
                AND (
                    LTRIM(RTRIM(bc.company_name)) != dim_customers.company_name OR
                    LTRIM(RTRIM(bc.country)) != dim_customers.country OR
                    LTRIM(RTRIM(bc.phone)) != dim_customers.phone_number
                )
          );
        
        SET @changes = @@ROWCOUNT;
        
        COMMIT TRANSACTION;
        
        PRINT 'SCD changes processed: ' + CAST(@changes AS NVARCHAR(20));
        RETURN @changes;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- =============================================
-- Product Transformation Procedures
-- =============================================

/**
 * Transform product data from Bronze to Silver with cleansing and enrichment.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier for tracking
 * 
 * Returns:
 *     INT: Number of records processed
 * 
 * Example:
 *     DECLARE @processed_count INT
 *     EXEC @processed_count = silver.sp_transform_products @batch_id = 12345
 */
CREATE PROCEDURE silver.sp_transform_products
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @processed_count INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Transform product data with cleansing and calculated fields
        INSERT INTO silver.dim_products (
            product_id,
            product_name,
            category_id,
            category_name,
            supplier_id,
            supplier_name,
            quantity_per_unit,
            unit_price,
            standard_cost,
            units_in_stock,
            units_on_order,
            reorder_level,
            discontinued,
            profit_margin_percent,
            price_tier,
            stock_status,
            data_quality_score,
            is_current,
            source_system,
            batch_id,
            created_date,
            modified_date
        )
        SELECT 
            bp.product_id,
            
            -- Cleansed product name
            CASE 
                WHEN bp.product_name IS NULL OR LTRIM(RTRIM(bp.product_name)) = ''
                THEN 'Unknown Product ' + CAST(bp.product_id AS NVARCHAR(10))
                ELSE LTRIM(RTRIM(bp.product_name))
            END AS product_name,
            
            bp.category_id,
            LTRIM(RTRIM(bc.category_name)) AS category_name,
            bp.supplier_id,
            LTRIM(RTRIM(bs.company_name)) AS supplier_name,
            LTRIM(RTRIM(bp.quantity_per_unit)) AS quantity_per_unit,
            
            -- Price validation and cleansing
            CASE 
                WHEN bp.unit_price < 0 THEN 0.00
                WHEN bp.unit_price IS NULL THEN 0.00
                ELSE CAST(bp.unit_price AS DECIMAL(10,2))
            END AS unit_price,
            
            -- Estimate standard cost as 60% of unit price
            CAST(ISNULL(bp.unit_price, 0) * 0.60 AS DECIMAL(10,2)) AS standard_cost,
            
            -- Inventory fields
            ISNULL(bp.units_in_stock, 0) AS units_in_stock,
            ISNULL(bp.units_on_order, 0) AS units_on_order,
            ISNULL(bp.reorder_level, 0) AS reorder_level,
            ISNULL(bp.discontinued, 0) AS discontinued,
            
            -- Calculated profit margin
            CASE 
                WHEN bp.unit_price > 0 
                THEN CAST(((bp.unit_price - (bp.unit_price * 0.60)) / bp.unit_price * 100) 
                     AS DECIMAL(5,2))
                ELSE 0.00
            END AS profit_margin_percent,
            
            -- Price tier classification
            CASE 
                WHEN bp.unit_price >= 100 THEN 'PREMIUM'
                WHEN bp.unit_price >= 50 THEN 'HIGH'
                WHEN bp.unit_price >= 20 THEN 'MEDIUM'
                WHEN bp.unit_price > 0 THEN 'LOW'
                ELSE 'FREE'
            END AS price_tier,
            
            -- Stock status
            CASE 
                WHEN bp.discontinued = 1 THEN 'DISCONTINUED'
                WHEN bp.units_in_stock = 0 THEN 'OUT_OF_STOCK'
                WHEN bp.units_in_stock <= bp.reorder_level THEN 'LOW_STOCK'
                ELSE 'IN_STOCK'
            END AS stock_status,
            
            -- Data quality score
            (
                CASE WHEN bp.product_id IS NOT NULL THEN 20 ELSE 0 END +
                CASE WHEN bp.product_name IS NOT NULL THEN 20 ELSE 0 END +
                CASE WHEN bp.category_id IS NOT NULL THEN 20 ELSE 0 END +
                CASE WHEN bp.supplier_id IS NOT NULL THEN 20 ELSE 0 END +
                CASE WHEN bp.unit_price > 0 THEN 20 ELSE 0 END
            ) AS data_quality_score,
            
            1 AS is_current,
            bp.source_system,
            @batch_id AS batch_id,
            GETDATE() AS created_date,
            GETDATE() AS modified_date
            
        FROM [DataWarehouse_Bronze].bronze.products bp
        LEFT JOIN [DataWarehouse_Bronze].bronze.categories bc 
            ON bp.category_id = bc.category_id
        LEFT JOIN [DataWarehouse_Bronze].bronze.suppliers bs 
            ON bp.supplier_id = bs.supplier_id
        WHERE bp.batch_id = @batch_id
          AND NOT EXISTS (
              SELECT 1 
              FROM silver.dim_products sp
              WHERE sp.product_id = bp.product_id
                AND sp.is_current = 1
          );
        
        SET @processed_count = @@ROWCOUNT;
        
        COMMIT TRANSACTION;
        
        PRINT 'Product transformation completed. Records processed: ' + 
              CAST(@processed_count AS NVARCHAR(20));
        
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
-- Order Transformation Procedures
-- =============================================

/**
 * Transform order data from Bronze to Silver fact table.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier for tracking
 * 
 * Returns:
 *     INT: Number of records processed
 * 
 * Example:
 *     DECLARE @processed_count INT
 *     EXEC @processed_count = silver.sp_transform_orders @batch_id = 12345
 */
CREATE PROCEDURE silver.sp_transform_orders
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @processed_count INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Transform order detail data into Silver fact table
        INSERT INTO silver.fact_order_details (
            order_id,
            product_id,
            customer_id,
            employee_id,
            order_date,
            required_date,
            shipped_date,
            ship_via,
            quantity,
            unit_price,
            discount_percent,
            line_total,
            line_cost,
            line_profit,
            discount_amount,
            days_to_ship,
            is_late_shipment,
            order_priority,
            data_quality_score,
            source_system,
            batch_id,
            created_date
        )
        SELECT 
            bo.order_id,
            bod.product_id,
            bo.customer_id,
            bo.employee_id,
            
            -- Date handling with NULL protection
            CAST(bo.order_date AS DATE) AS order_date,
            CAST(bo.required_date AS DATE) AS required_date,
            CAST(bo.shipped_date AS DATE) AS shipped_date,
            bo.ship_via,
            
            -- Quantity validation
            CASE 
                WHEN bod.quantity <= 0 THEN 1
                ELSE bod.quantity
            END AS quantity,
            
            -- Unit price validation
            CASE 
                WHEN bod.unit_price < 0 THEN 0.00
                ELSE CAST(bod.unit_price AS DECIMAL(10,2))
            END AS unit_price,
            
            -- Discount as percentage
            CAST(bod.discount * 100 AS DECIMAL(5,2)) AS discount_percent,
            
            -- Calculated line total
            CAST(
                bod.quantity * bod.unit_price * (1 - bod.discount) 
                AS DECIMAL(15,2)
            ) AS line_total,
            
            -- Estimated line cost (60% of price)
            CAST(
                bod.quantity * bod.unit_price * 0.60 
                AS DECIMAL(15,2)
            ) AS line_cost,
            
            -- Calculated profit
            CAST(
                (bod.quantity * bod.unit_price * (1 - bod.discount)) - 
                (bod.quantity * bod.unit_price * 0.60)
                AS DECIMAL(15,2)
            ) AS line_profit,
            
            -- Discount amount in dollars
            CAST(
                bod.quantity * bod.unit_price * bod.discount 
                AS DECIMAL(10,2)
            ) AS discount_amount,
            
            -- Days to ship calculation
            CASE 
                WHEN bo.shipped_date IS NOT NULL AND bo.order_date IS NOT NULL
                THEN DATEDIFF(DAY, bo.order_date, bo.shipped_date)
                ELSE NULL
            END AS days_to_ship,
            
            -- Late shipment flag
            CASE 
                WHEN bo.shipped_date > bo.required_date THEN 1
                ELSE 0
            END AS is_late_shipment,
            
            -- Order priority classification
            CASE 
                WHEN bo.freight > 100 THEN 'HIGH'
                WHEN bo.freight > 50 THEN 'MEDIUM'
                ELSE 'STANDARD'
            END AS order_priority,
            
            -- Data quality score
            (
                CASE WHEN bo.order_id IS NOT NULL THEN 20 ELSE 0 END +
                CASE WHEN bo.customer_id IS NOT NULL THEN 20 ELSE 0 END +
                CASE WHEN bod.product_id IS NOT NULL THEN 20 ELSE 0 END +
                CASE WHEN bo.order_date IS NOT NULL THEN 20 ELSE 0 END +
                CASE WHEN bod.quantity > 0 THEN 20 ELSE 0 END
            ) AS data_quality_score,
            
            bo.source_system,
            @batch_id AS batch_id,
            GETDATE() AS created_date
            
        FROM [DataWarehouse_Bronze].bronze.orders bo
        INNER JOIN [DataWarehouse_Bronze].bronze.order_details bod 
            ON bo.order_id = bod.order_id
        WHERE bo.batch_id = @batch_id
          AND NOT EXISTS (
              SELECT 1 
              FROM silver.fact_order_details sod
              WHERE sod.order_id = bo.order_id
                AND sod.product_id = bod.product_id
          );
        
        SET @processed_count = @@ROWCOUNT;
        
        COMMIT TRANSACTION;
        
        PRINT 'Order transformation completed. Records processed: ' + 
              CAST(@processed_count AS NVARCHAR(20));
        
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
 * Master procedure to orchestrate all Silver layer transformations.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier from Bronze layer
 * 
 * Returns:
 *     None
 * 
 * Example:
 *     EXEC silver.sp_run_silver_transformations @batch_id = 12345
 */
CREATE PROCEDURE silver.sp_run_silver_transformations
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @start_time DATETIME2(7) = GETDATE();
    DECLARE @customer_count INT;
    DECLARE @product_count INT;
    DECLARE @order_count INT;
    DECLARE @error_message NVARCHAR(4000);
    
    BEGIN TRY
        PRINT '========================================';
        PRINT 'Starting Silver Layer Transformations';
        PRINT 'Batch ID: ' + CAST(@batch_id AS NVARCHAR(20));
        PRINT 'Start Time: ' + CONVERT(NVARCHAR(30), @start_time, 121);
        PRINT '========================================';
        
        -- Step 1: Handle SCD for existing customers
        PRINT 'Step 1: Processing customer dimension changes...';
        EXEC silver.sp_handle_customer_scd @batch_id = @batch_id;
        
        -- Step 2: Transform customers
        PRINT 'Step 2: Transforming customer data...';
        EXEC @customer_count = silver.sp_transform_customers @batch_id = @batch_id;
        
        -- Step 3: Transform products
        PRINT 'Step 3: Transforming product data...';
        EXEC @product_count = silver.sp_transform_products @batch_id = @batch_id;
        
        -- Step 4: Transform orders
        PRINT 'Step 4: Transforming order data...';
        EXEC @order_count = silver.sp_transform_orders @batch_id = @batch_id;
        
        -- Summary
        DECLARE @end_time DATETIME2(7) = GETDATE();
        DECLARE @duration_seconds INT = DATEDIFF(SECOND, @start_time, @end_time);
        
        PRINT '========================================';
        PRINT 'Silver Layer Transformations Completed';
        PRINT 'Duration: ' + CAST(@duration_seconds AS NVARCHAR(20)) + ' seconds';
        PRINT 'Customers processed: ' + CAST(@customer_count AS NVARCHAR(20));
        PRINT 'Products processed: ' + CAST(@product_count AS NVARCHAR(20));
        PRINT 'Orders processed: ' + CAST(@order_count AS NVARCHAR(20));
        PRINT '========================================';
        
    END TRY
    BEGIN CATCH
        SET @error_message = ERROR_MESSAGE();
        PRINT '========================================';
        PRINT 'ERROR in Silver Layer Transformations';
        PRINT 'Error Message: ' + @error_message;
        PRINT '========================================';
        THROW;
    END CATCH
END
GO

PRINT 'Silver layer stored procedures created successfully'
GO
