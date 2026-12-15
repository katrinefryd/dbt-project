select
    month,
    market_code,
    product_id,
    channel,
    count_if(interaction_status = 'Completed') as completed_interactions,
    count_if(interaction_status = 'Planned') as planned_interactions,
    count_if(interaction_status = 'Cancelled') as cancelled_interactions,
    count_if(is_stale_planned) as stale_planned_interactions,
    count(*) as total_interactions,
    count(distinct iff(interaction_status = 'Completed', hcp_id, null)) as hcps_reached
from {{ ref('fct_crm_interactions') }}
group by month, market_code, product_id, channel
