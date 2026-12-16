{{ config(materialized='table') }}

with sales as (
    select
        sales_key,
        sales_id,
        month,
        market_code,
        geography_id,
        product_id,
        units,
        net_sales_local,
        currency_code,
        is_return,
        loaded_at
    from {{ ref('enriched_sales_transactions') }}
),

products as (
    select product_id from {{ ref('enriched_product_master') }}
),

geographies as (
    select geography_id from {{ ref('enriched_geography_master') }}
)

select
    sales.sales_key,
    sales.sales_id,
    sales.month,
    sales.market_code,
    coalesce(products.product_id, '-1') as product_id,
    coalesce(geographies.geography_id, '-1') as geography_id,
    sales.product_id as source_product_id,
    sales.geography_id as source_geography_id,
    sales.units,
    sales.net_sales_local,
    sales.currency_code,
    sales.is_return,
    sales.loaded_at
from sales
left join products
    on sales.product_id = products.product_id
left join geographies
    on sales.geography_id = geographies.geography_id
