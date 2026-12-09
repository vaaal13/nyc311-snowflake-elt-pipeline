FROM apache/airflow:3.4.0

COPY ingestion/requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir -r /tmp/requirements.txt

# dbt Fusion CLI, pinned and placed in /home/airflow/.local/bin (already on PATH)
ARG DBT_FUSION_VERSION=2.0.17
RUN curl -fsSL -o /tmp/dbt.tar.gz \
        "https://public.cdn.getdbt.com/fs/cli/fs-v${DBT_FUSION_VERSION}-$(uname -m)-unknown-linux-gnu.tar.gz" \
    && python -c "import tarfile; tarfile.open('/tmp/dbt.tar.gz').extractall('/home/airflow/.local/bin', filter='data')" \
    && chmod +x /home/airflow/.local/bin/dbt \
    && rm /tmp/dbt.tar.gz \
    && dbt --version