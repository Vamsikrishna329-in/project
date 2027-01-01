# Bluestock Mutual Fund Analytics — Data Dictionary

**Database:** `bluestock_mf.db` (SQLite 3 Star Schema, `PRAGMA foreign_keys = ON`)  
**Schema DDL:** `schema.sql`  
**ETL Loader:** `load_to_sqlite.py` (SQLAlchemy `create_engine` + `DataFrame.to_sql()`)  
**Analytical Queries:** `queries.sql` (10 validated queries: Q01–Q10)  
**Processed CSVs:** `data/processed/01_fund_master.csv` – `data/processed/10_benchmark_indices.csv`  
**Total Loaded Rows:** 107,465 rows across 11 Star Schema tables (105,853 CSV records + 1,612 conformed `dim_date` calendar rows)

---

## 1. Star Schema & Source Inventory

| Table | Role | Source CSV | Rows | Cols | Primary Key | Foreign Keys |
|---|---|---|---:|---:|---|---|
| `dim_fund` | Dimension | `data/processed/01_fund_master.csv` | 40 | 15 | `amfi_code` | — |
| `dim_date` | Dimension | *(Generated calendar: 2022-01-01 to 2026-05-31)* | 1,612 | 13 | `date_key` | — |
| `fact_nav` | Core Fact | `data/processed/02_nav_history.csv` | 64,320 | 5 | `(amfi_code, date_key)` | `amfi_code → dim_fund`, `date_key → dim_date` |
| `fact_transactions` | Core Fact | `data/processed/08_investor_transactions.csv` | 32,778 | 15 | `tx_id` (`UNIQUE(investor_id, date_key, amfi_code, transaction_type)`) | `amfi_code → dim_fund`, `date_key → dim_date` |
| `fact_performance` | Core Fact | `data/processed/07_scheme_performance.csv` | 40 | 22 | `amfi_code` | `amfi_code → dim_fund` |
| `fact_aum` | Core Fact | `data/processed/03_aum_by_fund_house.csv` | 90 | 6 | `(date_key, fund_house)` | `date_key → dim_date` |
| `fact_sip_inflows` | Supp. Fact | `data/processed/04_monthly_sip_inflows.csv` | 48 | 7 | `month` | `date_key → dim_date` |
| `fact_category_inflows` | Supp. Fact | `data/processed/05_category_inflows.csv` | 144 | 4 | `(month, category)` | `date_key → dim_date` |
| `fact_folio_count` | Supp. Fact | `data/processed/06_industry_folio_count.csv` | 21 | 7 | `month` | `date_key → dim_date` |
| `fact_portfolio_holdings` | Supp. Fact | `data/processed/09_portfolio_holdings.csv` | 322 | 9 | `(amfi_code, stock_symbol, date_key)` | `amfi_code → dim_fund`, `date_key → dim_date` |
| `fact_benchmark_indices` | Supp. Fact | `data/processed/10_benchmark_indices.csv` | 8,050 | 4 | `(date_key, index_name)` | `date_key → dim_date` |

---

## 2. Star Schema Architecture

```text
                       ┌──────────────────────┐              ┌──────────────────────┐
                       │       dim_fund       │              │       dim_date       │
                       │ PK: amfi_code (40)   │              │ PK: date_key (1,612) │
                       └────┬────┬────┬───────┘              └──┬──┬──┬──┬──┬──┬──┬─┘
                            │    │    │                         │  │  │  │  │  │  │
        ┌───────────────────┘    │    └──────────────┐          │  │  │  │  │  │  │
        ▼                        ▼                   ▼          │  │  │  │  │  │  │
 ┌─────────────┐        ┌──────────────────┐  ┌────────────────┐│  │  │  │  │  │  │
 │  fact_nav   │◄───────┼──────────────────┼──┼────────────────┘│  │  │  │  │  │  │
 │ (64,320)    │        │fact_transactions │◄─┼─────────────────┘  │  │  │  │  │  │
 └─────────────┘        │ (32,778)         │  │fact_performance│   │  │  │  │  │  │
                        └──────────────────┘  │ (40)           │   │  │  │  │  │  │
                                              └────────────────┘   │  │  │  │  │  │
  Supplementary & Macro Fact Tables linked to dim_date (& dim_fund):│  │  │  │  │  │
    • fact_aum (90) ◄──────────────────────────────────────────────┘  │  │  │  │  │
    • fact_sip_inflows (48) ◄─────────────────────────────────────────┘  │  │  │  │
    • fact_category_inflows (144) ◄──────────────────────────────────────┘  │  │  │
    • fact_folio_count (21) ◄───────────────────────────────────────────────┘  │  │
    • fact_portfolio_holdings (322, also FK → dim_fund) ◄──────────────────────┘  │
    • fact_benchmark_indices (8,050) ◄────────────────────────────────────────────┘
```

