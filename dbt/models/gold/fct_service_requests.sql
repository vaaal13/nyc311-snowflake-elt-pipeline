with requests as (

    select * from {{ ref('stg_nyc311__service_requests') }}

)

select
    request_id,
    md5(agency_code)                                                              as agency_key,
    md5(coalesce(complaint_type, 'UNKNOWN') || '|' || coalesce(descriptor, ''))  as complaint_key,
    md5(coalesce(borough, 'UNSPECIFIED') || '|' || coalesce(zip_code, ''))       as location_key,
    created_at::date                                                              as created_date,
    closed_at::date                                                               as closed_date,
    created_at,
    closed_at,
    status,
    closed_at is not null                                                         as is_closed,
    case
        when closed_at >= created_at
            then datediff('minute', created_at, closed_at) / 60.0
    end                                                                           as resolution_hours,
    channel,
    latitude,
    longitude,
    source_updated_at
from requests