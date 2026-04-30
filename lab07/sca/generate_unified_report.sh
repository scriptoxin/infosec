#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${ROOT_DIR}/sca/unified-reports"
mkdir -p "${OUT_DIR}"
export ROOT_DIR OUT_DIR

echo "Generating unified security reports..."

python3 <<'PYTHON_EOF'
import csv
import html
import json
import os
from datetime import datetime
from pathlib import Path

root = Path(os.environ["ROOT_DIR"])
out_dir = Path(os.environ["OUT_DIR"])


def load_json(path):
    if not path.exists():
        return {}
    with path.open(encoding="utf-8") as f:
        return json.load(f)


semgrep_path = root / "sast" / "semgrep-report-fixed.json"
if not semgrep_path.exists():
    semgrep_path = root / "sast" / "semgrep-report.json"

checkov_path = root / "sast" / "checkov-report-fixed.json"
if not checkov_path.exists():
    checkov_path = root / "sast" / "checkov-report.json"

dependency_check_path = root / "sca" / "dependency-check-report" / "dependency-check-report.json"
pip_audit_path = root / "sca" / "pip-audit-report-filtered.json"
if not pip_audit_path.exists():
    pip_audit_path = root / "sca" / "pip-audit-report.json"

semgrep_data = load_json(semgrep_path)
checkov_data = load_json(checkov_path)
dependency_check_data = load_json(dependency_check_path)
pip_audit_data = load_json(pip_audit_path)

semgrep_findings = semgrep_data.get("results", [])
checkov_failed = checkov_data.get("results", {}).get("failed_checks", [])
dependency_check_deps = dependency_check_data.get("dependencies", [])
pip_audit_deps = pip_audit_data.get("dependencies", [])

pip_audit_findings = []
for dep in pip_audit_deps:
    for vuln in dep.get("vulns", []):
        pip_audit_findings.append(
            {
                "package": dep.get("name", ""),
                "version": dep.get("version", ""),
                "id": vuln.get("id", ""),
                "aliases": vuln.get("aliases", []),
                "fix_versions": vuln.get("fix_versions", []),
                "description": vuln.get("description", ""),
            }
        )

unified = {
    "timestamp": datetime.now().isoformat(timespec="seconds"),
    "sources": {
        "semgrep": str(semgrep_path.relative_to(root)),
        "checkov": str(checkov_path.relative_to(root)),
        "dependency_check": str(dependency_check_path.relative_to(root)),
        "pip_audit": str(pip_audit_path.relative_to(root)),
    },
    "semgrep": {
        "findings_count": len(semgrep_findings),
        "errors_count": len(semgrep_data.get("errors", [])),
        "results": semgrep_findings,
    },
    "checkov": {
        "passed": checkov_data.get("summary", {}).get("passed", 0),
        "failed": checkov_data.get("summary", {}).get("failed", 0),
        "skipped": checkov_data.get("summary", {}).get("skipped", 0),
        "failed_checks": checkov_failed,
    },
    "dependency_check": {
        "dependencies_count": len(dependency_check_deps),
        "dependencies": dependency_check_deps,
    },
    "pip_audit": {
        "dependencies_count": len(pip_audit_deps),
        "vulnerabilities_count": len(pip_audit_findings),
        "findings": pip_audit_findings,
    },
}

with (out_dir / "unified-report.json").open("w", encoding="utf-8") as f:
    json.dump(unified, f, indent=2, ensure_ascii=False)

