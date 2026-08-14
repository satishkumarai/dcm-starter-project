-- Multi-environment drift detection: compares DEV vs PROD object states
--
-- PURPOSE: Detects unintended divergence between DEV and PROD after deployments.
-- Compares table schemas, object counts, properties, and grants to catch drift
-- caused by manual changes outside DCM or missed deployments.
--
-- USAGE: snow sql -f scripts/multi_environment_drift_detection.sql
-- =============================================================================

-- =============================================================================
-- CHECK 1: Object count comparison (DEV vs PROD)
-- =============================================================================
SELECT '=== OBJECT COUNT COMPARISON ===' AS section;

SELECT 'DEV' AS env, TABLE_TYPE, COUNT(*) AS object_count
FROM ORDERS_DB_DEV.INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
GROUP BY TABLE_TYPE
UNION ALL
SELECT 'PROD' AS env, TABLE_TYPE, COUNT(*) AS object_count
FROM ORDERS_DB_PROD.INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
GROUP BY TABLE_TYPE
ORDER BY TABLE_TYPE, env;

-- =============================================================================
-- CHECK 2: Column-level drift (tables that differ between environments)
-- =============================================================================
SELECT '=== COLUMN DRIFT DETECTION ===' AS section;

WITH dev_columns AS (
    SELECT TABLE_SCHEMA || '.' || TABLE_NAME AS fqn, COLUMN_NAME, DATA_TYPE, IS_NULLABLE, ORDINAL_POSITION
    FROM ORDERS_DB_DEV.INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
),
prod_columns AS (
    SELECT TABLE_SCHEMA || '.' || TABLE_NAME AS fqn, COLUMN_NAME, DATA_TYPE, IS_NULLABLE, ORDINAL_POSITION
    FROM ORDERS_DB_PROD.INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
)
SELECT
    COALESCE(d.fqn, p.fqn) AS object_name,
    COALESCE(d.COLUMN_NAME, p.COLUMN_NAME) AS column_name,
    d.DATA_TYPE AS dev_type,
    p.DATA_TYPE AS prod_type,
    CASE
        WHEN d.COLUMN_NAME IS NULL THEN 'PROD_ONLY'
        WHEN p.COLUMN_NAME IS NULL THEN 'DEV_ONLY'
        WHEN d.DATA_TYPE != p.DATA_TYPE THEN 'TYPE_MISMATCH'
        WHEN d.IS_NULLABLE != p.IS_NULLABLE THEN 'NULLABLE_MISMATCH'
        ELSE 'MATCH'
    END AS drift_status
FROM dev_columns d
FULL OUTER JOIN prod_columns p
    ON d.fqn = p.fqn AND d.COLUMN_NAME = p.COLUMN_NAME
WHERE d.COLUMN_NAME IS NULL
   OR p.COLUMN_NAME IS NULL
   OR d.DATA_TYPE != p.DATA_TYPE
   OR d.IS_NULLABLE != p.IS_NULLABLE
ORDER BY drift_status, object_name, column_name;

-- =============================================================================
-- CHECK 3: Table property drift (retention, change tracking)
-- =============================================================================
SELECT '=== TABLE PROPERTY DRIFT ===' AS section;

WITH dev_tables AS (
    SELECT TABLE_SCHEMA || '.' || TABLE_NAME AS fqn, RETENTION_TIME, IS_TRANSIENT
    FROM ORDERS_DB_DEV.INFORMATION_SCHEMA.TABLES
    WHERE TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS') AND TABLE_TYPE = 'BASE TABLE'
),
prod_tables AS (
    SELECT TABLE_SCHEMA || '.' || TABLE_NAME AS fqn, RETENTION_TIME, IS_TRANSIENT
    FROM ORDERS_DB_PROD.INFORMATION_SCHEMA.TABLES
    WHERE TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS') AND TABLE_TYPE = 'BASE TABLE'
)
SELECT
    COALESCE(d.fqn, p.fqn) AS table_name,
    d.RETENTION_TIME AS dev_retention,
    p.RETENTION_TIME AS prod_retention,
    CASE
        WHEN d.RETENTION_TIME != p.RETENTION_TIME THEN 'RETENTION_DRIFT'
        WHEN d.IS_TRANSIENT != p.IS_TRANSIENT THEN 'TRANSIENT_DRIFT'
        ELSE 'MATCH'
    END AS drift_status
