#!/usr/bin/env bash
# Plants five realistic security mistakes on a new branch so you can watch the
# pipeline catch each one. Push the branch, open a pull request, and record
# the failing checks for your README. Never merge it.
#
#   ./scripts/break-it.sh && git push -u origin demo/break-the-gate
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

git switch -c demo/break-the-gate

# 1. SQL injection: user input pasted straight into the query (Semgrep)
python3 - <<'PY'
import pathlib
p = pathlib.Path("app/main.py")
src = p.read_text()
old = '''            rows = db.execute(
                "SELECT id, title, body FROM notes WHERE title LIKE ? ORDER BY id",
                (f"%{q}%",),
            ).fetchall()'''
new = '''            rows = db.execute(
                f"SELECT id, title, body FROM notes WHERE title LIKE '%{q}%' ORDER BY id"
            ).fetchall()'''
assert old in src, "app/main.py changed; update this demo"
p.write_text(src.replace(old, new))
PY

# 2. Hard-coded credential (gitleaks + Semgrep). The value is generated here,
#    so this script itself contains no secret.
key="$(python3 -c 'import secrets; print(secrets.token_urlsafe(24))')"
printf '\nPAYMENTS_API_KEY = "%s"\n' "$key" >> app/main.py

# 3. Dependency with known CVEs (pip-audit + Trivy)
echo "jinja2==2.10" >> requirements.txt

# 4. Container runs as root (Checkov)
sed -i 's/^USER app$/# USER app/' Dockerfile

# 5. Weak registry settings: mutable tags, no scanning (Checkov)
sed -i 's/"IMMUTABLE"/"MUTABLE"/; s/scan_on_push = true/scan_on_push = false/' infra/main.tf

git add -A
git commit -q -m "demo: plant security issues for the pipeline to catch"
echo "Branch demo/break-the-gate created. Push it and open a PR to see the gate fail."
