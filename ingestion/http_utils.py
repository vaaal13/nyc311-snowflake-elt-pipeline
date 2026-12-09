"""HTTP helpers shared by the API loaders."""

import logging
import time

import requests

log = logging.getLogger(__name__)

RETRYABLE_STATUS = (429, 500, 502, 503, 504)


def get_json(session, url, params, max_attempts=8, timeout=180):
    """GET a JSON response, retrying throttled or failed calls with backoff."""
    for attempt in range(1, max_attempts + 1):
        try:
            response = session.get(url, params=params, timeout=timeout)
            if response.status_code == 200:
                return response.json()
            if response.status_code not in RETRYABLE_STATUS:
                response.raise_for_status()
            reason = f"HTTP {response.status_code}"
        except (requests.ConnectionError, requests.Timeout) as exc:
            reason = type(exc).__name__

        if attempt == max_attempts:
            raise RuntimeError(f"{url} still failing after {max_attempts} attempts ({reason})")
        wait = min(2**attempt, 60)
        log.warning("%s on attempt %s, retrying in %ss", reason, attempt, wait)
        time.sleep(wait)