-- Q1: how units and local-currency sales change over time, by market.
-- Grain: one row per quarter × market. Sales stay in local currency; never sum across markets.
select
    cast(date_trunc('quarter', month) as date) as quarter_start,
    year(month) as year,
    quarter(month) as quarter,
    market_code,
    currency_code,
    sum(units) as net_units,
    sum(net_sales_local) as net_sales_local,
    sum(net_sales_local) / nullif(sum(units), 0) as net_price_per_unit_local
from {{ ref('fct_sales') }}
group by all