---

## 3. Data Cleaning & Validation Audit (Tasks 1–3)

### Task 1: `02_nav_history.csv` → `fact_nav`
* **Date Parsing & Sorting:** Parsed `date` to `datetime64`, formatted to strict ISO `YYYY-MM-DD`, and sorted ascending by `(amfi_code, date)`.
* **Holiday/Weekend Forward-Fill:** Raw file contained 46,000 rows (40 schemes × 1,150 Monday–Friday trading days from `2022-01-03` to `2026-05-29`). Reindexed each scheme across all **1,608 calendar days** and forward-filled **18,320 weekend/holiday rows**, producing **64,320** continuous daily NAV records. Added `is_ffilled` (`0` = original trading day, `1` = forward-filled weekend/holiday).
* **Deduplication & Domain Check:** 0 duplicate `(amfi_code, date)` pairs; 100% of rows validated `nav > 0` and 100% FK match to `dim_fund.amfi_code`.

### Task 2: `08_investor_transactions.csv` → `fact_transactions`
* **Transaction Type Standardization:** Canonicalized `transaction_type` to enum `{'SIP', 'Lumpsum', 'Redemption'}` (`SIP`: 19,716; `Lumpsum`: 8,095; `Redemption`: 4,967).
* **Amount & Date Validation:** Validated 100% of 32,778 rows have `amount_inr > 0` (`₹400` – `₹597,498`) and strict ISO `YYYY-MM-DD` `transaction_date` (`2024-01-01` – `2025-05-30`).
* **KYC Status Enum Check:** Validated 100% of rows fall within `{'Verified', 'Pending'}` (`Verified`: 30,146 [92.0%]; `Pending`: 2,632 [8.0%]).
* **Geographic Normalization:** Remapped NCR state–city mismatches (`Gurugram`: 873 rows `Delhi → Haryana`; `Noida`: 838 rows `Delhi → Uttar Pradesh`) so every city maps 1-to-1 to its state. Note: 880 SIP rows fall in `₹400–₹499` (below the `₹500` scheme minimum) and are preserved for auditability.

### Task 3: `07_scheme_performance.csv` → `fact_performance`
* **Numeric Return Validation:** Verified all return columns (`return_1yr_pct`, `return_3yr_pct`, `return_5yr_pct`, `benchmark_3yr_pct`) are valid numeric floats with zero nulls.
* **Expense Ratio Range Check (`0.1% – 2.5%`):** All 40/40 schemes fall within `0.55% – 1.64%` (`expense_ratio_in_range = 1` for all rows; `0` violations).
* **Anomaly Flagging (`anomaly_flag` & `anomaly_notes`):** Flagged **13 schemes** across 4 analytical anomaly rules:
  * `EXTREME_RISK_RATIO` (3 schemes): Liquid funds (`120507`, `120844`, `101208`) with Sharpe > 5.0 and Sortino > 8.7 driven by `std_dev_ann_pct = 0.50%`.
  * `DIRECT_UNDERPERFORMS_REGULAR_3Y` (5 schemes): Direct plans (`118633`, `119552`, `119599`, `125497`, `125498`) reporting lower 3-year return than their paired Regular plan despite lower TER.
  * `SEVERE_DRAWDOWN_GT_30PCT` (5 schemes): Schemes with `max_drawdown_pct < -30%` (`118634`, `119094`, `125497`, `125498`, `148568`).
  * `HIGH_PASSIVE_TER` (2 schemes): Passive index/ETF schemes with TER > 0.75% (`102885` at `1.57%`, `118635` at `0.89%`).

