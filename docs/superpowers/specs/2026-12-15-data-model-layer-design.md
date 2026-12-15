# Data model layer — design

## Intent
Answer the assignment's three expected outputs from the enriched layer:
1. Monthly product/market sales performance.
2. Year-over-year unit comparison.
3. CRM activity trends, without accidental many-to-many joins.

The assignment also asks us to state decisions for invalid records and revisions; those are below and
belong in the model descriptions too.

This is a take-home assignment, so the reviewers judge the modelling choices as much as the numbers.
The structure (dimensions, facts, outputs) should be easy to read, and every join's grain should be explicit.

## Inputs (the enriched layer, `models/enriched/`)
- `enriched_sales_transactions`: 1,000,000 rows, key `sales_key`.
  Columns: `sales_id, month, market_code, geography_id, product_id, units, net_sales_local, currency_code,
  loaded_at, is_return`. `month` is always the first of the month (2023-01-01 to 2025-12-01).
- `enriched_crm_interactions`: 500,000 rows, key `interaction_id`.
  Columns: `interaction_date (2023-01-01 to 2025-12-28), market_code, geography_id, product_id, hcp_id,
  channel (Email / In person / Remote), interaction_status (Cancelled / Completed / Planned)`.
- `enriched_product_master` (500, key `product_id`): `product_name, therapeutic_area, brand_family, launch_year`.
- `enriched_geography_master` (5,000, key `geography_id`): `market_code, region_name, territory_name, currency_code`.
- Each market has exactly one currency: DE and FR use EUR, JP uses JPY.

## Goals
- A star schema: conformed dimensions, two facts at their natural grain, three output models.
- Sales and CRM never join row-to-row. They meet only after both are aggregated to the same grain.
- Invalid records are kept and attributed to "Unknown" members, so totals reconcile with the facts.
- Every decision about invalid records and revisions is written down in model descriptions.

## Non-goals
- Currency conversion. There is no FX table. Amounts stay in local currency, and no output sums
  `net_sales_local` across markets.
- Incremental materialization (plain tables, like the enriched layer).
- Fixing source data. The enriched layer stays a faithful copy.

## Anti-goals
- Any join that multiplies rows: fact-to-fact at row level, or a join to a dimension on a non-unique key.
- Silently dropping invalid rows, so that the outputs don't reconcile with the source counts.

## Approaches considered
- **Chosen: star schema.** `dim_product`, `dim_geography`, `dim_month`, `fct_sales`, `fct_crm_interactions`
  (data model layer), then three output models (data products layer). Join and unknown-member logic is written once, and the grain is explicit.
- Three output models straight off the enriched tables. Rejected: the join and unknown logic would be
  repeated three times, and nothing would be reusable.
- One wide sales+CRM table. Rejected: that is the many-to-many fan-out the assignment warns about.

## Decisions on invalid records and revisions
| Case | Rows | Decision |
|---|---|---|
| Sales `product_id` is null | 3,000 | Kept. Mapped to the unknown product member `'UNKNOWN'`. |
| CRM `product_id = 'UNKNOWN'` | 2,500 | Kept. Mapped to the unknown product member `'UNKNOWN'`. |
| Sales `geography_id = 'G99999'` | 2,000 | Kept. Mapped to the unknown geography member `'UNKNOWN'`. `market_code` from the sales row is valid and used. |
| Rule behind the three above | — | Any product/geography id that is null or not in its master maps to `'UNKNOWN'` (left join + coalesce), so future bad ids are handled too. |
| Negative units/net sales (returns) | 3,500 | Valid. Included in net figures and also reported as return units. |
| CRM `Planned` dated before the latest CRM month | 63,004 | Not counted as activity. Activity = `Completed`. Planned/cancelled are counted separately, and past-dated planned rows are counted as `stale_planned`. |
| Duplicate `sales_id` across loads (01-15 vs 02-15) | 3,987 ids | **Not revisions.** The two rows differ in month, market, territory, product and amounts, so they are treated as distinct sales and both are kept (keyed by `sales_key`). |
| Genuine revisions (a later load repeating a `sales_id` with the same month, market, geography and product) | 0 today | **Detected, not resolved.** A test on `fct_sales` requires `[sales_id, month, market_code, geography_id, product_id]` to be unique (raw ids, before unknown mapping). It passes today. If a genuine revision arrives, the build fails and a person decides how to handle it. No dedup logic is built. |

