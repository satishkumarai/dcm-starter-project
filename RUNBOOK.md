# DCM Project Operational Runbook

Production operations guide for the Order Management DCM project.

## Quick Reference Commands

```bash
# Plan (dry-run, read-only)
snow dcm plan --target DEV
snow dcm plan --target PROD

# Plan only changed definitions (faster during development)
snow dcm plan --target DEV --delta

# Deploy with alias
snow dcm deploy --target DEV --alias "release-$(date +%Y%m%d)"
snow dcm deploy --target PROD --alias "release-v1.x.x"

# Test data quality expectations
snow dcm test --target DEV
snow dcm test --target PROD

# Preview data from a dynamic table before deploying changes
snow dcm preview ORDERS_DB_DEV.ANALYTICS.ORDER_SUMMARY --target DEV --limit 20
snow dcm preview ORDERS_DB_DEV.ANALYTICS.DAILY_REVENUE --target DEV --limit 50
```

## Verification After Deployment

### Show managed entities

```sql
-- List all objects managed by the DEV project
SHOW ENTITIES IN DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT;

-- Filter to specific object types
SHOW ENTITIES IN DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT
  ->> SELECT * FROM $1 WHERE "object_type" = 'DYNAMIC_TABLE';

-- List all managed grants
SHOW GRANTS IN DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT;

-- Show future grants (will be applied on next deploy)
SHOW FUTURE GRANTS IN DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT;
```

### Describe project (latest deployment info)

```sql
DESCRIBE DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT;
DESCRIBE DCM PROJECT ORDERS_DB_PROD.PROJECTS.ORDERS_PROJECT;
```

### View deployment artifacts

```sql
-- List all deployments
SHOW DEPLOYMENTS IN DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT;

-- List files in a specific deployment
LIST 'snow://project/ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT/deployments/DEPLOYMENT$1/';
```

## Deployment History Audit

```sql
-- Query deployment history (last 12 months)
SELECT
    DEPLOYMENT_NAME,
    DEPLOYMENT_ALIAS,
    STATUS,
    STARTED_AT,
    COMPLETED_AT,
    DATEDIFF('second', STARTED_AT, COMPLETED_AT) AS DURATION_SECONDS,
    ENTITIES_CREATED,
    ENTITIES_ALTERED,
    ENTITIES_DROPPED,
    ERROR_MESSAGE
FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
    project_name => 'ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT',
    result_limit => 50
))
ORDER BY STARTED_AT DESC;

-- Compare DEV and PROD deployment history
SELECT 'DEV' AS env, DEPLOYMENT_ALIAS, STATUS, STARTED_AT, ENTITIES_CREATED, ENTITIES_ALTERED, ENTITIES_DROPPED
FROM TABLE(ORDERS_DB_DEV.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
    project_name => 'ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT', result_limit => 10))
UNION ALL
SELECT 'PROD' AS env, DEPLOYMENT_ALIAS, STATUS, STARTED_AT, ENTITIES_CREATED, ENTITIES_ALTERED, ENTITIES_DROPPED
FROM TABLE(ORDERS_DB_PROD.INFORMATION_SCHEMA.DCM_DEPLOYMENT_HISTORY(
    project_name => 'ORDERS_DB_PROD.PROJECTS.ORDERS_PROJECT', result_limit => 10))
ORDER BY STARTED_AT DESC;
```

## PREVIEW Command (Validate Before Deploy)

Use PREVIEW to check transformation output before deploying changes:

```bash
# Preview dynamic table output (renders Jinja, runs SELECT, returns sample)
snow dcm preview ORDERS_DB_DEV.ANALYTICS.ORDER_SUMMARY --target DEV --limit 20

# Preview with SQL (more control)
```

```sql
-- SQL equivalent
EXECUTE DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT
    PREVIEW ORDERS_DB_DEV.ANALYTICS.DAILY_REVENUE
    USING CONFIGURATION DEV
    FROM 'snow://workspace/USER$.PUBLIC.DEFAULT$/versions/live/dcm-starter-project'
    LIMIT 100;
```

**When to use PREVIEW:**
- After modifying a dynamic table's SELECT body
- After changing upstream table schemas that feed dynamic tables
- Before deploying JOIN logic changes to validate output shape
- To verify Jinja variable substitution in complex queries