### Additional Cleaning Across Remaining 7 CSVs
* `01_fund_master.csv`: ISO `launch_date`, exact numeric dtypes, verified TER within `0.1%–2.5%`.
* `03_aum_by_fund_house.csv`: Verified `aum_lakh_crore * 100,000 == aum_crore` across all 90 rows and 100% AMC match.
* `04_monthly_sip_inflows.csv`: Validated 48 contiguous months (`2022-01`–`2025-12`); preserved 12 structural `NULL`s in 2022 `yoy_growth_pct`; noted `2025-04` `new_sip_accounts_lakh` spike (`46.00` lakh).
* `05_category_inflows.csv`: Converted whole-number float `net_inflow_crore` to `INTEGER` across 12 FY25 months × 12 categories.
* `06_industry_folio_count.csv`: Validated 21 snapshots; asset-class folio sums reconcile within `±0.01` crore rounding tolerance.
* `09_portfolio_holdings.csv`: Uppercased NSE tickers; verified all 34 equity schemes sum to `99.98%–100.02%` weight (6 debt schemes rightly excluded).
* `10_benchmark_indices.csv`: Verified 7 indices × 1,150 trading days (`2022-01-03`–`2026-05-29`), all `close_value > 0`.

---

## 4. Detailed Table & Column Definitions

### 4.1 `dim_fund` (`data/processed/01_fund_master.csv` | 40 rows)
Master dimension table describing all 40 Indian mutual fund schemes across 10 AMCs.

| Column | SQLite Type | Constraints | Business Definition | Observed Domain / Range | Source Reference |
|---|---|---|---|---|---|
| `amfi_code` | `INTEGER` | `PRIMARY KEY` | Unique 6-digit AMFI scheme code | `100016` – `149324` | `01_fund_master.csv` |
| `fund_house` | `TEXT` | `NOT NULL`, Indexed | Asset Management Company (AMC) name | 10 Indian AMCs | `01_fund_master.csv` |
| `scheme_name` | `TEXT` | `NOT NULL`, `UNIQUE` | Official mutual fund scheme name (plan + option) | 40 unique schemes | `01_fund_master.csv` |
| `category` | `TEXT` | `NOT NULL`, `CHECK` | Broad SEBI asset class | `Equity` (34), `Debt` (6) | `01_fund_master.csv` |
| `sub_category` | `TEXT` | `NOT NULL`, Indexed | Granular SEBI scheme classification | 12 sub-categories | `01_fund_master.csv` |
| `plan` | `TEXT` | `NOT NULL`, `CHECK` | Distribution channel (`Direct` vs `Regular`) | `Regular` (32), `Direct` (8) | `01_fund_master.csv` |
| `launch_date` | `TEXT` | `NOT NULL`, `YYYY-MM-DD` | Scheme inception date | `1996-09-11` – `2015-12-28` | `01_fund_master.csv` |
| `benchmark` | `TEXT` | `NOT NULL` | Official SEBI TRI/CRISIL performance benchmark | 10 benchmark indices | `01_fund_master.csv` |
| `expense_ratio_pct` | `REAL` | `NOT NULL`, `CHECK [0.1, 2.5]` | Annual Total Expense Ratio (TER %) | `0.55` – `1.64` | `01_fund_master.csv` |
| `exit_load_pct` | `REAL` | `NOT NULL`, `CHECK [0, 5]` | Early redemption exit load (%) | `0.00`, `0.50`, `1.00` | `01_fund_master.csv` |
| `min_sip_amount` | `INTEGER` | `NOT NULL`, `CHECK > 0` | Minimum monthly SIP installment (INR) | `500` | `01_fund_master.csv` |
| `min_lumpsum_amount` | `INTEGER` | `NOT NULL`, `CHECK > 0` | Minimum one-time lumpsum purchase (INR) | `100`, `1,000`, `5,000` | `01_fund_master.csv` |
| `fund_manager` | `TEXT` | `NOT NULL` | Primary portfolio manager | 29 distinct managers | `01_fund_master.csv` |
| `risk_category` | `TEXT` | `NOT NULL`, `CHECK` | SEBI Risk-o-Meter rating | `Low` to `Very High` (5 levels) | `01_fund_master.csv` |
| `sebi_category_code` | `TEXT` | `NOT NULL` | Internal/SEBI category identifier code | 9 codes (`EC01`–`EC06`, `EI01`, `DC01`, `DC02`) | `01_fund_master.csv` |