## Design
Two folders (a `data_model:` and a `data_products:` block in `dbt_project.yml`). Data model models are tables;
data products are views (changed after the build, at the user's request). Each folder builds into its own
schema with the exact name (`DATA_MODEL`, `DATA_PRODUCTS`), via `macros/generate_schema_name.sql`:
- `models/data_model/`: dimensions and facts. Tests in `models/data_model/data_model.yml`.
- `models/data_products/`: the three outputs. They read only from data_model models, never from enriched.
  Tests in `models/data_products/data_products.yml`.

### Dimensions (`models/data_model/`)
- `dim_product`: one row per `product_id` from `enriched_product_master`, plus one row
  `product_id = 'UNKNOWN'` (name `'Unknown product'`, other attributes `'Unknown'` / null).
  Tests: `product_id` unique, not_null.
- `dim_geography`: one row per `geography_id` from `enriched_geography_master`, plus one row
  `geography_id = 'UNKNOWN'` (names `'Unknown'`, and market/currency null, because the unknown
  territory spans markets). Tests: `geography_id` unique, not_null.
- `dim_month`: one row per month from the earliest to the latest month found in sales and CRM
  (2023-01-01 to 2025-12-01), built with `dbt_utils.date_spine`. Columns: `month` (date, first of month),
  `year`, `month_of_year`, `same_month_last_year`. Tests: `month` unique, not_null.

### Facts (`models/data_model/`)
- `fct_sales`: one row per `sales_key` (1,000,000 rows; same row count as the enriched table, tested with
  `equal_rowcount`).
  - Columns: `sales_key, sales_id, month, market_code, product_id, geography_id, source_product_id,
    source_geography_id, units, net_sales_local, currency_code, is_return, loaded_at`.
  - `product_id`/`geography_id` follow the unknown-member rule.
  - Tests: `sales_key` unique/not_null; `relationships` (error) to `dim_product`, `dim_geography` and
    `dim_month`.
  - Revision detection: `dbt_utils.unique_combination_of_columns` on
    `[sales_id, month, market_code, source_geography_id, source_product_id]`. `fct_sales` therefore also
    carries the raw ids as `source_product_id` / `source_geography_id` next to the mapped ones, so the test
    sees the original values and two different bad rows are not collapsed into one 'UNKNOWN'.
- `fct_crm_interactions`: one row per `interaction_id` (500,000 rows, `equal_rowcount`).
  - Columns: `interaction_id, interaction_date, month (date_trunc of interaction_date), market_code,
    product_id, geography_id, hcp_id, channel, interaction_status`.
  - The stale-planned rule (status `Planned` and `month` < the latest month in the CRM data) is not in the
    fact: it is computed in `crm_activity_monthly` (moved there after the build, at the user's request), so
    the fact holds only what the source recorded.
  - Unknown-member rule as above.
  - Tests: `interaction_id` unique/not_null; `relationships` (error) to the three dims.

### Outputs (data products, `models/data_products/`)
- `sales_monthly_product_market`: one row per month × product × market.
  - Columns:
    - `month, product_id, product_name, therapeutic_area, market_code, currency_code`;
    - `gross_units` (sum of units > 0), `return_units` (abs sum of units < 0), `net_units`;
    - `net_sales_local`;
    - `sales_rows`;
    - `completed_interactions`: CRM `Completed` count for the same month × product × market, joined
      **after** aggregating CRM to that grain. This is the one place sales and CRM meet. Rows with
      `product_id = 'UNKNOWN'` get null here: unknown CRM products and unknown sales products are not
      the same thing, so they are not matched. (Builder's call.)
  - Only combinations with sales appear here.
  - Tests:
    - `unique_combination_of_columns [month, product_id, market_code]`;
    - sum of `net_units` equals sum of `fct_sales.units`;
    - the `completed_interactions` total does not exceed the fact's `Completed` count.
- `units_yoy_product_market`: one row per month × product × market over the **full grid**
  (`dim_month` × products × markets that ever had sales), with months without sales as 0.
  - Columns: `month, product_id, market_code, net_units, net_units_last_year, units_change,
    units_change_pct`.
  - `net_units_last_year` comes from joining the grid to itself on `same_month_last_year`. It is null
    for 2023 (no prior year in the data). `units_change_pct` is null when `net_units_last_year` is 0 or null.
  - Units are comparable across markets; no currency is involved.
  - Tests: unique combination; a singular test that recomputes YoY for one sample cell.
- `crm_activity_monthly`: one row per month × market × product × channel.
  - Columns: `completed_interactions, planned_interactions, cancelled_interactions,
    stale_planned_interactions, total_interactions, hcps_reached` (distinct `hcp_id` over completed
    interactions; not additive across rows, which the description states).
  - Built from `fct_crm_interactions` only.
  - Tests: unique combination; sum of `total_interactions` equals the fact's row count.

### Docs
- Each model description states its grain.
- The decisions table above goes into the descriptions of `fct_sales` and `fct_crm_interactions`
  (the relevant rows) and into the README.

## Left to the builder
- Exact column order and descriptions.
- Whether the yoy grid includes product × market combinations that never sold (proposal: only those
  that sold at least once in the data).
- Success = `dbt build --select data_model data_products` with all tests passing and the reconciliation tests green.
