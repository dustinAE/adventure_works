WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'reseller',
            'resellers'
        ) }}
)
SELECT
    TRIM(reseller_code) AS reseller_code,
    TRIM(reseller_name) AS reseller_name,
    TRIM(business_type) AS business_type,
    TRIM(territory_code) AS territory_code,
    territory_effective_from,
    joined_date,
    updated_at,
    _loaded_at
FROM
    source
