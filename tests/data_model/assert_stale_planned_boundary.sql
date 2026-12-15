-- Fails (returns rows) when is_stale_planned does not follow the rule:
-- Planned and in a month before the latest CRM month. Planned rows in the latest month are never stale.
with crm as (
    select * from {{ ref('fct_crm_interactions') }}
),

latest as (
    select max(month) as latest_month from crm
)

select crm.interaction_id, crm.month, crm.interaction_status, crm.is_stale_planned
from crm
cross join latest
where crm.is_stale_planned
    <> (crm.interaction_status = 'Planned' and crm.month < latest.latest_month)
   or (crm.interaction_status = 'Planned' and crm.month = latest.latest_month and crm.is_stale_planned)
