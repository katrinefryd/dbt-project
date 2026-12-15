with pairs as (
    -- every product-market pair that sold at least once
    select distinct product_id, market_code
    from {{ ref('fct_sales') }}
),

monthly as (
    select month, product_id, market_code, sum(units) as net_units
    from {{ ref('fct_sales') }}
    group by month, product_id, market_code
),

-- full grid, so a month without sales is 0 instead of missing
grid as (
    select
        months.month,
        months.same_month_last_year,
        pairs.product_id,
        pairs.market_code,
        coalesce(monthly.net_units, 0) as net_units
    from {{ ref('dim_month') }} as months
    cross join pairs
    left join monthly
        on monthly.month = months.month
        and monthly.product_id = pairs.product_id
        and monthly.market_code = pairs.market_code
)

select
    current_year.month,
    current_year.product_id,
    current_year.market_code,
    current_year.net_units,
    last_year.net_units as net_units_last_year,
    current_year.net_units - last_year.net_units as units_change,
    (current_year.net_units - last_year.net_units) / nullif(last_year.net_units, 0) as units_change_pct
from grid as current_year
left join grid as last_year
    on last_year.month = current_year.same_month_last_year
    and last_year.product_id = current_year.product_id
    and last_year.market_code = current_year.market_code
