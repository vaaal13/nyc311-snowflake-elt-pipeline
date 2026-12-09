with requests as (

    select
        f.created_date,
        l.borough,
        c.complaint_type,
        f.is_closed,
        f.resolution_hours
    from {{ ref('fct_service_requests') }} as f
    inner join {{ ref('dim_location') }} as l
        on f.location_key = l.location_key
    inner join {{ ref('dim_complaint') }} as c
        on f.complaint_key = c.complaint_key

),

daily as (

    select
        created_date,
        borough,
        count(*)                                  as requests_created,
        count_if(is_closed)                       as requests_closed,
        count_if(complaint_type ilike 'HEAT%')    as heat_requests,
        count_if(complaint_type ilike 'NOISE%')   as noise_requests,
        avg(resolution_hours)                     as avg_resolution_hours,
        median(resolution_hours)                  as median_resolution_hours
    from requests
    group by created_date, borough

),

weather as (

    select * from {{ ref('stg_weather__daily_weather') }}

)

select
    daily.borough || '|' || to_char(daily.created_date, 'YYYY-MM-DD') as daily_borough_id,
    daily.created_date,
    daily.borough,
    daily.requests_created,
    daily.requests_closed,
    daily.heat_requests,
    daily.noise_requests,
    daily.avg_resolution_hours,
    daily.median_resolution_hours,
    weather.temperature_mean_c,
    weather.temperature_min_c,
    weather.temperature_max_c,
    weather.precipitation_mm,
    weather.snowfall_cm
from daily
left join weather
    on daily.created_date = weather.weather_date
    and daily.borough = weather.borough