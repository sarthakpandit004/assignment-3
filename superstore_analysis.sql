-- =============================================================================
-- Superstore Sales Analysis
-- SQL Assignment: Subqueries, CTEs, and Window Functions
-- Dataset: Sample Superstore (Kaggle)
-- =============================================================================


-- =============================================================================
-- SECTION 1: Load Superstore Raw Data
-- (In SQLite we load via Python/pandas; this is the DDL for reference)
-- =============================================================================

-- superstore_raw already loaded from CSV.
-- Schema:
--   Row ID, Order ID, Order Date, Ship Date, Ship Mode,
--   Customer ID, Customer Name, Segment, Country, City, State,
--   Postal Code, Region, Product ID, Category, Sub-Category,
--   Product Name, Sales, Quantity, Discount, Profit


-- =============================================================================
-- SECTION 2: Create Normalised Tables
-- =============================================================================

DROP TABLE IF EXISTS customers;
CREATE TABLE customers (
    customer_id   TEXT PRIMARY KEY,
    customer_name TEXT NOT NULL,
    segment       TEXT NOT NULL,
    region        TEXT NOT NULL
);

DROP TABLE IF EXISTS products;
CREATE TABLE products (
    product_id   TEXT PRIMARY KEY,
    product_name TEXT NOT NULL,
    category     TEXT NOT NULL,
    sub_category TEXT NOT NULL
);

DROP TABLE IF EXISTS orders;
CREATE TABLE orders (
    order_id      TEXT,
    order_date    TEXT,
    ship_date     TEXT,
    ship_mode     TEXT,
    customer_id   TEXT,
    city          TEXT,
    state         TEXT,
    country       TEXT,
    postal_code   TEXT,
    product_id    TEXT,
    sales         REAL,
    quantity      INTEGER,
    discount      REAL,
    profit        REAL,
    PRIMARY KEY   (order_id, product_id),
    FOREIGN KEY   (customer_id) REFERENCES customers(customer_id),
    FOREIGN KEY   (product_id)  REFERENCES products(product_id)
);


-- =============================================================================
-- SECTION 3: Populate Tables Using SELECT DISTINCT
-- =============================================================================

-- 3.1  Customers
INSERT INTO customers (customer_id, customer_name, segment, region)
SELECT DISTINCT
    "Customer ID",
    "Customer Name",
    "Segment",
    "Region"
FROM superstore_raw;

-- 3.2  Products
INSERT INTO products (product_id, product_name, category, sub_category)
SELECT DISTINCT
    "Product ID",
    "Product Name",
    "Category",
    "Sub-Category"
FROM superstore_raw;

-- 3.3  Orders  (one row per order-line)
INSERT INTO orders (order_id, order_date, ship_date, ship_mode,
                    customer_id, city, state, country, postal_code,
                    product_id, sales, quantity, discount, profit)
SELECT DISTINCT
    "Order ID",
    "Order Date",
    "Ship Date",
    "Ship Mode",
    "Customer ID",
    "City",
    "State",
    "Country",
    CAST("Postal Code" AS TEXT),
    "Product ID",
    "Sales",
    "Quantity",
    "Discount",
    "Profit"
FROM superstore_raw;


-- =============================================================================
-- SECTION 4: Subqueries
-- =============================================================================

-- 4.1  Orders with sales ABOVE the overall average sale value
-- (Scalar subquery in WHERE clause)
SELECT
    o.order_id,
    c.customer_name,
    c.segment,
    o.product_id,
    ROUND(o.sales, 2) AS sales
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
WHERE o.sales > (
    SELECT AVG(sales)
    FROM orders
)
ORDER BY o.sales DESC
LIMIT 20;


-- 4.2  The single highest-value order line per customer
-- (Correlated subquery)
SELECT
    c.customer_id,
    c.customer_name,
    c.segment,
    o.order_id,
    ROUND(o.sales, 2) AS max_sales
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
WHERE o.sales = (
    SELECT MAX(o2.sales)
    FROM orders o2
    WHERE o2.customer_id = o.customer_id
)
ORDER BY max_sales DESC
LIMIT 20;


-- 4.3  Customers whose total sales exceed the average customer-level total
-- (Subquery in HAVING via inline view)
SELECT
    c.customer_id,
    c.customer_name,
    ROUND(SUM(o.sales), 2) AS total_sales
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name
HAVING SUM(o.sales) > (
    SELECT AVG(cust_total)
    FROM (
        SELECT SUM(sales) AS cust_total
        FROM orders
        GROUP BY customer_id
    )
)
ORDER BY total_sales DESC
LIMIT 20;


-- =============================================================================
-- SECTION 5: Common Table Expressions (CTEs)
-- =============================================================================

