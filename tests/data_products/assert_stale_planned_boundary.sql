-- Fails (returns rows) when stale_planned_interactions in crm_activity_monthly does not follow the rule:
-- Planned and in a month before the latest CRM month. Rows in the latest month must never have stale counts.
with crm as (
    select * from {{ ref('fct_crm_interactions') }}
),

latest as (
    select max(month) as latest_month from crm
),

expected as (
    select
        crm.month,
        crm.market_code,
        crm.product_id,
        crm.channel,
        count_if(crm.interaction_status = 'Planned' and crm.month < latest.latest_month) as stale
    from crm
    cross join latest
    group by crm.month, crm.market_code, crm.product_id, crm.channel
)

select activity.month, activity.market_code, activity.product_id, activity.channel,
       activity.stale_planned_interactions, expected.stale as expected_stale
from {{ ref('crm_activity_monthly') }} as activity
cross join latest
left join expected
    on expected.month = activity.month
    and expected.market_code = activity.market_code
    and expected.product_id = activity.product_id
    and expected.channel = activity.channel
where activity.stale_planned_interactions is distinct from expected.stale
   or (activity.month = latest.latest_month and activity.stale_planned_interactions <> 0)
