-- Raw table definitions for the order management platform

-- =============================================================================
-- CUSTOMERS
-- =============================================================================

DEFINE TABLE {{db}}.RAW.CUSTOMERS (
    CUSTOMER_ID NUMBER NOT NULL,
    FIRST_NAME VARCHAR(100) NOT NULL,
    LAST_NAME VARCHAR(100) NOT NULL,
    EMAIL VARCHAR(255) NOT NULL,
    PHONE VARCHAR(50),
    ADDRESS VARCHAR(500),
    CITY VARCHAR(100),
    STATE VARCHAR(50),
    COUNTRY VARCHAR(100) DEFAULT 'US',
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
CHANGE_TRACKING = TRUE
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Customer master data from CRM system';

-- =============================================================================
-- PRODUCTS
-- =============================================================================

DEFINE TABLE {{db}}.RAW.PRODUCTS (
    PRODUCT_ID NUMBER NOT NULL,
    PRODUCT_NAME VARCHAR(200) NOT NULL,
    CATEGORY VARCHAR(100),
    SUBCATEGORY VARCHAR(100),
    UNIT_PRICE NUMBER(10,2) NOT NULL,
    COST_PRICE NUMBER(10,2),
    IS_ACTIVE BOOLEAN DEFAULT TRUE,
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
CHANGE_TRACKING = TRUE
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Product catalog from inventory system';

-- =============================================================================
-- ORDERS
-- =============================================================================

DEFINE TABLE {{db}}.RAW.ORDERS (
    ORDER_ID NUMBER NOT NULL,
    CUSTOMER_ID NUMBER NOT NULL,
    ORDER_DATE DATE NOT NULL,
    STATUS VARCHAR(20) DEFAULT 'PENDING',
    SHIPPING_ADDRESS VARCHAR(500),
    TOTAL_AMOUNT NUMBER(12,2),
    DISCOUNT_AMOUNT NUMBER(10,2) DEFAULT 0,
    TAX_AMOUNT NUMBER(10,2) DEFAULT 0,
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
CHANGE_TRACKING = TRUE
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Order header records from POS/e-commerce system';

-- =============================================================================
-- ORDER ITEMS
-- =============================================================================

DEFINE TABLE {{db}}.RAW.ORDER_ITEMS (
    ORDER_ITEM_ID NUMBER NOT NULL,
    ORDER_ID NUMBER NOT NULL,
    PRODUCT_ID NUMBER NOT NULL,
    QUANTITY NUMBER NOT NULL,
    UNIT_PRICE NUMBER(10,2) NOT NULL,
    LINE_TOTAL NUMBER(12,2) NOT NULL,
    DISCOUNT_PERCENT NUMBER(5,2) DEFAULT 0,
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
CHANGE_TRACKING = TRUE
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Order line items - one row per product per order';
