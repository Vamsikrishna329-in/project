-- =============================================================================
-- Bluestock Mutual Fund Analytics — SQLite Star Schema DDL
-- Database:   bluestock_mf.db
-- Dimensions: dim_fund, dim_date
-- Core Facts: fact_nav, fact_transactions, fact_performance, fact_aum
-- Supp Facts: fact_sip_inflows, fact_category_inflows, fact_folio_count,
--             fact_portfolio_holdings, fact_benchmark_indices
-- =============================================================================

PRAGMA foreign_keys = ON;

DROP TABLE IF EXISTS fact_benchmark_indices;
DROP TABLE IF EXISTS fact_portfolio_holdings;
DROP TABLE IF EXISTS fact_folio_count;
DROP TABLE IF EXISTS fact_category_inflows;
DROP TABLE IF EXISTS fact_sip_inflows;
DROP TABLE IF EXISTS fact_aum;
DROP TABLE IF EXISTS fact_performance;
DROP TABLE IF EXISTS fact_transactions;
DROP TABLE IF EXISTS fact_nav;
DROP TABLE IF EXISTS dim_date;
DROP TABLE IF EXISTS dim_fund;

-- -----------------------------------------------------------------------------
-- DIMENSION 1: dim_fund (Source: data/processed/01_fund_master.csv)
-- -----------------------------------------------------------------------------
CREATE TABLE dim_fund (
    amfi_code          INTEGER PRIMARY KEY,
    fund_house         TEXT    NOT NULL,
    scheme_name        TEXT    NOT NULL UNIQUE,
    category           TEXT    NOT NULL CHECK (category IN ('Equity', 'Debt', 'Hybrid', 'Others')),
    sub_category       TEXT    NOT NULL,
    plan               TEXT    NOT NULL CHECK (plan IN ('Regular', 'Direct')),
    launch_date        TEXT    NOT NULL CHECK (length(launch_date) = 10),
    benchmark          TEXT    NOT NULL,
    expense_ratio_pct  REAL    NOT NULL CHECK (expense_ratio_pct >= 0.1 AND expense_ratio_pct <= 2.5),
    exit_load_pct      REAL    NOT NULL CHECK (exit_load_pct >= 0 AND exit_load_pct <= 5.0),
    min_sip_amount     INTEGER NOT NULL CHECK (min_sip_amount > 0),
    min_lumpsum_amount INTEGER NOT NULL CHECK (min_lumpsum_amount > 0),
    fund_manager       TEXT    NOT NULL,
    risk_category      TEXT    NOT NULL CHECK (risk_category IN ('Low', 'Moderate', 'Moderately High', 'High', 'Very High')),
    sebi_category_code TEXT    NOT NULL
);

-- -----------------------------------------------------------------------------
-- DIMENSION 2: dim_date (Conformed Calendar Dimension: 2022-01-01 to 2026-05-31)
-- -----------------------------------------------------------------------------
CREATE TABLE dim_date (
    date_key       INTEGER PRIMARY KEY,         -- YYYYMMDD integer surrogate key
    full_date      TEXT    NOT NULL UNIQUE CHECK (length(full_date) = 10),
    year           INTEGER NOT NULL,
    quarter        INTEGER NOT NULL CHECK (quarter BETWEEN 1 AND 4),
    month          INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
    month_name     TEXT    NOT NULL,
    year_month     TEXT    NOT NULL CHECK (length(year_month) = 7),
    day            INTEGER NOT NULL CHECK (day BETWEEN 1 AND 31),
    day_of_week    INTEGER NOT NULL CHECK (day_of_week BETWEEN 0 AND 6), -- 0=Mon..6=Sun
    day_name       TEXT    NOT NULL,
    is_weekend     INTEGER NOT NULL CHECK (is_weekend IN (0, 1)),
    fiscal_year    TEXT    NOT NULL,            -- Indian FY (Apr-Mar), e.g., FY2024-25
    fiscal_quarter TEXT    NOT NULL             -- Q1..Q4 within Indian FY
);

