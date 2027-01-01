-- =============================================================================
-- Bluestock Mutual Fund Analytics — 10 Analytical SQL Queries (SQLite 3)
-- Target Database: bluestock_mf.db (Star Schema)
-- Required Queries: Q01–Q05 | Additional Analytical Queries: Q06–Q10
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Q01: Top 5 Funds by AUM
-- Joins dim_fund and fact_performance to rank the 5 largest mutual fund schemes.
-- -----------------------------------------------------------------------------
SELECT
    f.amfi_code,
    f.scheme_name,
    f.fund_house,
    f.category,
    f.sub_category,
    f.plan,
    p.aum_crore,
    p.return_3yr_pct,
    p.sharpe_ratio,
    f.expense_ratio_pct,
    p.morningstar_rating
FROM dim_fund f
INNER JOIN fact_performance p ON f.amfi_code = p.amfi_code
ORDER BY p.aum_crore DESC
LIMIT 5;

-- -----------------------------------------------------------------------------
-- Q02: Average NAV per Month (2022-01 to 2026-05)
-- Aggregates daily fact_nav joined to dim_date across calendar months, showing
-- overall average NAV, trading-day average NAV, and active scheme coverage.
-- -----------------------------------------------------------------------------
SELECT
    d.year_month,
    d.fiscal_year,
    COUNT(DISTINCT n.amfi_code)                                     AS schemes_tracked,
    COUNT(*)                                                        AS total_daily_obs,
    SUM(CASE WHEN n.is_ffilled = 0 THEN 1 ELSE 0 END)               AS trading_day_obs,
    ROUND(AVG(n.nav), 4)                                            AS avg_nav_all_days,
    ROUND(AVG(CASE WHEN n.is_ffilled = 0 THEN n.nav END), 4)        AS avg_nav_trading_days,
    ROUND(MIN(n.nav), 4)                                            AS min_nav,
    ROUND(MAX(n.nav), 4)                                            AS max_nav
FROM fact_nav n
INNER JOIN dim_date d ON n.date_key = d.date_key
GROUP BY d.year_month, d.fiscal_year
ORDER BY d.year_month;

-- -----------------------------------------------------------------------------
-- Q03: SIP YoY Growth (Monthly Trajectory with Calculated Verification)
-- Reports monthly industry SIP inflows, active accounts, SIP AUM, reported
-- YoY growth %, and SQL LAG(12) verification joined with dim_date.
-- -----------------------------------------------------------------------------
SELECT
    s.month,
    d.fiscal_year,
    s.sip_inflow_crore,
    LAG(s.sip_inflow_crore, 12) OVER (ORDER BY s.month)             AS prior_yr_inflow_cr,
    s.yoy_growth_pct                                                AS reported_yoy_growth_pct,
    ROUND(
        (1.0 * s.sip_inflow_crore / LAG(s.sip_inflow_crore, 12) OVER (ORDER BY s.month) - 1.0) * 100.0,
        2
    )                                                               AS calc_yoy_growth_pct,
    s.active_sip_accounts_crore,
    s.new_sip_accounts_lakh,
    s.sip_aum_lakh_crore
FROM fact_sip_inflows s
INNER JOIN dim_date d ON s.date_key = d.date_key
ORDER BY s.month;

-- -----------------------------------------------------------------------------
-- Q04: Transactions by State (Geographic Flow & Penetration Summary)
-- Summarizes retail investor activity across all 12 normalized Indian states,
-- breaking out SIP, Lumpsum, Redemption, net inflows, and T30/B30 city share.
-- -----------------------------------------------------------------------------
SELECT
    t.state,
    COUNT(DISTINCT t.investor_id)                                   AS unique_investors,
    COUNT(*)                                                        AS total_transactions,
    ROUND(100.0 * SUM(CASE WHEN t.city_tier = 'B30' THEN 1 ELSE 0 END) / COUNT(*), 2) AS b30_tx_share_pct,
    ROUND(SUM(CASE WHEN t.transaction_type = 'SIP'        THEN t.amount_inr ELSE 0 END) / 1e7, 2) AS sip_cr,
    ROUND(SUM(CASE WHEN t.transaction_type = 'Lumpsum'    THEN t.amount_inr ELSE 0 END) / 1e7, 2) AS lumpsum_cr,
    ROUND(SUM(CASE WHEN t.transaction_type = 'Redemption' THEN t.amount_inr ELSE 0 END) / 1e7, 2) AS redemption_cr,
    ROUND(SUM(CASE WHEN t.transaction_type IN ('SIP', 'Lumpsum') THEN t.amount_inr ELSE -t.amount_inr END) / 1e7, 2) AS net_inflow_cr,
    ROUND(AVG(t.amount_inr), 0)                                     AS avg_ticket_inr
