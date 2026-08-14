# DCM Starter Project: Order Management Platform

A production-ready Snowflake DCM (Database Change Management) project implementing an order management system with declarative infrastructure-as-code.

## Architecture

```
┌──────────────────────────────────────────────────────────────────────┐
│ ORDERS_DB_{DEV|PROD}                                                 │
│                                                                      │
│  ┌─────────────────────────────────┐                                 │
│  │ RAW SCHEMA                      │                                 │
│  │  CUSTOMERS | PRODUCTS           │                                 │
│  │  ORDERS    | ORDER_ITEMS        │                                 │
│  │  STAGES    | FILE FORMATS       │                                 │
│  └──────────────┬──────────────────┘                                 │
│                 │ (Dynamic Tables)                                    │
│                 ▼                                                     │
│  ┌─────────────────────────────────┐                                 │
│  │ ANALYTICS SCHEMA                │                                 │
│  │  ORDER_SUMMARY  (lag ≤ 10 min)  │                                 │
│  │  DAILY_REVENUE  (lag ≤ 30 min)  │                                 │
│  │  TOP_CUSTOMERS  (view)          │                                 │
│  │  REVENUE_DASHBOARD (view)       │                                 │
│  └─────────────────────────────────┘                                 │
│                                                                      │
│  ┌──────────────┐ ┌──────────────┐ ┌──────────────────────────────┐ │
│  │ PIPELINE     │ │ SECURITY     │ │ DATA QUALITY                 │ │
│  │ 4 Tasks(DAG) │ │ 3 Roles      │ │ 9 Expectations (DEV)         │ │
│  │ 2 Alerts     │ │ 3 Tags       │ │ 13 Expectations (PROD)       │ │
│  └──────────────┘ └──────────────┘ └──────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────────┘
```

## Project Structure

```
dcm-starter-project/
├── manifest.yml                      # Project configuration + targets
├── post_deploy.sql                   # Objects not supported by DEFINE
├── .github/
│   └── workflows/
│       └── dcm-deploy.yml            # CI/CD pipeline
└── sources/
    ├── definitions/
    │   ├── infrastructure.sql        # Schemas, warehouse, stages, file formats, sequences
    │   ├── tables.sql                # Raw tables (customers, products, orders, order_items)
    │   ├── analytics.sql             # Dynamic tables (order_summary, daily_revenue)
    │   ├── views.sql                 # Consumption views (top_customers, revenue_dashboard)
    │   ├── tasks.sql                 # Data loading DAG (root + 3 children)
    │   ├── alerts.sql                # Pipeline monitoring (stale orders, pipeline health)
    │   ├── access.sql                # 3-tier RBAC (reader, writer, admin) + tags
    │   └── expectations.sql          # Data quality DMFs + expectations
    └── macros/
        └── common.sql                # Shared Jinja macros
```

## Object Count (verified via `snow dcm deploy`)

| Category | Objects |
|----------|---------|
| Schemas | 2 |
| Warehouse | 1 |
| Sequences | 2 |
| File Formats | 3 |
| Internal Stages | 2 |
| Tables | 5 |
| Dynamic Tables | 2 |
| Views | 2 |
| Tasks | 4 (DAG) |
| Alerts | 2 |
| Roles | 3 |
| Tags | 3 |
| Custom DMFs | 1 |
| Expectations | 9 (DEV) / 13 (PROD) |
| Grants + Role Alters | 15+ |
| **Total deployed** | **34 entities** |

## Quick Start

### Prerequisites

- Snowflake CLI >= 3.17 (`pip install snowflake-cli`)
- A Snowflake account with SYSADMIN privileges
- Connection configured (`snow connection add`)

### Setup (5 minutes)

```bash
# 1. Clone the repo
git clone <this-repo>
cd dcm-starter-project

# 2. Create parent database and schema (DCM cannot define its own parents)
snow sql -q "CREATE DATABASE IF NOT EXISTS ORDERS_DB_DEV"
snow sql -q "CREATE SCHEMA IF NOT EXISTS ORDERS_DB_DEV.PROJECTS"

# 3. Register the DCM project
snow dcm create ORDERS_DB_DEV.PROJECTS.ORDERS_PROJECT

# 4. See what will be created (safe - read only)
snow dcm plan --target DEV

# 5. Deploy
snow dcm deploy --target DEV --alias "initial_setup"

# 6. Validate data quality expectations
snow dcm test --target DEV
```

### Promoting to Production

```bash
# Create PROD parent containers
snow sql -q "CREATE DATABASE IF NOT EXISTS ORDERS_DB_PROD"
snow sql -q "CREATE SCHEMA IF NOT EXISTS ORDERS_DB_PROD.PROJECTS"
snow dcm create ORDERS_DB_PROD.PROJECTS.ORDERS_PROJECT

# Plan + deploy
snow dcm plan --target PROD
snow dcm deploy --target PROD --alias "release-v1.0.0"

# Run post-deploy companion script (streams, external stages)
snow sql -f post_deploy.sql

# Validate
snow dcm test --target PROD
```

