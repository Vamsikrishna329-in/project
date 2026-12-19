"""
Day 1 - Tasks 2 & 3:
- Explore fund_master (fund houses, categories, sub-categories, risk grades, AMFI code structure)
- Validate AMFI codes between fund_master and nav_history
- Generate a concise Data Quality Summary (stdout + data_quality_summary.md)
"""

import argparse
from pathlib import Path
from typing import Optional
import pandas as pd


COLUMN_ALIASES = {
    "amfi_code": ["amfi_code", "scheme_code", "amfi_scheme_code", "fund_code", "code"],
    "fund_house": ["fund_house", "amc", "amc_name", "fund_house_name"],
    "category": ["category", "scheme_category", "fund_category", "asset_class"],
    "sub_category": ["sub_category", "subcategory", "scheme_sub_category", "sub-category"],
    "risk_grade": ["risk_grade", "risk_level", "riskometer", "risk_profile", "risk"],
    "date": ["date", "nav_date", "as_of_date"],
    "nav": ["nav", "nav_value", "net_asset_value"],
}


def resolve_file(cli_path: Optional[str], default_name: str) -> Path:
    """Locate CSV in CLI path, ./data/, or current directory."""
    candidates = [Path(cli_path)] if cli_path else [Path("data") / default_name, Path(default_name)]
    for path in candidates:
        if path.exists():
            return path
    checked = ", ".join(str(p) for p in candidates)
    raise FileNotFoundError(f"Could not find {default_name}. Checked: {checked}")


def find_column(df: pd.DataFrame, canonical_name: str) -> Optional[str]:
    """Match a column case-insensitively against known aliases."""
    normalized = {col.strip().lower().replace(" ", "_"): col for col in df.columns}
    for alias in COLUMN_ALIASES[canonical_name]:
        if alias in normalized:
            return normalized[alias]
    return None


def clean_amfi_code(series: pd.Series) -> pd.Series:
    """Normalize AMFI codes to clean strings (removes whitespace and float '.0')."""
    return (
        series.astype(str)
        .str.strip()
        .str.replace(r"\.0$", "", regex=True)
        .replace({"nan": pd.NA, "None": pd.NA, "": pd.NA})
    )


def print_unique_values(df: pd.DataFrame, col: Optional[str], label: str) -> list:
    """Print unique values and frequency counts for a categorical column."""
    print(f"\n--- {label} ---")
    if not col:
        print(f"[INFO] Column for '{label}' not found. Available columns: {list(df.columns)}")
        return []
    counts = df[col].dropna().astype(str).str.strip().value_counts()
    null_count = int(df[col].isna().sum())
    print(f"Column: '{col}' | Unique: {len(counts)} | Nulls: {null_count}")
    for val, cnt in counts.items():
        print(f"  - {val}: {cnt}")
    return counts.index.tolist()