FROM fact_transactions t
GROUP BY t.state
ORDER BY total_transactions DESC;

-- -----------------------------------------------------------------------------
-- Q05: Funds with Expense Ratio < 1%
-- Identifies all low-cost mutual fund schemes (TER < 1.00%) with performance,
-- risk-adjusted metrics, and AUM from dim_fund + fact_performance.
-- -----------------------------------------------------------------------------
SELECT
    f.amfi_code,
    f.scheme_name,
    f.fund_house,
    f.category,
    f.sub_category,
    f.plan,
    f.expense_ratio_pct,
    p.return_3yr_pct,
    p.alpha,
    p.sharpe_ratio,
    p.aum_crore,
    p.morningstar_rating
FROM dim_fund f
INNER JOIN fact_performance p ON f.amfi_code = p.amfi_code
WHERE f.expense_ratio_pct < 1.0
ORDER BY f.expense_ratio_pct ASC, p.return_3yr_pct DESC;

-- -----------------------------------------------------------------------------
-- Q06: Category Risk-Adjusted Leaders (Top Scheme per Sub-Category by Sharpe)
-- Uses a window function over dim_fund + fact_performance to find the top
-- risk-adjusted performer in each SEBI sub-category alongside anomaly status.
-- -----------------------------------------------------------------------------
WITH ranked_cat AS (
    SELECT
        f.sub_category,
        f.amfi_code,
        f.scheme_name,
        f.fund_house,
        f.plan,
        p.return_3yr_pct,
        p.alpha,
        p.sharpe_ratio,
        p.sortino_ratio,
        p.max_drawdown_pct,
        p.anomaly_flag,
        p.anomaly_notes,
        RANK() OVER (PARTITION BY f.sub_category ORDER BY p.sharpe_ratio DESC, p.alpha DESC) AS cat_rank
    FROM dim_fund f
    INNER JOIN fact_performance p ON f.amfi_code = p.amfi_code
)
SELECT
    sub_category,
    amfi_code,
    scheme_name,
    fund_house,
    plan,
    return_3yr_pct,
    alpha,
    sharpe_ratio,
    sortino_ratio,
    max_drawdown_pct,
    anomaly_notes
FROM ranked_cat
WHERE cat_rank = 1
ORDER BY sharpe_ratio DESC;

-- -----------------------------------------------------------------------------
-- Q07: Fund House AUM Growth, CAGR & Market Share Evolution (2022 vs. 2025)
-- Compares earliest vs. latest reporting date in fact_aum joined to dim_date.
-- -----------------------------------------------------------------------------
WITH bounds AS (
    SELECT MIN(date_key) AS start_dk, MAX(date_key) AS end_dk FROM fact_aum
),
totals AS (
    SELECT date_key, SUM(aum_crore) AS total_aum_cr
    FROM fact_aum
    GROUP BY date_key
)
SELECT
    e.fund_house,
    s.aum_lakh_crore                                                AS aum_2022_lcr,
    e.aum_lakh_crore                                                AS aum_2025_lcr,
    ROUND(e.aum_lakh_crore - s.aum_lakh_crore, 2)                   AS abs_growth_lcr,
    ROUND((e.aum_lakh_crore / s.aum_lakh_crore - 1.0) * 100.0, 2)   AS growth_pct,
    ROUND(
        (POWER(e.aum_lakh_crore / s.aum_lakh_crore,
               365.25 / (julianday(de.full_date) - julianday(ds.full_date))) - 1.0) * 100.0,
        2
    )                                                               AS aum_cagr_pct,
    ROUND(100.0 * s.aum_crore / ts.total_aum_cr, 2)                 AS share_2022_pct,
    ROUND(100.0 * e.aum_crore / te.total_aum_cr, 2)                 AS share_2025_pct,
    ROUND(100.0 * e.aum_crore / te.total_aum_cr
        - 100.0 * s.aum_crore / ts.total_aum_cr, 2)                 AS share_shift_pct
FROM bounds b
INNER JOIN fact_aum s   ON s.date_key = b.start_dk
INNER JOIN fact_aum e   ON e.date_key = b.end_dk AND s.fund_house = e.fund_house
INNER JOIN dim_date ds  ON ds.date_key = b.start_dk
INNER JOIN dim_date de  ON de.date_key = b.end_dk
INNER JOIN totals ts    ON ts.date_key = b.start_dk
INNER JOIN totals te    ON te.date_key = b.end_dk
ORDER BY e.aum_lakh_crore DESC;

