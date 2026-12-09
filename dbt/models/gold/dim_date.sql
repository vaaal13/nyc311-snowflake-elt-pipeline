with spine as (

    select
        dateadd(day, row_number() over (order by seq4()) - 1, '2020-01-01'::date) as date_day
    from table(generator(rowcount => 4018))

)

select
    date_day,
    year(date_day)                      as year_number,
    quarter(date_day)                   as quarter_number,
    month(date_day)                     as month_number,
    monthname(date_day)                 as month_name,
    date_trunc('month', date_day)::date as month_start,
    date_trunc('week', date_day)::date  as week_start,
    dayofweekiso(date_day)              as day_of_week,
    dayname(date_day)                   as day_name,
    dayofweekiso(date_day) in (6, 7)    as is_weekend
from spine