{{
    config(
        materialized='incremental',
        unique_key='request_id',
        incremental_strategy='merge',
        on_schema_change='append_new_columns'
    )
}}

with source as (

    select
        record,
        _source_file,
        _loaded_at
    from {{ source('nyc311', 'service_requests') }}

    {% if is_incremental() %}
    where _loaded_at > (select max(_loaded_at) from {{ this }})
    {% endif %}

),

renamed as (

    select
        record:unique_key::string                           as request_id,
        record:created_date::timestamp_ntz                  as created_at,
        record:closed_date::timestamp_ntz                   as closed_at,
        record:due_date::timestamp_ntz                      as due_at,
        record:resolution_action_updated_date::timestamp_ntz as resolution_updated_at,
        record:agency::string                               as agency_code,
        record:agency_name::string                          as agency_name,
        record:complaint_type::string                       as complaint_type,
        record:descriptor::string                           as descriptor,
        record:status::string                               as status,
        record:resolution_description::string               as resolution_description,
        record:open_data_channel_type::string               as channel,
        upper(record:borough::string)                       as borough,
        record:incident_zip::string                         as zip_code,
        record:city::string                                 as city,
        record:community_board::string                      as community_board,
        record:location_type::string                        as location_type,
        record:address_type::string                         as address_type,
        record:latitude::float                              as latitude,
        record:longitude::float                             as longitude,
        record[':updated_at']::timestamp_tz                 as source_updated_at,
        _source_file,
        _loaded_at
    from source

),

deduplicated as (

    select *
    from renamed
    qualify row_number() over (
        partition by request_id
        order by source_updated_at desc, _loaded_at desc
    ) = 1

)

select * from deduplicated