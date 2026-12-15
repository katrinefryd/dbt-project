-- Fails when the activity output does not add up to fct_crm_interactions.
with latest as (
    select max(month) as latest_month from {{ ref('fct_crm_interactions') }}
)

select o.total, f.total as fact_total, o.stale, f.stale as fact_stale
from (
    select sum(total_interactions) as total, sum(stale_planned_interactions) as stale
    from {{ ref('crm_activity_monthly') }}
) o
cross join (
    select
        count(*) as total,
        count_if(crm.interaction_status = 'Planned' and crm.month < latest.latest_month) as stale
    from {{ ref('fct_crm_interactions') }} as crm
    cross join latest
) f
where o.total is distinct from f.total
   or o.stale is distinct from f.stale
