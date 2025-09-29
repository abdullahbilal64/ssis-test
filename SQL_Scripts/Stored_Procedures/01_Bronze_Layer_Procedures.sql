-- =============================================
-- Bronze Layer Stored Procedures
-- Purpose: Data ingestion procedures with comprehensive error handling and edge cases
-- Author: SSIS ETL Pipeline
-- Date: 2025-09-29
-- =============================================

USE [DataWarehouse_Bronze]
GO

-- =============================================
-- Batch Management Procedures
-- =============================================

/**
 * Initialize a new ETL batch for tracking and auditing purposes.
 * 
 * Args:
 *     @batch_name (NVARCHAR(100)): Descriptive name for the batch
 *     @source_system (NVARCHAR(50)): Source system identifier
 *     @package_name (NVARCHAR(100)): SSIS package name executing the batch
 * 
 * Returns:
 *     BIGINT: The newly created batch_id for tracking
 * 
 * Example:
 *     DECLARE @batch_id BIGINT
 *     EXEC @batch_id = bronze.sp_initialize_batch 
 *         @batch_name = 'Daily_Northwind_Load_20250929',
 *         @source_system = 'NORTHWIND',
 *         @package_name = 'Bronze_Daily_Load.dtsx'
 */
CREATE PROCEDURE bronze.sp_initialize_batch
    @batch_name NVARCHAR(100),
    @source_system NVARCHAR(50),
    @package_name NVARCHAR(100),
    @batch_id BIGINT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRY
        -- Insert new batch record
        INSERT INTO bronze.etl_batch_control (
            batch_name,
            start_time,
            status,
            source_system,
            package_name,
            created_by
        )
        VALUES (
            @batch_name,
            GETDATE(),
            'RUNNING',
            @source_system,
            @package_name,
            SYSTEM_USER
        );
        
        -- Get the newly created batch_id
        SET @batch_id = SCOPE_IDENTITY();
        
        -- Log successful initialization
        PRINT 'Batch initialized successfully. Batch ID: ' + CAST(@batch_id AS NVARCHAR(20));
        
    END TRY
    BEGIN CATCH
        -- Handle errors during batch initialization
        DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
        DECLARE @error_number INT = ERROR_NUMBER();
        
        PRINT 'Error initializing batch: ' + @error_message;
        
        -- Re-throw the error
        THROW @error_number, @error_message, 1;
    END CATCH
END
GO

/**
 * Complete an ETL batch and update final statistics.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier to complete
 *     @status (NVARCHAR(20)): Final status ('COMPLETED', 'FAILED', 'CANCELLED')
 *     @records_processed (BIGINT): Total number of records processed
 *     @records_failed (BIGINT): Number of records that failed processing
 * 
 * Returns:
 *     None
 * 
 * Example:
 *     EXEC bronze.sp_complete_batch 
 *         @batch_id = 12345,
 *         @status = 'COMPLETED',
 *         @records_processed = 50000,
 *         @records_failed = 25
 */
CREATE PROCEDURE bronze.sp_complete_batch
    @batch_id BIGINT,
    @status NVARCHAR(20),
    @records_processed BIGINT = 0,
    @records_failed BIGINT = 0
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRY
        -- Validate status parameter
        IF @status NOT IN ('COMPLETED', 'FAILED', 'CANCELLED')
        BEGIN
            THROW 50001, 'Invalid status. Must be COMPLETED, FAILED, or CANCELLED', 1;
        END
        
        -- Update batch record
        UPDATE bronze.etl_batch_control
        SET 
            end_time = GETDATE(),
            status = @status,
            records_processed = @records_processed,
            records_failed = @records_failed
        WHERE batch_id = @batch_id;
        
        -- Check if batch was found and updated
        IF @@ROWCOUNT = 0
        BEGIN
            THROW 50002, 'Batch ID not found', 1;
        END
        
        -- Calculate and log batch duration
        DECLARE @duration_minutes DECIMAL(10,2);
        SELECT @duration_minutes = DATEDIFF(MINUTE, start_time, end_time)
        FROM bronze.etl_batch_control
        WHERE batch_id = @batch_id;
        
        PRINT 'Batch completed successfully. Duration: ' + CAST(@duration_minutes AS NVARCHAR(20)) + ' minutes';
        
    END TRY
    BEGIN CATCH
        DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
        DECLARE @error_number INT = ERROR_NUMBER();
        
        PRINT 'Error completing batch: ' + @error_message;
        THROW @error_number, @error_message, 1;
    END CATCH
