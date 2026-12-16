{{ config(materialized='table') }}

select
    {{ dbt_utils.generate_surrogate_key(['sales_id', 'loaded_at']) }} as sales_key,
    sales_id,
    month,
    market_code,
    geography_id,
    product_id,
    units,
    net_sales_local,
    currency_code,
    loaded_at,
    units < 0 as is_return
from {{ source('commercial', 'SALES_TRANSACTIONS') }}
