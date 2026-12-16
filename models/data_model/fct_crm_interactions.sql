{{ config(materialized='table') }}

with crm as (
    select
        interaction_id,
        interaction_date,
        cast(date_trunc('month', interaction_date) as date) as month,
        market_code,
        geography_id,
        product_id,
        hcp_id,
        channel,
        interaction_status
    from {{ ref('enriched_crm_interactions') }}
),

products as (
    select product_id from {{ ref('enriched_product_master') }}
),

geographies as (
    select geography_id from {{ ref('enriched_geography_master') }}
)

select
    crm.interaction_id,
    crm.interaction_date,
    crm.month,
    crm.market_code,
    coalesce(products.product_id, '-1') as product_id,
    coalesce(geographies.geography_id, '-1') as geography_id,
    crm.hcp_id,
    crm.channel,
    crm.interaction_status
from crm
left join products
    on crm.product_id = products.product_id
left join geographies
    on crm.geography_id = geographies.geography_id