END
GO

-- =============================================
-- Data Quality and Validation Procedures
-- =============================================

/**
 * Log data quality violations for monitoring and reporting.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier
 *     @table_name (NVARCHAR(100)): Name of the table with quality issues
 *     @column_name (NVARCHAR(100)): Specific column with issues (optional)
 *     @quality_rule (NVARCHAR(200)): Description of the quality rule violated
 *     @violation_count (BIGINT): Number of records violating the rule
 *     @sample_values (NVARCHAR(MAX)): Sample of violating values for analysis
 *     @severity (NVARCHAR(20)): Severity level of the violation
 * 
 * Returns:
 *     None
 * 
 * Example:
 *     EXEC bronze.sp_log_data_quality_violation
 *         @batch_id = 12345,
 *         @table_name = 'customers',
 *         @column_name = 'customer_id',
 *         @quality_rule = 'Customer ID cannot be null',
 *         @violation_count = 5,
 *         @sample_values = 'Records with IDs: 1001, 1002, 1003',
 *         @severity = 'ERROR'
 */
CREATE PROCEDURE bronze.sp_log_data_quality_violation
    @batch_id BIGINT,
    @table_name NVARCHAR(100),
    @column_name NVARCHAR(100) = NULL,
    @quality_rule NVARCHAR(200),
    @violation_count BIGINT,
    @sample_values NVARCHAR(MAX) = NULL,
    @severity NVARCHAR(20) = 'WARNING'
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRY
        -- Validate severity parameter
        IF @severity NOT IN ('INFO', 'WARNING', 'ERROR', 'CRITICAL')
        BEGIN
            SET @severity = 'WARNING'; -- Default to WARNING for invalid values
        END
        
        -- Insert quality violation log
        INSERT INTO bronze.data_quality_log (
            batch_id,
            table_name,
            column_name,
            quality_rule,
            violation_count,
            sample_values,
            severity,
            log_timestamp
        )
        VALUES (
            @batch_id,
            @table_name,
            @column_name,
            @quality_rule,
            @violation_count,
            @sample_values,
            @severity,
            GETDATE()
        );
        
        -- Log to console for immediate visibility
        PRINT 'Data Quality Violation Logged - Table: ' + @table_name + 
              ', Rule: ' + @quality_rule + 
              ', Count: ' + CAST(@violation_count AS NVARCHAR(20)) +
              ', Severity: ' + @severity;
              
    END TRY
    BEGIN CATCH
        DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
        PRINT 'Error logging data quality violation: ' + @error_message;
        -- Don't throw error here to avoid stopping the main ETL process
    END CATCH
END
GO

/**
 * Comprehensive data validation procedure for customer records with edge case handling.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier for tracking
 * 
 * Returns:
 *     INT: Number of validation errors found
 * 
 * Example:
 *     DECLARE @error_count INT
 *     EXEC @error_count = bronze.sp_validate_customer_data @batch_id = 12345
 */
