/*
===============================================================================
Quality Checks: Silver Layer
===============================================================================
Script Purpose:
    Runs data quality checks on the 'silver' tables after they are loaded.
    It checks for:
        - NULL or duplicate primary keys.
        - Unwanted leading/trailing spaces in text columns.
        - Inconsistent or non-standard values (data standardisation).
        - Invalid date ranges and date order.
        - Wrong or missing numeric values.
        - Keys that don't match between CRM and ERP tables.

Usage:
    Run after loading the silver layer:  EXEC silver.load_silver;
    Unless a check says otherwise, it should return NO ROWS.
    Any rows returned point to a problem to investigate.
===============================================================================
*/

USE DataWarehouse;
GO

-- ============================================================================
-- silver.crm_cust_info
-- ============================================================================

-- Check for NULL or duplicate primary keys
-- Expectation: No results
SELECT
    cst_id,
    COUNT(*) AS row_count
FROM silver.crm_cust_info
GROUP BY cst_id
HAVING COUNT(*) > 1 OR cst_id IS NULL;

-- Check for unwanted spaces in names
-- Expectation: No results
SELECT cst_id, cst_firstname, cst_lastname
FROM silver.crm_cust_info
WHERE cst_firstname != TRIM(cst_firstname)
   OR cst_lastname  != TRIM(cst_lastname);

-- Data standardisation: gender and marital status
-- Expectation: Only 'Male', 'Female', 'n/a' / 'Single', 'Married', 'n/a'
SELECT DISTINCT cst_gndr
FROM silver.crm_cust_info;

SELECT DISTINCT cst_marital_status
FROM silver.crm_cust_info;


-- ============================================================================
-- silver.crm_prd_info
-- ============================================================================

-- Check for NULL or duplicate primary keys
-- Expectation: No results
SELECT
    prd_id,
    COUNT(*) AS row_count
FROM silver.crm_prd_info
GROUP BY prd_id
HAVING COUNT(*) > 1 OR prd_id IS NULL;

-- Check for unwanted spaces in product names
-- Expectation: No results
SELECT prd_id, prd_nm
FROM silver.crm_prd_info
WHERE prd_nm != TRIM(prd_nm);

-- Check for negative or NULL costs
-- Expectation: No results
SELECT prd_id, prd_cost
FROM silver.crm_prd_info
WHERE prd_cost < 0 OR prd_cost IS NULL;

-- Data standardisation: product line
-- Expectation: Only 'Mountain', 'Roads', 'other Sales', 'Touring', 'n/a'
SELECT DISTINCT prd_line
FROM silver.crm_prd_info;

-- Check for invalid date order (end date before start date)
-- Expectation: No results
SELECT prd_id, prd_key, prd_start_dt, prd_end_dt
FROM silver.crm_prd_info
WHERE prd_end_dt < prd_start_dt;


-- ============================================================================
-- silver.crm_sales_details
-- ============================================================================

-- Check for dates outside a sensible range
-- (bronze stored dates as INT; silver has DATE, so invalid values should be NULL)
-- Expectation: No results
SELECT sls_ord_num, sls_order_dt, sls_ship_dt, sls_due_dt
FROM silver.crm_sales_details
WHERE sls_order_dt NOT BETWEEN '1900-01-01' AND '2050-01-01'
   OR sls_ship_dt  NOT BETWEEN '1900-01-01' AND '2050-01-01'
   OR sls_due_dt   NOT BETWEEN '1900-01-01' AND '2050-01-01';

-- Check for invalid date order (order > ship, or ship > due)
-- Expectation: No results
SELECT sls_ord_num, sls_order_dt, sls_ship_dt, sls_due_dt
FROM silver.crm_sales_details
WHERE sls_order_dt > sls_ship_dt
   OR sls_ship_dt  > sls_due_dt;

-- Check data consistency: sales = quantity * price
-- Expectation: No results
SELECT
    sls_ord_num,
    sls_sales,
    sls_quantity,
    sls_price
FROM silver.crm_sales_details
WHERE sls_sales != sls_quantity * sls_price
   OR sls_sales    IS NULL OR sls_sales    <= 0
   OR sls_quantity IS NULL OR sls_quantity <= 0
   OR sls_price    IS NULL OR sls_price    <= 0;


-- ============================================================================
-- silver.erp_cust_az12
-- ============================================================================

-- Check that customer IDs match CRM (the 'NAS' prefix should be removed)
-- Expectation: No results
SELECT cid
FROM silver.erp_cust_az12
WHERE cid NOT IN (SELECT cst_key FROM silver.crm_cust_info);

-- Check for out-of-range birthdates (older than ~100 years, or in the future)
-- Expectation: No future dates; very old dates are worth reviewing
SELECT DISTINCT bdate
FROM silver.erp_cust_az12
WHERE bdate < '1924-01-01' OR bdate > GETDATE();

-- Data standardisation: gender
-- Expectation: Only 'Male', 'Female', 'n/a'
SELECT DISTINCT gen
FROM silver.erp_cust_az12;


-- ============================================================================
-- silver.erp_loc_a101
-- ============================================================================

-- Check that customer IDs match CRM (the '-' should be removed)
-- Expectation: No results
SELECT cid
FROM silver.erp_loc_a101
WHERE cid NOT IN (SELECT cst_key FROM silver.crm_cust_info);

-- Data standardisation: country
-- Expectation: Full country names only (no codes like 'US' or 'DE'), plus 'n/a'
SELECT DISTINCT cntry
FROM silver.erp_loc_a101
ORDER BY cntry;


-- ============================================================================
-- silver.erp_px_cat_g1v2
-- ============================================================================

-- Check for unwanted spaces
-- Expectation: No results
SELECT *
FROM silver.erp_px_cat_g1v2
WHERE cat         != TRIM(cat)
   OR subcat      != TRIM(subcat)
   OR maintenance != TRIM(maintenance);

-- Data standardisation: maintenance
-- Expectation: Only 'Yes', 'No'
SELECT DISTINCT maintenance
FROM silver.erp_px_cat_g1v2;

-- Check for product category IDs with no match in the category table
-- Expectation: No results (unmatched products get a NULL category in gold)
SELECT DISTINCT cat_id
FROM silver.crm_prd_info
WHERE cat_id NOT IN (SELECT id FROM silver.erp_px_cat_g1v2);
