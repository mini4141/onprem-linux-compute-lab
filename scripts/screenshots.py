"""Headless screenshots of the lab UIs (run inside the Playwright container).

usage: python screenshots.py <out-dir> <prefix> <jenkins-url> <grafana-url> <prometheus-url>
"""
import sys

from playwright.sync_api import sync_playwright

out, prefix, jenkins, grafana, prom = sys.argv[1:6]
shots = [
    ("01", "jenkins", f"{jenkins}/job/sample-ci/", 1500),
    ("02", "grafana", f"{grafana}/d/olcl-cluster-health/cluster-health?orgId=1&from=now-30m&to=now&kiosk", 15000),
    ("03", "jenkins-agents", f"{jenkins}/computer/", 1500),
    ("04", "prometheus-targets", f"{prom}/targets", 3000),
    ("05", "prometheus-alert-rules", f"{prom}/alerts", 3000),
]
with sync_playwright() as p:
    browser = p.chromium.launch()
    page = browser.new_page(viewport={"width": 1600, "height": 1000})
    for num, name, url, wait_ms in shots:
        # Grafana lazy-loads panels below the fold: make the viewport tall enough
        page.set_viewport_size({"width": 1600, "height": 1300 if name == "grafana" else 1000})
        page.goto(url, wait_until="load", timeout=60000)
        page.wait_for_timeout(wait_ms)
        path = f"{out}/{num}-{prefix}{name}.png"
        page.screenshot(path=path, full_page=True)
        print("saved", path)
    browser.close()
