# Commercial analytics — dbt project

dbt project on Snowflake that models the `ANALYTICS.COMMERCIAL` source tables (sales transactions, CRM
interactions, product master, geography master) into three data products.

## Layers

| Layer | Folder | What it holds |
|---|---|---|
| Source | `models/source.yml` | The four tables in `ANALYTICS.COMMERCIAL`. |
| Enriched | `models/enriched/` | One table per source table, with values unchanged. Adds `sales_key` (surrogate key over `sales_id` + `loaded_at`) and `is_return`, and tests that surface known data issues. |
| Data model | `models/data_model/` | Star schema: `dim_product`, `dim_geography`, `dim_month`, `fct_sales` (one row per sale), `fct_crm_interactions` (one row per interaction). |
| Data products | `models/data_products/` | The expected outputs, built from the data model only. |

## Data products

One view per question:

| Question | View | Grain |
|---|---|---|
| 1. How do units and local-currency sales change over time by market and product? | `sales_trend_market_quarter` | quarter × market |
| | `sales_product_market_year` | year × product × market, with unit growth vs prior year |
| 2. Which products have the strongest year-on-year unit growth or decline? | `product_unit_growth_yoy` | year × product (all markets; units only), with growth and decline ranks |
| 3. How do completed CRM interactions vary alongside sales? | `crm_vs_sales_market_year` | year × market, with units per completed interaction and their correlation |

## Running

1. Load the four source tables into `ANALYTICS.COMMERCIAL` in Snowflake.
2. Run `dbt deps`.
3. Run `dbt build`. Each layer builds into its own schema (`ENRICHED`, `DATA_MODEL`, `DATA_PRODUCTS`).
