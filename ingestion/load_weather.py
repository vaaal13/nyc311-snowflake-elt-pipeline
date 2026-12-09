"""Load daily weather for the five NYC boroughs from the Open-Meteo API into RAW.WEATHER.

One batch per day. Recent days are preliminary and get revised by the source,
so re-running a day simply replaces its batch.

Examples:
  python ingestion/load_weather.py --start 2026-11-08 --end 2026-12-08
  python ingestion/load_weather.py --start 2026-12-08
"""

import argparse
import gzip
import json
import logging
import tempfile
from datetime import date, timedelta
from pathlib import Path

import requests
from dotenv import load_dotenv

from http_utils import get_json
from snowflake_utils import ensure_raw_table, get_connection, replace_batch

API_URL = "https://archive-api.open-meteo.com/v1/archive"
TABLE = "RAW.WEATHER.DAILY_WEATHER"

# Representative point per borough: (latitude, longitude)
BOROUGHS = {
    "MANHATTAN": (40.7831, -73.9712),
    "BROOKLYN": (40.6782, -73.9442),
    "QUEENS": (40.7282, -73.7949),
    "BRONX": (40.8448, -73.8648),
    "STATEN ISLAND": (40.5795, -74.1502),
}

DAILY_VARIABLES = [
    "temperature_2m_max",
    "temperature_2m_min",
    "temperature_2m_mean",
    "precipitation_sum",
    "snowfall_sum",
    "wind_speed_10m_max",
]

log = logging.getLogger("load_weather")


def fetch_day(session, day):
    """Return one record per borough, each wrapping the untouched API response."""
    params = {
        "latitude": ",".join(str(lat) for lat, _ in BOROUGHS.values()),
        "longitude": ",".join(str(lon) for _, lon in BOROUGHS.values()),
        "start_date": day.isoformat(),
        "end_date": day.isoformat(),
        "daily": ",".join(DAILY_VARIABLES),
        "timezone": "America/New_York",
    }
    responses = get_json(session, API_URL, params, timeout=60)
    if len(responses) != len(BOROUGHS):
        raise RuntimeError(f"Expected {len(BOROUGHS)} locations, got {len(responses)}")
    return [
        {"borough": borough, "weather_date": day.isoformat(), "response": response}
        for borough, response in zip(BOROUGHS, responses)
    ]


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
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
    conn = get_connection()
    try:
        ensure_raw_table(conn, TABLE)
        day = args.start
        while day < end:
            records = fetch_day(session, day)
            with tempfile.TemporaryDirectory() as tmp:
                path = Path(tmp) / "part_0001.json.gz"
                with gzip.open(path, "wt", encoding="utf-8") as handle:
                    for record in records:
                        handle.write(json.dumps(record) + "\n")
                replace_batch(conn, TABLE, f"daily/{day}", [path])
            day += timedelta(days=1)
    finally:
        conn.close()


if __name__ == "__main__":
    main()