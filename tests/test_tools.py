"""Happy-path tests for the Python ops tooling (stdlib unittest)."""
import io
import json
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

import alert_sink  # noqa: E402
import health_report  # noqa: E402


class AlertSinkTest(unittest.TestCase):
    def test_node_down_drains_then_resumes(self):
        alert_sink.SLURM_NODES = {"node3"}
        calls = []
        with mock.patch.object(alert_sink, "scontrol", lambda n, s, r=None: calls.append((n, s))), \
                mock.patch("sys.stdout", new=io.StringIO()):
            alert_sink.handle({"status": "firing", "labels": {"alertname": "NodeDown", "node": "node3"}})
            alert_sink.handle({"status": "resolved", "labels": {"alertname": "NodeDown", "node": "node3"}})
            alert_sink.handle({"status": "firing", "labels": {"alertname": "NodeDown", "node": "node4"}})
        self.assertEqual(calls, [("node3", "drain"), ("node3", "resume")])


class HealthReportTest(unittest.TestCase):
    def test_node_rows_from_prometheus(self):
        up = [{"metric": {"node": "node1"}, "value": [0, "1"]}, {"metric": {"node": "node3"}, "value": [0, "0"]}]
        with mock.patch.object(health_report, "prom", side_effect=[up, []]):
            rows = health_report.check_nodes("http://prom")
        self.assertEqual(rows, [("node node1", True, "exporter up"), ("node node3", False, "DOWN")])
        json.dumps(rows)


if __name__ == "__main__":
    unittest.main()
