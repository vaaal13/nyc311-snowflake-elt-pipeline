with source as (

    select
        record,
        _loaded_at
    from {{ source('weather', 'daily_weather') }}

),

parsed as (

    select
        upper(record:borough::string)                              as borough,
        record:weather_date::date                                  as weather_date,
        record:response:daily:temperature_2m_max[0]::float         as temperature_max_c,
        record:response:daily:temperature_2m_min[0]::float         as temperature_min_c,
        record:response:daily:temperature_2m_mean[0]::float        as temperature_mean_c,
        record:response:daily:precipitation_sum[0]::float          as precipitation_mm,
        record:response:daily:snowfall_sum[0]::float               as snowfall_cm,
        record:response:daily:wind_speed_10m_max[0]::float         as wind_speed_max_kmh,
        _loaded_at
    from source

),

deduplicated as (

    select
        borough || '|' || to_char(weather_date, 'YYYY-MM-DD') as weather_id,
        *
    from parsed
    qualify row_number() over (
        partition by borough, weather_date
        order by _loaded_at desc
    ) = 1

)

select * from deduplicated