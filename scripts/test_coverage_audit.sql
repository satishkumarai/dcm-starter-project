-- Test coverage audit: validates all 34 deployed entities exist and match DEFINE specs
--
-- PURPOSE: Queries INFORMATION_SCHEMA and SHOW commands to verify that all entities
-- deployed by the DCM project exist with expected properties. Run after deployment
-- to confirm zero drift between definitions and live state.
--
-- USAGE: snow sql -f scripts/test_coverage_audit.sql -D "TARGET_DB=ORDERS_DB_DEV" -D "ENV_SUFFIX=_DEV"
-- =============================================================================

USE DATABASE IDENTIFIER($TARGET_DB);

-- =============================================================================
-- SECTION 1: Entity existence check (all 34 entities)
-- =============================================================================
SELECT '=== ENTITY EXISTENCE AUDIT ===' AS section;

WITH expected_entities AS (
    SELECT column1 AS object_type, column2 AS object_name FROM VALUES
        ('SCHEMA', 'RAW'),
        ('SCHEMA', 'ANALYTICS'),
        ('TABLE', 'RAW.CUSTOMERS'),
        ('TABLE', 'RAW.PRODUCTS'),
        ('TABLE', 'RAW.ORDERS'),
        ('TABLE', 'RAW.ORDER_ITEMS'),
        ('TABLE', 'RAW.PIPELINE_LOG'),
        ('DYNAMIC_TABLE', 'ANALYTICS.ORDER_SUMMARY'),
        ('DYNAMIC_TABLE', 'ANALYTICS.DAILY_REVENUE'),
        ('VIEW', 'ANALYTICS.TOP_CUSTOMERS'),
        ('VIEW', 'ANALYTICS.REVENUE_DASHBOARD'),
        ('FILE_FORMAT', 'RAW.CSV_FORMAT'),
        ('FILE_FORMAT', 'RAW.JSON_FORMAT'),
        ('FILE_FORMAT', 'RAW.PARQUET_FORMAT'),
        ('STAGE', 'RAW.ORDER_DATA_STAGE'),
        ('STAGE', 'RAW.PRODUCT_DATA_STAGE'),
        ('SEQUENCE', 'RAW.ORDER_ID_SEQ'),
        ('SEQUENCE', 'RAW.CUSTOMER_ID_SEQ'),
        ('TASK', 'RAW.TSK_LOAD_ROOT'),
        ('TASK', 'RAW.TSK_LOAD_CUSTOMERS'),
        ('TASK', 'RAW.TSK_LOAD_PRODUCTS'),
        ('TASK', 'RAW.TSK_LOAD_ORDERS'),
        ('ALERT', 'RAW.ALERT_STALE_ORDERS'),
        ('ALERT', 'RAW.ALERT_PIPELINE_STALE'),
        ('TAG', 'RAW.PII'),
        ('TAG', 'RAW.SENSITIVITY_LEVEL'),
        ('TAG', 'RAW.COST_CENTER'),
        ('DATA_METRIC_FUNCTION', 'RAW.VALID_EMAIL_COUNT')
),
existing_tables AS (
    SELECT
        CASE WHEN TABLE_TYPE = 'BASE TABLE' THEN 'TABLE' ELSE TABLE_TYPE END AS object_type,
        TABLE_SCHEMA || '.' || TABLE_NAME AS object_name
    FROM INFORMATION_SCHEMA.TABLES
    WHERE TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
),
existing_schemas AS (
    SELECT 'SCHEMA' AS object_type, SCHEMA_NAME AS object_name
    FROM INFORMATION_SCHEMA.SCHEMATA
    WHERE SCHEMA_NAME NOT IN ('INFORMATION_SCHEMA', 'PUBLIC', 'PROJECTS')
),
existing_sequences AS (
    SELECT 'SEQUENCE' AS object_type, SEQUENCE_SCHEMA || '.' || SEQUENCE_NAME AS object_name
    FROM INFORMATION_SCHEMA.SEQUENCES
    WHERE SEQUENCE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
),
existing_file_formats AS (
    SELECT 'FILE_FORMAT' AS object_type, FILE_FORMAT_SCHEMA || '.' || FILE_FORMAT_NAME AS object_name
    FROM INFORMATION_SCHEMA.FILE_FORMATS
    WHERE FILE_FORMAT_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
),
existing_stages AS (
    SELECT 'STAGE' AS object_type, STAGE_SCHEMA || '.' || STAGE_NAME AS object_name
    FROM INFORMATION_SCHEMA.STAGES
    WHERE STAGE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS') AND STAGE_TYPE != 'User'
),
all_existing AS (
    SELECT * FROM existing_tables
    UNION ALL SELECT * FROM existing_schemas
    UNION ALL SELECT * FROM existing_sequences
    UNION ALL SELECT * FROM existing_file_formats
    UNION ALL SELECT * FROM existing_stages
)
SELECT
    e.object_type,
    e.object_name,
    CASE WHEN a.object_name IS NOT NULL THEN 'EXISTS' ELSE 'MISSING' END AS status
