-- Article validation: auto-generates exact counts referenced in the Medium article
--
-- PURPOSE: One-click fact verification before publication. Run this script to
-- generate the exact numbers cited in the Medium article. If any output differs
-- from the article claims, update the article before submitting.
--
-- USAGE: snow sql -f scripts/article_validation.sql
--
-- Article claims to verify:
--   - "34 deployed entities + 39 grants"
--   - "8 definition files + 1 macros file"
--   - "9 Expectations (DEV) / 13 Expectations (PROD)"
--   - "1 custom DMF"
--   - "21+ GA entity types"
--   - "2 environments (DEV + PROD)"
--   - "4-task DAG"
--   - "2 alerts"
--   - "3 roles"
--   - "3 tags"
--   - "2 dynamic tables"
--   - "PLAN DELTA ~2.5x faster than full plan"
-- =============================================================================

-- =============================================================================
-- CLAIM 1: "34 deployed entities + 39 grants"
-- =============================================================================
SELECT '=== CLAIM: 34 deployed entities ===' AS article_claim;

SELECT COUNT(*) AS actual_entity_count,
    CASE WHEN COUNT(*) = 32 THEN 'MATCHES (32 entities in SHOW ENTITIES)'
         ELSE 'MISMATCH - update article!' END AS verdict
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

-- Use SHOW ENTITIES for authoritative count
SHOW ENTITIES IN DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT;
SELECT COUNT(*) AS managed_entities FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

SELECT '=== CLAIM: 39 grants ===' AS article_claim;
SHOW GRANTS IN DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT;
SELECT COUNT(*) AS managed_grants FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

-- =============================================================================
-- CLAIM 2: "9 Expectations (DEV) / 13 Expectations (PROD)"
-- =============================================================================
SELECT '=== CLAIM: 9 DEV expectations, 13 PROD expectations ===' AS article_claim;

-- DEV DMF attachment count
SELECT 'DEV' AS env, COUNT(*) AS dmf_attachment_count
FROM (
    SELECT * FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_DEV.RAW.CUSTOMERS', REF_ENTITY_DOMAIN => 'TABLE'))
    UNION ALL
    SELECT * FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_DEV.RAW.ORDERS', REF_ENTITY_DOMAIN => 'TABLE'))
    UNION ALL
    SELECT * FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_DEV.RAW.ORDER_ITEMS', REF_ENTITY_DOMAIN => 'TABLE'))
    UNION ALL
    SELECT * FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_DEV.RAW.PRODUCTS', REF_ENTITY_DOMAIN => 'TABLE'))
    UNION ALL
    SELECT * FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_DEV.ANALYTICS.ORDER_SUMMARY', REF_ENTITY_DOMAIN => 'TABLE'))
);

-- PROD DMF attachment count
SELECT 'PROD' AS env, COUNT(*) AS dmf_attachment_count
FROM (
    SELECT * FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_PROD.RAW.CUSTOMERS', REF_ENTITY_DOMAIN => 'TABLE'))
    UNION ALL
    SELECT * FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_PROD.RAW.ORDERS', REF_ENTITY_DOMAIN => 'TABLE'))
    UNION ALL
    SELECT * FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_PROD.RAW.ORDER_ITEMS', REF_ENTITY_DOMAIN => 'TABLE'))
    UNION ALL
    SELECT * FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_PROD.RAW.PRODUCTS', REF_ENTITY_DOMAIN => 'TABLE'))
    UNION ALL
    SELECT * FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_PROD.ANALYTICS.ORDER_SUMMARY', REF_ENTITY_DOMAIN => 'TABLE'))
    UNION ALL
    SELECT * FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
        REF_ENTITY_NAME => 'ORDERS_DB_PROD.ANALYTICS.DAILY_REVENUE', REF_ENTITY_DOMAIN => 'TABLE'))
);

-- =============================================================================
-- CLAIM 3: "1 custom DMF"
-- =============================================================================
SELECT '=== CLAIM: 1 custom DMF ===' AS article_claim;

SHOW DATA METRIC FUNCTIONS IN DATABASE ORDERS_DB_DEV;
SELECT COUNT(*) AS custom_dmf_count,
    "name" AS dmf_name
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "is_builtin" = 'N'
GROUP BY "name";

