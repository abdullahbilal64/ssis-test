-- =============================================
-- Master Orchestration - SQL-Heavy Approach
-- Purpose: End-to-end ETL orchestration using stored procedures
-- Author: SSIS ETL Pipeline
-- Date: 2025-10-11
-- =============================================

-- This script demonstrates how to run the complete ETL pipeline
-- using the SQL-heavy approach with stored procedures

USE [master]
GO

/**
 * Master ETL orchestration procedure - runs complete Bronze → Silver → Gold pipeline.
 * 
 * Args:
 *     @load_type (NVARCHAR(20)): 'FULL' or 'INCREMENTAL'
 *     @source_system (NVARCHAR(50)): Source system identifier
 * 
 * Returns:
 *     INT: 0 for success, -1 for failure
 * 
 * Example:
 *     DECLARE @result INT
 *     EXEC @result = dbo.sp_master_etl_pipeline 
 *         @load_type = 'FULL',
 *         @source_system = 'NORTHWIND'
 */
CREATE OR ALTER PROCEDURE dbo.sp_master_etl_pipeline
    @load_type NVARCHAR(20) = 'FULL',
    @source_system NVARCHAR(50) = 'NORTHWIND'
AS
BEGIN
    SET NOCOUNT ON;
    
    DECLARE @batch_id BIGINT;
    DECLARE @batch_name NVARCHAR(100);
    DECLARE @package_name NVARCHAR(100) = 'Master_SQL_Heavy_Pipeline';
    DECLARE @start_time DATETIME2(7) = GETDATE();
    DECLARE @error_message NVARCHAR(4000);
    DECLARE @records_processed BIGINT = 0;
    DECLARE @records_failed BIGINT = 0;
    
    -- Validation
    IF @load_type NOT IN ('FULL', 'INCREMENTAL')
    BEGIN
        PRINT 'ERROR: @load_type must be FULL or INCREMENTAL';
        RETURN -1;
    END
    
    BEGIN TRY
        PRINT '╔════════════════════════════════════════════════════════════════╗';
        PRINT '║       MASTER ETL PIPELINE - SQL-HEAVY APPROACH                ║';
        PRINT '╚════════════════════════════════════════════════════════════════╝';
        PRINT '';
        PRINT 'Pipeline Start Time: ' + CONVERT(NVARCHAR(30), @start_time, 121);
        PRINT 'Load Type: ' + @load_type;
        PRINT 'Source System: ' + @source_system;
        PRINT '';
        
        -- =============================================
        -- PHASE 1: BRONZE LAYER (Raw Data Ingestion)
        -- =============================================
        PRINT '┌────────────────────────────────────────────────────────────────┐';
        PRINT '│ PHASE 1: BRONZE LAYER - Raw Data Ingestion                    │';
        PRINT '└────────────────────────────────────────────────────────────────┘';
        
        -- Initialize batch in Bronze layer
        SET @batch_name = 'ETL_' + @load_type + '_' + FORMAT(@start_time, 'yyyyMMdd_HHmmss');
        
        EXEC [DataWarehouse_Bronze].bronze.sp_initialize_batch
            @batch_name = @batch_name,
            @source_system = @source_system,
            @package_name = @package_name,
            @batch_id = @batch_id OUTPUT;
        
        PRINT 'Batch ID: ' + CAST(@batch_id AS NVARCHAR(20));
        PRINT '';
        
        -- In a real implementation, you would insert data from source here
        -- For this demo, we'll assume Bronze data already exists or use SSIS to load it
        
        PRINT 'Bronze layer ingestion: ASSUMED COMPLETE';
        PRINT '(In production, SSIS would load data from Northwind to Bronze here)';
        PRINT '';
        
        -- Data quality validation
        PRINT 'Running data quality validations...';
        DECLARE @validation_errors INT;
        EXEC @validation_errors = [DataWarehouse_Bronze].bronze.sp_validate_customer_data 
            @batch_id = @batch_id;
        
        PRINT 'Validation errors found: ' + CAST(@validation_errors AS NVARCHAR(20));
        PRINT '';
        
        -- Update batch status for Bronze
        EXEC [DataWarehouse_Bronze].bronze.sp_complete_batch
            @batch_id = @batch_id,
            @status = 'COMPLETED',
            @records_processed = 0, -- Would be actual count
            @records_failed = @validation_errors;
        
        PRINT '✓ Bronze layer phase completed';
        PRINT '';
        
        -- =============================================
        -- PHASE 2: SILVER LAYER (Cleansed & Enriched)
        -- =============================================
        PRINT '┌────────────────────────────────────────────────────────────────┐';
        PRINT '│ PHASE 2: SILVER LAYER - Data Cleansing & Enrichment           │';
        PRINT '└────────────────────────────────────────────────────────────────┘';
        PRINT '';
        
        -- Run all Silver transformations
        EXEC [DataWarehouse_Silver].silver.sp_run_silver_transformations
            @batch_id = @batch_id;
        
        PRINT '';
        PRINT '✓ Silver layer phase completed';
        PRINT '';
        
        -- =============================================
        -- PHASE 3: GOLD LAYER (Business Ready)
        -- =============================================
        PRINT '┌────────────────────────────────────────────────────────────────┐';
        PRINT '│ PHASE 3: GOLD LAYER - Star Schema & Aggregations              │';
        PRINT '└────────────────────────────────────────────────────────────────┘';
        PRINT '';
        
        -- Run all Gold transformations
        EXEC [DataWarehouse_Gold].gold.sp_run_gold_transformations
            @batch_id = @batch_id;
        
        PRINT '';
        PRINT '✓ Gold layer phase completed';
        PRINT '';
        
        -- =============================================
        -- FINAL SUMMARY
        -- =============================================
        DECLARE @end_time DATETIME2(7) = GETDATE();
        DECLARE @duration_minutes DECIMAL(10,2) = DATEDIFF(SECOND, @start_time, @end_time) / 60.0;
        
        PRINT '╔════════════════════════════════════════════════════════════════╗';
        PRINT '║                    PIPELINE COMPLETED                          ║';
        PRINT '╚════════════════════════════════════════════════════════════════╝';
        PRINT '';
        PRINT 'End Time: ' + CONVERT(NVARCHAR(30), @end_time, 121);
        PRINT 'Total Duration: ' + CAST(@duration_minutes AS NVARCHAR(20)) + ' minutes';
        PRINT 'Batch ID: ' + CAST(@batch_id AS NVARCHAR(20));
        PRINT 'Status: SUCCESS';
        PRINT '';
        
        RETURN 0;
        
    END TRY
    BEGIN CATCH
        SET @error_message = ERROR_MESSAGE();
        
        PRINT '';
        PRINT '╔════════════════════════════════════════════════════════════════╗';
        PRINT '║                    PIPELINE FAILED                             ║';
        PRINT '╚════════════════════════════════════════════════════════════════╝';
        PRINT '';
        PRINT 'Error Message: ' + @error_message;
        PRINT 'Error Line: ' + CAST(ERROR_LINE() AS NVARCHAR(20));
        PRINT 'Error Procedure: ' + ISNULL(ERROR_PROCEDURE(), 'N/A');
        PRINT '';
        
        -- Mark batch as failed if it was initialized
        IF @batch_id IS NOT NULL
        BEGIN
            EXEC [DataWarehouse_Bronze].bronze.sp_complete_batch
                @batch_id = @batch_id,
                @status = 'FAILED',
                @records_processed = 0,
                @records_failed = 0;
        END
        
        RETURN -1;
    END CATCH
