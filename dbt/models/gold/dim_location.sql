with requests as (

    select distinct
        coalesce(borough, 'UNSPECIFIED') as borough,
        coalesce(zip_code, '')           as zip_code
    from {{ ref('stg_nyc311__service_requests') }}

)

select
    md5(borough || '|' || zip_code) as location_key,
    borough,
    nullif(zip_code, '')            as zip_code
from requests