CREATE PROCEDURE bronze.sp_validate_customer_data
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @error_count INT = 0;
    DECLARE @violation_count BIGINT;
    
    BEGIN TRY
        -- Validation 1: Check for null customer IDs
        SELECT @violation_count = COUNT(*)
        FROM bronze.customers
        WHERE batch_id = @batch_id
          AND (customer_id IS NULL OR LTRIM(RTRIM(customer_id)) = '');
        
        IF @violation_count > 0
        BEGIN
            EXEC bronze.sp_log_data_quality_violation
                @batch_id = @batch_id,
                @table_name = 'customers',
                @column_name = 'customer_id',
                @quality_rule = 'Customer ID cannot be null or empty',
                @violation_count = @violation_count,
                @severity = 'CRITICAL';
            SET @error_count = @error_count + @violation_count;
        END
        
        -- Validation 2: Check for duplicate customer IDs within batch
        SELECT @violation_count = COUNT(*) - COUNT(DISTINCT customer_id)
        FROM bronze.customers
        WHERE batch_id = @batch_id
          AND customer_id IS NOT NULL;
        
        IF @violation_count > 0
        BEGIN
            EXEC bronze.sp_log_data_quality_violation
                @batch_id = @batch_id,
                @table_name = 'customers',
                @column_name = 'customer_id',
                @quality_rule = 'Duplicate customer IDs found within batch',
                @violation_count = @violation_count,
                @severity = 'ERROR';
            SET @error_count = @error_count + @violation_count;
        END
        
        -- Validation 3: Check for invalid customer ID format (should be 5 characters)
        SELECT @violation_count = COUNT(*)
        FROM bronze.customers
        WHERE batch_id = @batch_id
          AND customer_id IS NOT NULL
          AND LEN(LTRIM(RTRIM(customer_id))) != 5;
        
        IF @violation_count > 0
        BEGIN
            EXEC bronze.sp_log_data_quality_violation
                @batch_id = @batch_id,
                @table_name = 'customers',
                @column_name = 'customer_id',
                @quality_rule = 'Customer ID must be exactly 5 characters',
                @violation_count = @violation_count,
                @severity = 'WARNING';
        END
        
        -- Validation 4: Check for missing company names
        SELECT @violation_count = COUNT(*)
        FROM bronze.customers
        WHERE batch_id = @batch_id
          AND (company_name IS NULL OR LTRIM(RTRIM(company_name)) = '');
        
        IF @violation_count > 0
        BEGIN
            EXEC bronze.sp_log_data_quality_violation
                @batch_id = @batch_id,
                @table_name = 'customers',
                @column_name = 'company_name',
                @quality_rule = 'Company name should not be empty',
                @violation_count = @violation_count,
                @severity = 'WARNING';
        END
        
        -- Validation 5: Check for suspicious phone number formats
        SELECT @violation_count = COUNT(*)
        FROM bronze.customers
        WHERE batch_id = @batch_id
          AND phone IS NOT NULL
          AND phone NOT LIKE '%[0-9]%'; -- No digits in phone number
        
        IF @violation_count > 0
        BEGIN
            EXEC bronze.sp_log_data_quality_violation
                @batch_id = @batch_id,
                @table_name = 'customers',
                @column_name = 'phone',
                @quality_rule = 'Phone number should contain at least one digit',
                @violation_count = @violation_count,
                @severity = 'INFO';
        END
        
        -- Validation 6: Check for extremely long text fields (potential data corruption)
        SELECT @violation_count = COUNT(*)
        FROM bronze.customers
        WHERE batch_id = @batch_id
          AND (LEN(company_name) > 100 OR LEN(contact_name) > 100 OR LEN(address) > 200);
        
        IF @violation_count > 0
        BEGIN
            EXEC bronze.sp_log_data_quality_violation
                @batch_id = @batch_id,
                @table_name = 'customers',
                @quality_rule = 'Text fields exceed expected maximum length',
                @violation_count = @violation_count,
                @severity = 'WARNING';
        END
        
        RETURN @error_count;
        
    END TRY
    BEGIN CATCH
        DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
        PRINT 'Error during customer data validation: ' + @error_message;
        RETURN -1; -- Return negative value to indicate validation procedure failure
    END CATCH
END
GO

-- =============================================
-- Error Handling and Recovery Procedures
-- =============================================

/**
 * Log error records that fail processing for later analysis and reprocessing.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier
 *     @source_table (NVARCHAR(100)): Source table name where error occurred
 *     @error_type (NVARCHAR(50)): Type of error encountered
 *     @error_description (NVARCHAR(500)): Detailed error description
 *     @raw_data (NVARCHAR(MAX)): JSON representation of the failed record
 * 
 * Returns:
 *     None
 * 
 * Example:
 *     EXEC bronze.sp_log_error_record
 *         @batch_id = 12345,
 *         @source_table = 'customers',
 *         @error_type = 'DATA_TYPE_CONVERSION',
 *         @error_description = 'Unable to convert customer_id to proper format',
 *         @raw_data = '{"customer_id": "INVALID_ID", "company_name": "Test Company"}'
 */
