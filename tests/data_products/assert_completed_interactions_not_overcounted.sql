-- Fails when the output credits more completed interactions than fct_crm_interactions has.
select output_total, fact_total
from (
    select coalesce(sum(completed_interactions), 0) as output_total
    from {{ ref('sales_monthly_product_market') }}
) o
cross join (
    select count(*) as fact_total
    from {{ ref('fct_crm_interactions') }}
    where interaction_status = 'Completed'
) f
where output_total > fact_total