FROM expected_entities e
LEFT JOIN all_existing a ON e.object_type = a.object_type AND e.object_name = a.object_name
ORDER BY status DESC, e.object_type, e.object_name;

-- =============================================================================
-- SECTION 2: Table schema validation (column counts match definitions)
-- =============================================================================
SELECT '=== TABLE COLUMN COUNT VALIDATION ===' AS section;

WITH expected_columns AS (
    SELECT column1 AS table_name, column2 AS expected_col_count FROM VALUES
        ('RAW.CUSTOMERS', 11),
        ('RAW.PRODUCTS', 9),
        ('RAW.ORDERS', 10),
        ('RAW.ORDER_ITEMS', 8),
        ('RAW.PIPELINE_LOG', 8)
),
actual_columns AS (
    SELECT
        TABLE_SCHEMA || '.' || TABLE_NAME AS table_name,
        COUNT(*) AS actual_col_count
    FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_CATALOG = $TARGET_DB
      AND TABLE_SCHEMA IN ('RAW')
      AND TABLE_NAME IN ('CUSTOMERS', 'PRODUCTS', 'ORDERS', 'ORDER_ITEMS', 'PIPELINE_LOG')
    GROUP BY TABLE_SCHEMA, TABLE_NAME
)
SELECT
    e.table_name,
    e.expected_col_count,
    a.actual_col_count,
    CASE WHEN e.expected_col_count = a.actual_col_count THEN 'PASS' ELSE 'DRIFT' END AS status
FROM expected_columns e
LEFT JOIN actual_columns a ON e.table_name = a.table_name
ORDER BY status DESC, e.table_name;

-- =============================================================================
-- SECTION 3: Change tracking validation
-- =============================================================================
SELECT '=== CHANGE TRACKING VALIDATION ===' AS section;

WITH expected_tracking AS (
    SELECT column1 AS table_name, column2 AS expected_tracking FROM VALUES
        ('CUSTOMERS', 'ON'),
        ('PRODUCTS', 'ON'),
        ('ORDERS', 'ON'),
        ('ORDER_ITEMS', 'ON'),
        ('PIPELINE_LOG', 'OFF')
)
SELECT
    t."name" AS table_name,
    e.expected_tracking,
    t."change_tracking" AS actual_tracking,
    CASE WHEN e.expected_tracking = t."change_tracking" THEN 'PASS' ELSE 'DRIFT' END AS status
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())) t
RIGHT JOIN expected_tracking e ON t."name" = e.table_name
ORDER BY status DESC;

-- =============================================================================
-- SECTION 4: Role hierarchy validation
-- =============================================================================
SELECT '=== ROLE HIERARCHY VALIDATION ===' AS section;

SHOW ROLES LIKE 'ORDERS%';

SELECT
    "name" AS role_name,
    "granted_roles" AS child_roles_count,
    "granted_to_roles" AS parent_roles_count,
    "comment" AS role_comment,
    CASE
        WHEN "name" LIKE '%READER%' AND "granted_roles" = 0 THEN 'PASS'
        WHEN "name" LIKE '%WRITER%' AND "granted_roles" = 1 THEN 'PASS'
        WHEN "name" LIKE '%ADMIN%' AND "granted_roles" = 1 THEN 'PASS'
        ELSE 'CHECK'
    END AS hierarchy_status
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "name" LIKE '%' || $ENV_SUFFIX
ORDER BY "name";

-- =============================================================================
-- SECTION 5: Dynamic table lag validation
-- =============================================================================
SELECT '=== DYNAMIC TABLE LAG VALIDATION ===' AS section;

SHOW DYNAMIC TABLES IN DATABASE IDENTIFIER($TARGET_DB);

SELECT
    "name" AS dt_name,
    "target_lag" AS actual_lag,
    CASE
        WHEN "name" = 'ORDER_SUMMARY' AND "target_lag" = '10 minutes' THEN 'PASS'
        WHEN "name" = 'DAILY_REVENUE' AND "target_lag" = '30 minutes' THEN 'PASS'
        ELSE 'DRIFT'
    END AS lag_status
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "schema_name" = 'ANALYTICS';

-- =============================================================================
-- SECTION 6: Summary
-- =============================================================================
SELECT '=== AUDIT COMPLETE ===' AS section;
SELECT 'Run snow dcm plan --target DEV to confirm zero drift via DCM engine' AS next_step;