END
GO

-- =============================================
-- Convenience Procedures for Individual Layers
-- =============================================

/**
 * Run only Silver layer transformations.
 * 
 * Args:
 *     @batch_id (BIGINT): Batch ID from Bronze layer
 * 
 * Example:
 *     EXEC dbo.sp_run_silver_only @batch_id = 12345
 */
CREATE OR ALTER PROCEDURE dbo.sp_run_silver_only
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRY
        PRINT 'Starting Silver layer transformations for batch: ' + CAST(@batch_id AS NVARCHAR(20));
        
        EXEC [DataWarehouse_Silver].silver.sp_run_silver_transformations
            @batch_id = @batch_id;
        
        PRINT 'Silver layer completed successfully';
    END TRY
    BEGIN CATCH
        PRINT 'Error in Silver layer: ' + ERROR_MESSAGE();
        THROW;
    END CATCH
END
GO

/**
 * Run only Gold layer transformations.
 * 
 * Args:
 *     @batch_id (BIGINT): Batch ID from Bronze layer
 * 
 * Example:
 *     EXEC dbo.sp_run_gold_only @batch_id = 12345
 */
CREATE OR ALTER PROCEDURE dbo.sp_run_gold_only
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRY
        PRINT 'Starting Gold layer transformations for batch: ' + CAST(@batch_id AS NVARCHAR(20));
        
        EXEC [DataWarehouse_Gold].gold.sp_run_gold_transformations
            @batch_id = @batch_id;
        
        PRINT 'Gold layer completed successfully';
    END TRY
    BEGIN CATCH
        PRINT 'Error in Gold layer: ' + ERROR_MESSAGE();
        THROW;
    END CATCH
