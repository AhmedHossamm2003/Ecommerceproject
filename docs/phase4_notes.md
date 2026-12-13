# Course Phase 4 — Workflow Orchestration and Automation with Kestra

## Submission status

The Course Phase 4 deliverables are implemented. The repository's original roadmap calls the
configurable quality gate "Phase 4" and Kestra orchestration "Phase 5"; the current course brief
calls the Kestra work **Phase 4**. This document uses the course naming.

| Requirement | Repository evidence |
|---|---|
| Kestra in the master Docker Compose network | `docker-compose.yml`, services `kestra` and `kestra-postgres`, network `ecommerce_network` |
| Reproducible end-to-end flow | `flows/olist_ecommerce_pipeline.yaml` |
| Strict task sequence | `ingest_raw_files` → `build_clean_warehouse` → `enforce_quality_gate` → `prepare_bi_views` |
| Safe reruns/no duplicate data | SHA-256 ingestion lock/skip logic, verified snapshot reuse with transactional rebuild fallback, `sql/verify_phase4_idempotency.sql` |
| Schedule and monitoring | Monday 03:00 `Africa/Cairo`, retries, Kestra execution/task logs |
| Failure-log demonstration | Manual-only safe flow `flows/olist_ecommerce_failure_demo.yaml` |
| Live-demo helper | `scripts/phase4_demo.ps1` |

## Flow sequence and connections

```text
Olist CSV files
  -> ingest_raw_files
       Python ingestion image -> PostgreSQL raw_data
  -> build_clean_warehouse
       Python/SQL -> clean_data + warehouse + analytics
  -> enforce_quality_gate
       configurable SQL rules -> quality.gate_runs + quality.gate_results
  -> prepare_bi_views
       controlled analytics views for Power BI
```

Kestra runs each task as a Docker container on `ecommerce_network`. Containers reach the pipeline
database through host `postgres`, never `localhost`. Kestra stores its own metadata separately in
`kestra-postgres`. The common task image is built from `scripts/Dockerfile`, so the code exercised
manually, in tests, and by Kestra is the same version.

Database and Kestra passwords come from the ignored local `.env`. The flow contains environment
references, not real credentials. Raw CSV files are mounted read-only into the ingestion task.

## Scheduling and monitoring

The main flow has a schedule trigger:

- Cron: `0 3 * * 1`
- Time zone: `Africa/Cairo`
- Meaning: every Monday at 03:00 Cairo time

Each production task allows two total attempts with a constant 30-second interval. A failed task
stops later tasks. In Kestra, use the **Gantt** or **Topology** tab for task order and the **Logs** tab
to identify the task, exit code, and error message.

## Idempotency strategy

1. Ingestion calculates SHA-256 for every source file.
2. A PostgreSQL advisory lock serializes decisions for the same filename/hash.
3. An unchanged successful filename/hash pair is recorded as `skipped`; no raw rows are inserted.
4. Raw evidence is immutable. A deliberate `--force` creates another immutable run instead of
   overwriting old evidence.
5. Under a PostgreSQL advisory lock, the transformation compares the exact nine successful raw
   run IDs with the latest successful snapshot and verifies its stored clean/fact row counts.
6. When inputs and counts are unchanged, the verified snapshot is reused. New or inconsistent
   inputs trigger a full clean/warehouse rebuild inside one transaction, so no partial layer can
   be exposed.
7. Fact grain is (`order_id`, `order_item_id`) and the quality gate checks that it is unique.
8. `sql/verify_phase4_idempotency.sql` creates a stable fingerprint from row counts and revenue.

Metadata tables intentionally receive a new run record on each execution; stable business-data
tables must remain unchanged for an unchanged input dataset.

## Exact live-lab procedure

From the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\phase4_demo.ps1 start
```

Then:

1. Open `http://localhost:8080`.
2. Sign in using `KESTRA_ADMIN_USERNAME` and `KESTRA_ADMIN_PASSWORD` from the local `.env`.
3. Open **Flows** → `university.ecommerce` → `olist_ecommerce_pipeline`.
4. Press **Execute** and wait for all four tasks to become green. This first execution creates and
   populates the pipeline tables on a fresh machine.
