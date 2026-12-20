{%- set src_cols = [] -%}
{%- if execute -%}
    {%- set src_cols = adapter.get_columns_in_relation(source('shop','accounts')) 
                        | map(attribute='name') | map('lower') | list  -%}

{%- endif -%}

WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'shop',
            'accounts'
        ) }}
)
SELECT
    TRIM(web_account_id) AS web_account_id,
    {%- if 'merged_into_account_id' in src_cols  -%}
    TRIM(merged_into_account_id)
    {%- else -%}
    cast(null as varchar)
    {%- endif-%} as merged_into_account_id,
    LOWER(TRIM(email)) AS email,
    TRIM(display_name) AS display_name,
    TRIM(crm_customer_code) AS crm_customer_code,
    TRIM(account_status) AS account_status,
    created_at,
    updated_at,
    _loaded_at
FROM
    source