END
GO

/**
 * Rebuild Gold layer from existing Silver data (full refresh).
 * 
 * Example:
 *     EXEC dbo.sp_rebuild_gold_layer
 */
CREATE OR ALTER PROCEDURE dbo.sp_rebuild_gold_layer
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @batch_id BIGINT;
    
    BEGIN TRY
        PRINT 'Starting full Gold layer rebuild...';
        
        -- Get the latest batch ID from Silver
        SELECT @batch_id = MAX(batch_id)
        FROM [DataWarehouse_Silver].silver.dim_customers;
        
        IF @batch_id IS NULL
        BEGIN
            PRINT 'No data found in Silver layer. Aborting.';
            RETURN;
        END
        
        PRINT 'Using batch ID: ' + CAST(@batch_id AS NVARCHAR(20));
        
        -- Truncate Gold tables (caution!)
        PRINT 'Warning: Truncating Gold layer tables...';
        
        -- Would need to handle foreign keys properly here
        -- This is simplified for demonstration
        
        -- Rebuild
        EXEC [DataWarehouse_Gold].gold.sp_run_gold_transformations
            @batch_id = @batch_id;
        
        PRINT 'Gold layer rebuild completed';
    END TRY
    BEGIN CATCH
        PRINT 'Error rebuilding Gold layer: ' + ERROR_MESSAGE();
        THROW;
    END CATCH
END
GO

-- =============================================
-- Example Usage Scripts
-- =============================================

PRINT '
╔════════════════════════════════════════════════════════════════╗
║            Master Orchestration Procedures Created            ║
╚════════════════════════════════════════════════════════════════╝

USAGE EXAMPLES:
───────────────

1. Run complete pipeline (Bronze → Silver → Gold):
   
   EXEC dbo.sp_master_etl_pipeline 
       @load_type = ''FULL'',
       @source_system = ''NORTHWIND''

2. Run only Silver layer for existing batch:
   
   EXEC dbo.sp_run_silver_only @batch_id = 12345

3. Run only Gold layer for existing batch:
   
   EXEC dbo.sp_run_gold_only @batch_id = 12345

4. Rebuild entire Gold layer from Silver:
   
   EXEC dbo.sp_rebuild_gold_layer

5. Check batch status:
   
   SELECT * 
   FROM DataWarehouse_Bronze.bronze.etl_batch_control
   ORDER BY start_time DESC

6. View data quality issues:
   
   SELECT * 
   FROM DataWarehouse_Bronze.bronze.data_quality_log
   WHERE batch_id = 12345
   ORDER BY severity DESC

7. Query Gold layer results:
   
   -- Sales dashboard
   SELECT * FROM DataWarehouse_Gold.gold.vw_sales_dashboard
   
   -- Top customers
   SELECT * FROM DataWarehouse_Gold.gold.vw_top_customers

NOTES:
──────
- The Bronze layer ingestion assumes data is already loaded or uses SSIS
- For production, implement proper error handling and rollback
- Add alerting and notification mechanisms
- Consider implementing incremental loads with CDC
- Schedule via SQL Server Agent or external scheduler

'
GO
