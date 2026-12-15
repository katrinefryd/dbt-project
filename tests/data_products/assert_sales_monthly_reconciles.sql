-- Fails (returns rows) when a market's net units or net sales in the output differ from fct_sales.
-- Catches row multiplication from the CRM join.
with output as (
    select market_code, sum(net_units) as units, sum(net_sales_local) as sales
    from {{ ref('sales_monthly_product_market') }}
    group by market_code
),

fact as (
    select market_code, sum(units) as units, sum(net_sales_local) as sales
    from {{ ref('fct_sales') }}
    group by market_code
)

select fact.market_code, fact.units as fact_units, output.units as output_units,
       fact.sales as fact_sales, output.sales as output_sales
from fact
full outer join output on fact.market_code = output.market_code
where fact.units is distinct from output.units
   or fact.sales is distinct from output.sales
