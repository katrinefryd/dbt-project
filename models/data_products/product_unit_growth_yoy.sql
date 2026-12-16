{{ config(materialized='view') }}

with monthly as (
    select
        month,
        product_id,
        sum(units) as net_units
    from {{ ref('fct_sales') }}
    where product_id <> '-1'
    group by month, product_id
),

compared as (
    select
        year(cur.month) as year,
        cur.product_id,
        count(cur.month) as months_compared,
        sum(cur.net_units) as net_units,
        sum(prior.net_units) as net_units_prior_year
    from monthly as cur
    left join monthly as prior
        on cur.product_id = prior.product_id
        and dateadd(year, -1, cur.month) = prior.month
    group by year, cur.product_id
)

select
    compared.year,
    compared.product_id,
    products.product_name,
    compared.months_compared,
    compared.net_units,
    compared.net_units_prior_year,
    (compared.net_units - compared.net_units_prior_year)
        / nullif(compared.net_units_prior_year, 0) as yoy_unit_growth_pct
from compared
left join {{ ref('dim_product') }} as products
    on compared.product_id = products.product_id
