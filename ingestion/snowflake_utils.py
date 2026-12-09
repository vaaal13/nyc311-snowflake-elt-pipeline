"""Shared helpers for landing JSON files in Snowflake RAW tables."""

import logging
import os

import snowflake.connector

log = logging.getLogger(__name__)


def get_connection():
    """Connect as the pipeline service user with key-pair authentication."""
    account = f"{os.environ['SNOWFLAKE_ORGANIZATION']}-{os.environ['SNOWFLAKE_ACCOUNT']}"
    return snowflake.connector.connect(
        account=account,
        user=os.environ["SNOWFLAKE_USER"],
        authenticator="SNOWFLAKE_JWT",
        private_key_file=os.path.expanduser(os.environ["SNOWFLAKE_PRIVATE_KEY_PATH"]),
        role="LOADER",
        warehouse="LOADING_WH",
    )


def ensure_raw_table(conn, table):
    """Create the landing table if it does not exist yet."""
    conn.cursor().execute(
        f"""
        CREATE TABLE IF NOT EXISTS {table} (
            record       VARIANT,
            _source_file STRING,
            _loaded_at   TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
        )
        """
    )


def replace_batch(conn, table, batch, files):
    """Load files as one batch, replacing any earlier load of the same batch.

    Rows from a previous run of the batch are deleted in the same transaction
    as the new COPY, so re-running a day never duplicates or loses data.
    """
    database, schema, name = table.split(".")
    stage_path = f"@{database}.{schema}.%{name}/{batch}/"
    cur = conn.cursor()

    for path in files:
        cur.execute(f"PUT 'file://{path}' {stage_path} AUTO_COMPRESS=FALSE OVERWRITE=TRUE")

    cur.execute("BEGIN")
    try:
        cur.execute(
            f"DELETE FROM {table} WHERE _source_file LIKE %s",
            (f"%{batch}/%",),
        )
        cur.execute(
            f"""
            COPY INTO {table} (record, _source_file)
            FROM (SELECT $1, METADATA$FILENAME FROM {stage_path})
            FILE_FORMAT = (TYPE = JSON)
            FORCE = TRUE
            PURGE = TRUE
            """
        )
        rows_loaded = sum(row[3] for row in cur.fetchall())
        cur.execute("COMMIT")
    except Exception:
        cur.execute("ROLLBACK")
        raise

    log.info("Loaded %s rows into %s for batch %s", rows_loaded, table, batch)
    return rows_loaded