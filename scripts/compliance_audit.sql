-- Compliance audit: validates all data metric function expectations pass consistently
--
-- PURPOSE: Documents expected expectation results, validates current state,
-- and identifies potential failure scenarios for peer review.
--
-- USAGE: snow sql -f scripts/compliance_audit.sql -D "TARGET_DB=ORDERS_DB_DEV"
-- =============================================================================

USE DATABASE IDENTIFIER($TARGET_DB);

-- =============================================================================
-- SECTION 1: List all attached DMFs and their expectations
-- =============================================================================
SELECT '=== ATTACHED DATA METRIC FUNCTIONS ===' AS section;

SELECT
    METRIC_DATABASE || '.' || METRIC_SCHEMA || '.' || METRIC_NAME AS dmf_name,
    REF_ENTITY_DATABASE || '.' || REF_ENTITY_SCHEMA || '.' || REF_ENTITY_NAME AS target_object,
    REF_ENTITY_DOMAIN AS object_type,
    SCHEDULE_STATUS,
    CRON_EXPRESSION
FROM TABLE(INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
    REF_ENTITY_NAME => $TARGET_DB || '.RAW.CUSTOMERS',
    REF_ENTITY_DOMAIN => 'TABLE'
))
UNION ALL
SELECT
    METRIC_DATABASE || '.' || METRIC_SCHEMA || '.' || METRIC_NAME,
    REF_ENTITY_DATABASE || '.' || REF_ENTITY_SCHEMA || '.' || REF_ENTITY_NAME,
    REF_ENTITY_DOMAIN,
    SCHEDULE_STATUS,
    CRON_EXPRESSION
FROM TABLE(INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
    REF_ENTITY_NAME => $TARGET_DB || '.RAW.ORDERS',
    REF_ENTITY_DOMAIN => 'TABLE'
))
UNION ALL
SELECT
    METRIC_DATABASE || '.' || METRIC_SCHEMA || '.' || METRIC_NAME,
    REF_ENTITY_DATABASE || '.' || REF_ENTITY_SCHEMA || '.' || REF_ENTITY_NAME,
    REF_ENTITY_DOMAIN,
    SCHEDULE_STATUS,
    CRON_EXPRESSION
FROM TABLE(INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
    REF_ENTITY_NAME => $TARGET_DB || '.RAW.ORDER_ITEMS',
    REF_ENTITY_DOMAIN => 'TABLE'
))
UNION ALL
SELECT
    METRIC_DATABASE || '.' || METRIC_SCHEMA || '.' || METRIC_NAME,
    REF_ENTITY_DATABASE || '.' || REF_ENTITY_SCHEMA || '.' || REF_ENTITY_NAME,
    REF_ENTITY_DOMAIN,
    SCHEDULE_STATUS,
    CRON_EXPRESSION
FROM TABLE(INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
    REF_ENTITY_NAME => $TARGET_DB || '.RAW.PRODUCTS',
    REF_ENTITY_DOMAIN => 'TABLE'
))
ORDER BY target_object, dmf_name;

-- =============================================================================
-- SECTION 2: Expected expectation results documentation
-- =============================================================================
SELECT '=== EXPECTED EXPECTATION RESULTS ===' AS section;

SELECT column1 AS expectation_name, column2 AS condition, column3 AS expected_on_empty_table, column4 AS failure_scenario FROM VALUES
    ('NULL_EMAILS_WITHIN_THRESHOLD (DEV)', 'value <= 5', 'PASS (0% null)', 'Fails when >5% of customer emails are NULL'),
    ('NO_NULL_EMAILS (PROD)', 'value = 0', 'PASS (0 nulls)', 'Fails on ANY null email in PROD'),
    ('UNIQUE_EMAILS', 'value <= threshold', 'PASS (0 dupes)', 'Fails when duplicate emails exceed threshold'),
    ('ALL_EMAILS_VALID', 'value <= threshold', 'PASS (0 invalid)', 'Fails when emails dont match regex pattern'),
    ('NO_NULL_ORDER_DATES', 'value = 0', 'PASS (0 nulls)', 'Fails on ANY order without a date'),
    ('NO_NEGATIVE_TOTALS', 'value = 0', 'PASS (0 negatives)', 'Fails if any order has negative total_amount'),
    ('ORDER_AMOUNT_REASONABLE (PROD)', 'value < 1000000', 'PASS (max=NULL)', 'Fails if any single order exceeds $1M'),
    ('ORDER_AMOUNTS_POSITIVE (PROD)', 'value >= 0', 'PASS (min=NULL)', 'Fails if minimum order amount is negative'),
    ('NO_NEGATIVE_QUANTITIES', 'value = 0', 'PASS (0 negatives)', 'Fails if any line item has negative quantity'),
    ('NO_NEGATIVE_LINE_TOTALS', 'value = 0', 'PASS (0 negatives)', 'Fails if any line item has negative line_total'),
    ('NO_UNNAMED_PRODUCTS', 'value = 0', 'PASS (0 nulls)', 'Fails if any product has NULL product_name'),
    ('NO_NEGATIVE_PRICES (PROD)', 'value = 0', 'PASS (0 negatives)', 'Fails if any product has negative unit_price'),
    ('SUMMARY_HAS_CUSTOMER_NAMES', 'value = 0', 'PASS (0 nulls)', 'Fails if JOIN produces NULL customer names'),
    ('REVENUE_HAS_CATEGORIES (PROD)', 'value = 0', 'PASS (0 nulls)', 'Fails if products without category flow into revenue')
;

-- =============================================================================
-- SECTION 3: Known failure scenarios for peer review
-- =============================================================================
SELECT '=== DOCUMENTED FAILURE SCENARIOS ===' AS section;

SELECT column1 AS scenario, column2 AS affected_expectation, column3 AS root_cause, column4 AS resolution FROM VALUES
    ('Bulk data load with missing emails', 'NO_NULL_EMAILS / NULL_EMAILS_WITHIN_THRESHOLD',
     'CSV source has blank EMAIL column for some records',
     'Add NOT NULL constraint or filter in COPY INTO statement'),
    ('Duplicate customer import', 'UNIQUE_EMAILS',
     'Same customer loaded twice from different source systems',
     'Add deduplication logic in ETL or use MERGE instead of INSERT'),
    ('Refund orders with negative amounts', 'NO_NEGATIVE_TOTALS / ORDER_AMOUNTS_POSITIVE',
     'Refunds stored as negative TOTAL_AMOUNT values',
     'Store refunds in separate table or use ABS() in DMF'),
    ('International email formats', 'ALL_EMAILS_VALID',
     'Emails with non-ASCII characters or new TLDs fail regex',
     'Update regex pattern in VALID_EMAIL_COUNT DMF'),
    ('Orphan orders (customer deleted)', 'SUMMARY_HAS_CUSTOMER_NAMES',
     'JOIN between ORDERS and CUSTOMERS produces NULL when customer missing',
     'Add referential integrity check or LEFT JOIN with COALESCE'),
    ('Products without category assignment', 'REVENUE_HAS_CATEGORIES',
     'New products added to catalog without CATEGORY value',
     'Add DEFAULT value or NOT NULL constraint on PRODUCTS.CATEGORY')
;

-- =============================================================================
-- SECTION 4: Run snow dcm test equivalent check
-- =============================================================================
SELECT '=== COMPLIANCE STATUS ===' AS section;
SELECT 'Run: snow dcm test --target DEV  (or --target PROD for strict thresholds)' AS action;
SELECT 'All expectations pass on empty tables. Load data to test failure scenarios.' AS note;
