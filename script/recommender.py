"""
Bluestock Mutual Fund Analytics — Simple Risk-Based Fund Recommender
Recommends top N mutual fund schemes ranked by Sharpe Ratio within the
user's matching risk_grade (Low / Moderate / High).

Usage (CLI):
    python recommender.py --risk High
    python recommender.py --risk Moderate --top 3
    python recommender.py --all
    python recommender.py --risk High --include-adjacent

Usage (Python module):
    from recommender import recommend_funds, print_recommendations
    recs = recommend_funds("Moderate", top_n=3)
    print_recommendations("Moderate", recs)
"""

import argparse
import os
import sys
from typing import Optional
import pandas as pd

DEFAULT_DATA_PATHS = [
    "data/processed/07_scheme_performance.csv",
    "07_scheme_performance.csv",
]

VALID_RISK_MAP = {
    "low": ["Low"],
    "moderate": ["Moderate"],
    "moderately high": ["Moderately High"],
    "high": ["High"],
    "very high": ["Very High"],
}

ADJACENT_RISK_MAP = {
    "low": ["Low"],
    "moderate": ["Moderate", "Moderately High"],
    "high": ["High", "Very High"],
}


def _resolve_data_path(data_path: Optional[str] = None) -> str:
    if data_path and os.path.exists(data_path):
        return data_path
    for p in DEFAULT_DATA_PATHS:
        if os.path.exists(p):
            return p
    raise FileNotFoundError(
        f"Could not locate 07_scheme_performance.csv. Checked: {data_path or DEFAULT_DATA_PATHS}"
    )


def recommend_funds(
    risk_appetite: str,
    top_n: int = 3,
    include_adjacent: bool = False,
    data_path: Optional[str] = None,
) -> pd.DataFrame:
    """
    Return the top N mutual funds by Sharpe ratio matching the requested risk appetite.

    Parameters
    ----------
    risk_appetite : str
        One of 'Low', 'Moderate', 'High' (case-insensitive).
        Also accepts 'Moderately High' and 'Very High' when include_adjacent=False.
    top_n : int, default 3
        Number of top funds to return.
    include_adjacent : bool, default False
        If True, 'Moderate' includes 'Moderately High' and 'High' includes 'Very High'.
    data_path : str, optional
        Path to 07_scheme_performance.csv.

    Returns
    -------
    pd.DataFrame
        Ranked recommendation table with key risk/return metrics.
    """
    if not isinstance(risk_appetite, str) or not risk_appetite.strip():
        raise ValueError("risk_appetite must be a non-empty string: 'Low', 'Moderate', or 'High'.")

    key = risk_appetite.strip().lower()
    risk_map = ADJACENT_RISK_MAP if include_adjacent else VALID_RISK_MAP
    if key not in risk_map:
        allowed = ", ".join(k.title() for k in risk_map)
        raise ValueError(f"Invalid risk_appetite '{risk_appetite}'. Choose from: {allowed}")

    target_grades = risk_map[key]
    csv_path = _resolve_data_path(data_path)
    df = pd.read_csv(csv_path)

    filtered = df[df["risk_grade"].isin(target_grades)].copy()
    if filtered.empty:
        raise ValueError(f"No funds found for risk_grade in {target_grades}.")

    ranked = (
        filtered.sort_values(
            by=["sharpe_ratio", "return_3yr_pct", "expense_ratio_pct"],
            ascending=[False, False, True],
        )
        .head(top_n)
        .reset_index(drop=True)
    )
    ranked.insert(0, "rank", range(1, len(ranked) + 1))

    cols = [
        "rank",
        "amfi_code",
        "scheme_name",
        "fund_house",
        "category",
        "plan",
        "risk_grade",
        "sharpe_ratio",
        "return_3yr_pct",
        "std_dev_ann_pct",
        "expense_ratio_pct",
        "morningstar_rating",
    ]
    return ranked[[c for c in cols if c in ranked.columns]]


def format_recommendation_table(risk_appetite: str, recs: pd.DataFrame) -> str:
    """Format a recommendation DataFrame into a clean printable table."""
    display = recs.copy()
    rename_map = {
        "rank": "Rank",
        "amfi_code": "AMFI",
        "scheme_name": "Scheme Name",
        "category": "Category",
        "plan": "Plan",
        "risk_grade": "Risk Grade",
        "sharpe_ratio": "Sharpe",
        "return_3yr_pct": "3Y Ret (%)",
        "std_dev_ann_pct": "Vol (%)",
        "expense_ratio_pct": "TER (%)",
        "morningstar_rating": "Stars",
    }
    keep = [c for c in rename_map if c in display.columns]
    display = display[keep].rename(columns=rename_map)

    header = f"Top {len(display)} Recommended Funds — Risk Appetite: {risk_appetite.strip().title()}"
    sep = "=" * len(header)

    try:
        from tabulate import tabulate
        body = tabulate(
            display,
            headers="keys",
            tablefmt="github",
            showindex=False,
            floatfmt=(".0f", ".0f", "", "", "", "", ".2f", ".2f", ".1f", ".2f", ".0f"),
        )
    except ImportError:
        body = display.to_string(index=False)

    return f"{header}\n{sep}\n{body}"


def print_recommendations(
    risk_appetite: str,
    recs: Optional[pd.DataFrame] = None,
    top_n: int = 3,
    include_adjacent: bool = False,
    data_path: Optional[str] = None,
) -> pd.DataFrame:
    """Compute (if not provided) and print the formatted recommendation table."""
    if recs is None:
        recs = recommend_funds(
            risk_appetite=risk_appetite,
            top_n=top_n,
            include_adjacent=include_adjacent,
            data_path=data_path,
        )
    print(format_recommendation_table(risk_appetite, recs))
    return recs


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Bluestock Mutual Fund Recommender (ranked by Sharpe Ratio within risk_grade)."
    )
    parser.add_argument(
        "--risk",
        type=str,
        default=None,
        help="Risk appetite: Low, Moderate, or High",
    )
    parser.add_argument(
        "--top",
        type=int,
        default=3,
        help="Number of top funds to recommend (default: 3)",
    )
    parser.add_argument(
        "--include-adjacent",
        action="store_true",
        help="Include Moderately High in Moderate and Very High in High",
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="Print recommendations for all three core risk appetites (Low, Moderate, High)",
    )
    parser.add_argument(
        "--data",
        type=str,
        default=None,
        help="Optional path to 07_scheme_performance.csv",
    )
    args = parser.parse_args()

    if args.all:
        for level in ("Low", "Moderate", "High"):
            print_recommendations(
                level,
                top_n=args.top,
                include_adjacent=args.include_adjacent,
                data_path=args.data,
            )
            print()
        return

    risk = args.risk
    if risk is None:
        risk = input("Enter risk appetite (Low / Moderate / High): ").strip()

    try:
        print_recommendations(
            risk,
            top_n=args.top,
            include_adjacent=args.include_adjacent,
            data_path=args.data,
        )
    except ValueError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
