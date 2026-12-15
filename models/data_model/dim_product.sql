select
    product_id,
    product_name,
    therapeutic_area,
    brand_family,
    launch_year
from {{ ref('enriched_product_master') }}

union all

select
    'UNKNOWN' as product_id,
    'Unknown product' as product_name,
    'Unknown' as therapeutic_area,
    'Unknown' as brand_family,
    null as launch_year
