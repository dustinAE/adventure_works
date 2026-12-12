WITH source AS (
    SELECT
        *
    FROM
        "lab"."ref"."calendar"
)
SELECT
    calendar_date,
    _loaded_at
FROM
    source