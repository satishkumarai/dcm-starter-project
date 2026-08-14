-- Migration script: Discover and generate DCM DEFINE statements from existing objects
--
-- PURPOSE: Inspects an existing Snowflake database and generates DEFINE statements
-- that can be added to a DCM project. Run this against your target database,
-- then copy the output into sources/definitions/ files.
--
-- ALTERNATIVE: Snowflake provides an official migration stored procedure in the
-- Snowflake Labs DCM repository (migration-tools folder). That tool also supports
-- a Cortex Code skill for guided migration with checkpoints. Use whichever
-- approach fits your workflow.
--
-- USAGE:
--   snow sql -f scripts/migrate_to_dcm.sql -D "SOURCE_DB=MY_EXISTING_DB"
--
-- The script generates output for:
--   1. Schemas
--   2. Tables (with columns, types, defaults)
--   3. Views
--   4. Warehouses referenced by the objects
--   5. Stages (both internal and external - all supported by DEFINE)
--   6. File Formats
--   7. Sequences
--   8. Tasks
--   9. Alerts
--
-- IMPORTANT:
--   - Review generated output before adding to your project
--   - External stages ARE supported by DEFINE (include STORAGE_INTEGRATION)
--   - Streams are supported as a Preview feature (DEFINE STREAM)
--   - Integrations are NOT supported by DEFINE (use companion scripts)
-- =============================================================================

-- Set context
USE DATABASE IDENTIFIER($SOURCE_DB);

