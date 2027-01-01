"""
Day 1 - Task 1: Fetch live NAV history for 5 key mutual fund schemes via MFapi.in.
"""

from pathlib import Path
import time
import requests
import pandas as pd

BASE_URL = "https://api.mfapi.in/mf/{scheme_code}"

KEY_SCHEMES = {
    "119551": "SBI Bluechip",
    "120503": "ICICI Bluechip",
    "118632": "Nippon Large Cap",
    "119092": "Axis Bluechip",
    "120841": "Kotak Bluechip",
}

OUTPUT_DIR = Path("data")
HISTORY_CSV = OUTPUT_DIR / "live_nav_5_schemes.csv"
LATEST_CSV = OUTPUT_DIR / "live_nav_latest.csv"


def fetch_scheme_nav(scheme_code: str, session: requests.Session, timeout: int = 20) -> dict:
    """Fetch raw JSON payload for a single AMFI scheme code."""
    url = BASE_URL.format(scheme_code=scheme_code)
    response = session.get(url, timeout=timeout)
    response.raise_for_status()
    return response.json()


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    session = requests.Session()
    session.headers.update({"User-Agent": "MF-DataIngestion/1.0"})

    all_records = []
    latest_summary = []

    print("Fetching live NAV data from MFapi.in...\n")

    for code, expected_label in KEY_SCHEMES.items():
        try:
            payload = fetch_scheme_nav(code, session)
            meta = payload.get("meta", {})
            nav_rows = payload.get("data", [])

            if not nav_rows:
                print(f"[WARN] Code {code} ({expected_label}): No NAV records returned.")
                continue

            actual_name = meta.get("scheme_name", "Unknown")
            fund_house = meta.get("fund_house", "Unknown")
            scheme_category = meta.get("scheme_category", "Unknown")
            scheme_type = meta.get("scheme_type", "Unknown")

            df_scheme = pd.DataFrame(nav_rows)
            df_scheme["date"] = pd.to_datetime(df_scheme["date"], format="%d-%m-%Y", errors="coerce")
            df_scheme["nav"] = pd.to_numeric(df_scheme["nav"], errors="coerce")
            df_scheme = df_scheme.dropna(subset=["date", "nav"]).sort_values("date")

            df_scheme["amfi_code"] = str(meta.get("scheme_code", code))
            df_scheme["expected_label"] = expected_label
            df_scheme["scheme_name"] = actual_name
            df_scheme["fund_house"] = fund_house
            df_scheme["scheme_category"] = scheme_category
            df_scheme["scheme_type"] = scheme_type

            all_records.append(df_scheme)

            latest_row = df_scheme.iloc[-1]
            name_match = expected_label.split()[0].lower() in actual_name.lower()

            latest_summary.append({
                "amfi_code": code,
                "expected_label": expected_label,
                "actual_amfi_name": actual_name,
                "fund_house": fund_house,
                "scheme_category": scheme_category,
                "latest_date": latest_row["date"].strftime("%Y-%m-%d"),
                "latest_nav": round(float(latest_row["nav"]), 4),
                "start_date": df_scheme.iloc[0]["date"].strftime("%Y-%m-%d"),
                "total_records": len(df_scheme),
                "label_matches_amfi": name_match,
            })

            flag = "" if name_match else "  <-- [MISMATCH: verify AMFI code]"
            print(
                f"[OK] {code} | Expected: {expected_label:<18} | "
                f"AMFI: {actual_name} | Latest NAV: {latest_row['nav']:.4f} "
                f"({latest_row['date'].strftime('%Y-%m-%d')}){flag}"
            )

            time.sleep(0.3)  # Polite pause for API rate limiting

        except requests.RequestException as exc:
            print(f"[ERROR] Failed to fetch {code} ({expected_label}): {exc}")

    if not all_records:
        raise SystemExit("No NAV data was fetched. Check your internet connection or scheme codes.")

    history_df = pd.concat(all_records, ignore_index=True)
    col_order = [
        "amfi_code",
        "expected_label",
        "scheme_name",
        "fund_house",
        "scheme_category",
        "scheme_type",
        "date",
        "nav",
    ]
    history_df = history_df[col_order]
    history_df["date"] = history_df["date"].dt.strftime("%Y-%m-%d")
    history_df.to_csv(HISTORY_CSV, index=False)

    latest_df = pd.DataFrame(latest_summary)
    latest_df.to_csv(LATEST_CSV, index=False)

    print("\n--- Fetch Complete ---")
    print(f"Full NAV history saved to : {HISTORY_CSV} ({len(history_df):,} rows)")
    print(f"Latest NAV snapshot saved : {LATEST_CSV} ({len(latest_df)} schemes)")


if __name__ == "__main__":
    main()
