# Data Model and Data Products Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A star schema (`dim_product`, `dim_geography`, `dim_month`, `fct_sales`, `fct_crm_interactions`)
in `models/data_model/`, plus three data products in `models/data_products/`:
- monthly product/market sales;
- year-over-year units;
- monthly CRM activity.

**Architecture:**
- Dimensions and facts read from the enriched layer. Invalid product/geography ids map to an `'UNKNOWN'`
  dimension member.
- Data products read only from data_model models.
- Sales and CRM meet only after both are aggregated to month × product × market.
- Reconciliation and recomputation checks are singular tests in `tests/`.

**Tech Stack:** dbt Fusion through the dbt Cloud CLI (`./dbt.exe` in the repo root, run from Git Bash),
Snowflake, dbt_utils 1.4.2 (already installed).

**Spec:** `docs/superpowers/specs/2026-12-15-data-model-layer-design.md`

## Global Constraints

- All models `materialized: table`, set in `dbt_project.yml` with `data_model:` and `data_products:` blocks
  next to the existing `enriched:` block.
- Data products may `ref()` only data_model models (`dim_*`, `fct_*`), never `enriched_*`.
- The unknown member key is the literal `'UNKNOWN'` in both `dim_product.product_id` and
  `dim_geography.geography_id`.
- An id that is null or not found in its enriched master maps to `'UNKNOWN'` (left join + coalesce on the
  master's id).
- Never sum `net_sales_local` across markets. Every output with amounts is grouped by `market_code` and
  carries `currency_code`.
- Generic tests: arguments under `arguments:`, severity under `config:` (Fusion syntax, as in
  `models/enriched/enriched.yml`).
- **The dbt Cloud CLI exits 0 even when tests fail.** Judge every run by its `Summary:` line
  (`N total | N success`, and `error` must be absent).
- Commit messages use Conventional Commits, with the `Co-Authored-By` trailer.

## Review Focus

1. **Fan-out when sales meets CRM:** a join done before aggregation multiplies sales rows. Pinned by the
   Task 4 singular test: the sum of `net_units` equals the sum of `fct_sales.units`, and the sum of
   `net_sales_local` per market equals the fact's.
2. **Missing months break YoY:** a product × market with no sales in some month must show 0 that month
   and a correct last-year value the following year. Pinned by the Task 5 singular test, which
   recomputes `net_units_last_year` for every grid row independently from `fct_sales`.
3. **Unknown member collides with a real id:** if a master ever contains `'UNKNOWN'`, the dimension gets
   two rows. Pinned by `unique` on the dimension keys (Task 1).
4. **Stale-planned boundary:** `Planned` rows in the latest CRM month (2025-12) are *not* stale, and
   earlier ones are. Pinned by the Task 3 singular test.
5. **Unknown products matched across facts:** CRM `'UNKNOWN'` must not be credited to sales `'UNKNOWN'`.
   Pinned by the Task 4 test that `completed_interactions` is null where `product_id = 'UNKNOWN'`.

---

### Task 1: Dimensions

**Files:**
- Create: `models/data_model/dim_product.sql`, `dim_geography.sql`, `dim_month.sql`,
  `models/data_model/data_model.yml`
- Modify: `dbt_project.yml` (add `data_model:` and `data_products:` blocks, each `+materialized: table`)

**Interfaces:**
- Produces:
  - `dim_product(product_id, product_name, therapeutic_area, brand_family, launch_year)`: 501 rows,
    including `'UNKNOWN'`, `product_name = 'Unknown product'`, other text `'Unknown'`, `launch_year` null.
  - `dim_geography(geography_id, market_code, region_name, territory_name, currency_code)`: 5,001 rows.
    The `'UNKNOWN'` row has names `'Unknown'` and `market_code`/`currency_code` null.
  - `dim_month(month date, year int, month_of_year int, same_month_last_year date)`: 36 rows,
    2023-01-01 to 2025-12-01.

- [ ] **Step 1: Write the tests** in `data_model.yml`:
  - `product_id`, `geography_id` and `month` each `unique` + `not_null`;
  - `dbt_utils.expression_is_true` on `dim_month`: `same_month_last_year = dateadd(month, -12, month)`;
  - one description per model stating its grain.
- [ ] **Step 2: Run, expect failure.** `./dbt.exe build --select data_model`: "Unused schema.yml entry" /
  nothing to do.
- [ ] **Step 3: Write the three models and the config.**
  - `dim_month` takes its range from the data: `dbt_utils.date_spine(datepart="month",
    start_date="cast('2020-01-01' as date)", end_date="cast('2031-01-01' as date)")`, filtered to between
    the min and max of `enriched_sales_transactions.month` and `date_trunc('month',
    enriched_crm_interactions.interaction_date)`.
- [ ] **Step 4: Run, expect pass.** Same command. Expected: `Summary: ... | 0 error`, 3 tables.
  Then check counts with `./dbt.exe show --inline "select (select count(*) from {{ ref('dim_product') }}),
  (select count(*) from {{ ref('dim_geography') }}), (select count(*) from {{ ref('dim_month') }})"`.
  Expected: 501, 5001, 36.
- [ ] **Step 5: Commit** `feat(data_model): add product, geography and month dimensions`.

### Task 2: fct_sales

**Files:**
- Create: `models/data_model/fct_sales.sql`
- Modify: `models/data_model/data_model.yml`

**Interfaces:**
- Consumes: `enriched_sales_transactions`, `enriched_product_master`, `enriched_geography_master`; the
  `dim_*` models as relationship targets.
- Produces: `fct_sales(sales_key, sales_id, month, market_code, product_id, geography_id,
  source_product_id, source_geography_id, units, net_sales_local, currency_code, is_return, loaded_at)`,
  1,000,000 rows.

- [ ] **Step 1: Write the tests:**
  - `dbt_utils.equal_rowcount` vs `ref('enriched_sales_transactions')`;
  - `sales_key` unique + not_null;
  - `product_id`, `geography_id` and `month` each `not_null` + `relationships` (default error severity)
    to `dim_product`, `dim_geography` and `dim_month`;
  - revision detection: `dbt_utils.unique_combination_of_columns` on
    `[sales_id, month, market_code, source_geography_id, source_product_id]`, with
    `config: {severity: error}`;
  - description:
    - grain;
    - the decisions-table rows for sales: null product → UNKNOWN (3,000); G99999 → UNKNOWN (2,000);
      returns kept (3,500); duplicate ids across loads are distinct sales; genuine revisions are detected
      by the test, not resolved.
- [ ] **Step 2: Run, expect failure.** `./dbt.exe build --select fct_sales`: nothing to do.
- [ ] **Step 3: Write `fct_sales.sql`.**
  - `source_product_id`/`source_geography_id` are the enriched values unchanged.
  - `product_id = coalesce(p.product_id, 'UNKNOWN')` via a left join to `enriched_product_master`, and
    the same for geography.
- [ ] **Step 4: Run, expect pass.** `./dbt.exe build --select +fct_sales --exclude enriched`.
  Expected: 0 errors. Then check with `./dbt.exe show --inline "select product_id = 'UNKNOWN' as up,
  geography_id = 'UNKNOWN' as ug, count(*) from {{ ref('fct_sales') }} group by all"`. Expected: up=true
  3,000 rows; ug=true 2,000 rows.
- [ ] **Step 5: Commit** `feat(data_model): add sales fact with unknown members and revision detection`.

### Task 3: fct_crm_interactions

**Files:**
- Create: `models/data_model/fct_crm_interactions.sql`, `tests/data_model/assert_stale_planned_boundary.sql`
- Modify: `models/data_model/data_model.yml`

**Interfaces:**
- Consumes: `enriched_crm_interactions` and the two enriched masters (for the unknown mapping).
- Produces: `fct_crm_interactions(interaction_id, interaction_date, month, market_code, product_id,
  geography_id, hcp_id, channel, interaction_status, is_stale_planned boolean)`, 500,000 rows.

- [ ] **Step 1: Write the tests:**
  - `equal_rowcount` vs `ref('enriched_crm_interactions')`;
  - `interaction_id` unique + not_null;
  - `product_id`, `geography_id` and `month` each not_null + relationships to the three dims;
  - `is_stale_planned` not_null;
  - singular `assert_stale_planned_boundary.sql`. It returns rows (fails) when either of these is true:
    - some row has `is_stale_planned` different from
      `(interaction_status = 'Planned' and month < (select max(month) from {{ ref('fct_crm_interactions') }}))`;
    - some `Planned` row in the max month is flagged stale.
  - Description: grain, the 2,500 `'UNKNOWN'` products → UNKNOWN member, and the stale-planned rule.
- [ ] **Step 2: Run, expect failure.** `./dbt.exe build --select fct_crm_interactions`: nothing to do, or
  a compile error in the singular test (missing ref).
- [ ] **Step 3: Write `fct_crm_interactions.sql`** (`month = date_trunc('month', interaction_date)`, with
  the same unknown mapping as `fct_sales`).
- [ ] **Step 4: Run, expect pass.** `./dbt.exe build --select fct_crm_interactions
  assert_stale_planned_boundary`. Expected: 0 errors. Then check with `./dbt.exe show --inline "select
  count_if(is_stale_planned), count_if(product_id = 'UNKNOWN') from {{ ref('fct_crm_interactions') }}"`.
  Expected: 63,004 and 2,500.
- [ ] **Step 5: Commit** `feat(data_model): add crm interactions fact`.

### Task 4: sales_monthly_product_market

**Files:**
- Create: `models/data_products/sales_monthly_product_market.sql`, `models/data_products/data_products.yml`,
  `tests/data_products/assert_sales_monthly_reconciles.sql`,
  `tests/data_products/assert_completed_interactions_not_overcounted.sql`

**Interfaces:**
- Consumes: `fct_sales`, `fct_crm_interactions`, `dim_product`.
- Produces: `sales_monthly_product_market(month, product_id, product_name, therapeutic_area, market_code,
  currency_code, gross_units, return_units, net_units, net_sales_local, sales_rows, completed_interactions)`.

- [ ] **Step 1: Write the tests:**
  - `unique_combination_of_columns [month, product_id, market_code]`;
  - `expression_is_true`: `net_units = gross_units - return_units`;
  - `expression_is_true` with `config: {where: "product_id = 'UNKNOWN'"}`: `completed_interactions is null`;
  - singular `assert_sales_monthly_reconciles.sql`: per `market_code`, sum(`net_units`) and
    sum(`net_sales_local`) must equal the same sums over `fct_sales`. Return mismatching markets.
  - singular `assert_completed_interactions_not_overcounted.sql`: returns a row when
    sum(`completed_interactions`) > the count of `Completed` rows in `fct_crm_interactions`.
  - Description: grain; only combinations with sales; amounts in local currency, never summed across
    markets; CRM joined after aggregation; unknown product not matched.
- [ ] **Step 2: Run, expect failure.** `./dbt.exe build --select data_products`: nothing to do or compile error.
- [ ] **Step 3: Write the model.**
  - Two CTEs: sales aggregated from `fct_sales` to month × product × market, and CRM `Completed` counts
    aggregated from `fct_crm_interactions` to the same grain.
  - Left join them on all three keys, with the extra condition `sales.product_id <> 'UNKNOWN'`.
  - `currency_code` goes in the sales group by.
  - Join `dim_product` for the name and therapeutic area.
- [ ] **Step 4: Run, expect pass.** `./dbt.exe build --select sales_monthly_product_market+`.
  Expected: 0 errors.
- [ ] **Step 5: Commit** `feat(data_products): add monthly product/market sales performance`.

### Task 5: units_yoy_product_market

**Files:**
- Create: `models/data_products/units_yoy_product_market.sql`, `tests/data_products/assert_yoy_recomputes.sql`
- Modify: `models/data_products/data_products.yml`

**Interfaces:**
- Consumes: `fct_sales` and `dim_month(month, same_month_last_year)`.
- Produces: `units_yoy_product_market(month, product_id, market_code, net_units, net_units_last_year,
  units_change, units_change_pct)`.

- [ ] **Step 1: Write the tests:**
  - `unique_combination_of_columns [month, product_id, market_code]`;
  - `net_units` not_null;
  - `expression_is_true` with `where: "month >= '2024-01-01'"`: `net_units_last_year is not null`;
  - `expression_is_true` with `where: "month < '2024-01-01'"`: `net_units_last_year is null`;
  - singular `assert_yoy_recomputes.sql`. For every row, recompute last year's units directly as
    `coalesce(sum(fct_sales.units), 0)` for that product × market at `dateadd(month, -12, month)`.
    Return rows where `net_units_last_year` differs (only for month ≥ 2024-01-01), or where
    `units_change_pct` is not null while `net_units_last_year = 0`.
  - Description: grain = full grid of `dim_month` × product-market pairs that sold at least once;
    0 for months without sales; YoY null for 2023; pct null when last year is 0.
- [ ] **Step 2: Run, expect failure.** `./dbt.exe build --select units_yoy_product_market
  assert_yoy_recomputes`: nothing to do or compile error.
- [ ] **Step 3: Write the model.**
  - Grid = `dim_month` cross join `(select distinct product_id, market_code from fct_sales)`.
  - Left join the monthly sums: `net_units = coalesce(sum, 0)`.
  - Self-join the grid on `same_month_last_year`. `units_change = net_units - net_units_last_year`.
  - `units_change_pct = units_change / nullif(net_units_last_year, 0)`.
- [ ] **Step 4: Run, expect pass.** Same command. Expected: 0 errors. Row count = 36 × (distinct pairs),
  checked with `dbt show`.
- [ ] **Step 5: Commit** `feat(data_products): add year-over-year unit comparison`.

### Task 6: crm_activity_monthly + README

**Files:**
- Create: `models/data_products/crm_activity_monthly.sql`, `tests/data_products/assert_crm_activity_reconciles.sql`
- Modify: `models/data_products/data_products.yml`, `README.md` (replace the dbt starter text)

**Interfaces:**
- Consumes: `fct_crm_interactions`.
- Produces: `crm_activity_monthly(month, market_code, product_id, channel, completed_interactions,
  planned_interactions, cancelled_interactions, stale_planned_interactions, total_interactions, hcps_reached)`.

- [ ] **Step 1: Write the tests:**
  - `unique_combination_of_columns [month, market_code, product_id, channel]`;
  - `expression_is_true`: `total_interactions = completed_interactions + planned_interactions +
    cancelled_interactions`;
  - `expression_is_true`: `stale_planned_interactions <= planned_interactions`;
  - singular `assert_crm_activity_reconciles.sql`: sum(`total_interactions`) must equal the
    `fct_crm_interactions` row count, and sum(`stale_planned_interactions`) must equal
    count_if(`is_stale_planned`).
  - Description: grain; activity = Completed; `hcps_reached` = distinct HCPs with a completed interaction,
    not additive across rows.
- [ ] **Step 2: Run, expect failure.** `./dbt.exe build --select crm_activity_monthly
  assert_crm_activity_reconciles`.
- [ ] **Step 3: Write the model** (`count_if` per status; `count(distinct iff(interaction_status =
  'Completed', hcp_id, null))`).
- [ ] **Step 4: Write `README.md`:**
  - the layers (enriched → data_model → data_products) and what each holds;
  - the three outputs;
  - the full "Decisions on invalid records and revisions" table, copied from the spec;
  - how to run: `dbt deps`, then `dbt build`.
- [ ] **Step 5: Full verification.** `./dbt.exe build`. Expected: `Summary` with 0 errors and exactly
  2 warnings (the enriched relationship warnings).
- [ ] **Step 6: Commit** `feat(data_products): add crm activity trends and document decisions`.