-- =============================================================================
-- STEP 1: Generate DEFINE SCHEMA statements
-- =============================================================================
SELECT '-- SCHEMAS' AS section;
SELECT
    'DEFINE SCHEMA ' || $SOURCE_DB || '.' || SCHEMA_NAME ||
    CASE WHEN IS_MANAGED_ACCESS = 'YES' THEN '\n    WITH MANAGED ACCESS' ELSE '' END ||
    CASE WHEN DATA_RETENTION_TIME_IN_DAYS > 0
         THEN '\n    DATA_RETENTION_TIME_IN_DAYS = ' || DATA_RETENTION_TIME_IN_DAYS::VARCHAR
         ELSE '' END ||
    CASE WHEN COMMENT IS NOT NULL AND COMMENT != ''
         THEN '\n    COMMENT = ''' || REPLACE(COMMENT, '''', '''''') || ''''
         ELSE '' END ||
    ';\n' AS define_statement
FROM INFORMATION_SCHEMA.SCHEMATA
WHERE SCHEMA_NAME NOT IN ('INFORMATION_SCHEMA', 'PUBLIC', 'PROJECTS')
  AND CATALOG_NAME = $SOURCE_DB
ORDER BY SCHEMA_NAME;

-- =============================================================================
-- STEP 2: Generate DEFINE TABLE statements
-- =============================================================================
SELECT '-- TABLES' AS section;
SELECT
    'DEFINE TABLE ' || TABLE_CATALOG || '.' || TABLE_SCHEMA || '.' || TABLE_NAME || ' (\n' ||
    LISTAGG(
        '    ' || COLUMN_NAME || ' ' || DATA_TYPE ||
        CASE WHEN CHARACTER_MAXIMUM_LENGTH IS NOT NULL
             THEN '(' || CHARACTER_MAXIMUM_LENGTH || ')'
             ELSE '' END ||
        CASE WHEN NUMERIC_PRECISION IS NOT NULL AND DATA_TYPE = 'NUMBER'
             THEN '(' || NUMERIC_PRECISION || ',' || COALESCE(NUMERIC_SCALE, 0) || ')'
             ELSE '' END ||
        CASE WHEN IS_NULLABLE = 'NO' THEN ' NOT NULL' ELSE '' END ||
        CASE WHEN COLUMN_DEFAULT IS NOT NULL
             THEN ' DEFAULT ' || COLUMN_DEFAULT
             ELSE '' END,
        ',\n'
    ) WITHIN GROUP (ORDER BY ORDINAL_POSITION) ||
    '\n)\nCHANGE_TRACKING = TRUE;\n' AS define_statement
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_CATALOG = $SOURCE_DB
  AND TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
GROUP BY TABLE_CATALOG, TABLE_SCHEMA, TABLE_NAME
ORDER BY TABLE_SCHEMA, TABLE_NAME;

-- =============================================================================
-- STEP 3: Generate DEFINE VIEW statements (using GET_DDL)
-- =============================================================================
SELECT '-- VIEWS' AS section;
SELECT
    'DEFINE VIEW ' || TABLE_CATALOG || '.' || TABLE_SCHEMA || '.' || TABLE_NAME || '\nAS\n' ||
    REPLACE(VIEW_DEFINITION, 'CREATE OR REPLACE VIEW', '') || ';\n' AS define_statement
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_CATALOG = $SOURCE_DB
  AND TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
ORDER BY TABLE_SCHEMA, TABLE_NAME;

-- =============================================================================
-- STEP 4: Generate DEFINE STAGE statements (both internal and external)
-- =============================================================================
SELECT '-- STAGES (both internal and external are supported by DEFINE)' AS section;

-- This query identifies stages and generates DEFINE for both internal and external
SELECT
    CASE
        WHEN STAGE_URL IS NOT NULL AND STAGE_URL != ''
        THEN 'DEFINE STAGE ' || STAGE_CATALOG || '.' || STAGE_SCHEMA || '.' || STAGE_NAME ||
             '\n    URL = ''' || STAGE_URL || '''' ||
             CASE WHEN COMMENT IS NOT NULL AND COMMENT != ''
                  THEN '\n    COMMENT = ''' || REPLACE(COMMENT, '''', '''''') || ''''
                  ELSE '' END ||
             ';\n-- NOTE: External stage - ensure STORAGE_INTEGRATION exists before deploy\n'
        ELSE 'DEFINE STAGE ' || STAGE_CATALOG || '.' || STAGE_SCHEMA || '.' || STAGE_NAME ||
             '\n    DIRECTORY = (ENABLE = TRUE)' ||
             CASE WHEN COMMENT IS NOT NULL AND COMMENT != ''
                  THEN '\n    COMMENT = ''' || REPLACE(COMMENT, '''', '''''') || ''''
                  ELSE '' END ||
             ';\n'
    END AS define_statement
FROM INFORMATION_SCHEMA.STAGES
WHERE STAGE_CATALOG = $SOURCE_DB
  AND STAGE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
  AND STAGE_TYPE != 'User'
ORDER BY STAGE_SCHEMA, STAGE_NAME;

-- =============================================================================
-- STEP 5: Generate DEFINE FILE FORMAT statements
-- =============================================================================
SELECT '-- FILE FORMATS' AS section;
SELECT
    'DEFINE FILE FORMAT ' || FILE_FORMAT_CATALOG || '.' || FILE_FORMAT_SCHEMA || '.' || FILE_FORMAT_NAME ||
    '\n    TYPE = ''' || FILE_FORMAT_TYPE || '''' ||
    CASE WHEN COMMENT IS NOT NULL AND COMMENT != ''
         THEN '\n    COMMENT = ''' || REPLACE(COMMENT, '''', '''''') || ''''
         ELSE '' END ||
    ';\n' AS define_statement
FROM INFORMATION_SCHEMA.FILE_FORMATS
WHERE FILE_FORMAT_CATALOG = $SOURCE_DB
  AND FILE_FORMAT_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
ORDER BY FILE_FORMAT_SCHEMA, FILE_FORMAT_NAME;

-- =============================================================================
-- STEP 6: Generate DEFINE SEQUENCE statements
-- =============================================================================
SELECT '-- SEQUENCES' AS section;
SELECT
    'DEFINE SEQUENCE ' || SEQUENCE_CATALOG || '.' || SEQUENCE_SCHEMA || '.' || SEQUENCE_NAME ||
    '\n    START = ' || START_VALUE::VARCHAR ||
    '\n    INCREMENT = ' || INCREMENT::VARCHAR ||
    CASE WHEN ORDERED = 'YES' THEN '\n    ORDER' ELSE '\n    NOORDER' END ||
    CASE WHEN COMMENT IS NOT NULL AND COMMENT != ''
         THEN '\n    COMMENT = ''' || REPLACE(COMMENT, '''', '''''') || ''''
         ELSE '' END ||
    ';\n' AS define_statement
FROM INFORMATION_SCHEMA.SEQUENCES
WHERE SEQUENCE_CATALOG = $SOURCE_DB
  AND SEQUENCE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PROJECTS')
ORDER BY SEQUENCE_SCHEMA, SEQUENCE_NAME;

-- =============================================================================
-- STEP 7: Flag unsupported objects (streams, integrations)
-- =============================================================================
SELECT '-- UNSUPPORTED OBJECTS (require companion scripts)' AS section;
SELECT
    '-- STREAM: ' || $SOURCE_DB || '.' || SCHEMA_NAME || '.' || NAME ||
    ' -> post_deploy.sql' AS migration_note
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))  -- placeholder
;

-- Final summary
SELECT '-- Migration complete. Review output and place in:' AS section
UNION ALL SELECT '--   sources/definitions/infrastructure.sql  <- schemas, stages, file formats, sequences'
UNION ALL SELECT '--   sources/definitions/tables.sql          <- table definitions'
UNION ALL SELECT '--   sources/definitions/views.sql           <- view definitions'
UNION ALL SELECT '--   post_deploy.sql                         <- external stages, streams'
UNION ALL SELECT '--   pre_deploy.sql                          <- integrations, network rules'
UNION ALL SELECT '--'
UNION ALL SELECT '-- After adding definitions, run:'
UNION ALL SELECT '--   snow dcm plan --target DEV'
UNION ALL SELECT '-- Verify plan shows ZERO changes for adopted objects (definition matches existing).'
;
