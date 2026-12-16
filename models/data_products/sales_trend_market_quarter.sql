{{ config(materialized='view') }}

select
    cast(date_trunc('quarter', month) as date) as quarter_start,
    year(month) as year,
    quarter(month) as quarter,
    market_code,
    currency_code,
    sum(units) as net_units,
    sum(net_sales_local) as net_sales_local
from {{ ref('fct_sales') }}
group by quarter_start, year, quarter, market_code, currency_code
