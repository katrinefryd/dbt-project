# Enriched layer — design

## Intent
Build four dbt models, one per source table in `ANALYTICS.COMMERCIAL`. They are a copy of the source
with only keys and tests added: no derived columns and no cleanup of values. This layer is called
**enriched**. It is the base the later cleaning and reporting models will build on.

## What the source data looks like (profiled 2026-12-15)
- `SALES_TRANSACTIONS` (1,000,000 rows): 3,987 `SALES_ID`s appear twice. That comes from a second
  load on 2026-02-15 (4,000 rows) reusing IDs from the 2026-01-15 load, with completely different
  contents. `SALES_ID` + `LOADED_AT` is unique. 3,000 rows have an empty `PRODUCT_ID`. 2,000 rows have
  placeholder `GEOGRAPHY_ID = 'G99999'`, which is not in the geography table. 3,500 rows have negative
  units and negative amounts (returns).
- `CRM_INTERACTIONS` (500,000 rows): `INTERACTION_ID` is unique. 2,500 rows have `PRODUCT_ID = 'UNKNOWN'`.
  63,004 rows are `Planned` with dates before Dec 2025.
- `GEOGRAPHY_MASTER` (5,000) and `PRODUCT_MASTER` (500): IDs are unique, no issues found.
- Dates are proper `DATE`s. Markets are DE/FR/JP, currencies EUR/JPY, and they are consistent with geography.

## Goals
- One model per source table in `models/enriched/`, built as plain tables.
- Every sales row keeps its own unique key. No sales rows are dropped.
- Source columns and values are kept as they are. Data issues are surfaced by tests, not fixed.

## Non-goals
- Reporting/aggregate models (a later step).
- Derived columns (e.g. `is_return`) and cleanup of placeholder values (`'UNKNOWN'`, `'G99999'`).
  Both were in an earlier draft and were removed: "only keys and tests". They belong to a later layer.
- Incremental loading (deferred: "a normal table for now").
- Deciding the business meaning of the duplicate sales IDs or the past-dated `Planned` rows.

## Approaches considered
**Duplicate sales IDs**
- Keep only the latest row per `SALES_ID`. Rejected: drops 3,987 rows whose contents differ.
- **Chosen:** keep all rows and add a unique surrogate key over `SALES_ID` + `LOADED_AT`.

**How to build the key**
- **Chosen:** `dbt_utils.generate_surrogate_key`, plus dbt_utils' `unique_combination_of_columns` test.
- Hand-written `md5(...)`. Rejected in favour of the standard package.
- Hash of all columns or a row number. Rejected: not stable.

**Materialization**
- Views. Rejected by the user.
- Incremental tables (merge on key; sales filtered on `loaded_at`). Considered, then deferred.
  CRM has no load timestamp, so it would need a full re-read or a lookback window.
- **Chosen:** plain `table` for all four.

## Design
- `packages.yml`: `dbt-labs/dbt_utils` `>=1.0.0, <2.0.0`; run `dbt deps`.
- `dbt_project.yml`: replace the `example:` block with `enriched: +materialized: table`.
- Delete `models/example/`.
- `models/source.yml` stays as is. Models select from `{{ source('commercial', ...) }}`.
- Models (all source columns with their names, types and values unchanged):
  - `enriched_sales_transactions`: new `sales_key = generate_surrogate_key(['sales_id','loaded_at'])`
    as the first column, then all source columns.
  - `enriched_crm_interactions`, `enriched_geography_master`, `enriched_product_master`:
    all source columns, nothing added.
- Tests (in a yml next to the models):
  - sales:
    - `sales_key` unique + not_null;
    - `dbt_utils.unique_combination_of_columns` on `[sales_id, loaded_at]`.
  - crm / geography / product: their ID unique + not_null.
  - `relationships` from sales and crm `product_id` / `geography_id` to the two master models,
    with `severity: warn`. The placeholders remain, so these are expected to warn on 2,500 crm rows
    (`'UNKNOWN'`) and 2,000 sales rows (`'G99999'`). Nulls are ignored.
  - `accepted_values`:
    - `market_code` (DE, FR, JP);
    - `currency_code` (EUR, JPY);
    - `channel` (Email, In person, Remote);
    - `interaction_status` (Cancelled, Completed, Planned).
- Model descriptions record the known data issues above, including the past-dated `Planned` rows.

## Left to the builder
- Description wording.
- Success = `dbt build --select enriched` builds all models, all error-level tests pass, and the two
  relationship tests warn with exactly the counts above.