-- 5.1  Total sales and total profit per customer
WITH customer_summary AS (
    SELECT
        c.customer_id,
        c.customer_name,
        c.segment,
        c.region,
        COUNT(DISTINCT o.order_id)  AS total_orders,
        ROUND(SUM(o.sales),  2)     AS total_sales,
        ROUND(SUM(o.profit), 2)     AS total_profit,
        ROUND(AVG(o.sales),  2)     AS avg_order_sales
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    GROUP BY c.customer_id, c.customer_name, c.segment, c.region
)
SELECT *
FROM customer_summary
ORDER BY total_sales DESC
LIMIT 20;


-- 5.2  Category-level aggregation using CTE
WITH category_stats AS (
    SELECT
        p.category,
        p.sub_category,
        COUNT(DISTINCT o.order_id) AS num_orders,
        ROUND(SUM(o.sales), 2)     AS total_sales,
        ROUND(SUM(o.profit), 2)    AS total_profit,
        ROUND(AVG(o.discount), 3)  AS avg_discount
    FROM orders o
    JOIN products p ON o.product_id = p.product_id
    GROUP BY p.category, p.sub_category
)
SELECT *
FROM category_stats
ORDER BY total_sales DESC;


-- 5.3  Monthly sales trend using CTE
WITH monthly_sales AS (
    SELECT
        SUBSTR("order_date", 7, 4) AS order_year,
        SUBSTR("order_date", 4, 2) AS order_month,
        ROUND(SUM(sales), 2)       AS monthly_sales,
        ROUND(SUM(profit), 2)      AS monthly_profit,
        COUNT(DISTINCT order_id)   AS num_orders
    FROM orders
    GROUP BY order_year, order_month
)
SELECT
    order_year,
    order_month,
    monthly_sales,
    monthly_profit,
    num_orders
FROM monthly_sales
ORDER BY order_year, order_month;


-- =============================================================================
-- SECTION 6: Window Functions
-- =============================================================================

-- 6.1  ROW_NUMBER – assign unique row numbers to orders per customer
--      (ordered by sales descending so row 1 = best sale per customer)
SELECT
    c.customer_name,
    o.order_id,
    ROUND(o.sales, 2) AS sales,
    ROW_NUMBER() OVER (
        PARTITION BY o.customer_id
        ORDER BY o.sales DESC
    ) AS rn_within_customer
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
ORDER BY c.customer_name, rn_within_customer
LIMIT 30;


-- 6.2  RANK – rank customers by total sales (ties share the same rank)
SELECT
    c.customer_id,
    c.customer_name,
    c.segment,
    ROUND(SUM(o.sales), 2) AS total_sales,
    RANK() OVER (ORDER BY SUM(o.sales) DESC) AS sales_rank
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name, c.segment
ORDER BY sales_rank
LIMIT 20;


-- 6.3  DENSE_RANK by total sales within each segment
SELECT
    c.customer_id,
    c.customer_name,
    c.segment,
    ROUND(SUM(o.sales), 2) AS total_sales,
    DENSE_RANK() OVER (
        PARTITION BY c.segment
        ORDER BY SUM(o.sales) DESC
    ) AS rank_in_segment
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name, c.segment
ORDER BY c.segment, rank_in_segment
LIMIT 30;


-- 6.4  Running total of sales per region (cumulative sum window function)
SELECT
    c.region,
    o.order_date,
    ROUND(o.sales, 2) AS daily_sales,
    ROUND(SUM(o.sales) OVER (
        PARTITION BY c.region
        ORDER BY o.order_date
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ), 2) AS running_total_sales
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
ORDER BY c.region, o.order_date
LIMIT 40;


-- 6.5  LAG / LEAD – compare each order's sales to the previous order
--      (per customer, ordered by date)
SELECT
    c.customer_name,
    o.order_date,
    ROUND(o.sales, 2)                                              AS current_sales,
    ROUND(LAG(o.sales)  OVER (PARTITION BY o.customer_id ORDER BY o.order_date), 2) AS prev_order_sales,
    ROUND(LEAD(o.sales) OVER (PARTITION BY o.customer_id ORDER BY o.order_date), 2) AS next_order_sales
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
ORDER BY c.customer_name, o.order_date
LIMIT 30;


-- =============================================================================
-- SECTION 7: Combined Query – JOIN + CTE + Window Functions
-- (Customer, total sales, sales rank, profit, segment)
-- =============================================================================