with (out_dir / "unified-report.csv").open("w", newline="", encoding="utf-8") as f:
    writer = csv.writer(f)
    writer.writerow(
        [
            "Tool",
            "Type",
            "Severity",
            "Package/File",
            "Line/Version",
            "ID",
            "Description",
            "Fix versions",
        ]
    )

    for finding in semgrep_findings:
        writer.writerow(
            [
                "Semgrep",
                "SAST",
                finding.get("extra", {}).get("severity", ""),
                finding.get("path", ""),
                finding.get("start", {}).get("line", ""),
                finding.get("check_id", ""),
                finding.get("extra", {}).get("message", ""),
                "",
            ]
        )

    for finding in checkov_failed:
        writer.writerow(
            [
                "Checkov",
                "SAST/IaC",
                finding.get("severity") or "",
                finding.get("file_path", ""),
                (finding.get("file_line_range") or [""])[0],
                finding.get("check_id", ""),
                finding.get("check_name", ""),
                "",
            ]
        )

    for dep in dependency_check_deps:
        for vuln in dep.get("vulnerabilities", []):
            score = ""
            if vuln.get("cvssv3"):
                score = vuln["cvssv3"].get("baseScore", "")
            elif vuln.get("cvssv2"):
                score = vuln["cvssv2"].get("score", "")
            writer.writerow(
                [
                    "OWASP Dependency-Check",
                    "SCA",
                    vuln.get("severity", ""),
                    dep.get("fileName") or dep.get("filePath", ""),
                    score,
                    vuln.get("name", ""),
                    (vuln.get("description") or "")[:300],
                    "",
                ]
            )

    for finding in pip_audit_findings:
        writer.writerow(
            [
                "pip-audit",
                "SCA",
                "UNKNOWN",
                finding["package"],
                finding["version"],
                finding["id"],
                finding["description"][:300],
                ", ".join(finding["fix_versions"]),
            ]
        )

summary_rows = [
    ("Semgrep SAST findings", unified["semgrep"]["findings_count"]),
    ("Semgrep scan errors", unified["semgrep"]["errors_count"]),
    ("Checkov failed checks", unified["checkov"]["failed"]),
    ("Dependency-Check dependencies", unified["dependency_check"]["dependencies_count"]),
    ("pip-audit vulnerable findings", unified["pip_audit"]["vulnerabilities_count"]),
]

finding_rows = []
for finding in semgrep_findings:
    finding_rows.append(
        (
            "Semgrep",
            finding.get("check_id", ""),
            finding.get("extra", {}).get("severity", ""),
            f"{finding.get('path', '')}:{finding.get('start', {}).get('line', '')}",
            finding.get("extra", {}).get("message", ""),
        )
    )
for finding in checkov_failed:
    finding_rows.append(
        (
            "Checkov",
            finding.get("check_id", ""),
            finding.get("severity") or "",
            finding.get("file_path", ""),
            finding.get("check_name", ""),
        )
    )
for finding in pip_audit_findings[:80]:
    aliases = ", ".join(finding["aliases"][:2])
    finding_rows.append(
        (
            "pip-audit",
            finding["id"],
            "UNKNOWN",
            f"{finding['package']} {finding['version']}",
            aliases or finding["description"][:120],
        )
    )

html_rows = "\n".join(
    "<tr><td>{}</td><td>{}</td></tr>".format(html.escape(str(k)), html.escape(str(v)))
    for k, v in summary_rows
)
finding_html = "\n".join(
    "<tr><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>".format(
        *(html.escape(str(x)) for x in row)
    )
    for row in finding_rows
)

html_content = f"""<!doctype html>
<html lang="ru">
<head>
  <meta charset="utf-8">
  <title>lab07 unified security report</title>
  <style>
    body {{ font-family: Arial, sans-serif; margin: 24px; color: #222; }}
    table {{ border-collapse: collapse; width: 100%; margin: 16px 0; }}
    th, td {{ border: 1px solid #ddd; padding: 8px; vertical-align: top; }}
    th {{ background: #f3f4f6; text-align: left; }}
    code {{ background: #f3f4f6; padding: 2px 4px; }}
  </style>
</head>
<body>
  <h1>lab07 unified security report</h1>
  <p>Generated at <code>{html.escape(unified["timestamp"])}</code>.</p>
  <h2>Summary</h2>
  <table><tbody>{html_rows}</tbody></table>
  <h2>Findings</h2>
  <table>
    <thead><tr><th>Tool</th><th>ID</th><th>Severity</th><th>Target</th><th>Description</th></tr></thead>
    <tbody>{finding_html}</tbody>
  </table>
</body>
</html>
"""

with (out_dir / "unified-report.html").open("w", encoding="utf-8") as f:
    f.write(html_content)

print(f"[OK] Unified JSON report: {out_dir / 'unified-report.json'}")
print(f"[OK] Unified CSV report:  {out_dir / 'unified-report.csv'}")
print(f"[OK] Unified HTML report: {out_dir / 'unified-report.html'}")
PYTHON_EOF

echo "[+] Unified reports generated in: ${OUT_DIR}"
