# Bronze Layer SSIS Packages

## Overview

This directory contains SSIS packages for the Bronze layer of the medallion architecture. These packages handle raw data ingestion from the Northwind source system with comprehensive error handling and edge case management.

## Package Structure

### Core Packages

1. **Bronze_Master_Load.dtsx**
   - Master package that orchestrates all Bronze layer loads
   - Implements parallel execution for optimal performance
   - Comprehensive error handling and rollback capabilities

2. **Bronze_Customers_Load.dtsx**
   - Loads customer data from Northwind source
   - Implements data validation and quality checks
   - Handles duplicates and data type conversions

3. **Bronze_Products_Load.dtsx**
   - Loads product catalog data
   - Validates product hierarchies and pricing
   - Handles discontinued products and inventory data

4. **Bronze_Orders_Load.dtsx**
   - Loads order header information
   - Validates date ranges and customer references
   - Implements incremental loading strategies

5. **Bronze_OrderDetails_Load.dtsx**
   - Loads order line item details
   - Validates pricing and quantity data
   - Handles complex discount calculations

## Key Features

### Error Handling Strategy

- **Connection Failures**: Automatic retry with exponential backoff
- **Data Quality Issues**: Quarantine bad records for manual review
- **Transformation Errors**: Log detailed error information with context
- **Performance Issues**: Dynamic memory management and checkpoint support

### Edge Cases Handled

1. **Null Value Management**
   ```sql
   -- Example: Customer ID null handling
   CASE 
       WHEN customer_id IS NULL THEN 'UNK' + CAST(NEWID() AS NVARCHAR(36))
       WHEN LTRIM(RTRIM(customer_id)) = '' THEN 'EMPTY_' + CAST(ROW_NUMBER() OVER (ORDER BY load_timestamp) AS NVARCHAR(10))
       ELSE UPPER(LTRIM(RTRIM(customer_id)))
   END AS clean_customer_id
   ```

2. **Data Type Conversions**
   ```sql
   -- Example: Price conversion with validation
   CASE 
       WHEN ISNUMERIC(unit_price) = 1 THEN TRY_CAST(unit_price AS DECIMAL(10,2))
       WHEN unit_price LIKE '$%' THEN TRY_CAST(SUBSTRING(unit_price, 2, LEN(unit_price)-1) AS DECIMAL(10,2))
       WHEN unit_price = 'FREE' THEN 0.00
       ELSE NULL
   END AS converted_unit_price
   ```

3. **Duplicate Resolution**
   - KEEP_LATEST: Retain most recent record based on timestamp
   - KEEP_FIRST: Retain first occurrence
   - MANUAL_REVIEW: Flag for human intervention

### Performance Optimizations

- **Parallel Processing**: Multiple data flows execute concurrently
- **Balanced Data Distributor**: Even workload distribution across threads
- **Memory Management**: Dynamic buffer sizing based on data volume
- **Checkpoint Support**: Resume capability for long-running loads

## Package Configuration

### Connection Managers

1. **NorthwindSource**
   - Connection to source Northwind database
   - Failover support with secondary connection
   - Connection pooling enabled

2. **BronzeDestination**
   - Connection to Bronze layer database
   - Transaction support for data consistency
   - Bulk insert optimizations

### Variables

| Variable Name | Data Type | Description | Default Value |
|---------------|-----------|-------------|---------------|
| BatchId | Int64 | Current batch identifier | 0 |
| SourceSystem | String | Source system name | "NORTHWIND" |
| LoadType | String | Full or Incremental load | "FULL" |
| MaxRetries | Int32 | Maximum retry attempts | 3 |
| RetryDelay | Int32 | Delay between retries (seconds) | 30 |
| ErrorThreshold | Int32 | Maximum allowed errors | 100 |

### Parameters

| Parameter Name | Data Type | Description | Required |
|----------------|-----------|-------------|----------|
| ExecutionDate | DateTime | Date of execution | Yes |
| LoadMode | String | FULL, INCREMENTAL, or RECOVERY | Yes |
| DebugMode | Boolean | Enable detailed logging | No |

## Execution Instructions

### Prerequisites

1. Ensure Northwind source database is accessible
2. Bronze layer database schema is deployed
3. Service account has appropriate permissions
4. SSIS catalog is configured

### Running Individual Packages

