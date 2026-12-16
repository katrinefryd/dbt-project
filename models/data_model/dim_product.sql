{{ config(materialized='table') }}

select
    product_id,
    product_name,
    therapeutic_area,
    brand_family,
    launch_year
from {{ ref('enriched_product_master') }}

union all

select
    '-1' as product_id,
    '-1' as product_name,
    '-1' as therapeutic_area,
    '-1' as brand_family,
    null as launch_year
