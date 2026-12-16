{{ config(materialized='view') }}

with monthly as (
    select
        month,
        product_id,
        market_code,
        currency_code,
        sum(units) as net_units,
        sum(net_sales_local) as net_sales_local
    from {{ ref('fct_sales') }}
    group by month, product_id, market_code, currency_code
),

yearly as (
    select
        year(cur.month) as year,
        cur.product_id,
        cur.market_code,
        cur.currency_code,
        count(cur.month) as months_compared,
        sum(cur.net_units) as net_units,
        sum(cur.net_sales_local) as net_sales_local,
        sum(prior.net_units) as net_units_prior_year
    from monthly as cur
    left join monthly as prior
        on cur.product_id = prior.product_id
        and cur.market_code = prior.market_code
        and dateadd(year, -1, cur.month) = prior.month
    group by year, cur.product_id, cur.market_code, cur.currency_code
)

select
    yearly.year,
    yearly.product_id,
    products.product_name,
    yearly.market_code,
    yearly.currency_code,
    yearly.months_compared,
    yearly.net_units,
    yearly.net_sales_local,
    yearly.net_units_prior_year,
    (yearly.net_units - yearly.net_units_prior_year) / nullif(yearly.net_units_prior_year, 0) as unit_growth_pct
from yearly
left join {{ ref('dim_product') }} as products
    on yearly.product_id = products.product_id
