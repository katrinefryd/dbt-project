with crm as (
    select
        *,
        cast(date_trunc('month', interaction_date) as date) as month
    from {{ ref('enriched_crm_interactions') }}
),

products as (
    select product_id from {{ ref('enriched_product_master') }}
),

geographies as (
    select geography_id from {{ ref('enriched_geography_master') }}
),

latest as (
    select max(month) as latest_month from crm
)

select
    crm.interaction_id,
    crm.interaction_date,
    crm.month,
    crm.market_code,
    coalesce(products.product_id, 'UNKNOWN') as product_id,
    coalesce(geographies.geography_id, 'UNKNOWN') as geography_id,
    crm.hcp_id,
    crm.channel,
    crm.interaction_status,
    (crm.interaction_status = 'Planned' and crm.month < latest.latest_month) as is_stale_planned
from crm
cross join latest
left join products
    on crm.product_id = products.product_id
left join geographies
    on crm.geography_id = geographies.geography_id
