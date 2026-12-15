with sales as (
    select
        month,
        product_id,
        market_code,
        currency_code,
        sum(iff(units > 0, units, 0)) as gross_units,
        -sum(iff(units < 0, units, 0)) as return_units,
        sum(units) as net_units,
        sum(net_sales_local) as net_sales_local,
        count(*) as sales_rows
    from {{ ref('fct_sales') }}
    group by month, product_id, market_code, currency_code
),

-- CRM aggregated to the same grain BEFORE joining, so sales rows are never multiplied.
crm as (
    select
        month,
        product_id,
        market_code,
        count(*) as completed_interactions
    from {{ ref('fct_crm_interactions') }}
    where interaction_status = 'Completed'
    group by month, product_id, market_code
)

select
    sales.month,
    sales.product_id,
    products.product_name,
    products.therapeutic_area,
    sales.market_code,
    sales.currency_code,
    sales.gross_units,
    sales.return_units,
    sales.net_units,
    sales.net_sales_local,
    sales.sales_rows,
    iff(sales.product_id = 'UNKNOWN', null, coalesce(crm.completed_interactions, 0)) as completed_interactions
from sales
left join {{ ref('dim_product') }} as products
    on sales.product_id = products.product_id
left join crm
    on sales.month = crm.month
    and sales.product_id = crm.product_id
    and sales.market_code = crm.market_code
    and sales.product_id <> 'UNKNOWN'
