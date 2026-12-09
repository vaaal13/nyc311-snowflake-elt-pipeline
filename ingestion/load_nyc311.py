"""Load NYC 311 service requests from the NYC Open Data API into RAW.NYC311.

Two modes:
  backfill     one batch per day of created_date, for the initial history load
  incremental  one batch per day of the API's :updated_at, which picks up both
               new requests and later changes to existing ones

Examples:
  python ingestion/load_nyc311.py --mode backfill --start 2026-11-01 --end 2026-12-01
  python ingestion/load_nyc311.py --mode incremental --start 2026-12-08
"""

import argparse
import gzip
import json
import logging
import os
import tempfile
from datetime import date, timedelta
from pathlib import Path

import requests
from dotenv import load_dotenv

from http_utils import get_json
from snowflake_utils import ensure_raw_table, get_connection, replace_batch

API_URL = "https://data.cityofnewyork.us/resource/erm2-nwe9.json"
TABLE = "RAW.NYC311.SERVICE_REQUESTS"
PAGE_SIZE = 25_000

log = logging.getLogger("load_nyc311")


def build_filter(mode, day):
    next_day = day + timedelta(days=1)
    if mode == "incremental":
        return f":updated_at >= '{day}T00:00:00Z' AND :updated_at < '{next_day}T00:00:00Z'"
    return f"created_date >= '{day}T00:00:00' AND created_date < '{next_day}T00:00:00'"


def fetch_page(session, where, offset):
    """Fetch one page of records, ordered by row id so paging is stable."""
    params = {
        "$select": ":*, *",
        "$where": where,
        "$order": ":id",
        "$limit": PAGE_SIZE,
        "$offset": offset,
    }
    return get_json(session, API_URL, params)


def extract_day(session, mode, day, out_dir):
    """Write one day's records to gzipped JSON-lines files, one per page."""
    where = build_filter(mode, day)
    files, offset, total = [], 0, 0
    while True:
        records = fetch_page(session, where, offset)
        if not records:
            break
        path = Path(out_dir) / f"part_{len(files) + 1:04d}.json.gz"
        with gzip.open(path, "wt", encoding="utf-8") as handle:
            for record in records:
                handle.write(json.dumps(record) + "\n")
        files.append(path)
        total += len(records)
        if len(records) < PAGE_SIZE:
            break
        offset += PAGE_SIZE
    log.info("%s %s: fetched %s records in %s file(s)", mode, day, total, len(files))
    return files


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--mode", choices=["backfill", "incremental"], required=True)
    parser.add_argument("--start", type=date.fromisoformat, required=True, help="first day, YYYY-MM-DD")
    parser.add_argument("--end", type=date.fromisoformat, help="day after the last day (default: start + 1)")
    return parser.parse_args()


def main():
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    logging.getLogger("snowflake.connector").setLevel(logging.WARNING)
    load_dotenv()
    args = parse_args()
    end = args.end or args.start + timedelta(days=1)
    if end <= args.start:
        raise SystemExit("--end must be after --start")

    session = requests.Session()
    session.headers["X-App-Token"] = os.environ["SOCRATA_APP_TOKEN"]

    conn = get_connection()
    try:
        ensure_raw_table(conn, TABLE)
        day = args.start
        while day < end:
            with tempfile.TemporaryDirectory() as tmp:
                files = extract_day(session, args.mode, day, tmp)
                if files:
                    replace_batch(conn, TABLE, f"{args.mode}/{day}", files)
            day += timedelta(days=1)
    finally:
        conn.close()


if __name__ == "__main__":
    main()