---

### 4.2 `dim_date` (Conformed Calendar Dimension | 1,612 rows)
Generated calendar dimension spanning `2022-01-01` through `2026-05-31`, supporting both Gregorian calendar and Indian Fiscal Year (April–March) rollups.

| Column | SQLite Type | Constraints | Business Definition | Observed Domain / Range | Source Reference |
|---|---|---|---|---|---|
| `date_key` | `INTEGER` | `PRIMARY KEY` | Surrogate date key in `YYYYMMDD` integer format | `20220101` – `20260531` | Generated in `load_to_sqlite.py` |
| `full_date` | `TEXT` | `NOT NULL`, `UNIQUE` | ISO 8601 calendar date (`YYYY-MM-DD`) | `2022-01-01` – `2026-05-31` | Generated in `load_to_sqlite.py` |
| `year` | `INTEGER` | `NOT NULL` | Gregorian calendar year | `2022` – `2026` | Generated |
| `quarter` | `INTEGER` | `NOT NULL`, `CHECK 1..4` | Calendar quarter | `1` – `4` | Generated |
| `month` | `INTEGER` | `NOT NULL`, `CHECK 1..12` | Calendar month number | `1` – `12` | Generated |
| `month_name` | `TEXT` | `NOT NULL` | Full English month name | `January` – `December` | Generated |
| `year_month` | `TEXT` | `NOT NULL`, Indexed | Year-month rollup key (`YYYY-MM`) | `2022-01` – `2026-05` | Generated |
| `day` | `INTEGER` | `NOT NULL`, `CHECK 1..31` | Day of month | `1` – `31` | Generated |
| `day_of_week` | `INTEGER` | `NOT NULL`, `CHECK 0..6` | ISO weekday index (`0` = Monday, `6` = Sunday) | `0` – `6` | Generated |
| `day_name` | `TEXT` | `NOT NULL` | Day of week label | `Monday` – `Sunday` | Generated |
| `is_weekend` | `INTEGER` | `NOT NULL`, `CHECK 0/1` | Weekend flag (`1` = Sat/Sun, `0` = Mon–Fri) | `0`, `1` | Generated |
| `fiscal_year` | `TEXT` | `NOT NULL`, Indexed | Indian Fiscal Year (Apr 1 – Mar 31) | `FY2021-22` – `FY2026-27` | Generated |
| `fiscal_quarter` | `TEXT` | `NOT NULL`, Indexed | Indian Fiscal Quarter (`Q1` = Apr–Jun … `Q4` = Jan–Mar) | `Q1` – `Q4` | Generated |

---

### 4.3 `fact_nav` (`data/processed/02_nav_history.csv` | 64,320 rows)
Continuous daily Net Asset Value time series for all 40 schemes (1,608 daily calendar rows per scheme).

