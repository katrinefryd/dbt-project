with crm as (
    select * from {{ ref('fct_crm_interactions') }}
),

-- Latest month in the CRM data: planned interactions before it should already have happened.
latest as (
    select max(month) as latest_month from crm
)

select
    crm.month,
    crm.market_code,
    crm.product_id,
    crm.channel,
    count_if(crm.interaction_status = 'Completed') as completed_interactions,
    count_if(crm.interaction_status = 'Planned') as planned_interactions,
    count_if(crm.interaction_status = 'Cancelled') as cancelled_interactions,
    count_if(crm.interaction_status = 'Planned' and crm.month < latest.latest_month) as stale_planned_interactions,
    count(*) as total_interactions,
    count(distinct iff(crm.interaction_status = 'Completed', crm.hcp_id, null)) as hcps_reached
from crm
cross join latest
group by crm.month, crm.market_code, crm.product_id, crm.channel