def main() -> None:
    parser = argparse.ArgumentParser(description="Explore fund_master and validate AMFI codes.")
    parser.add_argument("--fund-master", help="Path to fund_master.csv")
    parser.add_argument("--nav-history", help="Path to nav_history.csv")
    parser.add_argument("--summary-out", default="data_quality_summary.md", help="Output markdown report path")
    args = parser.parse_args()

    master_path = resolve_file(args.fund_master, "fund_master.csv")
    nav_path = resolve_file(args.nav_history, "nav_history.csv")

    fund_master = pd.read_csv(master_path, dtype=str)
    nav_history = pd.read_csv(nav_path, dtype=str)

    print("=" * 65)
    print("TASK 2: FUND MASTER EXPLORATION")
    print("=" * 65)
    print(f"Loaded fund_master : {master_path} ({len(fund_master):,} rows, {len(fund_master.columns)} cols)")
    print(f"Columns            : {list(fund_master.columns)}")
    print(f"Loaded nav_history : {nav_path} ({len(nav_history):,} rows, {len(nav_history.columns)} cols)")
    print(f"Columns            : {list(nav_history.columns)}")

    col_master_code = find_column(fund_master, "amfi_code")
    col_nav_code = find_column(nav_history, "amfi_code")
    if not col_master_code or not col_nav_code:
        raise ValueError(
            f"AMFI/scheme code column not found. "
            f"fund_master cols={list(fund_master.columns)}, nav_history cols={list(nav_history.columns)}"
        )

    col_house = find_column(fund_master, "fund_house")
    col_cat = find_column(fund_master, "category")
    col_subcat = find_column(fund_master, "sub_category")
    col_risk = find_column(fund_master, "risk_grade")
    col_date = find_column(nav_history, "date")
    col_nav = find_column(nav_history, "nav")

    unique_houses = print_unique_values(fund_master, col_house, "Unique Fund Houses")
    unique_cats = print_unique_values(fund_master, col_cat, "Unique Categories")
    unique_subcats = print_unique_values(fund_master, col_subcat, "Unique Sub-Categories")
    unique_risks = print_unique_values(fund_master, col_risk, "Unique Risk Grades")

    # Normalize AMFI codes
    fund_master["_amfi_clean"] = clean_amfi_code(fund_master[col_master_code])
    nav_history["_amfi_clean"] = clean_amfi_code(nav_history[col_nav_code])

    # Inspect AMFI code structure
    valid_master_codes = fund_master["_amfi_clean"].dropna()
    is_numeric = valid_master_codes.str.fullmatch(r"\d+")
    code_lengths = valid_master_codes.str.len().value_counts().to_dict()
    dup_master_codes = int(valid_master_codes.duplicated().sum())

    print("\n--- AMFI Scheme Code Structure Check ---")
    print(f"Total rows in fund_master : {len(fund_master)}")
    print(f"Null AMFI codes           : {int(fund_master['_amfi_clean'].isna().sum())}")
    print(f"Duplicate AMFI codes      : {dup_master_codes}")
    print(f"Strictly numeric codes    : {int(is_numeric.sum())} / {len(valid_master_codes)}")
    print(f"Code digit length dist    : {code_lengths}")
    if is_numeric.any():
        numeric_vals = valid_master_codes[is_numeric].astype(int)
        print(f"Numeric range             : {numeric_vals.min()} to {numeric_vals.max()}")

    # Task 3: Cross-table validation
    print("\n" + "=" * 65)
    print("TASK 3: AMFI CODE VALIDATION & DATA QUALITY CHECKS")
    print("=" * 65)

    master_set = set(valid_master_codes.unique())
    nav_set = set(nav_history["_amfi_clean"].dropna().unique())

    matched = sorted(master_set & nav_set)
    missing_in_nav = sorted(master_set - nav_set)
    orphan_in_nav = sorted(nav_set - master_set)

    # Check NAV values & dates
    bad_nav_count = 0
    non_positive_nav_count = 0
    date_min = date_max = "N/A"
    dup_nav_keys = 0

    if col_nav:
        nav_numeric = pd.to_numeric(nav_history[col_nav], errors="coerce")
        bad_nav_count = int(nav_numeric.isna().sum())
        non_positive_nav_count = int((nav_numeric <= 0).sum())

    if col_date:
        parsed_dates = pd.to_datetime(nav_history[col_date], errors="coerce", format="mixed")
        if parsed_dates.notna().any():
            date_min = parsed_dates.min().strftime("%Y-%m-%d")
            date_max = parsed_dates.max().strftime("%Y-%m-%d")
        dup_nav_keys = int(nav_history.duplicated(subset=["_amfi_clean", col_date]).sum())

    all_matched = len(missing_in_nav) == 0
    status_text = "PASS (100% match)" if all_matched else f"FAIL ({len(missing_in_nav)} missing)"

    summary_md = f"""# Day 1 — Data Quality Summary

## 1. Dataset Overview
- **`fund_master.csv`**: {len(fund_master):,} rows, {len(fund_master.columns) - 1} columns
- **`nav_history.csv`**: {len(nav_history):,} rows, {len(nav_history.columns) - 1} columns
- **NAV Date Range**: `{date_min}` to `{date_max}`

## 2. Fund Master Coverage
- **Unique Fund Houses**: {len(unique_houses)}
- **Unique Categories**: {len(unique_cats)}
- **Unique Sub-Categories**: {len(unique_subcats)}
- **Unique Risk Grades**: {len(unique_risks)}

## 3. AMFI Scheme Code Integrity
- **Referential Check (`fund_master` -> `nav_history`)**: **{status_text}**
- **Unique Codes in `fund_master`**: {len(master_set)}
- **Unique Codes in `nav_history`**: {len(nav_set)}
- **Matched Codes**: {len(matched)}
- **In `fund_master` but missing in `nav_history`**: {len(missing_in_nav)} {missing_in_nav if missing_in_nav else ""}
- **Orphan codes in `nav_history` (not in `fund_master`)**: {len(orphan_in_nav)} {orphan_in_nav if orphan_in_nav else ""}

## 4. Additional Quality Checks
- **Duplicate AMFI codes in `fund_master`**: {dup_master_codes}
- **Non-numeric AMFI codes in `fund_master`**: {int((~is_numeric).sum())}
- **AMFI code length distribution**: `{code_lengths}`
- **Duplicate `(amfi_code, date)` rows in `nav_history`**: {dup_nav_keys:,}
- **Null / non-numeric NAV values**: {bad_nav_count:,}
- **Zero or negative NAV values**: {non_positive_nav_count:,}
"""

    Path(args.summary_out).write_text(summary_md, encoding="utf-8")
    print(summary_md)
    print(f"Saved data quality report to: {args.summary_out}")


if __name__ == "__main__":
    main()
