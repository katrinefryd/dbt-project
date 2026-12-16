{{ config(materialized='table') }}

select
    geography_id,
    market_code,
    region_name,
    territory_name,
    currency_code
from {{ ref('enriched_geography_master') }}

union all

select
    '-1' as geography_id,
    null as market_code,
    '-1' as region_name,
    '-1' as territory_name,
    null as currency_code
