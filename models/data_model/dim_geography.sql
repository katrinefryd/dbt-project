select
    geography_id,
    market_code,
    region_name,
    territory_name,
    currency_code
from {{ ref('enriched_geography_master') }}

union all

select
    'UNKNOWN' as geography_id,
    null as market_code,
    'Unknown' as region_name,
    'Unknown' as territory_name,
    null as currency_code
