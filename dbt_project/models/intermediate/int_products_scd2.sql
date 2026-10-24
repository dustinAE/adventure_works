{{ config(
    materialized='incremental',
    incremental_strategy='merge',
    unique_key='product_scd_key',
    merge_update_columns = ['valid_to', 'is_current'],
    schema='intermediate'
) }}

{% set cols = ['product_subcategory_key','product_sku','product_name','model_name',
               'product_description','product_color','product_size','product_style',
               'product_cost','product_price'] %}

with src as (
    select 
        product_key,
        {{ cols | join(', ') }},
        _dlt_load_id,
        _loaded_at,
        md5(concat_ws('||'
            
        ))
    from {{ ref('stg_sqlserver__products') }}

)









