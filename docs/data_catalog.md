# Data Catalog — Gold Layer

## Overview

The **gold layer** is the business-facing layer of the data warehouse. It combines cleaned data from the CRM and ERP source systems (via the silver layer) into a **star schema** that is ready for reporting and analytics.

It contains:

| Object | Type | Description |
|---|---|---|
| `gold.dim_customers` | Dimension | Who bought: one row per customer. |
| `gold.dim_products` | Dimension | What was bought: one row per currently active product. |
| `gold.fact_sales` | Fact | The sales transactions, linked to both dimensions. |

All three objects are **views** (SQL Server / T-SQL), defined in `scripts/gold/ddl_golden.sql`. They always reflect the current contents of the silver layer.

```mermaid
erDiagram
    dim_customers ||--o{ fact_sales : "customer_key"
    dim_products  ||--o{ fact_sales : "product_key"
```

---

## 1. `gold.dim_customers`

**Purpose:** Customer details enriched with demographic and location data.
**Grain:** One row per customer.
**Sources:** `silver.crm_cust_info` (master), `silver.erp_cust_az12` (birthdate, gender fallback), `silver.erp_loc_a101` (country).

| Column | Data Type | Description |
|---|---|---|
| `customer_key` | BIGINT | Surrogate key uniquely identifying each customer in the warehouse. Use it to join to `fact_sales`. |
| `customer_id` | INT | Numeric customer identifier from the CRM system, e.g. `11000`. |
| `customer_number` | NVARCHAR(50) | Alphanumeric customer code used to link CRM and ERP records, e.g. `AW00011000`. |
| `first_name` | NVARCHAR(50) | Customer's first name (whitespace trimmed). |
| `last_name` | NVARCHAR(50) | Customer's last name (whitespace trimmed). |
| `marital_status` | NVARCHAR(50) | `Single`, `Married`, or `n/a` if unknown. |
| `country` | NVARCHAR(50) | Country of residence: `Australia`, `Canada`, `France`, `Germany`, `United Kingdom`, `United States`, or `n/a` if unknown. `NULL` if the customer has no ERP location record. |
| `gender` | NVARCHAR(50) | `Male`, `Female`, or `n/a`. The CRM value is used first; if CRM has no gender, the ERP value is used. |
| `create_date` | DATETIME | Date the customer record was created in the CRM system. |
| `birthdate` | DATE | Customer's date of birth, e.g. `1971-10-06`. `NULL` if unknown or invalid (future dates are removed). |

---

## 2. `gold.dim_products`

**Purpose:** Product details with their category information.
**Grain:** One row per product. **Only current products** are included — historical versions of a product (those with an end date) are filtered out.
**Sources:** `silver.crm_prd_info` (master), `silver.erp_px_cat_g1v2` (category, subcategory, maintenance).

| Column | Data Type | Description |
|---|---|---|
| `product_key` | BIGINT | Surrogate key uniquely identifying each product in the warehouse. Use it to join to `fact_sales`. |
| `product_id` | INT | Numeric product identifier from the CRM system. |
| `product_number` | NVARCHAR(50) | Alphanumeric product code, e.g. `BK-R93R-62`. |
| `product_name` | NVARCHAR(50) | Descriptive product name, including details like color and size, e.g. `HL Road Frame - Black- 58`. |
| `category_id` | NVARCHAR(50) | Code of the product's category/subcategory, e.g. `CO_RF`. Links to the ERP category table. |
| `category` | NVARCHAR(50) | Top-level grouping: `Accessories`, `Bikes`, `Clothing`, `Components`. `NULL` if the category ID has no match in ERP. |
| `subcategory` | NVARCHAR(50) | Finer grouping within the category, e.g. `Road Bikes`, `Helmets`, `Tires and Tubes`. |
| `maintenance` | NVARCHAR(50) | Whether the product requires maintenance: `Yes` or `No`. |
| `cost` | INT | Base cost of the product in whole currency units. `0` if the source had no cost. |
| `product_line` | NVARCHAR(50) | Product line: `Mountain`, `Roads`, `Touring`, `other Sales`, or `n/a` if unknown. |
| `start_date` | DATE | Date the current version of the product became available. |

---

## 3. `gold.fact_sales`

**Purpose:** Sales transactions for analysis of revenue, volume, and timing.
**Grain:** One row per order line (an order can contain several products).
**Sources:** `silver.crm_sales_details`, joined to `gold.dim_products` and `gold.dim_customers`.

| Column | Data Type | Description |
|---|---|---|
| `order_number` | NVARCHAR(50) | Sales order identifier, e.g. `SO43697`. Not unique on its own — repeated for each line of the same order. |
| `product_key` | BIGINT | Surrogate key → `gold.dim_products.product_key`. |
| `customer_key` | BIGINT | Surrogate key → `gold.dim_customers.customer_key`. |
| `order_date` | DATE | Date the order was placed. `NULL` if the source date was invalid. |
| `shipping_date` | DATE | Date the order was shipped. `NULL` if the source date was invalid. |
| `due_date` | DATE | Date payment for the order was due. `NULL` if the source date was invalid. |
| `sales` | INT | Total value of the line, in whole currency units. Always equals `quantity × price`. |
| `quantity` | INT | Number of units ordered on the line. |
| `price` | INT | Price per unit, in whole currency units. |

Order dates in the current dataset range from **2010-12-29** to **2014-01-28**.

---

## Usage Notes

- **Always join on the surrogate keys** (`customer_key`, `product_key`), not on the source IDs.
- **Don't store the surrogate keys outside the warehouse.** Because the gold objects are views, the keys are generated with `ROW_NUMBER()` every time the view is queried. They are consistent within a query, but can change after the silver layer is reloaded.
- **`product_key` can be `NULL` in `fact_sales`** if a sale refers to a product that has no current version in `dim_products`. Likewise, `customer_key` is `NULL` if the customer is not found. Use `LEFT JOIN` if you need to keep those sales.
- **`n/a` vs `NULL`:** `n/a` means the source system had the record but the value was missing or unrecognised; `NULL` means no matching record was found in the joined source.

### Example query

Total sales by country and product category:

```sql
SELECT
    c.country,
    p.category,
    SUM(f.sales)    AS total_sales,
    SUM(f.quantity) AS total_quantity
FROM gold.fact_sales AS f
LEFT JOIN gold.dim_customers AS c ON f.customer_key = c.customer_key
LEFT JOIN gold.dim_products  AS p ON f.product_key  = p.product_key
GROUP BY c.country, p.category
ORDER BY total_sales DESC;
```
