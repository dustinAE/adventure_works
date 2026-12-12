WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'ref',
            'calendar'
        ) }}
)
SELECT
    calendar_date,
    _loaded_at
FROM
    source
