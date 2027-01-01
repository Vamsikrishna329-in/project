"""
Bluestock Mutual Fund Star Schema ETL Loader
Populates bluestock_mf.db from data/processed/*.csv using SQLAlchemy create_engine
+ pandas DataFrame.to_sql() and verifies row counts & foreign-key integrity.
"""
import os
import sqlite3
import pandas as pd

try:
    from sqlalchemy import create_engine, event
    HAS_SQLALCHEMY = True
except ImportError:
    HAS_SQLALCHEMY = False

DB_PATH = "bluestock_mf.db"
SCHEMA_PATH = "schema.sql"
PROCESSED_DIR = "data/processed"


def build_dim_date(start: str = "2022-01-01", end: str = "2026-05-31") -> pd.DataFrame:
    dates = pd.date_range(start, end, freq="D")
    fy_start = dates.year.where(dates.month >= 4, dates.year - 1)
    fq_num = ((dates.month - 4) % 12) // 3 + 1
    return pd.DataFrame({
        "date_key": dates.strftime("%Y%m%d").astype(int),
        "full_date": dates.strftime("%Y-%m-%d"),
        "year": dates.year,
        "quarter": dates.quarter,
        "month": dates.month,
        "month_name": dates.strftime("%B"),
        "year_month": dates.strftime("%Y-%m"),
        "day": dates.day,
        "day_of_week": dates.dayofweek,
        "day_name": dates.strftime("%A"),
        "is_weekend": (dates.dayofweek >= 5).astype(int),
        "fiscal_year": [f"FY{y}-{str(y + 1)[-2:]}" for y in fy_start],
        "fiscal_quarter": [f"Q{q}" for q in fq_num],
    })


def to_date_key(series: pd.Series, is_month: bool = False) -> pd.Series:
    s = series.astype(str) + "-01" if is_month else series.astype(str)
    return pd.to_datetime(s).dt.strftime("%Y%m%d").astype(int)


def load_database() -> dict:
    if os.path.exists(DB_PATH):
        os.remove(DB_PATH)

    with open(SCHEMA_PATH, "r", encoding="utf-8") as f:
        ddl = f.read()

    init_conn = sqlite3.connect(DB_PATH)
    init_conn.execute("PRAGMA foreign_keys = ON;")
    init_conn.executescript(ddl)
    init_conn.commit()
    init_conn.close()

    if HAS_SQLALCHEMY:
        engine = create_engine(f"sqlite:///{DB_PATH}")

        @event.listens_for(engine, "connect")
        def _set_sqlite_pragma(dbapi_connection, _connection_record):
            cursor = dbapi_connection.cursor()
            cursor.execute("PRAGMA foreign_keys=ON;")
            cursor.close()

        con = engine
    else:
        con = sqlite3.connect(DB_PATH)
        con.execute("PRAGMA foreign_keys = ON;")

    dim_date_df = build_dim_date("2022-01-01", "2026-05-31")
    dim_date_df.to_sql("dim_date", con=con, if_exists="append", index=False)

    load_specs = [
        ("dim_fund",                "01_fund_master.csv",           None,               False),
        ("fact_nav",                "02_nav_history.csv",           "date",             False),
        ("fact_aum",                "03_aum_by_fund_house.csv",     "date",             False),
        ("fact_sip_inflows",        "04_monthly_sip_inflows.csv",   "month",            True),
        ("fact_category_inflows",   "05_category_inflows.csv",      "month",            True),
        ("fact_folio_count",        "06_industry_folio_count.csv",  "month",            True),
        ("fact_performance",        "07_scheme_performance.csv",    None,               False),
        ("fact_transactions",       "08_investor_transactions.csv", "transaction_date", False),
        ("fact_portfolio_holdings", "09_portfolio_holdings.csv",    "portfolio_date",   False),
        ("fact_benchmark_indices",  "10_benchmark_indices.csv",     "date",             False),
    ]

    counts = {"dim_date": (len(dim_date_df), None)}
    for table, csv_name, dt_col, is_month in load_specs:
        df = pd.read_csv(os.path.join(PROCESSED_DIR, csv_name))
        if dt_col is not None:
            df["date_key"] = to_date_key(df[dt_col], is_month=is_month)
        df.to_sql(table, con=con, if_exists="append", index=False, chunksize=5000)
        counts[table] = (len(df), csv_name)

    if not HAS_SQLALCHEMY:
        con.commit()
        con.close()
    else:
        engine.dispose()

    chk_conn = sqlite3.connect(DB_PATH)
    chk_conn.execute("PRAGMA foreign_keys = ON;")
    fk_errors = chk_conn.execute("PRAGMA foreign_key_check;").fetchall()
    integrity = chk_conn.execute("PRAGMA integrity_check;").fetchall()
    assert len(fk_errors) == 0, f"FK errors: {fk_errors}"
    assert integrity == [("ok",)], f"Integrity check failed: {integrity}"

    verified = {}
    for table, (exp_rows, csv_name) in counts.items():
        actual_rows = chk_conn.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        assert actual_rows == exp_rows, f"Row mismatch in {table}: {actual_rows} != {exp_rows}"
        verified[table] = (csv_name or "(generated)", exp_rows, actual_rows)

    chk_conn.execute("ANALYZE;")
    chk_conn.execute("VACUUM;")
    chk_conn.close()
    return verified


if __name__ == "__main__":
    results = load_database()
    print(f"Engine mode: {'SQLAlchemy + df.to_sql()' if HAS_SQLALCHEMY else 'sqlite3 + df.to_sql()'}")
    print(f"{'Table':26s} | {'Source CSV':30s} | {'CSV Rows':>8s} | {'DB Rows':>8s} | Status")
    print("-" * 90)
    for tbl, (src, exp, act) in results.items():
        print(f"{tbl:26s} | {src:30s} | {exp:8,d} | {act:8,d} | MATCH")