CREATE PROCEDURE bronze.sp_log_error_record
    @batch_id BIGINT,
    @source_table NVARCHAR(100),
    @error_type NVARCHAR(50),
    @error_description NVARCHAR(500),
    @raw_data NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRY
        INSERT INTO bronze.error_records (
            batch_id,
            source_table,
            error_type,
            error_description,
            raw_data,
            error_timestamp,
            resolved
        )
        VALUES (
            @batch_id,
            @source_table,
            @error_type,
            @error_description,
            @raw_data,
            GETDATE(),
            0
        );
        
        PRINT 'Error record logged for table: ' + @source_table + ', Error: ' + @error_type;
        
    END TRY
    BEGIN CATCH
        DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
        PRINT 'Failed to log error record: ' + @error_message;
        -- Don't throw error to avoid stopping main process
    END CATCH
END
GO

/**
 * Handle duplicate records with configurable resolution strategies.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier
 *     @table_name (NVARCHAR(100)): Table containing duplicates
 *     @resolution_strategy (NVARCHAR(50)): How to resolve duplicates
 * 
 * Returns:
 *     INT: Number of duplicate records resolved
 * 
 * Example:
 *     DECLARE @resolved_count INT
 *     EXEC @resolved_count = bronze.sp_handle_duplicate_records
 *         @batch_id = 12345,
 *         @table_name = 'customers',
 *         @resolution_strategy = 'KEEP_LATEST'
 */
CREATE PROCEDURE bronze.sp_handle_duplicate_records
    @batch_id BIGINT,
    @table_name NVARCHAR(100),
    @resolution_strategy NVARCHAR(50) = 'KEEP_LATEST'
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @resolved_count INT = 0;
    DECLARE @duplicate_count INT = 0;
    
    BEGIN TRY
        -- Handle customer duplicates
        IF @table_name = 'customers'
        BEGIN
            -- Find duplicates first
            SELECT @duplicate_count = COUNT(*) - COUNT(DISTINCT customer_id)
            FROM bronze.customers
            WHERE batch_id = @batch_id
              AND customer_id IS NOT NULL;
            
            IF @duplicate_count > 0
            BEGIN
                -- Log duplicate detection
                INSERT INTO bronze.duplicate_records (
                    batch_id,
                    table_name,
                    source_key_values,
                    duplicate_count,
                    resolution_strategy,
                    resolved,
                    created_timestamp
                )
                SELECT 
                    @batch_id,
                    'customers',
                    customer_id,
                    COUNT(*) - 1, -- Number of extra duplicates
                    @resolution_strategy,
                    0,
                    GETDATE()
                FROM bronze.customers
                WHERE batch_id = @batch_id
                  AND customer_id IS NOT NULL
                GROUP BY customer_id
                HAVING COUNT(*) > 1;
                
                -- Apply resolution strategy
                IF @resolution_strategy = 'KEEP_LATEST'
                BEGIN
                    -- Mark older duplicates as deleted
                    WITH RankedCustomers AS (
                        SELECT bronze_record_id,
                               ROW_NUMBER() OVER (
                                   PARTITION BY customer_id 
                                   ORDER BY load_timestamp DESC, bronze_record_id DESC
                               ) AS rn
                        FROM bronze.customers
                        WHERE batch_id = @batch_id
                          AND customer_id IS NOT NULL
                    )
                    UPDATE c
                    SET is_deleted = 1
                    FROM bronze.customers c
                    INNER JOIN RankedCustomers r ON c.bronze_record_id = r.bronze_record_id
                    WHERE r.rn > 1;
                    
                    SET @resolved_count = @@ROWCOUNT;
                END
                ELSE IF @resolution_strategy = 'KEEP_FIRST'
                BEGIN
                    -- Mark newer duplicates as deleted
                    WITH RankedCustomers AS (
                        SELECT bronze_record_id,
                               ROW_NUMBER() OVER (
                                   PARTITION BY customer_id 
                                   ORDER BY load_timestamp ASC, bronze_record_id ASC
                               ) AS rn
                        FROM bronze.customers
                        WHERE batch_id = @batch_id
                          AND customer_id IS NOT NULL
                    )
                    UPDATE c
                    SET is_deleted = 1
                    FROM bronze.customers c
                    INNER JOIN RankedCustomers r ON c.bronze_record_id = r.bronze_record_id
                    WHERE r.rn > 1;
                    
                    SET @resolved_count = @@ROWCOUNT;
                END
                
                -- Update duplicate records as resolved
                UPDATE bronze.duplicate_records
                SET resolved = 1
                WHERE batch_id = @batch_id
                  AND table_name = @table_name;
                  
                PRINT 'Resolved ' + CAST(@resolved_count AS NVARCHAR(20)) + 
                      ' duplicate records using strategy: ' + @resolution_strategy;
            END
        END
        
        RETURN @resolved_count;
        
    END TRY
    BEGIN CATCH
        DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
        PRINT 'Error handling duplicate records: ' + @error_message;
        RETURN -1;
    END CATCH
