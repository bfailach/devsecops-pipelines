# DevSecOps Pipeline

![devsecops](https://github.com/bfailach/devsecops-pipelines/actions/workflows/devsecops.yml/badge.svg)

A CI/CD pipeline that checks every commit for security problems before it ships. It looks for leaked secrets, insecure code, vulnerable dependencies, misconfigured infrastructure and vulnerable container images. Merging is blocked until all checks pass. Images on `main` are signed and published with a software bill of materials (SBOM).

The app it protects is a small FastAPI notes service. The pipeline is the project.

## Pipeline

```mermaid
flowchart LR
    PR[Push / Pull request] --> T[Unit tests]
    PR --> S[Secret scan<br/>gitleaks]
    PR --> A[SAST<br/>Semgrep + custom rules]
    PR --> D[Dependency scan<br/>pip-audit]
    PR --> I[IaC + workflow scan<br/>Checkov, zizmor]
    T --> B[Build image] --> V[Image scan<br/>Trivy] --> SB[SBOM<br/>Syft]
    S & A & D & I & SB --> G{Security gate}
    G -- main only --> P[Push to GHCR] --> C[Sign + attest<br/>cosign / Sigstore]
```

| Stage | Tool | What it catches |
|---|---|---|
| Secret scan | gitleaks | API keys, tokens, passwords committed to any point in the git history |
| SAST | Semgrep (registry packs + [custom rules](.semgrep/rules.yml)) | SQL injection, unsafe deserialization, hard-coded credentials |
| Dependency scan | pip-audit | Python packages with known CVEs |
| IaC scan | Checkov | Insecure Terraform (AWS ECR, IAM, KMS), Dockerfile and workflow settings |
| Workflow lint | zizmor | Insecure GitHub Actions patterns: injection, over-broad permissions, unpinned actions |
| Image scan | Trivy | Vulnerable OS and language packages inside the built container |
| SBOM | Syft | A full list of what's in the image, in SPDX format |
| Signing | cosign (keyless) | Proves the image was built by this pipeline and hasn't been changed since |

Findings are uploaded as SARIF, so they appear in the repo's **Security → Code scanning** tab.

## Security decisions worth noting

- **Actions pinned to commit SHAs.** In March 2026 attackers force-pushed 75 of the 76 version tags of `aquasecurity/trivy-action` to point at a credential stealer. Every pipeline that referenced a tag ran it. A commit SHA can't be moved. Dependabot keeps the SHAs current, with a 7-day cooldown so brand-new releases aren't adopted before problems can surface.
- **Least-privilege tokens.** The workflow defaults to `contents: read`. Each job asks only for what it needs: `security-events: write` to upload findings, and `packages` / `id-token` for publishing. Checkouts don't persist credentials.
- **No cloud keys in GitHub.** The Terraform in [`infra/`](infra/) creates an IAM role that GitHub Actions assumes through OIDC. Only the `main` branch of this repo can use it, and only to push to one ECR repository.
- **Hardened container.** Multi-stage build, non-root user, healthcheck, no pip cache.
- **One required check.** Branch protection requires only **Security gate**, which passes only when every other check passes.

## See it catch problems

`scripts/break-it.sh` creates a branch with five planted mistakes:

| Planted mistake | Caught by |
|---|---|
| SQL query built with an f-string | Semgrep (custom rule + registry rule), unit test |
| Hard-coded API key | gitleaks, Semgrep custom rule |
| `jinja2==2.10` (known CVEs) | pip-audit, Trivy |
| Container runs as root | Checkov `CKV_DOCKER_3` |
| ECR with mutable tags and no scanning | Checkov `CKV_AWS_51`, `CKV_AWS_163` |

```bash
./scripts/break-it.sh
git push -u origin demo/break-the-gate   # open a PR, watch it go red, never merge it
```

<!-- Add a screenshot of the failing PR checks and the Security tab here. -->

## Run it yourself

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
make test          # unit tests
make run           # API at http://127.0.0.1:8000/docs
pip install pre-commit && pre-commit install   # same checks before every commit
```

`make scan` runs every stage locally. It also needs `semgrep`, `checkov`, `pip-audit`, `zizmor`, `gitleaks`, `trivy` and Docker.

### Setup on GitHub

1. Push this repo to GitHub as a **public** repository. Code scanning is free on public repos.
2. **Settings → Branches → Add rule** for `main`: require a pull request and require the status check **Security gate**.
3. Optional AWS part: `cd infra && terraform init && terraform apply -var github_repo=<you>/<repo>`. The output gives you the role ARN.

## What I learned

<!-- Write this section yourself after building it. It's what interviewers read. Ideas:
     - a finding that surprised you and how you fixed it
     - how you handled a false positive (suppress with a reason, don't just disable the rule)
     - why SHA pinning matters (trivy-action, March 2026)
     - what you'd add next: DAST with OWASP ZAP, policy-as-code with OPA, signature verification at deploy time -->
