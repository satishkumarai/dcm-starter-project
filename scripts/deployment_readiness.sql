-- Deployment readiness checklist: queries DCM_DEPLOYMENT_HISTORY and project state
--
-- PURPOSE: Validates deployment health across both DEV and PROD environments.
-- Confirms all entities deployed successfully, identifies failed attempts,
-- and checks for drift between planned and deployed states.
--
-- USAGE: snow sql -f scripts/deployment_readiness.sql
-- =============================================================================

-- =============================================================================
-- CHECK 1: DEV deployment history
-- =============================================================================
SELECT '=== DEV DEPLOYMENT HISTORY ===' AS section;

SELECT
    DEPLOYMENT_NAME,
    DEPLOYMENT_ALIAS,
    STATUS,
    STARTED_AT,
    COMPLETED_AT,
    DATEDIFF('second', STARTED_AT, COMPLETED_AT) AS duration_sec,
    ENTITIES_CREATED,
    ENTITIES_ALTERED,
    ENTITIES_DROPPED,
    ERROR_MESSAGE
FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
    project_name => 'ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT',
    result_limit => 20
))
ORDER BY STARTED_AT DESC;

-- =============================================================================
-- CHECK 2: PROD deployment history
-- =============================================================================
SELECT '=== PROD DEPLOYMENT HISTORY ===' AS section;

SELECT
    DEPLOYMENT_NAME,
    DEPLOYMENT_ALIAS,
    STATUS,
    STARTED_AT,
    COMPLETED_AT,
    DATEDIFF('second', STARTED_AT, COMPLETED_AT) AS duration_sec,
    ENTITIES_CREATED,
    ENTITIES_ALTERED,
    ENTITIES_DROPPED,
    ERROR_MESSAGE
FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
    project_name => 'ORDERS_DB_PROD.PROJECTS.ORDERS_PROJECT',
    result_limit => 20
))
ORDER BY STARTED_AT DESC;

-- =============================================================================
-- CHECK 3: Failed deployments (needs attention)
-- =============================================================================
SELECT '=== FAILED DEPLOYMENTS ===' AS section;

SELECT 'DEV' AS env, DEPLOYMENT_NAME, DEPLOYMENT_ALIAS, STATUS, ERROR_MESSAGE, STARTED_AT
FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
    project_name => 'ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT', result_limit => 50))
WHERE STATUS = 'FAILED'
UNION ALL
SELECT 'PROD' AS env, DEPLOYMENT_NAME, DEPLOYMENT_ALIAS, STATUS, ERROR_MESSAGE, STARTED_AT
FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
    project_name => 'ORDERS_DB_PROD.PROJECTS.ORDERS_PROJECT', result_limit => 50))
WHERE STATUS = 'FAILED'
ORDER BY STARTED_AT DESC;

-- =============================================================================
-- CHECK 4: Entity counts match between environments
-- =============================================================================
SELECT '=== ENTITY COUNT COMPARISON ===' AS section;

SELECT 'DEV' AS env, COUNT(*) AS total_objects
FROM ORDERS_DB_DEV.INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
UNION ALL
SELECT 'PROD' AS env, COUNT(*) AS total_objects
FROM ORDERS_DB_PROD.INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS');

-- =============================================================================
-- CHECK 5: Latest deployment timestamp comparison
-- =============================================================================
SELECT '=== LATEST DEPLOYMENT SYNC CHECK ===' AS section;

WITH dev_latest AS (
    SELECT MAX(COMPLETED_AT) AS last_deploy FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
        project_name => 'ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT', result_limit => 1))
    WHERE STATUS = 'SUCCEEDED'
),
prod_latest AS (
    SELECT MAX(COMPLETED_AT) AS last_deploy FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
        project_name => 'ORDERS_DB_PROD.PROJECTS.ORDERS_PROJECT', result_limit => 1))
    WHERE STATUS = 'SUCCEEDED'
)
SELECT
    d.last_deploy AS dev_last_deploy,
    p.last_deploy AS prod_last_deploy,
    DATEDIFF('minute', d.last_deploy, p.last_deploy) AS minutes_apart,
    CASE
        WHEN ABS(DATEDIFF('minute', d.last_deploy, p.last_deploy)) < 60 THEN 'IN_SYNC'
        ELSE 'OUT_OF_SYNC'
    END AS sync_status
FROM dev_latest d, prod_latest p;

-- =============================================================================
-- CHECK 6: Describe both projects (current state)
-- =============================================================================
SELECT '=== PROJECT DESCRIPTIONS ===' AS section;
DESCRIBE DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT;
DESCRIBE DCM PROJECT ORDERS_DB_PROD.PROJECTS.ORDERS_PROJECT;

-- =============================================================================
-- READINESS VERDICT
-- =============================================================================
SELECT '=== DEPLOYMENT READINESS VERDICT ===' AS section;
SELECT 'If no FAILED deployments and entity counts match, project is ready for next iteration.' AS verdict;
SELECT 'Next steps: edit definitions -> snow dcm plan --delta -> snow dcm plan -> snow dcm deploy' AS workflow;
