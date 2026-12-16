{{ config(materialized='table') }}

with spine as (
    {{ dbt_utils.date_spine(
        datepart="month",
        start_date="cast('2020-01-01' as date)",
        end_date="cast('2031-01-01' as date)"
    ) }}
),

data_months as (
    select month as month from {{ ref('enriched_sales_transactions') }}
    union all
    select date_trunc('month', interaction_date) from {{ ref('enriched_crm_interactions') }}
),

bounds as (
    select min(month) as first_month, max(month) as last_month
    from data_months
)

select
    cast(spine.date_month as date) as month,
    year(spine.date_month) as year,
    month(spine.date_month) as month_of_year,
    cast(dateadd(month, -12, spine.date_month) as date) as same_month_last_year
from spine
cross join bounds
where spine.date_month between bounds.first_month and bounds.last_month
