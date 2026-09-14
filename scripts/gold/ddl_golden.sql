/*
===============================================================================
DDL Script: Create Gold Views
===============================================================================
Script Purpose:
    Creates the views in the 'gold' schema. The gold layer is the final,
    business-ready layer, modelled as a star schema:
        - gold.dim_customers : one row per customer (CRM + ERP data combined)
        - gold.dim_products  : one row per current product, with categories
        - gold.fact_sales    : one row per order line, linked to both dimensions

    The views read directly from the silver tables, so they always show the
    latest loaded data. No data is copied.

Usage:
    Query the views directly for reporting and analytics, e.g.
        SELECT * FROM gold.fact_sales;
    See docs/data_catalog.md for a description of every column.

Note:
    Each view is DROPPED first if it already exists, so the script can be
    re-run safely to apply changes.
===============================================================================
*/

IF OBJECT_ID('gold.dim_customers', 'V') IS NOT NULL
    DROP VIEW gold.dim_customers;
GO

CREATE VIEW gold.dim_customers AS
SELECT 
    ROW_NUMBER() OVER (ORDER BY cst_id) AS customer_key,
    ci.cst_id as customer_id,
    ci.cst_key as customer_number,
    ci.cst_firstname as first_name,
    ci.cst_lastname as last_name,
    ci.cst_marital_status as marital_status,
    la.cntry as country,
    CASE WHEN ci.cst_gndr != 'n/a' THEN ci.cst_gndr
        ELSE COALESCE(ca.gen, 'n/a')
    END AS gender,
    ci.cst_create_date as create_date,
    ca.bdate birthdate
FROM silver.crm_cust_info as ci
LEFT JOIN silver.erp_cust_az12 as ca
ON ci.cst_key = ca.cid
LEFT JOIN silver.erp_loc_a101 as la
ON ci.cst_key = la.cid;

GO

IF OBJECT_ID('gold.dim_products', 'V') IS NOT NULL
    DROP VIEW gold.dim_products;
GO

CREATE VIEW gold.dim_products as
SELECT 
    ROW_NUMBER() OVER(ORDER BY pn.prd_start_dt, pn.prd_key) as product_key,
    pn.prd_id as product_id,
    pn.prd_key as product_number,
    pn.prd_nm as product_name,
    pn.cat_id as category_id,
    pc.cat as category,
    pc.subcat as subcategory,
    pc.maintenance,
    pn.prd_cost as cost,
    pn.prd_line as product_line,
    pn.prd_start_dt as start_date
FROM silver.crm_prd_info as pn
LEFT JOIN silver.erp_px_cat_g1v2 as pc
ON pn.cat_id = pc.id
WHERE pn.prd_end_dt IS NULL;

GO

IF OBJECT_ID('gold.fact_sales', 'V') IS NOT NULL
    DROP VIEW gold.fact_sales;
GO

CREATE VIEW gold.fact_sales as
SELECT 
    sd.sls_ord_num as order_number,
    dp.product_key,
    dc.customer_key,
    sd.sls_order_dt as order_date,
    sd.sls_ship_dt as shipping_date,
    sd.sls_due_dt as due_date,
    sd.sls_sales as sales,
    sd.sls_quantity as quantity,
    sd.sls_price as price
FROM silver.crm_sales_details as sd
LEFT JOIN gold.dim_products dp
ON sd.sls_prd_key = dp.product_number
LEFT JOIN gold.dim_customers as dc
ON sd.sls_cust_id = dc.customer_id

GO