-- -----------------------------------------------------------------------------
-- Q08: Direct vs. Regular Plan Comparison (TER Savings & 3-Year Return Spread)
-- Pairs Regular and Direct variants of the same scheme family to evaluate fee
-- savings and highlight 3-year return inversion anomalies.
-- -----------------------------------------------------------------------------
WITH paired AS (
    SELECT
        f.amfi_code,
        f.fund_house,
        f.sub_category,
        f.plan,
        TRIM(REPLACE(REPLACE(REPLACE(REPLACE(f.scheme_name,
            ' - Regular Plan - Growth', ''),
            ' - Direct Plan - Growth', ''),
            ' - Regular - Growth', ''),
            ' - Direct - Growth', '')) AS scheme_family,
        f.expense_ratio_pct,
        p.return_3yr_pct,
        p.aum_crore,
        p.anomaly_notes
    FROM dim_fund f
    INNER JOIN fact_performance p ON f.amfi_code = p.amfi_code
)
SELECT
    r.fund_house,
    r.scheme_family,
    r.sub_category,
    r.expense_ratio_pct                                             AS regular_ter_pct,
    d.expense_ratio_pct                                             AS direct_ter_pct,
    ROUND(r.expense_ratio_pct - d.expense_ratio_pct, 2)             AS ter_savings_pct,
    r.return_3yr_pct                                                AS regular_3yr_pct,
    d.return_3yr_pct                                                AS direct_3yr_pct,
    ROUND(d.return_3yr_pct - r.return_3yr_pct, 2)                   AS direct_minus_regular_pct,
    d.anomaly_notes                                                 AS direct_plan_audit
FROM paired r
INNER JOIN paired d
    ON r.fund_house = d.fund_house
   AND r.scheme_family = d.scheme_family
   AND r.plan = 'Regular'
   AND d.plan = 'Direct'
ORDER BY ter_savings_pct DESC;

-- -----------------------------------------------------------------------------
-- Q09: Investor Demographics & KYC Compliance Summary by Age Group & Gender
-- Segments retail investors by age_group and gender, reporting average income,
-- transaction volume, net inflows, and Pending-KYC transaction share.
-- -----------------------------------------------------------------------------
SELECT
    t.age_group,
    t.gender,
    COUNT(DISTINCT t.investor_id)                                   AS unique_investors,
    COUNT(*)                                                        AS total_txns,
    ROUND(AVG(t.annual_income_lakh), 1)                             AS avg_income_lakh,
    ROUND(SUM(CASE WHEN t.transaction_type = 'SIP' THEN t.amount_inr ELSE 0 END) / 1e7, 2) AS sip_cr,
    ROUND(SUM(CASE WHEN t.transaction_type IN ('SIP', 'Lumpsum') THEN t.amount_inr ELSE -t.amount_inr END) / 1e7, 2) AS net_inflow_cr,
    ROUND(100.0 * SUM(CASE WHEN t.kyc_status = 'Pending' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pending_kyc_pct
FROM fact_transactions t
GROUP BY t.age_group, t.gender
ORDER BY t.age_group, t.gender;

-- -----------------------------------------------------------------------------
-- Q10: Top 10 Consensus Equity Holdings Across All 34 Equity Schemes
-- Aggregates fact_portfolio_holdings joined to dim_fund to identify the most
-- widely held NSE stocks, average portfolio weight, and reported market value.
-- -----------------------------------------------------------------------------
SELECT
    h.stock_symbol,
    h.stock_name,
    h.sector,
    COUNT(DISTINCT h.amfi_code)                                     AS equity_schemes_holding,
    ROUND(100.0 * COUNT(DISTINCT h.amfi_code) / (
        SELECT COUNT(*) FROM dim_fund WHERE category = 'Equity'
    ), 1)                                                           AS pct_of_equity_schemes,
    ROUND(AVG(h.weight_pct), 2)                                     AS avg_weight_pct,
    ROUND(MAX(h.weight_pct), 2)                                     AS max_weight_pct,
    ROUND(SUM(h.market_value_cr), 2)                                AS total_market_value_cr
FROM fact_portfolio_holdings h
INNER JOIN dim_fund f ON h.amfi_code = f.amfi_code
GROUP BY h.stock_symbol, h.stock_name, h.sector
ORDER BY equity_schemes_holding DESC, avg_weight_pct DESC
LIMIT 10;
