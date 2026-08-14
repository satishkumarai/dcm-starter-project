-- Task definitions for the data loading pipeline (DAG pattern)

-- =============================================================================
-- ROOT TASK: Orchestrates the data loading pipeline
-- Runs every 2 hours, initializes the load batch
-- =============================================================================

DEFINE TASK {{db}}.RAW.TSK_LOAD_ROOT
WAREHOUSE = 'ORDERS_WH{{env_suffix}}'
SCHEDULE = 'USING CRON 0 */2 * * * UTC'
COMMENT = 'Root task: triggers data loading pipeline every 2 hours'
SUSPENDED
AS
BEGIN
    INSERT INTO {{db}}.RAW.PIPELINE_LOG (BATCH_ID, TASK_NAME, STATUS, STARTED_AT)
    VALUES ({{db}}.RAW.ORDER_ID_SEQ.NEXTVAL, 'TSK_LOAD_ROOT', 'STARTED', CURRENT_TIMESTAMP());
END;

-- =============================================================================
-- CHILD TASK: Load customers from stage
-- =============================================================================

DEFINE TASK {{db}}.RAW.TSK_LOAD_CUSTOMERS
WAREHOUSE = 'ORDERS_WH{{env_suffix}}'
COMMENT = 'Loads customer data from internal stage'
AFTER {{db}}.RAW.TSK_LOAD_ROOT
AS
BEGIN
    COPY INTO {{db}}.RAW.CUSTOMERS
    FROM @{{db}}.RAW.ORDER_DATA_STAGE/customers/
    FILE_FORMAT = (FORMAT_NAME = '{{db}}.RAW.CSV_FORMAT')
    ON_ERROR = 'CONTINUE'
    PURGE = TRUE;
END;

-- =============================================================================
-- CHILD TASK: Load products from stage
-- =============================================================================

DEFINE TASK {{db}}.RAW.TSK_LOAD_PRODUCTS
WAREHOUSE = 'ORDERS_WH{{env_suffix}}'
COMMENT = 'Loads product data from internal stage'
AFTER {{db}}.RAW.TSK_LOAD_ROOT
AS
BEGIN
    COPY INTO {{db}}.RAW.PRODUCTS
    FROM @{{db}}.RAW.PRODUCT_DATA_STAGE/products/
    FILE_FORMAT = (FORMAT_NAME = '{{db}}.RAW.JSON_FORMAT')
    ON_ERROR = 'CONTINUE'
    PURGE = TRUE;
END;

-- =============================================================================
-- CHILD TASK: Load orders (depends on customers + products)
-- =============================================================================

DEFINE TASK {{db}}.RAW.TSK_LOAD_ORDERS
WAREHOUSE = 'ORDERS_WH{{env_suffix}}'
COMMENT = 'Loads order and order item data after dimension tables are refreshed'
AFTER {{db}}.RAW.TSK_LOAD_CUSTOMERS, {{db}}.RAW.TSK_LOAD_PRODUCTS
AS
BEGIN
    COPY INTO {{db}}.RAW.ORDERS
    FROM @{{db}}.RAW.ORDER_DATA_STAGE/orders/
    FILE_FORMAT = (FORMAT_NAME = '{{db}}.RAW.CSV_FORMAT')
    ON_ERROR = 'CONTINUE'
    PURGE = TRUE;

    COPY INTO {{db}}.RAW.ORDER_ITEMS
    FROM @{{db}}.RAW.ORDER_DATA_STAGE/order_items/
    FILE_FORMAT = (FORMAT_NAME = '{{db}}.RAW.CSV_FORMAT')
    ON_ERROR = 'CONTINUE'
    PURGE = TRUE;
END;

-- =============================================================================
-- PIPELINE LOG TABLE (tracks batch execution)
-- =============================================================================

DEFINE TABLE {{db}}.RAW.PIPELINE_LOG (
    LOG_ID NUMBER NOT NULL DEFAULT {{db}}.RAW.ORDER_ID_SEQ.NEXTVAL,
    BATCH_ID NUMBER,
    TASK_NAME VARCHAR(100),
    STATUS VARCHAR(20),
    STARTED_AT TIMESTAMP_NTZ,
    COMPLETED_AT TIMESTAMP_NTZ,
    ROWS_LOADED NUMBER DEFAULT 0,
    ERROR_MESSAGE VARCHAR(2000)
)
COMMENT = 'Audit log for pipeline task execution';
