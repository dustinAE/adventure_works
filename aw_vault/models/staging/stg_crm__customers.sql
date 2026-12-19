{#-
  Chỉ đưa vào các batch MỚI: _loaded_at > max(load_datetime) đã có trong sat_customer_status.
  automate_dv.sat giả định staging chỉ chứa batch mới; nếu đưa cả lịch sử, bản cũ hơn bản mới nhất
  bị coi là "thay đổi" và chèn lại mỗi lần chạy → trùng (hash key, load_datetime).

  - Không dùng ref() vì sat phụ thuộc staging này → vòng lặp DAG; đọc bảng qua adapter.get_relation.
  - Mốc được tính lúc compile và "đóng băng" vào view, nên hub/link/sat chạy cùng lượt đều thấy cùng mốc.
  - Lần đầu (sat chưa tồn tại) hoặc --full-refresh: không lọc, lấy toàn bộ lịch sử.
-#}
{%- set watermark = none -%}
{%- if execute and not flags.FULL_REFRESH -%}
    {%- set sat = adapter.get_relation(
            database=this.database,
            schema=generate_schema_name('raw_vault', none),
            identifier='sat_customer_status') -%}
    {%- if sat is not none -%}
        {%- set watermark = run_query('select max(load_datetime) from ' ~ sat).columns[0].values()[0] -%}
    {%- endif -%}
{%- endif -%}

{#- Sự cố P2 (ngày 8): CRM đổi tên email -> email_address cho cả bảng. Staging giữ tên chuẩn là `email`. -#}
{%- set email_col = 'email' -%}
{%- if execute  -%}
    {%- set src_cols = adapter.get_columns_in_relation(source('crm', 'customers')) 
                        | map(attribute='name') | map('lower') | list -%}

    {%- if 'email_address' in src_cols -%}
        {%- set email_col = 'email_address' -%}
    {%- elif 'email' not in src_cols -%}
        {{ exceptions.raise_compiler_error("crm.customers không có cột email / email_address") }}
    {%- endif -%}
{%- endif -%}



with source as (
    select * from {{ source('crm', 'customers') }}
    {%- if watermark is not none %}
    where _loaded_at > cast('{{ watermark }}' as timestamp)
    {%- endif %}
),

renamed as (
    select
        trim(customer_code)              as customer_code,
        trim(title)                      as title,
        trim(first_name)                 as first_name,
        trim(last_name)                  as last_name,
        birth_date,
        marital_status,
        gender,
        {# lower(trim(email))               as email, #}
        lower(trim({{ email_col }}))     as email,

        annual_income,
        total_children,
        education_level,
        occupation,
        home_owner,
        created_at,
        updated_at,
        trim(territory_code)             as territory_code,
        
        _extract_date,
        _loaded_at
    from source
)

select * from renamed