| Column | SQLite Type | Constraints | Business Definition | Observed Domain / Range | Source Reference |
|---|---|---|---|---|---|
| `amfi_code` | `INTEGER` | `PK`, `FK → dim_fund` | Mutual fund scheme identifier | 40 schemes | `02_nav_history.csv` |
| `date_key` | `INTEGER` | `PK`, `FK → dim_date` | Surrogate date key (`YYYYMMDD`) | `20220103` – `20260529` | Derived from `date` |
| `date` | `TEXT` | `NOT NULL`, `YYYY-MM-DD` | Calendar date | `2022-01-03` – `2026-05-29` | `02_nav_history.csv` |
| `nav` | `REAL` | `NOT NULL`, `CHECK > 0` | Net Asset Value per unit (INR, 4 dp) | `26.1366` – `4268.5497` | `02_nav_history.csv` |
| `is_ffilled` | `INTEGER` | `NOT NULL`, `CHECK 0/1` | `0` = original trading-day NAV (46,000 rows); `1` = forward-filled weekend/holiday (18,320 rows) | `0`, `1` | Cleaning Task 1 |

---

### 4.4 `fact_transactions` (`data/processed/08_investor_transactions.csv` | 32,778 rows)
Retail investor-level SIP, Lumpsum, and Redemption ledger covering 5,000 unique investors.

| Column | SQLite Type | Constraints | Business Definition | Observed Domain / Range | Source Reference |
|---|---|---|---|---|---|
| `tx_id` | `INTEGER` | `PRIMARY KEY AUTOINCREMENT` | Surrogate transaction identifier | `1` – `32,778` | Generated in SQLite |
| `investor_id` | `TEXT` | `NOT NULL`, `UNIQUE` composite | Anonymized retail investor identifier | `INV000001` – `INV005000` | `08_investor_transactions.csv` |
| `date_key` | `INTEGER` | `NOT NULL`, `FK → dim_date` | Transaction date key (`YYYYMMDD`) | `20240101` – `20250530` | Derived from `transaction_date` |
| `transaction_date` | `TEXT` | `NOT NULL`, `YYYY-MM-DD` | Transaction date | `2024-01-01` – `2025-05-30` | `08_investor_transactions.csv` |
| `amfi_code` | `INTEGER` | `NOT NULL`, `FK → dim_fund` | Target mutual fund scheme | 40 schemes | `08_investor_transactions.csv` |
| `transaction_type` | `TEXT` | `NOT NULL`, `CHECK` | Standardized flow type | `SIP`, `Lumpsum`, `Redemption` | `08_investor_transactions.csv` |
| `amount_inr` | `INTEGER` | `NOT NULL`, `CHECK > 0` | Transaction value in Indian Rupees (₹) | `400` – `597,498` | `08_investor_transactions.csv` |
| `state` | `TEXT` | `NOT NULL`, Indexed | Investor state (NCR normalized) | 12 Indian states/UTs | `08_investor_transactions.csv` |
| `city` | `TEXT` | `NOT NULL`, Indexed | Investor city (1:1 with `state`) | 24 cities | `08_investor_transactions.csv` |
| `city_tier` | `TEXT` | `NOT NULL`, `CHECK` | SEBI geography tier (`T30` Top-30 vs `B30` Beyond-30) | `T30` (21,719), `B30` (11,059) | `08_investor_transactions.csv` |
| `age_group` | `TEXT` | `NOT NULL`, `CHECK` | Investor age cohort | `18-25`, `26-35`, `36-45`, `46-55`, `56+` | `08_investor_transactions.csv` |
| `gender` | `TEXT` | `NOT NULL`, `CHECK` | Investor gender | `Male`, `Female` | `08_investor_transactions.csv` |
| `annual_income_lakh` | `REAL` | `NOT NULL`, `CHECK > 0` | Annual income in ₹ Lakh (1 dp) | `3.0` – `99.7` | `08_investor_transactions.csv` |
| `payment_mode` | `TEXT` | `NOT NULL`, `CHECK` | Settlement payment channel | `UPI`, `Net Banking`, `Mandate`, `Cheque` | `08_investor_transactions.csv` |
| `kyc_status` | `TEXT` | `NOT NULL`, `CHECK` | Transaction-level KYC compliance enum | `Verified`, `Pending` | `08_investor_transactions.csv` |

---

### 4.5 `fact_performance` (`data/processed/07_scheme_performance.csv` | 40 rows)
Point-in-time scheme performance, risk ratios, AUM, Morningstar rating, TER compliance, and anomaly flags.

