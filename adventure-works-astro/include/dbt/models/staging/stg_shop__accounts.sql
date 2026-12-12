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
    LOWER(TRIM(email)) AS email,
    TRIM(display_name) AS display_name,
    TRIM(crm_customer_code) AS crm_customer_code,
    TRIM(account_status) AS account_status,
    created_at,
    updated_at,
    _loaded_at
FROM
    source
