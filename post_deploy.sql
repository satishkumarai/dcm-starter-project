-- Post-deployment companion script for objects not manageable via DEFINE
--
-- IMPORTANT: This file does NOT support Jinja templating.
-- Run with: snow sql -f post_deploy.sql
--
-- Only objects that CANNOT be managed via DEFINE belong here:
--   - Integrations (API, storage, notification)
--   - Account/user-level policy assignments (ALTER ACCOUNT/USER SET ...)
--   - Cloud-side event notification configuration
--
-- NOTE: External stages, network rules, and network policies ARE supported
-- by DEFINE as of the August 7, 2026 GA release. Prefer DEFINE STAGE (with URL),
-- DEFINE NETWORK RULE, and DEFINE NETWORK POLICY in your definitions/ files.
--
-- Streams are supported as a Preview feature (DEFINE STREAM).
-- =============================================================================

-- =============================================================================
-- NOTIFICATION INTEGRATION (requires ACCOUNTADMIN - not supported by DEFINE)
-- =============================================================================

-- USE ROLE ACCOUNTADMIN;
-- CREATE NOTIFICATION INTEGRATION IF NOT EXISTS ORDERS_EMAIL_INTEGRATION
--     TYPE = EMAIL
--     ENABLED = TRUE
--     ALLOWED_RECIPIENTS = ('oncall@yourcompany.com');

-- =============================================================================
-- ACCOUNT-LEVEL POLICY ASSIGNMENT (cannot be done via DEFINE)
-- =============================================================================

-- ALTER ACCOUNT SET NETWORK_POLICY = 'ORDERS_NETWORK_POLICY_DEV';

-- =============================================================================
-- EXAMPLE: Streams (Preview - can also use DEFINE STREAM in definitions/)
-- =============================================================================

-- DEFINE STREAM is available as a Preview feature. You can either:
-- (a) Use DEFINE STREAM in sources/definitions/ (recommended if Preview is acceptable)
-- (b) Or manage streams here as companion SQL (if you want GA-only in definitions/)

-- CREATE OR REPLACE STREAM ORDERS_DB_DEV.RAW.ORDERS_STREAM
--     ON TABLE ORDERS_DB_DEV.RAW.ORDERS
--     SHOW_INITIAL_ROWS = TRUE
--     COMMENT = 'CDC stream on orders table for real-time processing';
