-- Fails when last year's units in the output differ from an independent recomputation from fct_sales,
-- or when a percentage is reported against a zero base.
with output as (
    select * from {{ ref('units_yoy_product_market') }}
),

monthly as (
    select month, product_id, market_code, sum(units) as units
    from {{ ref('fct_sales') }}
    group by month, product_id, market_code
)

select output.month, output.product_id, output.market_code,
       output.net_units_last_year, coalesce(monthly.units, 0) as expected_last_year
from output
left join monthly
    on monthly.month = dateadd(month, -12, output.month)
    and monthly.product_id = output.product_id
    and monthly.market_code = output.market_code
where (output.month >= '2024-01-01'
       and output.net_units_last_year is distinct from coalesce(monthly.units, 0))
   or (output.net_units_last_year = 0 and output.units_change_pct is not null)
