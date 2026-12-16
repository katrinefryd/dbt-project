{{ config(materialized='view') }}

with sales as (
    select
        month,
        product_id,
        market_code,
        currency_code,
        sum(units) as net_units,
        sum(net_sales_local) as net_sales_local
    from {{ ref('fct_sales') }}
    where product_id <> '-1'
    group by month, product_id, market_code, currency_code
),

crm as (
    select
        month,
        product_id,
        market_code,
        count(*) as completed_interactions
    from {{ ref('fct_crm_interactions') }}
    where interaction_status = 'Completed'
        and product_id <> '-1'
    group by month, product_id, market_code
),

monthly as (
    select
        sales.month,
        sales.market_code,
        sales.currency_code,
        sales.net_units,
        sales.net_sales_local,
        coalesce(crm.completed_interactions, 0) as completed_interactions
    from sales
    left join crm
        on sales.month = crm.month
        and sales.product_id = crm.product_id
        and sales.market_code = crm.market_code
)

select
    year(month) as year,
    market_code,
    currency_code,
    sum(completed_interactions) as completed_interactions,
    sum(net_units) as net_units,
    sum(net_sales_local) as net_sales_local,
    sum(net_units) / nullif(sum(completed_interactions), 0) as units_per_completed_interaction
from monthly
group by year, market_code, currency_code
