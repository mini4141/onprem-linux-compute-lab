#!/usr/bin/env python3
"""Cluster health report: one table built from Prometheus, Slurm, MinIO and Jenkins.

Exit code 0 when every check is healthy, 1 otherwise. Stdlib only.
"""
import argparse
import json
import subprocess
import urllib.parse
import urllib.request


def get_json(url, timeout=5):
    with urllib.request.urlopen(url, timeout=timeout) as resp:
        return json.load(resp)


def prom(base, query):
    url = f"{base}/api/v1/query?" + urllib.parse.urlencode({"query": query})
    return get_json(url)["data"]["result"]


def check_nodes(prom_url):
    rows = []
    for r in prom(prom_url, 'up{job="node"}'):
        rows.append((f"node {r['metric']['node']}", r["value"][1] == "1", "exporter up" if r["value"][1] == "1" else "DOWN"))
    for r in prom(prom_url, 'ALERTS{alertstate="firing"}'):
        rows.append((f"alert {r['metric']['alertname']}", False, r["metric"].get("node", "")))
    return rows


def check_slurm():
    out = subprocess.run(["sinfo", "-N", "-h", "-o", "%N %T"], capture_output=True, text=True, check=False)
    rows = []
    for line in out.stdout.strip().splitlines():
        node, state = line.split()
        rows.append((f"slurm {node}", state in ("idle", "mixed", "allocated"), state))
    return rows or [("slurm", False, out.stderr.strip() or "no nodes")]


def check_minio(minio_url):
    try:
        with urllib.request.urlopen(f"{minio_url}/minio/health/cluster", timeout=5) as resp:
            ok = resp.status == 200
    except OSError as exc:
        return [("minio cluster", False, str(exc))]
    return [("minio cluster", ok, "write quorum ok" if ok else "no quorum")]


def check_jenkins(jenkins_url):
    data = get_json(f"{jenkins_url}/computer/api/json?tree=computer[displayName,offline]")
    return [(f"jenkins {c['displayName']}", not c["offline"], "offline" if c["offline"] else "online")
            for c in data["computer"] if c["displayName"] != "Built-In Node"]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--prometheus", default="http://node4:9090")
    p.add_argument("--minio", default="http://127.0.0.1:9000")
    p.add_argument("--jenkins", default="http://127.0.0.1:8080")
    p.add_argument("--json", action="store_true")
    args = p.parse_args()

    rows = []
    for fn, arg in ((check_nodes, args.prometheus), (check_slurm, None), (check_minio, args.minio), (check_jenkins, args.jenkins)):
        try:
            rows += fn(arg) if arg is not None else fn()
        except Exception as exc:  # report the failing check, keep going
            rows.append((fn.__name__, False, f"error: {exc}"))

    if args.json:
        print(json.dumps([{"check": c, "ok": ok, "detail": d} for c, ok, d in rows], indent=2))
    else:
        width = max(len(c) for c, _, _ in rows)
        for check, ok, detail in rows:
            print(f"{'OK  ' if ok else 'FAIL'}  {check:<{width}}  {detail}")
        print(f"\n{sum(ok for _, ok, _ in rows)}/{len(rows)} checks healthy")
    return 0 if all(ok for _, ok, _ in rows) else 1


if __name__ == "__main__":
    raise SystemExit(main())
