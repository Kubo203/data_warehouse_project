/*
===============================================================================
Quality Checks: Bronze Layer
===============================================================================
Script Purpose:
    Profiles the raw data in the 'bronze' tables to find quality problems
    that the silver layer must fix. It checks for:
        - NULL or duplicate primary keys.
        - Unwanted leading/trailing spaces and hidden carriage returns (CHAR(13)).
        - Inconsistent codes and values (data standardisation).
        - Invalid dates and wrong date order.
        - Wrong or missing numeric values.
        - Keys that don't match between CRM and ERP tables.

Usage:
    Run after loading the bronze layer:  EXEC bronze.load_bronze;
    Bronze holds raw data, so rows ARE expected here. Each check notes which
    fix in silver.load_silver handles the problem it finds.
    For the same checks on cleaned data, see tests/quality_check_silver.sql.
===============================================================================
*/

USE DataWarehouse;
GO

-- ============================================================================
-- bronze.crm_cust_info
-- ============================================================================

-- Check for NULL or duplicate primary keys
-- Fix in silver: drop NULL IDs, keep the latest record per customer
SELECT
    cst_id,
    COUNT(*) AS row_count
FROM bronze.crm_cust_info
GROUP BY cst_id
HAVING COUNT(*) > 1 OR cst_id IS NULL;

-- Show the older duplicate records that silver will remove
SELECT *
FROM (
    SELECT
        *,
        ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC) AS flag_last
    FROM bronze.crm_cust_info
) t
WHERE flag_last > 1;

-- Check for unwanted spaces in names
-- Fix in silver: TRIM()
SELECT cst_id, cst_firstname, cst_lastname
FROM bronze.crm_cust_info
WHERE cst_firstname != TRIM(cst_firstname)
   OR cst_lastname  != TRIM(cst_lastname);

-- Data standardisation: gender and marital status codes
-- Fix in silver: 'M'/'F' -> 'Male'/'Female', 'S'/'M' -> 'Single'/'Married', else 'n/a'
SELECT DISTINCT cst_gndr
FROM bronze.crm_cust_info;

SELECT DISTINCT cst_marital_status
FROM bronze.crm_cust_info;


-- ============================================================================
-- bronze.crm_prd_info
-- ============================================================================

-- Check for NULL or duplicate primary keys
-- Expectation: No results
SELECT
    prd_id,
    COUNT(*) AS row_count
FROM bronze.crm_prd_info
GROUP BY prd_id
HAVING COUNT(*) > 1 OR prd_id IS NULL;

-- Check for unwanted spaces in product names
-- Expectation: No results
SELECT prd_id, prd_nm
FROM bronze.crm_prd_info
WHERE prd_nm != TRIM(prd_nm);

-- Check for negative or NULL costs
-- Fix in silver: ISNULL(prd_cost, 0)
SELECT prd_id, prd_cost
FROM bronze.crm_prd_info
WHERE prd_cost < 0 OR prd_cost IS NULL;

-- Data standardisation: product line codes
-- Fix in silver: 'M'/'R'/'S'/'T' -> full names, else 'n/a'
SELECT DISTINCT prd_line
FROM bronze.crm_prd_info;

-- Check for invalid date order (end date before start date)
-- Fix in silver: end date = day before the next version's start date (LEAD)
SELECT
    prd_id,
    prd_key,
    prd_start_dt,
    prd_end_dt,
    DATEADD(day, -1, LEAD(prd_start_dt) OVER (PARTITION BY prd_key ORDER BY prd_start_dt)) AS new_end_dt
FROM bronze.crm_prd_info
WHERE prd_end_dt < prd_start_dt;

-- Check for product category IDs (first 5 chars of prd_key) missing from ERP
-- Fix in silver: cat_id = REPLACE(SUBSTRING(prd_key, 1, 5), '-', '_')
-- Expectation: Few or no results
SELECT DISTINCT REPLACE(SUBSTRING(prd_key, 1, 5), '-', '_') AS cat_id
FROM bronze.crm_prd_info
WHERE REPLACE(SUBSTRING(prd_key, 1, 5), '-', '_') NOT IN (SELECT id FROM bronze.erp_px_cat_g1v2);


-- ============================================================================
-- bronze.crm_sales_details
-- ============================================================================

