with requests as (

    select distinct
        coalesce(complaint_type, 'UNKNOWN') as complaint_type,
        coalesce(descriptor, '')            as descriptor
    from {{ ref('stg_nyc311__service_requests') }}

)

select
    md5(complaint_type || '|' || descriptor) as complaint_key,
    complaint_type,
    nullif(descriptor, '')                   as descriptor
from requests