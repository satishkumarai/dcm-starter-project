-- Alert definitions for pipeline monitoring

-- =============================================================================
-- ALERT: Stale orders detection
-- Fires when orders are stuck in PENDING status for more than 4 hours
-- =============================================================================

DEFINE ALERT {{db}}.RAW.ALERT_STALE_ORDERS
    WAREHOUSE = ORDERS_WH{{env_suffix}}
    SCHEDULE = '30 MINUTES'
    SUSPENDED
    IF (EXISTS (
        SELECT 1
        FROM {{db}}.RAW.ORDERS
        WHERE STATUS = 'PENDING'
          AND CREATED_AT < DATEADD('hour', -4, CURRENT_TIMESTAMP())
        LIMIT 1
    ))
    THEN
        INSERT INTO {{db}}.RAW.PIPELINE_LOG (TASK_NAME, STATUS, STARTED_AT, ERROR_MESSAGE)
        VALUES (
            'ALERT_STALE_ORDERS',
            'ALERT_FIRED',
            CURRENT_TIMESTAMP(),
            'Orders stuck in PENDING for over 4 hours detected'
        );

-- =============================================================================
-- ALERT: Pipeline failure detection
-- Fires when the load pipeline hasn't run successfully in 6 hours
-- =============================================================================

DEFINE ALERT {{db}}.RAW.ALERT_PIPELINE_STALE
    WAREHOUSE = ORDERS_WH{{env_suffix}}
    SCHEDULE = 'USING CRON 0 */3 * * * UTC'
    SUSPENDED
    IF (EXISTS (
        SELECT 1
        FROM {{db}}.RAW.PIPELINE_LOG
        WHERE TASK_NAME = 'TSK_LOAD_ROOT'
          AND STATUS = 'STARTED'
        HAVING MAX(STARTED_AT) < DATEADD('hour', -6, CURRENT_TIMESTAMP())
    ))
    THEN
        INSERT INTO {{db}}.RAW.PIPELINE_LOG (TASK_NAME, STATUS, STARTED_AT, ERROR_MESSAGE)
        VALUES (
            'ALERT_PIPELINE_STALE',
            'ALERT_FIRED',
            CURRENT_TIMESTAMP(),
            'Pipeline has not run successfully in the last 6 hours'
        );
