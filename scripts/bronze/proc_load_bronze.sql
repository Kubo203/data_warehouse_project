/*
===============================================================================
Stored Procedure: Load Bronze Layer (Source -> Bronze)
===============================================================================
Script Purpose:
    Loads data from the source CSV files into the 'bronze' tables.
    For each table the procedure:
        1. Truncates the table (removes existing rows).
        2. Uses BULK INSERT to load the CSV file (header row skipped).
        3. Prints how long the load took.
    Any error is caught and its message, number and state are printed.

Source files (paths inside the SQL Server container):
    /var/opt/mssql/datasets/source_crm/  cust_info.csv, prd_info.csv, sales_details.csv
    /var/opt/mssql/datasets/source_erp/  CUST_AZ12.csv, LOC_A101.csv, PX_CAT_G1V2.csv

Parameters:
    None. The procedure takes no parameters and returns no values.

Usage:
    EXEC bronze.load_bronze;
===============================================================================
*/

Create Or Alter PROCEDURE bronze.load_bronze AS
BEGIN
    DECLARE @start_time DATETIME, @end_time DATETIME;
    BEGIN TRY

        PRINT '================================================';
        PRINT 'Loading Bronze Layer';
        PRINT '================================================';


		SET @start_time = GETDATE();
            Truncate Table bronze.crm_cust_info;
            BULK INSERT bronze.crm_cust_info
            FROM '/var/opt/mssql/datasets/source_crm/cust_info.csv'
            WITH (
                FIRSTROW = 2,
                FIELDTERMINATOR = ',',
                TABLOCK
            );
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> bronze.crm_cust_info';
        PRINT '>> -------------';

        SET @start_time = GETDATE();
            Truncate Table bronze.crm_prd_info;
            BULK INSERT bronze.crm_prd_info
            FROM '/var/opt/mssql/datasets/source_crm/prd_info.csv'
            WITH (
                FIRSTROW = 2,
                FIELDTERMINATOR = ',',
                TABLOCK
            );
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> bronze.crm_prd_info';
        PRINT '>> -------------';


        SET @start_time = GETDATE();
            Truncate Table bronze.crm_sales_details;
            BULK INSERT bronze.crm_sales_details
            FROM '/var/opt/mssql/datasets/source_crm/sales_details.csv'
            WITH (
                FIRSTROW = 2,
                FIELDTERMINATOR = ',',
                TABLOCK
            );
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> bronze.crm_sales_details';
        PRINT '>> -------------';

        SET @start_time = GETDATE();
            Truncate Table bronze.erp_cust_az12;
            BULK INSERT bronze.erp_cust_az12
            FROM '/var/opt/mssql/datasets/source_erp/CUST_AZ12.csv'
            WITH (
                FIRSTROW = 2,
                FIELDTERMINATOR = ',',
                TABLOCK
            );
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> bronze.erp_cust_az12';
        PRINT '>> -------------';


        SET @start_time = GETDATE();
            Truncate Table bronze.erp_loc_a101;
            BULK INSERT bronze.erp_loc_a101
            FROM '/var/opt/mssql/datasets/source_erp/LOC_A101.csv'
            WITH (
                FIRSTROW = 2,
                FIELDTERMINATOR = ',',
                TABLOCK
            );
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> bronze.erp_loc_a101';
        PRINT '>> -------------';


        SET @start_time = GETDATE();
            Truncate Table bronze.erp_px_cat_g1v2;
            BULK INSERT bronze.erp_px_cat_g1v2
            FROM '/var/opt/mssql/datasets/source_erp/PX_CAT_G1V2.csv'
            WITH (
                FIRSTROW = 2,
                FIELDTERMINATOR = ',',
                TABLOCK
            );
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> bronze.erp_px_cat_g1v2';
        PRINT '>> -------------';
    
    END TRY
    BEGIN CATCH
		PRINT '=========================================='
		PRINT 'ERROR OCCURED DURING LOADING BRONZE LAYER'
		PRINT 'Error Message' + ERROR_MESSAGE();
		PRINT 'Error Message' + CAST (ERROR_NUMBER() AS NVARCHAR);
		PRINT 'Error Message' + CAST (ERROR_STATE() AS NVARCHAR);
		PRINT '=========================================='
	END CATCH
END