| Column | SQLite Type | Constraints | Business Definition | Observed Domain / Range | Source Reference |
|---|---|---|---|---|---|
| `amfi_code` | `INTEGER` | `PK`, `FK → dim_fund` | Scheme identifier (1:1 with `dim_fund`) | 40 schemes | `07_scheme_performance.csv` |
| `scheme_name` | `TEXT` | `NOT NULL` | Official scheme name | 40 unique | `07_scheme_performance.csv` |
| `fund_house` | `TEXT` | `NOT NULL` | Managing AMC | 10 AMCs | `07_scheme_performance.csv` |
| `category` | `TEXT` | `NOT NULL` | Scheme sub-category (matches `dim_fund.sub_category`) | 12 categories | `07_scheme_performance.csv` |
| `plan` | `TEXT` | `NOT NULL`, `CHECK` | Distribution plan | `Regular`, `Direct` | `07_scheme_performance.csv` |
| `return_1yr_pct` | `REAL` | `NOT NULL` | 1-year annualized return (%) | `4.26` – `24.93` | `07_scheme_performance.csv` |
| `return_3yr_pct` | `REAL` | `NOT NULL` | 3-year annualized CAGR (%) | `5.14` – `23.39` | `07_scheme_performance.csv` |
| `return_5yr_pct` | `REAL` | `NOT NULL` | 5-year annualized CAGR (%) | `5.43` – `23.80` | `07_scheme_performance.csv` |
| `benchmark_3yr_pct` | `REAL` | `NOT NULL` | 3-year benchmark annualized return (%) | `3.96` – `22.16` | `07_scheme_performance.csv` |
| `alpha` | `REAL` | `NOT NULL` | 3-year excess return (`return_3yr_pct - benchmark_3yr_pct`) | `0.51` – `1.98` | `07_scheme_performance.csv` |
| `beta` | `REAL` | `NOT NULL`, `CHECK >= 0` | Systematic sensitivity vs. benchmark | `0.22` – `1.04` | `07_scheme_performance.csv` |
| `sharpe_ratio` | `REAL` | `NOT NULL` | Risk-adjusted return per unit total volatility | `0.80` – `7.68` | `07_scheme_performance.csv` |
| `sortino_ratio` | `REAL` | `NOT NULL` | Risk-adjusted return per unit downside deviation | `1.03` – `10.37` | `07_scheme_performance.csv` |
| `std_dev_ann_pct` | `REAL` | `NOT NULL`, `CHECK >= 0` | Annualized volatility (%) | `0.50` – `25.00` | `07_scheme_performance.csv` |
| `max_drawdown_pct` | `REAL` | `NOT NULL`, `CHECK <= 0` | Maximum historical peak-to-trough decline (%) | `-33.50` – `-2.23` | `07_scheme_performance.csv` |
| `aum_crore` | `INTEGER` | `NOT NULL`, `CHECK > 0` | Scheme Assets Under Management (₹ Crore) | `979` – `49,046` | `07_scheme_performance.csv` |
| `expense_ratio_pct` | `REAL` | `NOT NULL`, `CHECK [0.1, 2.5]` | Total Expense Ratio (% p.a.) | `0.55` – `1.64` | `07_scheme_performance.csv` |
| `morningstar_rating` | `INTEGER` | `NOT NULL`, `CHECK 1..5` | Morningstar star rating | `3` (7), `4` (16), `5` (17) | `07_scheme_performance.csv` |
| `risk_grade` | `TEXT` | `NOT NULL`, `CHECK` | SEBI Risk-o-Meter grade | 5 levels | `07_scheme_performance.csv` |
| `expense_ratio_in_range` | `INTEGER` | `NOT NULL`, `CHECK 0/1` | `1` if TER ∈ `[0.1%, 2.5%]`, else `0` | `1` (40/40) | Cleaning Task 3 |
| `anomaly_flag` | `INTEGER` | `NOT NULL`, `CHECK 0/1` | `1` if any statistical/domain anomaly triggered | `0` (27), `1` (13) | Cleaning Task 3 |
| `anomaly_notes` | `TEXT` | `NOT NULL` | Semicolon-delimited anomaly codes or `OK` | 13 flagged / 27 `OK` | Cleaning Task 3 |

