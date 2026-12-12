WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'crm',
            'customer_addresses'
        ) }}
)
SELECT
    TRIM(customer_code) AS customer_code,
    LOWER(TRIM(address_type)) AS address_type,
    TRIM(address_line1) AS address_line1,
    TRIM(city) AS city,
    TRIM(state_province) AS state_province,
    TRIM(postal_code) AS postal_code,
    UPPER(TRIM(country_code)) AS country_code,
    _extract_date,
    _loaded_at
FROM
    source
