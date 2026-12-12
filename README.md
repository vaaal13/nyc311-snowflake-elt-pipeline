# NYC 311 Service Requests: Snowflake ELT Pipeline

An end-to-end data pipeline that loads New York City 311 service requests and daily weather into Snowflake, models them into a star schema with dbt, runs on a daily Airflow schedule, and serves a Power BI report. Infrastructure is defined in Terraform and every change is tested in CI before it reaches production.

![Power BI report](docs/images/dashboard.png)

## Architecture

```mermaid
flowchart LR
    subgraph Sources
        A[NYC Open Data<br/>311 Service Requests API]
        B[Open-Meteo<br/>Daily Weather API]
    end

    subgraph Orchestration
        C[Airflow DAG<br/>nyc311_daily]
    end

    subgraph Snowflake
        D[(RAW<br/>bronze, VARIANT)]
        E[(SILVER<br/>typed, deduplicated)]
        F[(GOLD<br/>star schema + mart)]
    end

    G[Power BI<br/>semantic model + report]

    A --> C
    B --> C
    C -->|Python: stage + COPY INTO| D
    D -->|dbt| E
    E -->|dbt| F
    F -->|key-pair, read-only role| G

    T[Terraform] -.->|databases, warehouses,<br/>roles, users, grants| Snowflake
    H[GitHub Actions] -.->|CI on pull request,<br/>deploy on merge| Snowflake
```

## Stack

| Layer | Tool |
|---|---|
| Warehouse | Snowflake |
| Infrastructure as code | Terraform (`snowflakedb/snowflake` provider) |
| Ingestion | Python, Snowflake connector |
| Transformation and testing | dbt Fusion |
| Orchestration | Apache Airflow 3 (Docker Compose) |
| CI/CD | GitHub Actions |
| Reporting | Power BI (Microsoft Fabric) |

## How it works

### 1. Infrastructure

Terraform creates everything in Snowflake: three databases (`RAW`, `ANALYTICS_DEV`, `ANALYTICS_PROD`), three extra-small warehouses that suspend after 60 seconds, three functional roles, two service users, and the grants between them.

| Role | Can do | Used by |
|---|---|---|
| `LOADER` | Write to `RAW` | Ingestion scripts |
| `TRANSFORMER` | Read `RAW`, build `ANALYTICS_DEV` and `ANALYTICS_PROD` | dbt |
| `REPORTER` | Read `ANALYTICS_PROD.GOLD` only | Power BI |

Each role has its own warehouse, so loading, transforming and reporting costs are visible separately. Service users authenticate with RSA key pairs; no passwords are used anywhere.

### 2. Ingestion (bronze)

Two Python scripts pull from the source APIs, write compressed newline-delimited JSON, upload it to a table stage and `COPY INTO` a `VARIANT` column. Raw payloads are kept unchanged so the silver layer can be rebuilt at any time.

- Loads are idempotent: each run replaces its own batch, so a retry never duplicates rows.
- HTTP calls retry with exponential backoff. The 311 API returns occasional 503s, and the pipeline recovers from them without intervention.
- The 311 load is incremental on the record's last-updated timestamp, so requests that are closed days after being opened are picked up again.

### 3. Transformation (silver and gold)

dbt turns raw JSON into typed, tested tables.

- **Silver** casts and renames fields, deduplicates to the latest version of each request with an incremental merge, and standardises boroughs.
- **Gold** is a star schema: one fact table and four dimensions, plus a daily mart that joins request counts to weather.

![Semantic model](docs/images/semantic_model.png)

| Model | Grain |
|---|---|
| `fct_service_requests` | One row per service request |
| `dim_date` | One row per day |
| `dim_agency` | One row per agency |
| `dim_complaint` | One row per complaint type and descriptor |
| `dim_location` | One row per borough and zip code |
| `agg_daily_borough_requests` | One row per day and borough, with weather |

Tests cover uniqueness and not-null on every key, accepted values on categorical fields, and referential integrity from the fact table to each dimension. `dbt build` runs models and tests together, so a failing test stops downstream models from being built.

### 4. Orchestration

A single Airflow DAG runs daily at 09:00 UTC, after the city publishes the previous day's data. The two loads run in parallel, then dbt builds and tests the models.