END
GO

-- =============================================
-- Data Cleansing and Standardization Procedures
-- =============================================

/**
 * Standardize and cleanse customer data with comprehensive edge case handling.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier for processing
 * 
 * Returns:
 *     INT: Number of records processed
 * 
 * Example:
 *     DECLARE @processed_count INT
 *     EXEC @processed_count = bronze.sp_cleanse_customer_data @batch_id = 12345
 */
CREATE PROCEDURE bronze.sp_cleanse_customer_data
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @processed_count INT = 0;
    
    BEGIN TRY
        -- Update customer records with cleansed data
        UPDATE bronze.customers
        SET 
            -- Standardize customer_id (trim and uppercase)
            customer_id = CASE 
                WHEN customer_id IS NOT NULL 
                THEN UPPER(LTRIM(RTRIM(customer_id)))
                ELSE 'UNK' + RIGHT('00000' + CAST(bronze_record_id AS NVARCHAR(5)), 5)
            END,
            
            -- Cleanse company name
            company_name = CASE 
                WHEN company_name IS NULL OR LTRIM(RTRIM(company_name)) = '' 
                THEN 'Unknown Company'
                ELSE LTRIM(RTRIM(company_name))
            END,
            
            -- Standardize contact name
            contact_name = CASE 
                WHEN contact_name IS NULL OR LTRIM(RTRIM(contact_name)) = ''
                THEN NULL
                ELSE LTRIM(RTRIM(contact_name))
            END,
            
            -- Cleanse and standardize address
            address = CASE 
                WHEN address IS NOT NULL 
                THEN LTRIM(RTRIM(REPLACE(REPLACE(address, CHAR(13), ' '), CHAR(10), ' ')))
                ELSE NULL
            END,
            
            -- Standardize city names
            city = CASE 
                WHEN city IS NOT NULL 
                THEN LTRIM(RTRIM(city))
                ELSE NULL
            END,
            
            -- Standardize country names with common corrections
            country = CASE 
                WHEN UPPER(LTRIM(RTRIM(ISNULL(country, '')))) IN ('USA', 'US', 'UNITED STATES') 
                THEN 'United States'
                WHEN UPPER(LTRIM(RTRIM(ISNULL(country, '')))) IN ('UK', 'UNITED KINGDOM', 'GREAT BRITAIN') 
                THEN 'United Kingdom'
                WHEN UPPER(LTRIM(RTRIM(ISNULL(country, '')))) = 'DEUTSCHLAND' 
                THEN 'Germany'
                WHEN country IS NULL OR LTRIM(RTRIM(country)) = '' 
                THEN 'Unknown'
                ELSE LTRIM(RTRIM(country))
            END,
            
            -- Standardize phone numbers (remove common formatting)
            phone = CASE 
                WHEN phone IS NOT NULL 
                THEN LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(REPLACE(phone, '(', ''), ')', ''), '-', ''), ' ', '')))
                ELSE NULL
            END,
            
            -- Calculate data quality score based on completeness
            data_quality_score = (
                CASE WHEN customer_id IS NOT NULL AND LTRIM(RTRIM(customer_id)) != '' THEN 20 ELSE 0 END +
                CASE WHEN company_name IS NOT NULL AND LTRIM(RTRIM(company_name)) != '' THEN 20 ELSE 0 END +
                CASE WHEN contact_name IS NOT NULL AND LTRIM(RTRIM(contact_name)) != '' THEN 15 ELSE 0 END +
                CASE WHEN address IS NOT NULL AND LTRIM(RTRIM(address)) != '' THEN 15 ELSE 0 END +
                CASE WHEN city IS NOT NULL AND LTRIM(RTRIM(city)) != '' THEN 10 ELSE 0 END +
                CASE WHEN country IS NOT NULL AND LTRIM(RTRIM(country)) != '' THEN 10 ELSE 0 END +
                CASE WHEN phone IS NOT NULL AND LTRIM(RTRIM(phone)) != '' THEN 10 ELSE 0 END
            )
        WHERE batch_id = @batch_id
          AND is_deleted = 0;
        
        SET @processed_count = @@ROWCOUNT;
        
        PRINT 'Cleansed ' + CAST(@processed_count AS NVARCHAR(20)) + ' customer records';
        
        RETURN @processed_count;
        
    END TRY
    BEGIN CATCH
        DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
        PRINT 'Error during customer data cleansing: ' + @error_message;
        RETURN -1;
    END CATCH
