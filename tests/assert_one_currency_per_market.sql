-- Fails when a market has more than one currency in fct_sales.
-- Sales are only summed per market, so this must hold for that to be safe.
select
    market_code,
    count(distinct currency_code) as currencies
from {{ ref('fct_sales') }}
group by market_code
having count(distinct currency_code) > 1