![Airflow DAG run](docs/images/airflow_dag.png)

Each task retries twice with a five-minute delay. Load windows overlap by a day or more, which together with idempotent loads means a missed or late run repairs itself on the next one.

### 5. CI/CD

| Workflow | Trigger | What it does |
|---|---|---|
| CI | Pull request to `main` | Checks Terraform formatting, lints Python with ruff, then builds and tests every dbt model in schemas created for that pull request, and drops them afterwards |
| Deploy | Merge to `main` | Runs `dbt build` against `ANALYTICS_PROD` |

![Pull request checks](docs/images/ci_checks.png)

Pull request builds go to `ANALYTICS_DEV.PR_<number>_SILVER` and `PR_<number>_GOLD`, so open pull requests never collide with each other or with production.

### 6. Reporting

Power BI connects to `ANALYTICS_PROD.GOLD` as a read-only service user with key-pair authentication. The semantic model imports the gold tables, keeps the same star schema relationships, and defines measures for request volume, closure rate and median resolution time.

## Design decisions

- **ELT with raw JSON in bronze.** Source fields change over time. Landing the payload untouched means a schema change is a dbt edit, not a reload.
- **Median, not average, for resolution time.** A small number of requests stay open for months and pull the average far from the typical case.
- **Resolution hours instead of on-time rate.** Fewer than 1% of requests carry a due date, so an on-time metric would describe almost none of the data.
- **Surrogate keys as hashes of natural keys.** The fact table and dimensions compute the same key independently, so they can be built in any order and rebuilt without key drift.
- **Import mode in Power BI.** The data changes once a day and is small, so importing gives fast visuals and keeps the reporting warehouse asleep between refreshes.
- **Separate warehouses per workload.** Costs are attributable, and a heavy transformation never slows a report query.

## Repository layout

```text
.
├── .github/workflows/   CI and deploy pipelines
├── airflow/             Dockerfile, Compose file and the daily DAG
├── dbt/                 Models, tests, macros and profiles
├── docs/                Images used in this README
├── ingestion/           Python loaders for 311 and weather data
└── terraform/           Snowflake databases, warehouses, roles, users, grants
```

## Running it yourself

You need a Snowflake account, Terraform, Python 3.12, the dbt Fusion CLI and Docker.

1. **Keys.** Generate RSA key pairs for the Terraform, pipeline and reporting users and keep them outside the repository.

2. **Infrastructure.** Create a Snowflake user for Terraform with its public key, then:

   ```bash
   cd terraform
   cp example.tfvars terraform.tfvars   # fill in your account details
   terraform init
   terraform apply
   ```

3. **Environment.** Copy `.env.example` to `.env` and fill in the Snowflake account, the pipeline user, the path to its private key and an NYC Open Data app token.

4. **Pipeline.** Start Airflow and trigger the DAG:

   ```bash
   cd airflow
   docker compose up -d --build
   ```

   Open http://localhost:8080, unpause `nyc311_daily` and trigger a run.

5. **dbt on its own.** To build the models without Airflow:

   ```bash
   cd dbt
   set -a; source ../.env; set +a
   dbt build
   ```

For CI and deploy, add `SNOWFLAKE_ORGANIZATION`, `SNOWFLAKE_ACCOUNT` and `SNOWFLAKE_PRIVATE_KEY` as repository secrets.

## Security

- Key-pair authentication for every service user; no passwords.
- Least-privilege roles: the reporting user cannot read raw or silver data, and the loader cannot touch analytics.
- Private keys, `.env`, Terraform state and variable files are git-ignored. CI reads its key from an encrypted repository secret and writes it to the runner only for the duration of the job.

## Limitations and next steps

- Terraform state is local. A team setup would move it to a remote backend with locking.
- Airflow runs on a single machine with the local executor, which suits this volume but not a production cluster.
- Weather history starts on 8 November 2026, so the report covers 8 November to 6 December 2026.
- Planned: a dbt snapshot to track status changes on each request over time, and a longer historical backfill.

## Data sources

- [311 Service Requests](https://data.cityofnewyork.us/Social-Services/311-Service-Requests-from-2010-to-Present/erm2-nwe9), NYC Open Data
- [Open-Meteo](https://open-meteo.com/), daily historical weather