---

### 4.6 `fact_aum` (`data/processed/03_aum_by_fund_house.csv` | 90 rows)
Periodic AMC-level Assets Under Management across 10 fund houses and 9 reporting dates.

| Column | SQLite Type | Constraints | Business Definition | Observed Domain / Range | Source Reference |
|---|---|---|---|---|---|
| `date_key` | `INTEGER` | `PK`, `FK → dim_date` | Snapshot reporting date key (`YYYYMMDD`) | `20220331` – `20251231` | Derived from `date` |
| `date` | `TEXT` | `NOT NULL`, `YYYY-MM-DD` | Reporting period-end date | 9 reporting dates | `03_aum_by_fund_house.csv` |
| `fund_house` | `TEXT` | `PK`, Indexed | Asset Management Company name | 10 AMCs | `03_aum_by_fund_house.csv` |
| `aum_lakh_crore` | `REAL` | `NOT NULL`, `CHECK > 0` | AMC AUM in ₹ Lakh Crore | `1.05` – `12.50` | `03_aum_by_fund_house.csv` |
| `aum_crore` | `INTEGER` | `NOT NULL`, `CHECK > 0` | AMC AUM in ₹ Crore (`= aum_lakh_crore * 100,000`) | `105,000` – `1,250,000` | `03_aum_by_fund_house.csv` |
| `num_schemes` | `INTEGER` | `NOT NULL`, `CHECK > 0` | Total active schemes managed by the AMC | `56` – `216` | `03_aum_by_fund_house.csv` |

---

### 4.7 Supplementary Macro & Portfolio Fact Tables

#### `fact_sip_inflows` (`data/processed/04_monthly_sip_inflows.csv` | 48 rows)
| Column | SQLite Type | Constraints | Business Definition | Observed Range |
|---|---|---|---|---|
| `month` | `TEXT` | `PRIMARY KEY` | Reporting month (`YYYY-MM`) | `2022-01` – `2025-12` |
| `date_key` | `INTEGER` | `NOT NULL`, `FK → dim_date` | Month-start surrogate key (`YYYYMM01`) | `20220101` – `20251201` |
| `sip_inflow_crore` | `INTEGER` | `NOT NULL`, `CHECK > 0` | Monthly industry SIP inflows (₹ Crore) | `11,438` – `31,002` |
| `active_sip_accounts_crore` | `REAL` | `NOT NULL`, `CHECK > 0` | Active industry SIP accounts (Crore) | `4.91` – `9.35` |
| `new_sip_accounts_lakh` | `REAL` | `NOT NULL`, `CHECK >= 0` | New SIP registrations (Lakh; spike of `46.00` in `2025-04`) | `7.50` – `46.00` |
| `sip_aum_lakh_crore` | `REAL` | `NOT NULL`, `CHECK > 0` | Cumulative SIP AUM (₹ Lakh Crore) | `4.80` – `15.90` |
| `yoy_growth_pct` | `REAL` | Nullable | YoY % growth in `sip_inflow_crore` (`NULL` for all 12 months of 2022) | `15.80` – `53.05` |

#### `fact_category_inflows` (`data/processed/05_category_inflows.csv` | 144 rows)
| Column | SQLite Type | Constraints | Business Definition | Observed Range |
|---|---|---|---|---|
| `month` | `TEXT` | `PK` | FY 2024–25 reporting month (`YYYY-MM`) | `2024-04` – `2025-03` |
| `date_key` | `INTEGER` | `NOT NULL`, `FK → dim_date` | Month-start surrogate key (`YYYYMM01`) | `20240401` – `20250301` |
| `category` | `TEXT` | `PK`, Indexed | AMFI mutual fund category | 12 categories |
| `net_inflow_crore` | `INTEGER` | `NOT NULL` | Net monthly inflow (₹ Crore) | `437` – `41,952` |