-- Check for invalid dates (stored as INT in YYYYMMDD format)
-- Fix in silver: zero, negative or wrong-length values -> NULL, then cast to DATE
SELECT sls_ord_num, sls_order_dt, sls_ship_dt, sls_due_dt
FROM bronze.crm_sales_details
WHERE sls_order_dt <= 0 OR LEN(sls_order_dt) != 8
   OR sls_ship_dt  <= 0 OR LEN(sls_ship_dt)  != 8
   OR sls_due_dt   <= 0 OR LEN(sls_due_dt)   != 8;

-- Check for invalid date order (order > ship, or ship > due)
-- Expectation: No results
SELECT sls_ord_num, sls_order_dt, sls_ship_dt, sls_due_dt
FROM bronze.crm_sales_details
WHERE sls_order_dt > sls_ship_dt
   OR sls_ship_dt  > sls_due_dt;

-- Check data consistency: sales = quantity * price
-- Fix in silver: recalculate sales from quantity * ABS(price), derive missing price
SELECT
    sls_ord_num,
    sls_sales,
    sls_quantity,
    sls_price
FROM bronze.crm_sales_details
WHERE sls_sales != sls_quantity * sls_price
   OR sls_sales    IS NULL OR sls_sales    <= 0
   OR sls_quantity IS NULL OR sls_quantity <= 0
   OR sls_price    IS NULL OR sls_price    <= 0;

-- Check that sales link to known products and customers
-- Expectation: No results
SELECT sls_ord_num, sls_prd_key
FROM bronze.crm_sales_details
WHERE sls_prd_key NOT IN (SELECT SUBSTRING(prd_key, 7, LEN(prd_key)) FROM bronze.crm_prd_info);

SELECT sls_ord_num, sls_cust_id
FROM bronze.crm_sales_details
WHERE sls_cust_id NOT IN (SELECT cst_id FROM bronze.crm_cust_info WHERE cst_id IS NOT NULL);


-- ============================================================================
-- bronze.erp_cust_az12
-- ============================================================================

-- Check for customer IDs that don't match CRM
-- Fix in silver: remove the 'NAS' prefix
SELECT cid
FROM bronze.erp_cust_az12
WHERE cid NOT IN (SELECT cst_key FROM bronze.crm_cust_info WHERE cst_key IS NOT NULL);

-- Check for out-of-range birthdates (older than ~100 years, or in the future)
-- Fix in silver: future dates -> NULL
SELECT DISTINCT bdate
FROM bronze.erp_cust_az12
WHERE bdate < '1924-01-01' OR bdate > GETDATE();

-- Data standardisation: gender
-- Fix in silver: remove CHAR(13), map 'F'/'FEMALE' and 'M'/'MALE', else 'n/a'
-- LEN() reveals hidden characters: 'Male' with a carriage return has length 5
SELECT DISTINCT gen, LEN(gen) AS length
FROM bronze.erp_cust_az12;


-- ============================================================================
-- bronze.erp_loc_a101
-- ============================================================================

-- Check for customer IDs that don't match CRM
-- Fix in silver: remove '-' from cid
SELECT cid
FROM bronze.erp_loc_a101
WHERE cid NOT IN (SELECT cst_key FROM bronze.crm_cust_info WHERE cst_key IS NOT NULL);

-- Data standardisation: country
-- Fix in silver: remove CHAR(13), 'US'/'USA' -> 'United States', 'DE' -> 'Germany',
-- empty or NULL -> 'n/a'
SELECT DISTINCT cntry, LEN(cntry) AS length
FROM bronze.erp_loc_a101
ORDER BY cntry;


-- ============================================================================
-- bronze.erp_px_cat_g1v2
-- ============================================================================

-- Check for unwanted spaces
-- Expectation: No results
SELECT *
FROM bronze.erp_px_cat_g1v2
WHERE cat         != TRIM(cat)
   OR subcat      != TRIM(subcat)
   OR maintenance != TRIM(maintenance);

-- Data standardisation: maintenance
-- Fix in silver: remove CHAR(13)
-- LEN() reveals hidden characters: 'Yes' with a carriage return has length 4
SELECT DISTINCT maintenance, LEN(maintenance) AS length
FROM bronze.erp_px_cat_g1v2;