5. Open **Gantt** to show the strict sequence, then open one task's **Logs**.
6. Back in PowerShell, capture the stable business-data baseline:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\phase4_demo.ps1 baseline
```

7. Execute `olist_ecommerce_pipeline` a second time and wait for all four tasks to become green.
   In `ingest_raw_files` logs, show that all nine unchanged filename/hash pairs are skipped. In
   `build_clean_warehouse`, show `reused_snapshot=True` for the verified unchanged snapshot.
8. Back in PowerShell, compare the post-rerun snapshot with the baseline:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\phase4_demo.ps1 verify
```

The command prints `IDEMPOTENCY PASS` only when the before/after data row, revenue, and fingerprint
are identical. Metadata run tables receive new audit rows by design; business-data counts and
values do not change.

## Safe failed-task demonstration

The failure demo cannot modify PostgreSQL and has no schedule:

1. Open `university.ecommerce.olist_ecommerce_failure_demo`.
2. Press **Execute**.
3. Open task `intentional_quality_failure` → **Logs**.
4. Show the nonzero exit and search for:

```text
PHASE4_DEMO_FAILURE: intentional safe failure for Kestra log demonstration
```

The flow is expected to be red/failed. This proves that Kestra identifies the failing task and
preserves its logs without corrupting pipeline data.

## Screenshot checklist

The latest successful Gantt and safe failure-log screenshots from 10 December 2026 are versioned
below. The live lab should additionally capture the terminal's `IDEMPOTENCY PASS` and the schedule
trigger page.

### Successful four-task execution

![Kestra successful four-task Gantt](evidence/phase4_kestra_success_2026-12-10.png)

### Safe intentional failure log

![Kestra safe failure log](evidence/phase4_kestra_failure_log_2026-12-10.png)

### Execution history containing success and earlier failures

![Kestra execution history](evidence/phase4_kestra_execution_history.png)

Store screenshots in `docs/evidence/` without showing passwords or `.env` content:

1. `phase4_kestra_success_2026-12-10.png`: Gantt with four green production tasks.
2. `phase4_idempotency_pass.png`: terminal showing identical before/after fingerprint and PASS.
3. `phase4_kestra_failure_log_2026-12-10.png`: failed demo task log containing `PHASE4_DEMO_FAILURE` and exit code 42.
4. `phase4_kestra_schedule.png`: Triggers tab showing Monday 03:00 Cairo.

## Team speaking division

For a three-person team:

1. **Member 1 — architecture and Docker:** explain Compose services, network, volumes, and secrets.
2. **Member 2 — flow and idempotency:** execute the main flow, explain task sequence, and run the
   baseline/verify proof.
3. **Member 3 — monitoring and failure handling:** show schedule/retries, execute the failure demo,
   and explain the failed-task logs.

Every member should be able to answer why the database host is `postgres`, how hashes prevent raw
duplicates, why the transformation is transactional, and why a blocking quality failure stops the
workflow.

## GitHub submission files

- `docker-compose.yml`
- `config/kestra/application.yaml`
- `flows/olist_ecommerce_pipeline.yaml`
- `flows/olist_ecommerce_failure_demo.yaml`
- `scripts/phase4_demo.ps1`
- `sql/verify_phase4_idempotency.sql`
- `docs/phase4_notes.md`
- `docs/evidence/PHASE4_TO_6_VERIFICATION.md`

Repository: <https://github.com/AhmedHossamm2003/Ecommerceproject>

## Official references

- Kestra documentation: <https://kestra.io/docs>
- Docker Compose installation: <https://kestra.io/docs/installation/docker-compose>
- Docker CLI Run task used by both flows: <https://kestra.io/plugins/plugin-docker/docker-cli/io.kestra.plugin.docker.cli.run>
- Data Engineering Zoomcamp Kestra guide: <https://github.com/DataTalksClub/data-engineering-zoomcamp>
