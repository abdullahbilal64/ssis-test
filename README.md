# Microsoft SSIS ETL - Medallion Architecture with Northwind Data

## Overview

This project implements a comprehensive Microsoft SQL Server Integration Services (SSIS) ETL pipeline using the medallion architecture pattern. The pipeline transforms Northwind database data through Bronze, Silver, and Gold layers to create a robust data warehouse solution ready for reporting and analytics.

## Architecture

### Medallion Architecture Layers

1. **Bronze Layer (Raw Data)**
   - Direct ingestion from Northwind source database
   - Minimal transformation, preserving original data structure
   - Includes audit columns and data lineage tracking
   - Handles various data quality issues and edge cases

2. **Silver Layer (Cleansed & Enriched)**
   - Data cleansing and standardization
   - Business rule application
   - Data type conversions and validations
   - Deduplication and data quality improvements

3. **Gold Layer (Business Ready)**
   - Aggregated and denormalized data models
   - Dimension and fact tables for reporting
   - Pre-calculated metrics and KPIs
   - Optimized for analytical queries

## Project Structure

```
ssis-test/
├── README.md
├── Documentation/
│   ├── Architecture.md
│   ├── DataLineage.md
│   └── EdgeCases.md
├── SSIS_Packages/
│   ├── Bronze_Layer/
│   ├── Silver_Layer/
│   ├── Gold_Layer/
│   └── Master_Package/
├── SQL_Scripts/
│   ├── DDL/
│   ├── Stored_Procedures/
│   └── Views/
├── Configuration/
│   ├── ConnectionManagers/
│   └── Variables/
├── Testing/
│   ├── Unit_Tests/
│   └── Integration_Tests/
└── Reporting/
    ├── Sample_Queries/
    └── Dashboard_Examples/
```

## Prerequisites

- Microsoft SQL Server 2019 or later
- SQL Server Integration Services (SSIS)
- SQL Server Data Tools (SSDT) or Visual Studio with SSIS extension
- Northwind sample database

## Installation & Setup

1. Clone this repository
2. Restore Northwind database to your SQL Server instance
3. Update connection strings in SSIS packages
4. Deploy packages to SSIS catalog
5. Execute master package to run full pipeline

## Key Features

- **Comprehensive Error Handling**: Robust error handling with logging and alerting
- **Data Quality Checks**: Built-in data validation and quality monitoring
- **Edge Case Handling**: Comprehensive handling of null values, duplicates, and data anomalies
- **Scalable Design**: Modular architecture supporting incremental loads
- **Audit Trail**: Complete data lineage and audit logging
- **Performance Optimized**: Efficient data processing with parallel execution

## Edge Cases Covered

- Null value handling across all data types
- Duplicate record detection and resolution
- Data type mismatches and conversions
- Referential integrity violations
- Large dataset processing
- Network connectivity issues
- Source system unavailability
- Partial data loads and recovery

## Usage

### Running the Complete Pipeline
```sql
-- Execute master package
EXEC [SSISDB].[catalog].[start_execution] @execution_id = @execution_id
```

### Running Individual Layers
- Bronze Layer: Ingests raw data from Northwind
- Silver Layer: Cleanses and enriches data
- Gold Layer: Creates analytical models

## Monitoring & Logging

All packages include comprehensive logging and monitoring capabilities:
- Execution logs in SSIS catalog
- Custom audit tables for data lineage
- Performance metrics and statistics
- Error handling and alerting

## Contributing

1. Follow the coding standards defined in this project
2. Include comprehensive documentation for new components
3. Add appropriate error handling and logging
4. Test thoroughly including edge cases

## License

This project is for educational and testing purposes.
