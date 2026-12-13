#!/usr/bin/env python3
"""Alertmanager webhook for the lab: incident response automation.

NodeDown firing   -> drain the node in Slurm so no new jobs land on it.
NodeDown resolved -> resume the node once it is back.
Every alert is logged as one JSON line (journald -> Alloy -> Loki).
"""
import json
import os
import subprocess
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

SLURM_NODES = set(filter(None, os.environ.get("SLURM_NODES", "").split(",")))
PORT = int(os.environ.get("PORT", "9095"))


def log(**fields):
    print(json.dumps({"ts": round(time.time(), 3), **fields}), flush=True)


def scontrol(node, state, reason=None):
    cmd = ["scontrol", "update", f"nodename={node}", f"state={state}"]
    if reason:
        cmd.append(f"reason={reason}")
    result = subprocess.run(cmd, capture_output=True, text=True, check=False)
    log(level="info" if result.returncode == 0 else "error", action="scontrol",
        node=node, state=state, rc=result.returncode, stderr=result.stderr.strip())


def handle(alert):
    name = alert["labels"].get("alertname")
    node = alert["labels"].get("node")
    status = alert.get("status")
    log(level="warn" if status == "firing" else "info", event="alert", alertname=name, node=node, status=status)
    if name != "NodeDown" or node not in SLURM_NODES:
        return
    if status == "firing":
        scontrol(node, "drain", "NodeDown alert (auto-drained)")
    else:
        scontrol(node, "resume")


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self._reply(200, {"status": "ok"} if self.path == "/healthz" else {"error": "not found"})

    def do_POST(self):
        payload = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        for alert in payload.get("alerts", []):
            handle(alert)
        self._reply(200, {"received": len(payload.get("alerts", []))})

    def _reply(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt, *args):
        pass


if __name__ == "__main__":
    log(level="info", event="start", port=PORT, slurm_nodes=sorted(SLURM_NODES))
    try:
        HTTPServer(("", PORT), Handler).serve_forever()
    except KeyboardInterrupt:
        sys.exit(0)
