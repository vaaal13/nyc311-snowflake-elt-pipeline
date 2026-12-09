with requests as (

    select
        agency_code,
        agency_name,
        source_updated_at
    from {{ ref('stg_nyc311__service_requests') }}

)

select
    md5(agency_code)                        as agency_key,
    agency_code,
    max_by(agency_name, source_updated_at)  as agency_name
from requests
group by agency_code