WITH customer_totals AS (
    SELECT
        c.customer_id,
        c.customer_name,
        c.segment,
        c.region,
        COUNT(DISTINCT o.order_id)  AS total_orders,
        ROUND(SUM(o.sales),  2)     AS total_sales,
        ROUND(SUM(o.profit), 2)     AS total_profit
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    GROUP BY c.customer_id, c.customer_name, c.segment, c.region
),
ranked_customers AS (
    SELECT
        customer_id,
        customer_name,
        segment,
        region,
        total_orders,
        total_sales,
        total_profit,
        RANK()       OVER (ORDER BY total_sales DESC)                       AS overall_rank,
        DENSE_RANK() OVER (PARTITION BY segment ORDER BY total_sales DESC)  AS rank_in_segment,
        ROUND(
            total_profit * 100.0 / NULLIF(total_sales, 0),
            2
        )                                                                   AS profit_margin_pct,
        ROUND(AVG(total_sales) OVER (), 2)                                  AS avg_sales_all_customers
    FROM customer_totals
)
SELECT
    overall_rank,
    customer_name,
    segment,
    region,
    total_orders,
    total_sales,
    total_profit,
    profit_margin_pct,
    rank_in_segment,
    avg_sales_all_customers,
    CASE
        WHEN total_sales > avg_sales_all_customers THEN 'Above Average'
        ELSE 'Below Average'
    END AS sales_category
FROM ranked_customers
ORDER BY overall_rank
LIMIT 30;


-- =============================================================================
-- SECTION 8: Business Queries
-- =============================================================================

-- BQ-1  Top 10 customers by total sales
SELECT
    c.customer_name,
    c.segment,
    c.region,
    ROUND(SUM(o.sales), 2)  AS total_sales,
    ROUND(SUM(o.profit), 2) AS total_profit,
    COUNT(DISTINCT o.order_id) AS num_orders
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name, c.segment, c.region
ORDER BY total_sales DESC
LIMIT 10;


-- BQ-2  Bottom 10 customers (lowest revenue — candidates for churn or re-engagement)
SELECT
    c.customer_name,
    c.segment,
    c.region,
    ROUND(SUM(o.sales), 2)  AS total_sales,
    ROUND(SUM(o.profit), 2) AS total_profit,
    COUNT(DISTINCT o.order_id) AS num_orders
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name, c.segment, c.region
ORDER BY total_sales ASC
LIMIT 10;


-- BQ-3  Customers who placed only a single order (retention risk)
SELECT
    c.customer_id,
    c.customer_name,
    c.segment,
    c.region,
    COUNT(DISTINCT o.order_id) AS num_orders,
    ROUND(SUM(o.sales), 2)     AS total_sales
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name, c.segment, c.region
HAVING COUNT(DISTINCT o.order_id) = 1
ORDER BY total_sales DESC;


-- BQ-4  Order lines with above-average sales (high-value transactions)
SELECT
    o.order_id,
    c.customer_name,
    p.category,
    p.sub_category,
    ROUND(o.sales, 2)        AS sales,
    ROUND(AVG(o.sales) OVER (), 2) AS avg_sales
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN products  p ON o.product_id  = p.product_id
WHERE o.sales > (SELECT AVG(sales) FROM orders)
ORDER BY o.sales DESC
LIMIT 20;


-- BQ-5  Most profitable sub-categories
SELECT
    p.category,
    p.sub_category,
    ROUND(SUM(o.profit), 2)  AS total_profit,
    ROUND(SUM(o.sales),  2)  AS total_sales,
    ROUND(SUM(o.profit) * 100.0 / NULLIF(SUM(o.sales), 0), 2) AS profit_margin_pct
FROM orders o
JOIN products p ON o.product_id = p.product_id
GROUP BY p.category, p.sub_category
ORDER BY total_profit DESC;


-- BQ-6  Region-wise sales and profit summary
SELECT
    c.region,
    ROUND(SUM(o.sales),  2)          AS total_sales,
    ROUND(SUM(o.profit), 2)          AS total_profit,
    COUNT(DISTINCT c.customer_id)    AS num_customers,
    COUNT(DISTINCT o.order_id)       AS num_orders,
    ROUND(AVG(o.discount) * 100, 2)  AS avg_discount_pct
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.region
ORDER BY total_sales DESC;


-- BQ-7  High-discount orders that are still unprofitable (loss-making)
SELECT
    o.order_id,
    c.customer_name,
    p.category,
    ROUND(o.discount * 100, 0) AS discount_pct,
    ROUND(o.sales, 2)          AS sales,
    ROUND(o.profit, 2)         AS profit
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN products  p ON o.product_id  = p.product_id
WHERE o.discount >= 0.4
  AND o.profit < 0
ORDER BY o.profit ASC
LIMIT 20;


-- BQ-8  Segment-wise performance (Consumer vs Corporate vs Home Office)
SELECT
    c.segment,
    COUNT(DISTINCT c.customer_id)   AS num_customers,
    COUNT(DISTINCT o.order_id)      AS num_orders,
    ROUND(SUM(o.sales),  2)         AS total_sales,
    ROUND(SUM(o.profit), 2)         AS total_profit,
    ROUND(AVG(o.sales),  2)         AS avg_order_value
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.segment
ORDER BY total_sales DESC;


-- =============================================================================
-- END OF SCRIPT
-- =============================================================================