FROM dev_tables d
FULL OUTER JOIN prod_tables p ON d.fqn = p.fqn
ORDER BY drift_status DESC, table_name;

-- =============================================================================
-- CHECK 4: Grant drift (privileges that exist in one env but not the other)
-- =============================================================================
SELECT '=== GRANT DRIFT DETECTION ===' AS section;

WITH dev_grants AS (
    SELECT PRIVILEGE_TYPE, OBJECT_TYPE,
           OBJECT_SCHEMA || '.' || OBJECT_NAME AS object_name,
           REPLACE(GRANTEE, '_DEV', '') AS normalized_grantee
    FROM ORDERS_DB_DEV.INFORMATION_SCHEMA.OBJECT_PRIVILEGES
    WHERE OBJECT_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
      AND GRANTOR IS NOT NULL AND PRIVILEGE_TYPE != 'OWNERSHIP'
),
prod_grants AS (
    SELECT PRIVILEGE_TYPE, OBJECT_TYPE,
           OBJECT_SCHEMA || '.' || OBJECT_NAME AS object_name,
           REPLACE(GRANTEE, '_PROD', '') AS normalized_grantee
    FROM ORDERS_DB_PROD.INFORMATION_SCHEMA.OBJECT_PRIVILEGES
    WHERE OBJECT_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
      AND GRANTOR IS NOT NULL AND PRIVILEGE_TYPE != 'OWNERSHIP'
)
SELECT
    COALESCE(d.PRIVILEGE_TYPE, p.PRIVILEGE_TYPE) AS privilege,
    COALESCE(d.object_name, p.object_name) AS object_name,
    COALESCE(d.normalized_grantee, p.normalized_grantee) AS role_base,
    CASE
        WHEN d.PRIVILEGE_TYPE IS NULL THEN 'PROD_ONLY'
        WHEN p.PRIVILEGE_TYPE IS NULL THEN 'DEV_ONLY'
        ELSE 'MATCH'
    END AS drift_status
FROM dev_grants d
FULL OUTER JOIN prod_grants p
    ON d.PRIVILEGE_TYPE = p.PRIVILEGE_TYPE
    AND d.object_name = p.object_name
    AND d.normalized_grantee = p.normalized_grantee
WHERE d.PRIVILEGE_TYPE IS NULL OR p.PRIVILEGE_TYPE IS NULL
ORDER BY drift_status, object_name;

-- =============================================================================
-- CHECK 5: Sequence drift
-- =============================================================================
SELECT '=== SEQUENCE DRIFT ===' AS section;

SELECT 'DEV' AS env, SEQUENCE_NAME, INCREMENT
FROM ORDERS_DB_DEV.INFORMATION_SCHEMA.SEQUENCES
WHERE SEQUENCE_SCHEMA = 'RAW'
UNION ALL
SELECT 'PROD' AS env, SEQUENCE_NAME, INCREMENT
FROM ORDERS_DB_PROD.INFORMATION_SCHEMA.SEQUENCES
WHERE SEQUENCE_SCHEMA = 'RAW'
ORDER BY SEQUENCE_NAME, env;

-- =============================================================================
-- SUMMARY
-- =============================================================================
SELECT '=== DRIFT DETECTION COMPLETE ===' AS section;
SELECT 'If all checks show MATCH or empty results, environments are in sync.' AS result;
SELECT 'For authoritative drift check, run: snow dcm plan --target DEV && snow dcm plan --target PROD' AS authoritative_check;