#### `fact_folio_count` (`data/processed/06_industry_folio_count.csv` | 21 rows)
| Column | SQLite Type | Constraints | Business Definition | Observed Range |
|---|---|---|---|---|
| `month` | `TEXT` | `PRIMARY KEY` | Snapshot month (`YYYY-MM`) | `2022-01` – `2025-12` (21 snapshots) |
| `date_key` | `INTEGER` | `NOT NULL`, `FK → dim_date` | Month-start surrogate key (`YYYYMM01`) | `20220101` – `20251201` |
| `total_folios_crore` | `REAL` | `NOT NULL`, `CHECK > 0` | Total industry folios (Crore) | `13.26` – `26.12` |
| `equity_folios_crore` | `REAL` | `NOT NULL`, `CHECK >= 0` | Equity scheme folios (Crore) | `9.28` – `18.28` |
| `debt_folios_crore` | `REAL` | `NOT NULL`, `CHECK >= 0` | Debt scheme folios (Crore) | `1.86` – `3.66` |
| `hybrid_folios_crore` | `REAL` | `NOT NULL`, `CHECK >= 0` | Hybrid scheme folios (Crore) | `0.80` – `1.57` |
| `others_folios_crore` | `REAL` | `NOT NULL`, `CHECK >= 0` | Index/ETF/FoF/other folios (Crore) | `1.33` – `2.61` |

#### `fact_portfolio_holdings` (`data/processed/09_portfolio_holdings.csv` | 322 rows)
| Column | SQLite Type | Constraints | Business Definition | Observed Range |
|---|---|---|---|---|
| `amfi_code` | `INTEGER` | `PK`, `FK → dim_fund` | Equity scheme identifier | 34 equity schemes |
| `stock_symbol` | `TEXT` | `PK`, Indexed | Uppercased NSE equity ticker | 30 unique stocks |
| `stock_name` | `TEXT` | `NOT NULL` | Listed company full name | 30 companies |
| `sector` | `TEXT` | `NOT NULL`, Indexed | Industry sector classification | 14 sectors |
| `weight_pct` | `REAL` | `NOT NULL`, `CHECK (0, 100]` | Portfolio weight % (sums to `99.98%–100.02%` per scheme) | `0.99` – `38.18` |
| `market_value_cr` | `REAL` | `NOT NULL`, `CHECK >= 0` | Reported position value (₹ Crore) | `55.74` – `1,999.50` |
| `current_price_inr` | `REAL` | `NOT NULL`, `CHECK > 0` | Snapshot share price (INR) | `246.78` – `7,942.96` |
| `date_key` | `INTEGER` | `PK`, `FK → dim_date` | Portfolio disclosure date key (`20251231`) | `20251231` |
| `portfolio_date` | `TEXT` | `NOT NULL`, `YYYY-MM-DD` | Portfolio disclosure date | `2025-12-31` |

#### `fact_benchmark_indices` (`data/processed/10_benchmark_indices.csv` | 8,050 rows)
| Column | SQLite Type | Constraints | Business Definition | Observed Range |
|---|---|---|---|---|
| `date_key` | `INTEGER` | `PK`, `FK → dim_date` | Trading date key (`YYYYMMDD`) | `20220103` – `20260529` |
| `date` | `TEXT` | `NOT NULL`, `YYYY-MM-DD` | Trading date (Mon–Fri, 1,150 days) | `2022-01-03` – `2026-05-29` |
| `index_name` | `TEXT` | `PK`, Indexed | Standardized benchmark index key | 7 indices (`NIFTY50`, `NIFTY100`, `NIFTY500`, `NIFTY_MIDCAP150`, `BSE_SMALLCAP`, `CRISIL_GILT`, `CRISIL_LIQUID`) |
| `close_value` | `REAL` | `NOT NULL`, `CHECK > 0` | Daily closing index level | `1,444.13` – `79,075.39` |
