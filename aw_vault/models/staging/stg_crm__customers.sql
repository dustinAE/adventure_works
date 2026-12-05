with source as (
    select * from {{ source('crm', 'customers') }}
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
        lower(trim(email))               as email,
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