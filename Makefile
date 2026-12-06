# Run the pipeline's checks locally. Needs: pip install -r requirements-dev.txt
# semgrep checkov pip-audit zizmor, plus the gitleaks and trivy binaries.

.PHONY: test sast deps iac secrets image scan run

test:
	pytest -q

sast:
	semgrep scan --metrics=off --error --config p/python --config p/security-audit --config p/secrets --config .semgrep/rules.yml

deps:
	pip-audit -r requirements.txt --strict

iac:
	checkov --directory . --compact --quiet --framework terraform dockerfile github_actions
	zizmor --persona=regular .github/workflows/

secrets:
	gitleaks git --verbose

image:
	docker build -t notes-api:local .
	trivy image --severity CRITICAL,HIGH --ignore-unfixed --exit-code 1 notes-api:local

scan: test secrets sast deps iac image

run:
	uvicorn app.main:app --reload
