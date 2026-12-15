# Enriched Layer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Four dbt table models in `models/enriched/`, one per `ANALYTICS.COMMERCIAL` source table. They copy
the source as it is and add a sales surrogate key, an `is_return` flag and tests.

**Architecture:** Each model is `select` from `{{ source('commercial', '<TABLE>') }}` with no row filtering
and no value changes. Sales adds `sales_key` (dbt_utils surrogate key over `sales_id` + `loaded_at`) as the first
column and `is_return` as the last. Tests live in one `models/enriched/enriched.yml`.

**Tech Stack:** dbt (Fusion engine through the dbt Cloud CLI `./dbt.exe` in the repo root), Snowflake, dbt_utils.

**Spec:** `docs/superpowers/specs/2026-12-15-enriched-layer-design.md`

## Global Constraints

- Package: `dbt-labs/dbt_utils`, version `[">=1.0.0", "<2.0.0"]`.
- All four models are `materialized: table`, set once in `dbt_project.yml` under `enriched:`.
- Model names: `enriched_sales_transactions`, `enriched_crm_interactions`, `enriched_geography_master`,
  `enriched_product_master`.
- Source columns keep their names, types and values. No placeholder cleanup (`'UNKNOWN'` and `'G99999'` stay).
- `sales_key = {{ dbt_utils.generate_surrogate_key(['sales_id', 'loaded_at']) }}`, the first column.
  `is_return = units < 0`, the last column.
- Relationship tests use `severity: warn`. All other tests use error severity (the default).
- Generic test arguments go under `arguments:` and severity under `config:`. That is the syntax Fusion expects.
- Run dbt as `./dbt.exe ...` from the repo root (Git Bash). Commit messages use Conventional Commits.

## Review Focus

1. **No rows dropped or duplicated:** each model's row count must equal its source's count (sales 1,000,000,
   crm 500,000, geography 5,000, product 500). Pinned by `dbt_utils.equal_rowcount` on each model.
2. **Sales rows with null `product_id` (3,000):** they must still get a non-null, unique `sales_key` and be
   ignored by the relationship test. Covered by the `sales_key` not_null/unique tests and the exact warn counts.
3. **`is_return` boundary:** `units = 0` (none today) must give `false`, not null. Pinned by
   `dbt_utils.expression_is_true` with `expression: "is_return = (units < 0)"` plus `not_null` on `is_return`.
4. **Expected warnings must not hide new problems:** the relationship warnings must be exactly crm.product_id
   2,500 and sales.geography_id 2,000, with crm.geography_id and sales.product_id at 0. Checked in the final
   verification step.
5. **Column-name case:** Snowflake columns are uppercase. The yml uses lowercase, unquoted names, and no
   `quote: true` anywhere, so the tests resolve to the same columns.

---

### Task 1: Project setup + master models

**Files:**
- Create: `packages.yml`, `models/enriched/enriched_product_master.sql`,
  `models/enriched/enriched_geography_master.sql`, `models/enriched/enriched.yml`
- Modify: `dbt_project.yml` (replace the `example:` block under `models: my_new_project:` with
  `enriched:` / `+materialized: table`)
- Delete: `models/example/` (all 3 files)

**Interfaces:**
- Produces: models `enriched_product_master` (key `product_id`) and `enriched_geography_master` (key
  `geography_id`). Later tasks use them as `ref()` targets in relationship tests. Also produces
  `enriched.yml`, which later tasks extend.

- [ ] **Step 1: Add `packages.yml` and install**
  Content: `packages: - package: dbt-labs/dbt_utils, version: [">=1.0.0", "<2.0.0"]`.
  Run: `./dbt.exe deps`. Expected: dbt_utils installed, no error.

- [ ] **Step 2: Write the tests first** in `models/enriched/enriched.yml` (`version: 2`, `models:`):
  - `enriched_product_master`: model test `dbt_utils.equal_rowcount` with `compare_model: source('commercial', 'PRODUCT_MASTER')`;
    `product_id`: `unique`, `not_null`.
  - `enriched_geography_master`: `equal_rowcount` against `source('commercial', 'GEOGRAPHY_MASTER')`;
    `geography_id`: `unique`, `not_null`; `market_code`: `accepted_values` `['DE', 'FR', 'JP']`;
    `currency_code`: `accepted_values` `['EUR', 'JPY']`.
  - Model descriptions: one line each, "1:1 copy of COMMERCIAL.<TABLE>; no known data issues."