END
GO

-- =============================================
-- Utility and Maintenance Procedures
-- =============================================

/**
 * Generate comprehensive data quality report for a specific batch.
 * 
 * Args:
 *     @batch_id (BIGINT): The batch identifier to report on
 * 
 * Returns:
 *     Result set with data quality metrics
 * 
 * Example:
 *     EXEC bronze.sp_generate_data_quality_report @batch_id = 12345
 */
CREATE PROCEDURE bronze.sp_generate_data_quality_report
    @batch_id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRY
        -- Batch summary
        SELECT 
            'Batch Summary' AS report_section,
            batch_name,
            start_time,
            end_time,
            status,
            records_processed,
            records_failed,
            CASE 
                WHEN records_processed > 0 
                THEN CAST((records_processed - records_failed) AS DECIMAL(10,2)) / records_processed * 100
                ELSE 0 
            END AS success_rate_percent
        FROM bronze.etl_batch_control
        WHERE batch_id = @batch_id;
        
        -- Data quality violations summary
        SELECT 
            'Quality Violations' AS report_section,
            table_name,
            quality_rule,
            violation_count,
            severity,
            log_timestamp
        FROM bronze.data_quality_log
        WHERE batch_id = @batch_id
        ORDER BY severity DESC, violation_count DESC;
        
        -- Error records summary
        SELECT 
            'Error Records' AS report_section,
            source_table,
            error_type,
            COUNT(*) AS error_count,
            MIN(error_timestamp) AS first_error,
            MAX(error_timestamp) AS last_error
        FROM bronze.error_records
        WHERE batch_id = @batch_id
        GROUP BY source_table, error_type
        ORDER BY error_count DESC;
        
        -- Duplicate records summary
        SELECT 
            'Duplicate Records' AS report_section,
            table_name,
            resolution_strategy,
            SUM(duplicate_count) AS total_duplicates,
            SUM(CASE WHEN resolved = 1 THEN duplicate_count ELSE 0 END) AS resolved_duplicates,
            SUM(CASE WHEN resolved = 0 THEN duplicate_count ELSE 0 END) AS unresolved_duplicates
        FROM bronze.duplicate_records
        WHERE batch_id = @batch_id
        GROUP BY table_name, resolution_strategy;
        
    END TRY
    BEGIN CATCH
        DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
        PRINT 'Error generating data quality report: ' + @error_message;
        THROW;
    END CATCH
END
GO

PRINT 'Bronze layer stored procedures created successfully'
GO
