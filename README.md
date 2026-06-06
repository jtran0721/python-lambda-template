# Python Lambda Template

A production-ready template for deploying a Python application to AWS Lambda as a container image, with a full GitHub Actions CI/CD pipeline.

## What's included

| File | Purpose |
|------|---------|
| `.github/workflows/ci-cd.yml` | CI/CD pipeline |
| `Dockerfile` | Lambda container image |
| `pyproject.toml` | Project config, deps, tool settings |

### Pipeline jobs

```
push to any branch:   test ──┬── lint
                              │
merge to main:                └── build-and-push ── approve (manual) ── deploy ── health-check
                                                                                       │ (fail)
                                                                                    rollback
```

---

## Setup

### 1. Clone and rename

```bash
git clone <this-repo> my-lambda
cd my-lambda
```

Update the three placeholder values in `.github/workflows/ci-cd.yml`:

```yaml
env:
  ECR_REPOSITORY: your-ecr-repo-name
  LAMBDA_FUNCTION_NAME: your-lambda-function-name
  AWS_REGION: us-east-1  # change if needed
```

### 2. Install uv

```bash
curl -LsSf https://astral.sh/uv/install.sh | sh
```

### 3. Initialise the project

```bash
uv sync          # creates .venv and installs all deps from pyproject.toml
```

Add your runtime dependencies:

```bash
uv add boto3 pydantic   # example
uv add --dev pytest-mock # dev-only
```

Commit both `pyproject.toml` and `uv.lock`. The pipeline runs `uv sync --frozen`, which hard-fails if the lockfile is stale.

### 4. Write your handler

Put your code under `src/`. The Dockerfile expects the entry point at:

```
src/handler.py  →  handler.lambda_handler
```

---

## AWS prerequisites

### IAM role (OIDC)

Create an IAM role that GitHub Actions can assume via OIDC — no long-lived keys needed.

Trust policy:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Federated": "arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": { "token.actions.githubusercontent.com:aud": "sts.amazonaws.com" },
      "StringLike":   { "token.actions.githubusercontent.com:sub": "repo:<ORG>/<REPO>:*" }
    }
  }]
}
```

Minimum permissions the role needs:

```
ecr:GetAuthorizationToken
ecr:BatchCheckLayerAvailability
ecr:PutImage
ecr:InitiateLayerUpload
ecr:UploadLayerPart
ecr:CompleteLayerUpload
lambda:GetFunction
lambda:UpdateFunctionCode
lambda:PublishVersion
lambda:GetAlias
lambda:CreateAlias
lambda:UpdateAlias
```

### ECR repository

```bash
aws ecr create-repository --repository-name your-ecr-repo-name --region us-east-1
```

### Lambda function

Create the function pointing at any initial image (you can use `public.ecr.aws/lambda/python:3.12` as a placeholder):

```bash
aws lambda create-function \
  --function-name your-lambda-function-name \
  --package-type Image \
  --code ImageUri=<ECR_URI>:latest \
  --role arn:aws:iam::<ACCOUNT_ID>:role/<EXECUTION_ROLE>

aws lambda create-alias \
  --function-name your-lambda-function-name \
  --name live \
  --function-version 1
```

The pipeline deploys to the `live` alias — it must exist before the first deploy.

---

## GitHub secrets

Add these in **Settings → Secrets and variables → Actions**:

| Secret | Value |
|--------|-------|
| `AWS_DEPLOY_ROLE_ARN` | `arn:aws:iam::<ACCOUNT_ID>:role/<ROLE_NAME>` |
| `HEALTH_CHECK_URL` | HTTPS URL that returns `200` when Lambda is healthy |
| `SLACK_WEBHOOK_URL` | Incoming webhook URL (rollback alert) |
| `CODECOV_TOKEN` | From codecov.io (optional) |

---

## Production approval gate

The pipeline pauses before deploy and waits for a human to approve.

1. Go to **Settings → Environments → New environment** and name it `production`
2. Enable **Required reviewers** and add yourself or your team
3. Optionally set a **wait timer** (e.g. 10 minutes) to allow time to cancel a bad merge

---

## Local development

```bash
uv run pytest                  # run tests
uv run ruff check src tests    # lint
uv run ruff format src tests   # auto-format
uv run mypy                    # type check
```

Build and test the container locally:

```bash
docker build -t lambda-local .
docker run -p 9000:8080 lambda-local
curl -X POST http://localhost:9000/2015-03-31/functions/function/invocations \
  -d '{"key": "value"}'
```
