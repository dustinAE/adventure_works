WITH raw_territories AS (
    SELECT 
        cast (sales_territory_key as bigint) AS sales_territory_key,
        cast (region as varchar) AS region,
        cast (country as varchar) AS country,
        cast (continent as varchar) AS continent,
        _DLT_LOAD_ID,
        _DLT_ID
    FROM {{ source('sqlserver', 'TERRITORIES') }}
)

SELECT 
    sales_territory_key,
    region,
    country,
    continent,
    _DLT_LOAD_ID,
    _DLT_ID
FROM raw_territories