**Limitations:**
- Requires data in source tables
- Does not run tasks or CREATE TABLE AS SELECT
- Must use fully qualified name (no Jinja variables in object name)

## Development Workflow with PLAN DELTA

During active development, use `--delta` for faster feedback:

```bash
# 1. Edit a definition file
vim sources/definitions/analytics.sql

# 2. Quick validation of just your changes (seconds, not minutes)
snow dcm plan --target DEV --delta

# 3. Once satisfied, run full plan before deploying
snow dcm plan --target DEV

# 4. Deploy
snow dcm deploy --target DEV --alias "feature-xyz"

# 5. Test expectations
snow dcm test --target DEV
```

**PLAN DELTA limitations:**
- Only evaluates changed definitions + downstream dependencies
- Does NOT detect external changes (objects modified outside DCM)
- Always run full PLAN before final deployment

## Multi-Environment Promotion (DEV → STAGING → PROD)

To extend this project to 3 environments, add a STAGING target to manifest.yml:

```yaml
targets:
  DEV:
    account_identifier: TFAZLOK-TN80116
    project_name: 'ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT'
    project_owner: ACCOUNTADMIN
    templating_config: 'DEV'
  STAGING:
    account_identifier: TFAZLOK-TN80116
    project_name: 'ORDERS_DB_STG.PROJECTS.ORDERS_PROJECT'
    project_owner: DCM_STAGE_DEPLOYER
    templating_config: 'STAGING'
  PROD:
    account_identifier: TFAZLOK-TN80116
    project_name: 'ORDERS_DB_PROD.PROJECTS.ORDERS_PROJECT'
    project_owner: DCM_PROD_DEPLOYER
    templating_config: 'PROD'

templating:
  configurations:
    STAGING:
      db: 'ORDERS_DB_STG'
      env_suffix: '_STG'
      env: 'STAGING'
      wh_size: 'XSMALL'
      dq_max_null_pct: 0
      dq_max_duplicate_emails: 0
      dq_max_invalid_emails: 0
```

**Progressive approval workflow:**

```
PR opened → PLAN DEV (auto)
PR merged → Deploy DEV → Test DEV
  ↓ (auto if tests pass)
Deploy STAGING → Test STAGING → Load production-like data → Test again
  ↓ (manual approval via GitHub environment protection)
Deploy PROD → Test PROD
```

**Setup:**
```bash
snow sql -q "CREATE DATABASE IF NOT EXISTS ORDERS_DB_STG"
snow sql -q "CREATE SCHEMA IF NOT EXISTS ORDERS_DB_STG.PROJECTS"
snow dcm create ORDERS_DB_STG.PROJECTS.ORDERS_PROJECT
snow dcm deploy --target STAGING --alias "initial"
snow dcm test --target STAGING
```

## Troubleshooting

### Secondary roles issue
DCM always executes with primary role only. Test manually:
```sql
USE SECONDARY ROLES NONE;
-- Now run the failing DDL to reproduce
```

### Privilege errors
```sql
-- Check what role owns the project
DESCRIBE DCM PROJECT ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT;

-- Verify role hierarchy
SHOW GRANTS TO ROLE ACCOUNTADMIN;
```

### Detach an object from DCM management
```sql
-- Remove object from DCM tracking (object stays, just unmanaged)
ALTER TABLE ORDERS_DB_DEV.RAW.CUSTOMERS UNSET DCM PROJECT;
-- Then remove the DEFINE statement from your definitions before next deploy
```

### Purge a dev/sandbox project
```bash
# WARNING: Destructive! Drops ALL managed objects
snow dcm purge ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT --alias "cleanup"
snow dcm drop ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT
```

## GA-Supported Object Types Reference