```powershell
# Execute customer load package
dtexec /Project "Bronze_Layer" /Package "Bronze_Customers_Load.dtsx" /Parameter "ExecutionDate;2025-09-29" /Parameter "LoadMode;FULL"

# Execute with debug mode
dtexec /Project "Bronze_Layer" /Package "Bronze_Customers_Load.dtsx" /Parameter "ExecutionDate;2025-09-29" /Parameter "LoadMode;FULL" /Parameter "DebugMode;true"
```

### Running Master Package

```powershell
# Execute complete Bronze layer load
dtexec /Project "Bronze_Layer" /Package "Bronze_Master_Load.dtsx" /Parameter "ExecutionDate;2025-09-29" /Parameter "LoadMode;FULL"
```

### SSIS Catalog Execution

```sql
-- Execute via SSIS catalog
DECLARE @execution_id BIGINT
EXEC [SSISDB].[catalog].[create_execution] 
    @package_name = N'Bronze_Master_Load.dtsx',
    @project_name = N'Bronze_Layer',
    @folder_name = N'ETL_Medallion',
    @execution_id = @execution_id OUTPUT

EXEC [SSISDB].[catalog].[set_execution_parameter_value] 
    @execution_id = @execution_id,
    @object_type = 20,
    @parameter_name = N'ExecutionDate',
    @parameter_value = N'2025-09-29'

EXEC [SSISDB].[catalog].[start_execution] @execution_id = @execution_id
```

## Monitoring and Troubleshooting

### Key Performance Indicators

- **Execution Time**: Target < 30 minutes for full load
- **Error Rate**: Target < 1% of total records
- **Data Quality Score**: Target > 95%
- **Throughput**: Target > 10,000 records/minute

### Common Issues and Solutions

1. **Connection Timeouts**
   - Increase connection timeout values
   - Check network connectivity
   - Verify source system availability

2. **Memory Pressure**
   - Reduce buffer sizes
   - Enable streaming mode
   - Implement batch processing

3. **Data Quality Failures**
   - Review data quality logs
   - Update validation rules
   - Implement data cleansing routines

### Log Analysis

```sql
-- Check execution status
SELECT 
    e.execution_id,
    e.package_name,
    e.start_time,
    e.end_time,
    e.status,
    em.message
FROM [SSISDB].[catalog].[executions] e
LEFT JOIN [SSISDB].[catalog].[event_messages] em ON e.execution_id = em.operation_id
WHERE e.project_name = 'Bronze_Layer'
ORDER BY e.start_time DESC
```

## Data Lineage and Auditing

### Audit Trail

Every record includes:
- `batch_id`: Links to ETL batch control
- `load_timestamp`: When record was loaded
- `source_system`: Origin system identifier
- `source_row_hash`: For change detection
- `data_quality_score`: Quality assessment

### Data Quality Metrics

```sql
-- Generate quality report
EXEC bronze.sp_generate_data_quality_report @batch_id = 12345
```

## Testing and Validation

### Unit Testing

1. **Data Validation Tests**
   - Null value handling
   - Data type conversions
   - Business rule compliance

2. **Error Handling Tests**
   - Connection failure scenarios
   - Invalid data processing
   - Recovery mechanisms

3. **Performance Tests**
   - Large dataset processing
   - Concurrent execution
   - Memory usage optimization

### Integration Testing

1. **End-to-End Flow**
   - Source to Bronze complete pipeline
   - Error recovery scenarios
   - Data consistency validation

2. **Edge Case Testing**
   - Malformed data handling
   - Network interruption recovery
   - Partial load scenarios

## Maintenance and Support

### Regular Maintenance Tasks

1. **Performance Monitoring**
   - Review execution logs weekly
   - Monitor resource utilization
   - Optimize slow-running packages

2. **Data Quality Assessment**
   - Monthly quality score review
   - Update validation rules as needed
   - Address recurring data issues

3. **Capacity Planning**
   - Monitor data growth trends
   - Plan for infrastructure scaling
   - Update performance baselines

### Support Contacts

- **ETL Team**: etl-support@company.com
- **Database Team**: dba-support@company.com
- **Infrastructure Team**: infra-support@company.com

## Version History

| Version | Date | Changes | Author |
|---------|------|---------|--------|
| 1.0 | 2025-09-29 | Initial implementation | SSIS ETL Pipeline |
| 1.1 | TBD | Performance optimizations | TBD |
| 1.2 | TBD | Additional edge cases | TBD |
