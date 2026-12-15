select *
from {{ source('commercial', 'PRODUCT_MASTER') }}
