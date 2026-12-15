select *
from {{ source('commercial', 'CRM_INTERACTIONS') }}
