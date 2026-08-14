-- Infrastructure definitions: schemas, warehouse, stages, file formats, sequences

-- =============================================================================
-- SCHEMAS
-- =============================================================================

DEFINE SCHEMA {{db}}.RAW
    COMMENT = 'Landing zone for raw ingested data'
    DATA_RETENTION_TIME_IN_DAYS = {{raw_retention_days}};

DEFINE SCHEMA {{db}}.ANALYTICS
    WITH MANAGED ACCESS
    COMMENT = 'Transformed analytics layer - dynamic tables and aggregations'
    DATA_RETENTION_TIME_IN_DAYS = {{analytics_retention_days}};

-- =============================================================================
-- WAREHOUSE
-- =============================================================================

DEFINE WAREHOUSE ORDERS_WH{{env_suffix}}
WITH
    WAREHOUSE_SIZE = '{{wh_size}}'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'Order management warehouse - {{env}} environment';

-- =============================================================================
-- SEQUENCES
-- =============================================================================

DEFINE SEQUENCE {{db}}.RAW.ORDER_ID_SEQ
    START = 1
    INCREMENT = 1
    COMMENT = 'Auto-incrementing order ID sequence';

DEFINE SEQUENCE {{db}}.RAW.CUSTOMER_ID_SEQ
    START = 1
    INCREMENT = 1
    COMMENT = 'Auto-incrementing customer ID sequence';

-- =============================================================================
-- FILE FORMATS
-- =============================================================================

DEFINE FILE FORMAT {{db}}.RAW.CSV_FORMAT
    TYPE = 'CSV'
    SKIP_HEADER = 1
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    NULL_IF = ('', 'NULL', 'N/A')
    TRIM_SPACE = TRUE
    ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE
    COMMENT = 'Standard CSV ingest format for order data';

DEFINE FILE FORMAT {{db}}.RAW.JSON_FORMAT
    TYPE = 'JSON'
    STRIP_OUTER_ARRAY = TRUE
    STRIP_NULL_VALUES = FALSE
    COMMENT = 'JSON format for API payload ingestion';

DEFINE FILE FORMAT {{db}}.RAW.PARQUET_FORMAT
    TYPE = 'PARQUET'
    COMPRESSION = 'SNAPPY'
    BINARY_AS_TEXT = FALSE
    COMMENT = 'Parquet format for columnar data ingestion';

-- =============================================================================
-- INTERNAL STAGES
-- =============================================================================

DEFINE STAGE {{db}}.RAW.ORDER_DATA_STAGE
    DIRECTORY = (ENABLE = TRUE)
    FILE_FORMAT = (FORMAT_NAME = '{{db}}.RAW.CSV_FORMAT')
    COMMENT = 'Internal stage for order CSV file uploads';

DEFINE STAGE {{db}}.RAW.PRODUCT_DATA_STAGE
    DIRECTORY = (ENABLE = TRUE)
    FILE_FORMAT = (FORMAT_NAME = '{{db}}.RAW.JSON_FORMAT')
    COMMENT = 'Internal stage for product JSON data';