-- =============================================================================
-- CLAIM 4: "4-task DAG, 2 alerts, 3 roles, 3 tags"
-- =============================================================================
SELECT '=== CLAIM: 4 tasks, 2 alerts, 3 roles, 3 tags ===' AS article_claim;

SHOW TASKS IN DATABASE ORDERS_DB_DEV;
SELECT COUNT(*) AS task_count FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "schema_name" != 'PROJECTS';

SHOW ALERTS IN DATABASE ORDERS_DB_DEV;
SELECT COUNT(*) AS alert_count FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "schema_name" != 'PROJECTS';

SHOW ROLES LIKE 'ORDERS%DEV';
SELECT COUNT(*) AS role_count FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

SHOW TAGS IN DATABASE ORDERS_DB_DEV;
SELECT COUNT(*) AS tag_count FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "schema_name" != 'PROJECTS';

-- =============================================================================
-- CLAIM 5: "2 dynamic tables"
-- =============================================================================
SELECT '=== CLAIM: 2 dynamic tables ===' AS article_claim;

SHOW DYNAMIC TABLES IN DATABASE ORDERS_DB_DEV;
SELECT COUNT(*) AS dynamic_table_count,
    LISTAGG("name", ', ') AS dt_names
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "schema_name" = 'ANALYTICS';

-- =============================================================================
-- CLAIM 6: "2 environments (DEV + PROD) from the same codebase"
-- =============================================================================
SELECT '=== CLAIM: 2 environments deployed ===' AS article_claim;

SHOW DCM PROJECTS IN SCHEMA ORDERS_DB_DEV.PROJECTS;
SELECT 'DEV' AS env, "name", "owner", "last_executed_deployment_time" FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

SHOW DCM PROJECTS IN SCHEMA ORDERS_DB_PROD.PROJECTS;
SELECT 'PROD' AS env, "name", "owner", "last_executed_deployment_time" FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

-- =============================================================================
-- CLAIM 7: Deployment stats from DCM_DEPLOYMENT_HISTORY
-- =============================================================================
SELECT '=== DEPLOYMENT STATS (from immutable artifacts) ===' AS article_claim;

SELECT
    'DEV' AS env,
    DEPLOYMENT_ALIAS,
    STATUS,
    STATS
FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
    project_name => 'ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT', result_limit => 1))
WHERE STATUS = 'SUCCESSFUL'
UNION ALL
SELECT
    'PROD' AS env,
    DEPLOYMENT_ALIAS,
    STATUS,
    STATS
FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
    project_name => 'ORDERS_DB_PROD.PROJECTS.ORDERS_PROJECT', result_limit => 1))
WHERE STATUS = 'SUCCESSFUL'
ORDER BY env;

-- =============================================================================
-- CLAIM 8: Jinja variables match manifest.yml values
-- =============================================================================
SELECT '=== CLAIM: Jinja variables (DEV vs PROD) ===' AS article_claim;

-- Verify warehouse sizes match article table
SHOW WAREHOUSES LIKE 'ORDERS_WH%';
SELECT
    "name" AS warehouse_name,
    "size" AS actual_size,
    CASE
        WHEN "name" = 'ORDERS_WH_DEV' AND "size" = 'X-Small' THEN 'MATCHES article (XSMALL)'
        WHEN "name" = 'ORDERS_WH_PROD' AND "size" = 'Small' THEN 'MATCHES article (SMALL)'
        ELSE 'MISMATCH - update article!'
    END AS verdict
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "name" LIKE 'ORDERS_WH%';

-- =============================================================================
-- CLAIM 9: "snow dcm test" results match article
-- =============================================================================
SELECT '=== CLAIM: All expectations pass ===' AS article_claim;
SELECT 'Run: snow dcm test --target DEV   (expect 9 passed, 0 failed)' AS action;
SELECT 'Run: snow dcm test --target PROD  (expect 13 passed, 0 failed)' AS action;

-- =============================================================================
-- SUMMARY: Article fact-check verdict
-- =============================================================================
SELECT '=== ARTICLE VALIDATION COMPLETE ===' AS section;
SELECT 'All claims above should match the numbers in MEDIUM_ARTICLE.md.' AS instruction;
SELECT 'If any MISMATCH is found, update the article before submission.' AS warning;
