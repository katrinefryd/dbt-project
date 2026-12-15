-- Q1: how units and local-currency sales change over time, by product and market.
-- Grain: one row per year × product × market. Sales stay in local currency; never sum across markets.
with yearly as (
    select
        year(month) as year,
        product_id,
        market_code,
        currency_code,
        sum(units) as net_units,
        sum(net_sales_local) as net_sales_local
    from {{ ref('fct_sales') }}
    group by all
)

select
    cur.year,
    cur.product_id,
    products.product_name,
    cur.market_code,
    cur.currency_code,
    cur.net_units,
    cur.net_sales_local,
    prior.net_units as net_units_prior_year,
    (cur.net_units - prior.net_units) / nullif(prior.net_units, 0) as unit_growth_pct
from yearly as cur
left join yearly as prior
    on prior.year = cur.year - 1
    and prior.product_id = cur.product_id
    and prior.market_code = cur.market_code
left join {{ ref('dim_product') }} as products
    on products.product_id = cur.product_id