### Infrastructure
| Type | Keyword | Example |
|------|---------|---------|
| Database | `DEFINE DATABASE` | `DEFINE DATABASE my_db;` |
| Schema | `DEFINE SCHEMA` | `DEFINE SCHEMA my_db.my_schema;` |
| Warehouse | `DEFINE WAREHOUSE` | `DEFINE WAREHOUSE my_wh WITH warehouse_size='SMALL';` |
| Internal Stage | `DEFINE STAGE` | `DEFINE STAGE my_db.s.stg DIRECTORY=(ENABLE=TRUE);` |
| External Stage | `DEFINE STAGE` | `DEFINE STAGE my_db.s.stg URL='s3://bucket/';` |
| File Format | `DEFINE FILE FORMAT` | `DEFINE FILE FORMAT my_db.s.ff TYPE='CSV';` |
| Sequence | `DEFINE SEQUENCE` | `DEFINE SEQUENCE my_db.s.seq START=1 INCREMENT=1;` |

### Data Pipeline
| Type | Keyword | Example |
|------|---------|---------|
| Table | `DEFINE TABLE` | `DEFINE TABLE my_db.s.t (id NUMBER) CHANGE_TRACKING=TRUE;` |
| Dynamic Table | `DEFINE DYNAMIC TABLE` | `DEFINE DYNAMIC TABLE my_db.s.dt WAREHOUSE='wh' TARGET_LAG='10 minutes' AS SELECT ...;` |
| View | `DEFINE VIEW` | `DEFINE VIEW my_db.s.v AS SELECT ...;` |
| Task | `DEFINE TASK` | `DEFINE TASK my_db.s.tsk WAREHOUSE='wh' SCHEDULE='60 MINUTE' SUSPENDED AS ...;` |
| Alert | `DEFINE ALERT` | `DEFINE ALERT my_db.s.alrt WAREHOUSE='wh' SCHEDULE='30 MINUTES' SUSPENDED IF(...) THEN ...;` |

### Code
| Type | Keyword | Example |
|------|---------|---------|
| SQL Function | `DEFINE FUNCTION` | `DEFINE FUNCTION my_db.s.f(x NUMBER) RETURNS NUMBER AS 'x*2';` |
| Procedure | `DEFINE PROCEDURE` | `DEFINE PROCEDURE my_db.s.p() RETURNS VARCHAR LANGUAGE SQL AS 'BEGIN ... END';` |
| Data Metric Function | `DEFINE DATA METRIC FUNCTION` | `DEFINE DATA METRIC FUNCTION my_db.s.dmf(T TABLE(C VARCHAR)) RETURNS NUMBER AS $$ ... $$;` |

### Security & Governance
| Type | Keyword | Example |
|------|---------|---------|
| Account Role | `DEFINE ROLE` | `DEFINE ROLE my_role;` |
| Database Role | `DEFINE DATABASE ROLE` | `DEFINE DATABASE ROLE my_db.my_role;` |
| Tag | `DEFINE TAG` | `DEFINE TAG my_db.s.my_tag;` |
| Auth Policy | `DEFINE AUTHENTICATION POLICY` | `DEFINE AUTHENTICATION POLICY my_db.s.pol ...;` |
| Network Rule | `DEFINE NETWORK RULE` | `DEFINE NETWORK RULE my_db.s.nr TYPE=HOST_PORT MODE=EGRESS ...;` |
| Network Policy | `DEFINE NETWORK POLICY` | `DEFINE NETWORK POLICY my_db.s.np ALLOWED_NETWORK_RULE_LIST=(...);` |

### Grants & Attachments
| Type | Syntax | Example |
|------|--------|---------|
| Grant | `GRANT ... TO ROLE ...` | `GRANT SELECT ON ALL TABLES IN SCHEMA my_db.s TO ROLE r;` |
| Ownership | `GRANT OWNERSHIP ...` | `GRANT OWNERSHIP ON TABLE my_db.s.t TO ROLE r;` |
| DMF Attachment | `ATTACH DATA METRIC FUNCTION` | `ATTACH DATA METRIC FUNCTION ... TO TABLE ... EXPECTATION ...;` |

### Preview Features (available but not GA)
| Type | Keyword |
|------|---------|
| Pipe | `DEFINE PIPE` |
| Stream | `DEFINE STREAM` |
| Masking Policy | `DEFINE MASKING POLICY` |
| Row Access Policy | `DEFINE ROW ACCESS POLICY` |
| Share | `DEFINE SHARE` |
| Tag Attachment | `ATTACH TAG` |
| Inherited Grants | `GRANT INHERITED ...` |
| Container MANAGE GRANTS | `GRANT MANAGE GRANTS ON ...` |
