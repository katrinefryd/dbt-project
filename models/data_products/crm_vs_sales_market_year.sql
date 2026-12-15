-- Q3: how completed CRM interactions vary alongside sales. Descriptive only: no causal claim.
-- Grain: one row per year × market. Sales stay in local currency; never sum across markets.
-- Sales and CRM are each aggregated to month × product × market BEFORE joining, so no rows multiply.
-- The unknown product ('-1') is excluded: its CRM activity and sales cannot be matched.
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
    group by all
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
    group by all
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
        on crm.month = sales.month
        and crm.product_id = sales.product_id
        and crm.market_code = sales.market_code
)

select
    year(month) as year,
    market_code,
    currency_code,
    sum(completed_interactions) as completed_interactions,
    sum(net_units) as net_units,
    sum(net_sales_local) as net_sales_local,
    sum(net_units) / nullif(sum(completed_interactions), 0) as units_per_completed_interaction,
    corr(net_units, completed_interactions) as corr_units_completed_interactions
from monthly
group by all