## Environments

| Variable | DEV | PROD |
|----------|-----|------|
| `{{db}}` | ORDERS_DB_DEV | ORDERS_DB_PROD |
| `{{env_suffix}}` | _DEV | _PROD |
| `{{env}}` | DEV | PROD |
| `{{wh_size}}` | XSMALL | SMALL |

The `--target` flag selects which configuration to apply. Same codebase, different environments.

## Key Patterns

### Declarative Infrastructure
```sql
-- DEFINE instead of CREATE = idempotent, tracked, auto-dependency-resolved
DEFINE TABLE {{db}}.RAW.ORDERS (
    ORDER_ID NUMBER NOT NULL,
    ...
) CHANGE_TRACKING = TRUE;
```

### Dynamic Tables (Pipelines as Code)
```sql
DEFINE DYNAMIC TABLE {{db}}.ANALYTICS.DAILY_REVENUE
WAREHOUSE = 'ORDERS_WH{{env_suffix}}'
TARGET_LAG = '30 minutes'
AS SELECT ... ;
```

### Data Quality Gates
```sql
ATTACH DATA METRIC FUNCTION SNOWFLAKE.CORE.NULL_COUNT
    TO TABLE {{db}}.RAW.CUSTOMERS ON (EMAIL)
    EXPECTATION NO_NULL_EMAILS (value = 0);
```

### RBAC as Code
```sql
DEFINE ROLE ORDERS_READER{{env_suffix}};
GRANT SELECT ON ALL TABLES IN SCHEMA {{db}}.ANALYTICS
    TO ROLE ORDERS_READER{{env_suffix}};
```

## CI/CD Workflow

```
PR opened → Lint + Plan (DEV) → Post plan as comment → Block if DROPs
PR merged → Deploy DEV → Test DEV → Deploy PROD → Test PROD
```

See `.github/workflows/dcm-deploy.yml` for the full pipeline.

## What DCM Supports vs Companion Scripts

**GA entity types (DEFINE):**

| Category | Object Types |
|----------|-------------|
| Infrastructure | Database, Schema, Warehouse, Internal Stage, External Stage, File Format, Sequence |
| Data | Table, Dynamic Table, View |
| Orchestration | Task (with DAG + target state), Alert (with target state) |
| Code | Functions (SQL/Java/JS/Python/Scala), Procedures, Data Metric Functions |
| Security | Role, Database Role, Tag, Authentication Policy, Network Rule, Network Policy |
| Grants | GRANT, OWNERSHIP grants |
| Attachments | ATTACH Data Metric Function (with EXPECTATION) |

**Preview entity types (available but not GA):**

| Object Type | Notes |
|-------------|-------|
| Pipe | Immutable body after creation |
| Stream | Immutable after creation (except COMMENT) |
| Masking Policy | Cannot attach to columns via DCM yet |
| Row Access Policy | Cannot attach to tables via DCM yet |
| Share | Consumer account assignment done outside DCM |
| ATTACH TAG | Assign tags to objects declaratively |
| Inherited Grants | `GRANT INHERITED ... ON ALL ... IN ...` |
| Container-level MANAGE GRANTS | Delegate grant admin for DB/schema |

**Companion scripts (manual SQL required):**

| Object | Why |
|--------|-----|
| Integrations (API, storage, notification) | Not supported by DEFINE |
| External event notifications (S3/Azure/GCS) | Cloud-side configuration |
| Account/user-level policy assignments | `ALTER ACCOUNT/USER SET ...` outside DCM |

> **Note:** `snow dcm test` is a Preview feature (available to all accounts but not GA).
> External stages, network rules, and network policies are all GA-supported DEFINE types.

## Documentation

- Snowflake DCM Projects: search `DCM Projects` in [docs.snowflake.com](https://docs.snowflake.com)
- GA Release Notes: August 7, 2026
- CLI Reference: `snow dcm --help` for all available commands
- Supported Object Types: 21+ GA entity types, 8 in Preview (see table above)

---

## Notice & Attribution

© 2026 **Satish Kumar — Snowflake Chronicles**

Code, SQL, and configuration are licensed under the **Apache License 2.0**. Documentation and other original content are licensed under **CC BY 4.0**, unless otherwise stated.

If you reuse or substantially adapt this work, please retain the applicable license notices and credit:
**Satish Kumar — Snowflake Chronicles**

🔗 **Article:** [Snowflake Chronicles on Medium](https://snowflakechronicles.medium.com/)
👤 **Author:** [Satish Kumar — LinkedIn](https://www.linkedin.com/in/satishkumar-snowflake/)

See [`NOTICE.md`](NOTICE.md) for full attribution and reuse details.