-- -----------------------------------------------------------------------------
-- CORE FACT 1: fact_nav (Source: data/processed/02_nav_history.csv)
-- Continuous daily NAV history with weekend/holiday forward-fill flag.
-- -----------------------------------------------------------------------------
CREATE TABLE fact_nav (
    amfi_code  INTEGER NOT NULL,
    date_key   INTEGER NOT NULL,
    date       TEXT    NOT NULL CHECK (length(date) = 10),
    nav        REAL    NOT NULL CHECK (nav > 0),
    is_ffilled INTEGER NOT NULL DEFAULT 0 CHECK (is_ffilled IN (0, 1)),
    PRIMARY KEY (amfi_code, date_key),
    FOREIGN KEY (amfi_code) REFERENCES dim_fund (amfi_code) ON UPDATE CASCADE ON DELETE RESTRICT,
    FOREIGN KEY (date_key)  REFERENCES dim_date (date_key)  ON UPDATE CASCADE ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- CORE FACT 2: fact_transactions (Source: data/processed/08_investor_transactions.csv)
-- Retail investor SIP, Lumpsum, and Redemption transaction ledger.
-- -----------------------------------------------------------------------------
CREATE TABLE fact_transactions (
    tx_id              INTEGER PRIMARY KEY AUTOINCREMENT,
    investor_id        TEXT    NOT NULL,
    date_key           INTEGER NOT NULL,
    transaction_date   TEXT    NOT NULL CHECK (length(transaction_date) = 10),
    amfi_code          INTEGER NOT NULL,
    transaction_type   TEXT    NOT NULL CHECK (transaction_type IN ('SIP', 'Lumpsum', 'Redemption')),
    amount_inr         INTEGER NOT NULL CHECK (amount_inr > 0),
    state              TEXT    NOT NULL,
    city               TEXT    NOT NULL,
    city_tier          TEXT    NOT NULL CHECK (city_tier IN ('T30', 'B30')),
    age_group          TEXT    NOT NULL CHECK (age_group IN ('18-25', '26-35', '36-45', '46-55', '56+')),
    gender             TEXT    NOT NULL CHECK (gender IN ('Male', 'Female')),
    annual_income_lakh REAL    NOT NULL CHECK (annual_income_lakh > 0),
    payment_mode       TEXT    NOT NULL CHECK (payment_mode IN ('UPI', 'Net Banking', 'Mandate', 'Cheque')),
    kyc_status         TEXT    NOT NULL CHECK (kyc_status IN ('Verified', 'Pending')),
    UNIQUE (investor_id, date_key, amfi_code, transaction_type),
    FOREIGN KEY (amfi_code) REFERENCES dim_fund (amfi_code) ON UPDATE CASCADE ON DELETE RESTRICT,
    FOREIGN KEY (date_key)  REFERENCES dim_date (date_key)  ON UPDATE CASCADE ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- CORE FACT 3: fact_performance (Source: data/processed/07_scheme_performance.csv)
-- Scheme risk-return snapshot, TER validation, and anomaly flags.
-- -----------------------------------------------------------------------------
CREATE TABLE fact_performance (
    amfi_code              INTEGER PRIMARY KEY,
    scheme_name            TEXT    NOT NULL,
    fund_house             TEXT    NOT NULL,
    category               TEXT    NOT NULL,
    plan                   TEXT    NOT NULL CHECK (plan IN ('Regular', 'Direct')),
    return_1yr_pct         REAL    NOT NULL,
    return_3yr_pct         REAL    NOT NULL,
    return_5yr_pct         REAL    NOT NULL,
    benchmark_3yr_pct      REAL    NOT NULL,
    alpha                  REAL    NOT NULL,
    beta                   REAL    NOT NULL CHECK (beta >= 0),
    sharpe_ratio           REAL    NOT NULL,
    sortino_ratio          REAL    NOT NULL,
    std_dev_ann_pct        REAL    NOT NULL CHECK (std_dev_ann_pct >= 0),
    max_drawdown_pct       REAL    NOT NULL CHECK (max_drawdown_pct <= 0),
    aum_crore              INTEGER NOT NULL CHECK (aum_crore > 0),
    expense_ratio_pct      REAL    NOT NULL CHECK (expense_ratio_pct >= 0.1 AND expense_ratio_pct <= 2.5),
    morningstar_rating     INTEGER NOT NULL CHECK (morningstar_rating BETWEEN 1 AND 5),
    risk_grade             TEXT    NOT NULL CHECK (risk_grade IN ('Low', 'Moderate', 'Moderately High', 'High', 'Very High')),
    expense_ratio_in_range INTEGER NOT NULL CHECK (expense_ratio_in_range IN (0, 1)),
    anomaly_flag           INTEGER NOT NULL CHECK (anomaly_flag IN (0, 1)),
    anomaly_notes          TEXT    NOT NULL,
    FOREIGN KEY (amfi_code) REFERENCES dim_fund (amfi_code) ON UPDATE CASCADE ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- CORE FACT 4: fact_aum (Source: data/processed/03_aum_by_fund_house.csv)
-- Periodic AMC-level Assets Under Management snapshots.
-- -----------------------------------------------------------------------------
CREATE TABLE fact_aum (
    date_key       INTEGER NOT NULL,
    date           TEXT    NOT NULL CHECK (length(date) = 10),
    fund_house     TEXT    NOT NULL,
    aum_lakh_crore REAL    NOT NULL CHECK (aum_lakh_crore > 0),
    aum_crore      INTEGER NOT NULL CHECK (aum_crore > 0),
    num_schemes    INTEGER NOT NULL CHECK (num_schemes > 0),
    PRIMARY KEY (date_key, fund_house),
    FOREIGN KEY (date_key) REFERENCES dim_date (date_key) ON UPDATE CASCADE ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- SUPPLEMENTARY FACT 5: fact_sip_inflows (Source: data/processed/04_monthly_sip_inflows.csv)
-- -----------------------------------------------------------------------------
CREATE TABLE fact_sip_inflows (
    month                     TEXT    PRIMARY KEY CHECK (length(month) = 7),
    date_key                  INTEGER NOT NULL, -- Month start YYYYMM01
    sip_inflow_crore          INTEGER NOT NULL CHECK (sip_inflow_crore > 0),
    active_sip_accounts_crore REAL    NOT NULL CHECK (active_sip_accounts_crore > 0),
    new_sip_accounts_lakh     REAL    NOT NULL CHECK (new_sip_accounts_lakh >= 0),
    sip_aum_lakh_crore        REAL    NOT NULL CHECK (sip_aum_lakh_crore > 0),
    yoy_growth_pct            REAL,
    FOREIGN KEY (date_key) REFERENCES dim_date (date_key) ON UPDATE CASCADE ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- SUPPLEMENTARY FACT 6: fact_category_inflows (Source: data/processed/05_category_inflows.csv)
-- -----------------------------------------------------------------------------
CREATE TABLE fact_category_inflows (
    month            TEXT    NOT NULL CHECK (length(month) = 7),
    date_key         INTEGER NOT NULL, -- Month start YYYYMM01
    category         TEXT    NOT NULL,
    net_inflow_crore INTEGER NOT NULL,
    PRIMARY KEY (month, category),
    FOREIGN KEY (date_key) REFERENCES dim_date (date_key) ON UPDATE CASCADE ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- SUPPLEMENTARY FACT 7: fact_folio_count (Source: data/processed/06_industry_folio_count.csv)
-- -----------------------------------------------------------------------------
CREATE TABLE fact_folio_count (
    month               TEXT    PRIMARY KEY CHECK (length(month) = 7),
    date_key            INTEGER NOT NULL, -- Month start YYYYMM01
    total_folios_crore  REAL    NOT NULL CHECK (total_folios_crore > 0),
    equity_folios_crore REAL    NOT NULL CHECK (equity_folios_crore >= 0),
    debt_folios_crore   REAL    NOT NULL CHECK (debt_folios_crore >= 0),
    hybrid_folios_crore REAL    NOT NULL CHECK (hybrid_folios_crore >= 0),
    others_folios_crore REAL    NOT NULL CHECK (others_folios_crore >= 0),
    FOREIGN KEY (date_key) REFERENCES dim_date (date_key) ON UPDATE CASCADE ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- SUPPLEMENTARY FACT 8: fact_portfolio_holdings (Source: data/processed/09_portfolio_holdings.csv)
-- -----------------------------------------------------------------------------
CREATE TABLE fact_portfolio_holdings (
    amfi_code         INTEGER NOT NULL,
    stock_symbol      TEXT    NOT NULL,
    stock_name        TEXT    NOT NULL,
    sector            TEXT    NOT NULL,
    weight_pct        REAL    NOT NULL CHECK (weight_pct > 0 AND weight_pct <= 100),
    market_value_cr   REAL    NOT NULL CHECK (market_value_cr >= 0),
    current_price_inr REAL    NOT NULL CHECK (current_price_inr > 0),
    date_key          INTEGER NOT NULL,
    portfolio_date    TEXT    NOT NULL CHECK (length(portfolio_date) = 10),
    PRIMARY KEY (amfi_code, stock_symbol, date_key),
    FOREIGN KEY (amfi_code) REFERENCES dim_fund (amfi_code) ON UPDATE CASCADE ON DELETE RESTRICT,
    FOREIGN KEY (date_key)  REFERENCES dim_date (date_key)  ON UPDATE CASCADE ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- SUPPLEMENTARY FACT 9: fact_benchmark_indices (Source: data/processed/10_benchmark_indices.csv)
-- -----------------------------------------------------------------------------
CREATE TABLE fact_benchmark_indices (
    date_key    INTEGER NOT NULL,
    date        TEXT    NOT NULL CHECK (length(date) = 10),
    index_name  TEXT    NOT NULL,
    close_value REAL    NOT NULL CHECK (close_value > 0),
    PRIMARY KEY (date_key, index_name),
    FOREIGN KEY (date_key) REFERENCES dim_date (date_key) ON UPDATE CASCADE ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- INDEXES FOR STAR SCHEMA ANALYTICS
-- -----------------------------------------------------------------------------
CREATE INDEX idx_dim_fund_house        ON dim_fund (fund_house);
CREATE INDEX idx_dim_fund_cat_plan     ON dim_fund (category, sub_category, plan);
CREATE INDEX idx_dim_fund_ter          ON dim_fund (expense_ratio_pct);

CREATE INDEX idx_dim_date_ym           ON dim_date (year_month);
CREATE INDEX idx_dim_date_fy           ON dim_date (fiscal_year, fiscal_quarter);

CREATE INDEX idx_fact_nav_date         ON fact_nav (date_key, is_ffilled);

CREATE INDEX idx_fact_tx_date          ON fact_transactions (date_key);
CREATE INDEX idx_fact_tx_amfi_type     ON fact_transactions (amfi_code, transaction_type);
CREATE INDEX idx_fact_tx_geo           ON fact_transactions (state, city, city_tier);
CREATE INDEX idx_fact_tx_demo          ON fact_transactions (age_group, gender);
CREATE INDEX idx_fact_tx_kyc           ON fact_transactions (kyc_status);

CREATE INDEX idx_fact_perf_aum         ON fact_performance (aum_crore DESC);
CREATE INDEX idx_fact_perf_cat_sharpe  ON fact_performance (category, sharpe_ratio DESC);
CREATE INDEX idx_fact_perf_anomaly     ON fact_performance (anomaly_flag);

CREATE INDEX idx_fact_aum_house        ON fact_aum (fund_house, date_key);

CREATE INDEX idx_fact_cat_inflows_cat  ON fact_category_inflows (category, month);
CREATE INDEX idx_fact_holdings_sym     ON fact_portfolio_holdings (stock_symbol);
CREATE INDEX idx_fact_holdings_sector  ON fact_portfolio_holdings (sector);
CREATE INDEX idx_fact_bench_idx_date   ON fact_benchmark_indices (index_name, date_key);
