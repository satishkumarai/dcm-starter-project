-- Shared Jinja macros for the order management DCM project

{# Macro: Grant read access on a schema to a role #}
{% macro grant_schema_read(db, schema, role) %}
    GRANT USAGE ON SCHEMA {{db}}.{{schema}} TO ROLE {{role}};
    GRANT SELECT ON ALL TABLES IN SCHEMA {{db}}.{{schema}} TO ROLE {{role}};
    GRANT SELECT ON ALL VIEWS IN SCHEMA {{db}}.{{schema}} TO ROLE {{role}};
    GRANT SELECT ON ALL DYNAMIC TABLES IN SCHEMA {{db}}.{{schema}} TO ROLE {{role}};
{% endmacro %}

{# Macro: Grant write access on a schema to a role #}
{% macro grant_schema_write(db, schema, role) %}
    GRANT INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA {{db}}.{{schema}} TO ROLE {{role}};
{% endmacro %}

{# Macro: Standard table with audit columns #}
{% macro audit_columns() %}
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
{% endmacro %}
