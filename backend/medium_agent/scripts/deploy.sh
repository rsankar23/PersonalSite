#!/usr/bin/env bash
# Build and deploy the stack using settings from .env, then sync secrets.
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f .env ] || { echo "Missing .env. Copy .env.example to .env and fill it in." >&2; exit 1; }
set -a; . ./.env; set +a
export AWS_REGION="${AWS_REGION:-us-west-2}"
[ -n "${AWS_PROFILE:-}" ] && export AWS_PROFILE

command -v sam >/dev/null || { echo "AWS SAM CLI not found: https://docs.aws.amazon.com/serverless-application-model/latest/developerguide/install-sam-cli.html" >&2; exit 1; }

if command -v cfn-lint >/dev/null; then
  cfn-lint template.yaml
else
  echo "warning: cfn-lint not installed; skipping template lint (pip install -r requirements-dev.txt)" >&2
fi

python3 scripts/estimate_cost.py
echo

sam build
sam deploy \
  --stack-name "${STACK_NAME:-medium-agent}" \
  --region "$AWS_REGION" \
  --capabilities CAPABILITY_IAM \
  --resolve-s3 \
  --no-fail-on-empty-changeset \
  --parameter-overrides \
    "AllowedOrigin=${ALLOWED_ORIGIN:-http://localhost:8080}" \
    "ScheduleExpression=${DAILY_SCHEDULE:-cron(0 11 * * ? *)}" \
    "AuthorName=${AUTHOR_NAME:-the author}" \
    "AuthorProfile=${AUTHOR_PROFILE:-a senior GenAI engineer and architect who writes for practitioners and technical leaders}" \
    "DefaultProfile=${DEFAULT_PROFILE:-economy}" \
    "TopicProfile=${TOPIC_PROFILE:-economy}" \
    "DraftBudgetUsd=${DRAFT_BUDGET_USD:-0.08}" \
    "BudgetCeilingUsd=${BUDGET_CEILING_USD:-0.50}" \
    "NewsFeeds=${NEWS_FEEDS:-}" \
    "OpmlCategories=${OPML_CATEGORIES:-Machine Learning,Tech News,Startup,Engineering blogs,Products & Ideas}" \
    "LinkedinVersion=${LINKEDIN_VERSION:-202610}" \
    "PublicBaseUrl=${PUBLIC_BASE_URL:-}" \
    "ApiReservedConcurrency=${API_RESERVED_CONCURRENCY:-}"

python3 scripts/push_secrets.py
