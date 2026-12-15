select
    {{ dbt_utils.generate_surrogate_key(['sales_id', 'loaded_at']) }} as sales_key,
    *,
    units < 0 as is_return
from {{ source('commercial', 'SALES_TRANSACTIONS') }}
