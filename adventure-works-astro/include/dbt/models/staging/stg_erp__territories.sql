WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'erp',
            'territories'
        ) }}
)
SELECT
    sales_territory_key,
    TRIM(territory_code) AS territory_code,
    TRIM(region) AS region,
    TRIM(country) AS country,
    TRIM(continent) AS continent,
    UPPER(TRIM(currency_code)) AS currency_code,
    _loaded_at
FROM
    source
