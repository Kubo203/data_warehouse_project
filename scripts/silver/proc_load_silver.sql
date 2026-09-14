/*
===============================================================================
Stored Procedure: Load Silver Layer (Bronze -> Silver)
===============================================================================
Script Purpose:
    Transforms data from the 'bronze' tables and loads it into the 'silver'
    tables. For each table it truncates the silver table, inserts the cleaned
    data and prints how long the load took.

    Transformations applied:
        - Removing duplicates (keeps the latest record per customer).
        - Trimming extra spaces and removing hidden carriage returns (CHAR(13)).
        - Standardising codes into readable values
          (e.g. 'M' -> 'Male', 'S' -> 'Single', 'US'/'USA' -> 'United States').
        - Replacing missing or unknown values with 'n/a' or 0.
        - Converting integer dates (YYYYMMDD) to DATE, and setting invalid
          dates to NULL.
        - Deriving values: category ID from the product key, product end dates,
          and sales = quantity * price when the source value is wrong.
        - Aligning customer IDs so CRM and ERP records can be joined.

Parameters:
    None. The procedure takes no parameters and returns no values.

Usage:
    EXEC silver.load_silver;
    (Run bronze.load_bronze first so the bronze tables contain data.)
===============================================================================
*/

Create Or Alter PROCEDURE silver.load_silver AS
BEGIN

    DECLARE @start_time DATETIME, @end_time DATETIME, @start_procedure DATETIME,@end_procedure DATETIME ;
    BEGIN TRY
        SET @start_procedure = GETDATE();
        PRINT '================================================';
        PRINT 'Loading Silver Layer';
        PRINT '================================================';

        SET @start_time = GETDATE();
            Print '>> Tuncating Table: silver.crm_cust_info'
            Truncate Table silver.crm_cust_info;
            Print '>> Inserting Data into: silver.crm_cust_info'
            INSERT INTO silver.crm_cust_info(
                cst_id,
                cst_key,
                cst_firstname,
                cst_lastname,
                cst_marital_status,
                cst_gndr,
                cst_create_date
            )
            SELECT 
                cst_id,
                cst_key,
                TRIM(cst_firstname) as cst_firstname,
                TRIM(cst_lastname) as cst_lastname,
                CASE WHEN cst_marital_status = 'S' THEN 'Single'
                    WHEN cst_marital_status = 'M' THEN 'Married'
                    ELSE 'n/a'
                END cst_marital_status,
                CASE WHEN cst_gndr = 'F' THEN 'Female'
                    WHEN cst_gndr = 'M' THEN 'Male'
                    ELSE 'n/a'
                END cst_gndr,
                cst_create_date
            FROM(
                SELECT *,
                ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC) as flag_last
                FROM bronze.crm_cust_info
                WHERE cst_id IS NOT NULL
            )t WHere flag_last =1;
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> silver.crm_cust_info';
        PRINT '>> -------------';
        PRINT '>> -------------';



        SET @start_time = GETDATE();
            Print '>> Tuncating Table: silver.crm_prd_info'
            Truncate Table silver.crm_prd_info;
            Print '>> Inserting Data into: silver.crm_prd_info'
            INSERT INTO silver.crm_prd_info (
                prd_id,
                cat_id,
                prd_key,
                prd_nm,
                prd_cost,
                prd_line,
                prd_start_dt,
                prd_end_dt
            )
            SELECT
            prd_id, 
            REPLACE (SUBSTRING (prd_key, 1, 5), '-', '_') AS cat_id,
            SUBSTRING(prd_key,7,LEN(prd_key)) as prd_key,
            prd_nm, 
            ISNULL(prd_cost, 0) as prd_cost, 
            CASE TRIM(UPPER(prd_line))
                WHEN 'M' THEN 'Mountain'
                WHEN 'R' THEN 'Roads'
                WHEN 'S' THEN 'other Sales'
                WHEN 'T' THEN 'Touring'
                ELSE 'n/a'
            END AS prd_line,
            CAST(prd_start_dt AS DATE) as prd_start_dt, 
            CASE 
            WHEN prd_end_dt < prd_start_dt
                THEN CAST(DATEADD(day,-1, LEAD(prd_start_dt) OVER (PARTITION BY prd_key ORDER BY prd_start_dt)) AS DATE)
                ELSE CAST(prd_end_dt AS DATE)
            END AS prd_end_dt
            FROM bronze.crm_prd_info;
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> silver.crm_prd_info';
        PRINT '>> -------------';
        PRINT '>> -------------';


        SET @start_time = GETDATE();
            Print '>> Tuncating Table: silver.crm_sales_details'
            Truncate Table silver.crm_sales_details;
            Print '>> Inserting Data into: silver.crm_sales_details'
            INSERT INTO silver.crm_sales_details(
                sls_ord_num,
                sls_prd_key,
                sls_cust_id,
                sls_order_dt,
                sls_ship_dt,
                sls_due_dt,
                sls_sales,
                sls_quantity,
                sls_price
            )
            SELECT
            sls_ord_num, 
            sls_prd_key, 
            sls_cust_id,
            CASE WHEN sls_order_dt<=0 OR LEN(sls_order_dt)!= 8 THEN NULL
                ELSE CAST(CAST(sls_order_dt AS VARCHAR) AS DATE)
            END AS sls_order_dt,
            CASE WHEN sls_ship_dt<=0 OR LEN(sls_ship_dt)!= 8 THEN NULL
                ELSE CAST(CAST(sls_ship_dt AS VARCHAR) AS DATE)
            END AS sls_ship_dt,
            CASE WHEN sls_due_dt<=0 OR LEN(sls_due_dt)!= 8 THEN NULL
                ELSE CAST(CAST(sls_due_dt AS VARCHAR) AS DATE)
            END AS sls_due_dt,
            CASE WHEN sls_sales IS NULL OR sls_sales <= 0 OR sls_sales != sls_quantity* ABS(sls_price)
                THEN sls_quantity* ABS(sls_price)
                ELSE sls_sales
            END AS sls_sales,
            sls_quantity, 
            CASE WHEN sls_price IS NULL OR sls_price <= 0 
                THEN sls_sales/NULLIF(sls_quantity,0)
                ELSE sls_price
            END AS sls_price
            FROM bronze.crm_sales_details;
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> silver.crm_sales_details';
        PRINT '>> -------------';
        PRINT '>> -------------';


        SET @start_time = GETDATE();
            Print '>> Tuncating Table: silver.erp_cust_az12'
            Truncate Table silver.erp_cust_az12;
            Print '>> Inserting Data into: silver.erp_cust_az12'
            INSERT INTO silver.erp_cust_az12 (
                cid,
                bdate,
                gen
            )
            SELECT 
                CASE WHEN cid LIKE 'NAS%' THEN SUBSTRING(cid, 4, LEN(cid))
                    ELSE cid
                END as cid,
                CASE WHEN bdate > GETDATE() THEN NULL
                    ELSE bdate
                END as bdate,
                CASE 
                    WHEN UPPER(TRIM(REPLACE(gen, CHAR(13), ''))) IN ('F','FEMALE') THEN 'Female'
                    WHEN UPPER(TRIM(REPLACE(gen, CHAR(13), ''))) IN ('M','MALE') THEN 'Male'
                    ELSE 'n/a'
                END as gen
            FROM bronze.erp_cust_az12;
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> silver.erp_cust_az12';
        PRINT '>> -------------';
        PRINT '>> -------------';

        SET @start_time = GETDATE();
            Print '>> Tuncating Table: silver.erp_loc_a101'
            Truncate Table silver.erp_loc_a101;
            Print '>> Inserting Data into: silver.erp_loc_a101'
            INSERT INTO silver.erp_loc_a101
            (cid, cntry)
            SELECT 
                REPLACE(cid,'-', '') as cid,
                    CASE 
                    WHEN TRIM(REPLACE(cntry, CHAR(13), '')) IN ('US', 'USA') THEN 'United States'
                    WHEN TRIM(REPLACE(cntry, CHAR(13), '')) = 'DE' THEN 'Germany'
                    WHEN TRIM(REPLACE(cntry, CHAR(13), '')) = '' OR cntry IS NULL THEN 'n/a'
                    ELSE TRIM(REPLACE(cntry, CHAR(13), ''))
                END as cntry
            FROM bronze.erp_loc_a101;
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> silver.erp_loc_a101';
        PRINT '>> -------------';
        PRINT '>> -------------';

        SET @start_time = GETDATE();
            Print '>> Tuncating Table: silver.erp_px_cat_g1v2'
            Truncate Table silver.erp_px_cat_g1v2;
            Print '>> Inserting Data into: silver.erp_px_cat_g1v2'
            INSERT INTO silver.erp_px_cat_g1v2
            (id,cat,subcat,maintenance)
            SELECT
            id,
            cat,
            subcat,
            REPLACE(maintenance, CHAR(13), '') as maintenance
            FROM bronze.erp_px_cat_g1v2;
        SET @end_time = GETDATE();
		PRINT '>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> silver.erp_px_cat_g1v2';
        PRINT '>> -------------';
        PRINT '>> -------------';
    SET @end_procedure = GETDATE();
    PRINT '>> ===============================================================================================';
    PRINT '>> Total Duration: ' + CAST(DATEDIFF(second, @start_procedure, @end_procedure) AS NVARCHAR) + ' seconds';
    PRINT '>> ===============================================================================================';
    
    END TRY
    BEGIN CATCH
        PRINT '=========================================='
		PRINT 'ERROR OCCURED DURING LOADING SILVER LAYER'
		PRINT 'Error Message' + ERROR_MESSAGE();
		PRINT 'Error Message' + CAST (ERROR_NUMBER() AS NVARCHAR);
		PRINT 'Error Message' + CAST (ERROR_STATE() AS NVARCHAR);
		PRINT '=========================================='
    END CATCH
END