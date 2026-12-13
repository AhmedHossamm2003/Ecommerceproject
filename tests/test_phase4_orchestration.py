from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class Phase4OrchestrationContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.compose = (ROOT / "docker-compose.yml").read_text(encoding="utf-8")
        cls.flow = (ROOT / "flows" / "olist_ecommerce_pipeline.yaml").read_text(
            encoding="utf-8"
        )
        cls.failure_flow = (
            ROOT / "flows" / "olist_ecommerce_failure_demo.yaml"
        ).read_text(encoding="utf-8")
        cls.idempotency_sql = (
            ROOT / "sql" / "verify_phase4_idempotency.sql"
        ).read_text(encoding="utf-8")
        cls.transformation = (
            ROOT / "scripts" / "ingestion" / "transformation.py"
        ).read_text(encoding="utf-8")

    def test_compose_contains_kestra_and_separate_metadata_database(self) -> None:
        self.assertRegex(self.compose, r"(?m)^  kestra-postgres:\s*$")
        self.assertRegex(self.compose, r"(?m)^  kestra:\s*$")
        self.assertIn("jdbc:postgresql://kestra-postgres:5432/kestra", self._config())
        self.assertIn("/var/run/docker.sock:/var/run/docker.sock", self.compose)
        self.assertIn("ecommerce_network", self.compose)

    def test_main_flow_has_required_strict_task_order(self) -> None:
        task_ids = re.findall(r"(?m)^  - id: ([a-z0-9_]+)\s*$", self.flow)
        self.assertEqual(
            task_ids[:4],
            [
                "ingest_raw_files",
                "build_clean_warehouse",
                "enforce_quality_gate",
                "prepare_bi_views",
            ],
        )

    def test_main_flow_is_scheduled_and_retryable(self) -> None:
        self.assertIn("type: io.kestra.plugin.core.trigger.Schedule", self.flow)
        self.assertIn('cron: "0 3 * * 1"', self.flow)
        self.assertIn("timezone: Africa/Cairo", self.flow)
        self.assertEqual(self.flow.count("maxAttempts: 2"), 4)

    def test_main_flow_uses_secret_reference_and_read_only_raw_mount(self) -> None:
        self.assertIn('{{ envs.pipeline_db_password }}', self.flow)
        self.assertIn('{{ envs.pipeline_raw_data_host_path }}:/data/raw:ro', self.flow)
        self.assertNotIn("change_me_local_only", self.flow)
        self.assertEqual(self.flow.count("{{ envs.pipeline_db_password }}"), 4)

    def test_failure_demo_is_manual_and_non_database_mutating(self) -> None:
        self.assertNotRegex(self.failure_flow, r"(?m)^triggers:\s*$")
        self.assertIn("PHASE4_DEMO_FAILURE", self.failure_flow)
        self.assertNotIn("POSTGRES_PASSWORD", self.failure_flow)
        self.assertNotIn("/data/raw", self.failure_flow)

    def test_idempotency_snapshot_uses_real_dimension_table_names(self) -> None:
        for table in ("dim_customers", "dim_products", "dim_sellers"):
            self.assertIn(f"warehouse.{table}", self.idempotency_sql)

        self.assertNotRegex(
            self.idempotency_sql,
            r"warehouse\.dim_(?:customer|product|seller)(?!s)",
        )

    def test_unchanged_source_runs_reuse_a_verified_snapshot(self) -> None:
        self.assertIn("source_ingestion_runs = %s", self.transformation)
        self.assertIn("actual_clean_records != int(clean_records)", self.transformation)
        self.assertIn("actual_fact_records != int(fact_records)", self.transformation)
        self.assertIn("reused_snapshot=reused_snapshot", self.transformation)

    @staticmethod
    def _config() -> str:
        return (ROOT / "config" / "kestra" / "application.yaml").read_text(
            encoding="utf-8"
        )


if __name__ == "__main__":
    unittest.main()
