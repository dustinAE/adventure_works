WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'ref',
            'fx_rates'
        ) }}
)
SELECT
    rate_date,
    UPPER(TRIM(base_currency)) AS base_currency,
    UPPER(TRIM(quote_currency)) AS quote_currency,
    units_per_usd,
    _loaded_at
FROM
    source
