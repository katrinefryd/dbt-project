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

- **`sales_monthly_product_market`**: monthly product/market sales performance. Grain: month × product × market.
  Reports gross, return and net units, net sales in local currency and completed CRM interactions.
- **`units_yoy_product_market`**: year-over-year unit comparison over a full grid of months ×
  product-market pairs, so a month without sales counts as 0.
- **`crm_activity_monthly`**: CRM activity trends. Grain: month × market × product × channel. Reports
  completed, planned, cancelled and stale-planned interactions, and HCPs reached.

**No accidental many-to-many joins:** sales and CRM are never joined row to row. CRM is aggregated to
month × product × market before it meets the sales aggregate. The data model tests guarantee one row
per dimension key and that every fact row joins, so joins to dimensions cannot multiply rows.

**Currency:** each market has one currency (DE and FR use EUR, JP uses JPY). There is no FX table, so amounts stay in local
currency and are never summed across markets.

## Decisions on invalid records and revisions

| Case | Rows | Decision |
|---|---|---|
| Sales `product_id` is null | 3,000 | Kept. Mapped to the unknown product member `'-1'`. |
| CRM `product_id = 'UNKNOWN'` | 2,500 | Kept. Mapped to the unknown product member `'-1'`. |
| Sales `geography_id = 'G99999'` | 2,000 | Kept. Mapped to the unknown geography member `'-1'`. `market_code` from the sales row is valid and used. |
| Rule behind the three above | — | Any product/geography id that is null or not in its master maps to `'-1'`, so future bad ids are handled too. The original ids stay in `fct_sales.source_product_id` / `source_geography_id`. |
| Negative units/net sales (returns) | 3,500 | Valid. Included in net figures and also reported as return units. |
| CRM `Planned` dated before the latest CRM month | 63,004 | Not counted as activity. Activity = `Completed`. Planned/cancelled are counted separately, and past-dated planned rows are counted as stale. The rule is applied in `crm_activity_monthly`, not in the fact. |
| Unknown product in sales vs CRM | — | Not matched: `completed_interactions` is null for the unknown product in the sales output. |
| Duplicate `sales_id` across loads (2026-01-15 vs 2026-02-15) | 3,987 ids | **Not revisions.** The two rows differ in month, market, territory, product and amounts, so they are treated as distinct sales and both are kept (keyed by `sales_key`). |
| Genuine revisions (a later load repeating a `sales_id` with the same month, market, territory and product) | 0 today | **Not handled yet (planned enhancement).** None exist in the current data. A planned enhancement is a uniqueness test on `fct_sales` (`sales_id`, month, market and the original territory/product ids) that fails the build if one appears, so a person decides how to handle it. |

## Running

1. **Load the source data.** Load the four source tables into the `COMMERCIAL` schema of the `ANALYTICS`
   database in Snowflake:
   - `ANALYTICS.COMMERCIAL.CRM_INTERACTIONS`
   - `ANALYTICS.COMMERCIAL.GEOGRAPHY_MASTER`
   - `ANALYTICS.COMMERCIAL.PRODUCT_MASTER`
   - `ANALYTICS.COMMERCIAL.SALES_TRANSACTIONS`

   `models/source.yml` points to these tables.
2. **Install packages:**
   ```bash
   dbt deps
   ```
   This installs `dbt_utils`, which the surrogate key and several tests use.
3. **Schema macro.** `macros/generate_schema_name.sql` makes every layer build into a schema with
   exactly its folder's name: `ENRICHED`, `DATA_MODEL` and `DATA_PRODUCTS`. There is no separate command
   to run: dbt applies the macro automatically during the build and creates the schemas if they don't exist.
4. **Build models and run tests:**
   ```bash
   dbt build
   ```
   This builds every model in dependency order (enriched → data model → data products) and runs every test.

With the dbt Cloud CLI on Windows, run `./dbt.exe` instead of `dbt`. Note that the Cloud CLI exits with code
0 even when tests fail, so check the `Summary:` line at the end of the output.

Two warnings are expected: the enriched relationship tests report the 2,000 `G99999` sales rows and the
2,500 `'UNKNOWN'` CRM products. They turn into errors if those counts grow.
