-- Dynamic table definitions for the analytics layer

-- =============================================================================
-- ORDER SUMMARY (lag <= 10 minutes)
-- Joins orders with items and customers for a denormalized order view
-- =============================================================================

DEFINE DYNAMIC TABLE {{db}}.ANALYTICS.ORDER_SUMMARY
WAREHOUSE = 'ORDERS_WH{{env_suffix}}'
TARGET_LAG = '10 minutes'
INITIALIZE = 'ON_CREATE'
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
AS
SELECT
    o.ORDER_ID,
    o.CUSTOMER_ID,
    c.FIRST_NAME || ' ' || c.LAST_NAME AS CUSTOMER_NAME,
    c.EMAIL AS CUSTOMER_EMAIL,
    o.ORDER_DATE,
    o.STATUS,
    COUNT(oi.ORDER_ITEM_ID) AS ITEM_COUNT,
    SUM(oi.QUANTITY) AS TOTAL_QUANTITY,
    SUM(oi.LINE_TOTAL) AS SUBTOTAL,
    o.DISCOUNT_AMOUNT,
    o.TAX_AMOUNT,
    o.TOTAL_AMOUNT,
    o.CREATED_AT AS ORDER_CREATED_AT
FROM {{db}}.RAW.ORDERS o
JOIN {{db}}.RAW.ORDER_ITEMS oi ON o.ORDER_ID = oi.ORDER_ID
JOIN {{db}}.RAW.CUSTOMERS c ON o.CUSTOMER_ID = c.CUSTOMER_ID
GROUP BY
    o.ORDER_ID, o.CUSTOMER_ID, c.FIRST_NAME, c.LAST_NAME, c.EMAIL,
    o.ORDER_DATE, o.STATUS, o.DISCOUNT_AMOUNT, o.TAX_AMOUNT,
    o.TOTAL_AMOUNT, o.CREATED_AT;

-- =============================================================================
-- DAILY REVENUE (lag <= 30 minutes)
-- Revenue broken down by date and product category
-- =============================================================================

DEFINE DYNAMIC TABLE {{db}}.ANALYTICS.DAILY_REVENUE
WAREHOUSE = 'ORDERS_WH{{env_suffix}}'
TARGET_LAG = '30 minutes'
INITIALIZE = 'ON_CREATE'
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
AS
SELECT
    o.ORDER_DATE,
    p.CATEGORY,
    p.SUBCATEGORY,
    COUNT(DISTINCT o.ORDER_ID) AS ORDER_COUNT,
    COUNT(DISTINCT o.CUSTOMER_ID) AS UNIQUE_CUSTOMERS,
    SUM(oi.QUANTITY) AS UNITS_SOLD,
    SUM(oi.LINE_TOTAL) AS REVENUE,
    AVG(oi.LINE_TOTAL) AS AVG_LINE_VALUE,
    SUM(o.DISCOUNT_AMOUNT) AS TOTAL_DISCOUNTS
FROM {{db}}.RAW.ORDERS o
JOIN {{db}}.RAW.ORDER_ITEMS oi ON o.ORDER_ID = oi.ORDER_ID
JOIN {{db}}.RAW.PRODUCTS p ON oi.PRODUCT_ID = p.PRODUCT_ID
WHERE o.STATUS != 'CANCELLED'
GROUP BY o.ORDER_DATE, p.CATEGORY, p.SUBCATEGORY;