- [ ] **Step 3: Run to confirm it fails**
  Run: `./dbt.exe build --select enriched`. Expected: error that the models in `enriched.yml` do not exist
  (or nothing to build).

- [ ] **Step 4: Write the two models, the config change and the deletion**
  Each model: `select *` (or an explicit column list) from its source. No filters.

- [ ] **Step 5: Run to confirm it passes**
  Run: `./dbt.exe build --select enriched`. Expected: 2 tables built, all tests PASS. Also run
  `./dbt.exe parse`: no deprecation warnings about the test syntax.

- [ ] **Step 6: Commit**
  `git add -A -- packages.yml dbt_project.yml models/` then
  `git commit -m "feat(enriched): add product and geography enriched models"`.
  Do not commit `dbt_packages/` (it is already in .gitignore). Check `package-lock.yml`: commit it if `deps` created it.

### Task 2: Sales model

**Files:**
- Create: `models/enriched/enriched_sales_transactions.sql`
- Modify: `models/enriched/enriched.yml`

**Interfaces:**
- Consumes: `enriched_product_master.product_id` and `enriched_geography_master.geography_id` (Task 1).
- Produces: `enriched_sales_transactions` with columns `sales_key`, then the 9 source columns in source order, then `is_return` (boolean).

- [ ] **Step 1: Write the tests first** in `enriched.yml` for `enriched_sales_transactions`:
  - model tests:
    - `dbt_utils.equal_rowcount` vs `source('commercial', 'SALES_TRANSACTIONS')`;
    - `dbt_utils.unique_combination_of_columns` with `combination_of_columns: ['sales_id', 'loaded_at']`;
    - `dbt_utils.expression_is_true` with `expression: "is_return = (units < 0)"`.
  - `sales_key`: `unique`, `not_null`.
  - `is_return`: `not_null`.
  - `market_code`: `accepted_values ['DE', 'FR', 'JP']`; `currency_code`: `accepted_values ['EUR', 'JPY']`.
  - `product_id`: `relationships` to `ref('enriched_product_master')` field `product_id`, `severity: warn`.
  - `geography_id`: `relationships` to `ref('enriched_geography_master')` field `geography_id`, `severity: warn`.
  - Description: records the duplicate `sales_id`s across loads, the 3,000 null `product_id`s, the 2,000
    `G99999` placeholders and the 3,500 returns.

- [ ] **Step 2: Run to confirm it fails**
  Run: `./dbt.exe build --select enriched_sales_transactions`. Expected: model not found / error.

- [ ] **Step 3: Write the model.** Columns: `sales_key`, all source columns, then `units < 0 as is_return`.

- [ ] **Step 4: Run to confirm it passes**
  Run: `./dbt.exe build --select enriched_sales_transactions`. Expected: table built, all error tests PASS, the
  product_id relationship test PASS (nulls ignored), the geography_id relationship test WARN with 2000.

- [ ] **Step 5: Commit** `feat(enriched): add sales enriched model with surrogate key`.

### Task 3: CRM model + full verification

**Files:**
- Create: `models/enriched/enriched_crm_interactions.sql`
- Modify: `models/enriched/enriched.yml`

**Interfaces:**
- Consumes: the same master models as Task 2.
- Produces: `enriched_crm_interactions`, all 8 source columns unchanged.

- [ ] **Step 1: Write the tests first** for `enriched_crm_interactions`:
  - `equal_rowcount` vs `source('commercial', 'CRM_INTERACTIONS')`;
  - `interaction_id`: `unique`, `not_null`;
  - `market_code`: `accepted_values ['DE', 'FR', 'JP']`;
  - `channel`: `accepted_values ['Email', 'In person', 'Remote']`;
  - `interaction_status`: `accepted_values ['Cancelled', 'Completed', 'Planned']`;
  - `product_id` and `geography_id`: `relationships` to the master models, `severity: warn`.
  - Description: records the 2,500 `'UNKNOWN'` product IDs and the 63,004 `Planned` rows dated before Dec 2025.

- [ ] **Step 2: Run to confirm it fails.** `./dbt.exe build --select enriched_crm_interactions`: model not found.

- [ ] **Step 3: Write the model** (`select` from the source, no changes).

- [ ] **Step 4: Full verification**
  Run: `./dbt.exe build --select enriched`. Expected: 4 tables, 0 errors, exactly 2 warnings:
  crm `product_id` relationship = 2500 and sales `geography_id` relationship = 2000. The crm `geography_id`
  and sales `product_id` relationship tests PASS.

- [ ] **Step 5: Commit** `feat(enriched): add crm enriched model`.
