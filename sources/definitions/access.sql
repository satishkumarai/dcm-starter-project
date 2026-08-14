-- Access control: roles, grants, and RBAC hierarchy

-- =============================================================================
-- ROLE DEFINITIONS (3-tier pattern: READER < WRITER < ADMIN)
-- =============================================================================

DEFINE ROLE ORDERS_READER{{env_suffix}}
    COMMENT = 'Read-only access to order analytics data - {{env}}';

DEFINE ROLE ORDERS_WRITER{{env_suffix}}
    COMMENT = 'Read/write access for data engineers - {{env}}';

DEFINE ROLE ORDERS_ADMIN{{env_suffix}}
    COMMENT = 'Full administrative access for platform owners - {{env}}';

-- =============================================================================
-- ROLE HIERARCHY: READER -> WRITER -> ADMIN -> SYSADMIN
-- =============================================================================

GRANT ROLE ORDERS_READER{{env_suffix}} TO ROLE ORDERS_WRITER{{env_suffix}};
GRANT ROLE ORDERS_WRITER{{env_suffix}} TO ROLE ORDERS_ADMIN{{env_suffix}};
GRANT ROLE ORDERS_ADMIN{{env_suffix}} TO ROLE SYSADMIN;

-- =============================================================================
-- WAREHOUSE ACCESS (account roles only - database roles cannot hold WH grants)
-- =============================================================================

GRANT USAGE ON WAREHOUSE ORDERS_WH{{env_suffix}} TO ROLE ORDERS_READER{{env_suffix}};
GRANT USAGE ON WAREHOUSE ORDERS_WH{{env_suffix}} TO ROLE ORDERS_WRITER{{env_suffix}};
GRANT USAGE ON WAREHOUSE ORDERS_WH{{env_suffix}} TO ROLE ORDERS_ADMIN{{env_suffix}};

-- =============================================================================
-- DATABASE + SCHEMA ACCESS
-- =============================================================================

GRANT USAGE ON DATABASE {{db}} TO ROLE ORDERS_READER{{env_suffix}};
GRANT USAGE ON DATABASE {{db}} TO ROLE ORDERS_WRITER{{env_suffix}};

-- =============================================================================
-- READER: SELECT on analytics (consumption layer) - using global macro
-- =============================================================================

{{ grant_schema_read(db, 'ANALYTICS', 'ORDERS_READER' ~ env_suffix) }}

-- =============================================================================
-- WRITER: INSERT/UPDATE/DELETE on RAW tables + SELECT on all
-- =============================================================================

{{ grant_schema_read(db, 'RAW', 'ORDERS_WRITER' ~ env_suffix) }}
{{ grant_schema_write(db, 'RAW', 'ORDERS_WRITER' ~ env_suffix) }}

-- =============================================================================
-- ADMIN: DDL privileges + stage access
-- =============================================================================

GRANT CREATE TABLE, CREATE VIEW, CREATE DYNAMIC TABLE ON SCHEMA {{db}}.RAW TO ROLE ORDERS_ADMIN{{env_suffix}};
GRANT CREATE TABLE, CREATE VIEW, CREATE DYNAMIC TABLE ON SCHEMA {{db}}.ANALYTICS TO ROLE ORDERS_ADMIN{{env_suffix}};

-- =============================================================================
-- TAGS (for governance and classification)
-- =============================================================================

DEFINE TAG {{db}}.RAW.PII
    COMMENT = 'Marks columns containing Personally Identifiable Information';

DEFINE TAG {{db}}.RAW.SENSITIVITY_LEVEL
    COMMENT = 'Data sensitivity classification: LOW, MEDIUM, HIGH, CRITICAL';

DEFINE TAG {{db}}.RAW.COST_CENTER
    COMMENT = 'Maps objects to business cost center for chargeback';
