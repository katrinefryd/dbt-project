-- Q2: which products have the strongest year-on-year unit growth or decline.
-- Grain: one row per year × product, all markets combined (units are additive; no currency involved).
-- The unknown product ('-1') is excluded.
with yearly as (
    select
        year(month) as year,
        product_id,
        sum(units) as net_units
    from {{ ref('fct_sales') }}
    where product_id <> '-1'
    group by all
),

growth as (
    select
        cur.year,
        cur.product_id,
        cur.net_units,
        prior.net_units as net_units_prior_year,
        (cur.net_units - prior.net_units) / nullif(prior.net_units, 0) as yoy_unit_growth_pct
    from yearly as cur
    left join yearly as prior
        on prior.year = cur.year - 1
        and prior.product_id = cur.product_id
)

select
    growth.year,
    growth.product_id,
    products.product_name,
    growth.net_units,
    growth.net_units_prior_year,
    growth.yoy_unit_growth_pct,
    iff(growth.yoy_unit_growth_pct is null, null,
        rank() over (partition by growth.year order by growth.yoy_unit_growth_pct desc nulls last)) as growth_rank,
    iff(growth.yoy_unit_growth_pct is null, null,
        rank() over (partition by growth.year order by growth.yoy_unit_growth_pct asc nulls last)) as decline_rank
from growth
left join {{ ref('dim_product') }} as products
    on products.product_id = growth.product_id
