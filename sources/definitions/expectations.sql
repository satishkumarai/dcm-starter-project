-- Data quality expectations with environment-specific thresholds
--
-- Thresholds are defined in manifest.yml per target:
--   DEV:  relaxed (allows some nulls/duplicates for testing)
--   PROD: strict  (zero tolerance for data quality issues)
--
-- NOTE: DMF column types must match available signatures:
--   NULL_COUNT/NULL_PERCENT: VARCHAR, NUMBER, DATE, TIMESTAMP_*
--   DUPLICATE_COUNT: VARCHAR, NUMBER, DATE, TIMESTAMP_*
--   NEGATIVE_COUNT: NUMBER, FLOAT
--   MAX/MIN: NUMBER, FLOAT
--   FRESHNESS: DATE, TIMESTAMP_LTZ, TIMESTAMP_TZ (NOT TIMESTAMP_NTZ)

-- =============================================================================
-- CUSTOM DATA METRIC FUNCTIONS
-- =============================================================================

-- Validates that email addresses match a basic email pattern
DEFINE DATA METRIC FUNCTION {{db}}.RAW.VALID_EMAIL_COUNT(
    TABLE_NAME TABLE(
        COLUMN_VALUE VARCHAR
    )
)
RETURNS NUMBER
AS
$$
    SELECT COUNT(*)
    FROM TABLE_NAME
    WHERE COLUMN_VALUE IS NOT NULL
      AND COLUMN_VALUE NOT REGEXP '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$'
$$
;

-- =============================================================================
-- EXPECTATIONS: CUSTOMERS TABLE
-- Environment-specific thresholds via Jinja variables from manifest.yml
-- =============================================================================

-- Null check: PROD = zero nulls, DEV = allows up to dq_max_null_pct% null
{% if env == 'PROD' %}
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT
    TO TABLE {{db}}.RAW.CUSTOMERS
    ON (EMAIL)
    EXPECTATION NO_NULL_EMAILS (value = 0);
{% else %}
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_PERCENT
    TO TABLE {{db}}.RAW.CUSTOMERS
    ON (EMAIL)
    EXPECTATION NULL_EMAILS_WITHIN_THRESHOLD (value <= {{dq_max_null_pct}});
{% endif %}

-- Duplicate check: PROD = zero dupes, DEV = allows some for testing
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.DUPLICATE_COUNT
    TO TABLE {{db}}.RAW.CUSTOMERS
    ON (EMAIL)
    EXPECTATION UNIQUE_EMAILS (value <= {{dq_max_duplicate_emails}});

-- Email format validation (custom DMF)
ATTACH DATA METRIC FUNCTION {{db}}.RAW.VALID_EMAIL_COUNT
    TO TABLE {{db}}.RAW.CUSTOMERS
    ON (EMAIL)
    EXPECTATION ALL_EMAILS_VALID (value <= {{dq_max_invalid_emails}});

-- =============================================================================
-- EXPECTATIONS: ORDERS TABLE
-- =============================================================================

-- No null order dates
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT
    TO TABLE {{db}}.RAW.ORDERS
    ON (ORDER_DATE)
    EXPECTATION NO_NULL_ORDER_DATES (value = 0);

-- No negative order totals (uses built-in NEGATIVE_COUNT for NUMBER columns)
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NEGATIVE_COUNT
    TO TABLE {{db}}.RAW.ORDERS
    ON (TOTAL_AMOUNT)
    EXPECTATION NO_NEGATIVE_TOTALS (value = 0);

{% if env == 'PROD' %}
-- PROD-only: order amounts should be reasonable (< $1M per order)
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.MAX
    TO TABLE {{db}}.RAW.ORDERS
    ON (TOTAL_AMOUNT)
    EXPECTATION ORDER_AMOUNT_REASONABLE (value < 1000000);

-- PROD-only: minimum value should not be negative
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.MIN
    TO TABLE {{db}}.RAW.ORDERS
    ON (TOTAL_AMOUNT)
    EXPECTATION ORDER_AMOUNTS_POSITIVE (value >= 0);
{% endif %}

-- =============================================================================
-- EXPECTATIONS: ORDER_ITEMS TABLE
-- =============================================================================

ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NEGATIVE_COUNT
    TO TABLE {{db}}.RAW.ORDER_ITEMS
    ON (QUANTITY)
    EXPECTATION NO_NEGATIVE_QUANTITIES (value = 0);

ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NEGATIVE_COUNT
    TO TABLE {{db}}.RAW.ORDER_ITEMS
    ON (LINE_TOTAL)
    EXPECTATION NO_NEGATIVE_LINE_TOTALS (value = 0);

-- =============================================================================
-- EXPECTATIONS: PRODUCTS TABLE
-- =============================================================================

ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT
    TO TABLE {{db}}.RAW.PRODUCTS
    ON (PRODUCT_NAME)
    EXPECTATION NO_UNNAMED_PRODUCTS (value = 0);

{% if env == 'PROD' %}
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NEGATIVE_COUNT
    TO TABLE {{db}}.RAW.PRODUCTS
    ON (UNIT_PRICE)
    EXPECTATION NO_NEGATIVE_PRICES (value = 0);
{% endif %}

-- =============================================================================
-- EXPECTATIONS: DYNAMIC TABLE (ORDER_SUMMARY)
-- =============================================================================

ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT
    TO DYNAMIC TABLE {{db}}.ANALYTICS.ORDER_SUMMARY
    ON (CUSTOMER_NAME)
    EXPECTATION SUMMARY_HAS_CUSTOMER_NAMES (value = 0);

{% if env == 'PROD' %}
-- PROD-only: no null amounts in summary
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT
    TO DYNAMIC TABLE {{db}}.ANALYTICS.DAILY_REVENUE
    ON (CATEGORY)
    EXPECTATION REVENUE_HAS_CATEGORIES (value = 0);
{% endif %}
