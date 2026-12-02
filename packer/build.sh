#!/usr/bin/env bash
# Packer cannot read this machine's login_session-based ~/.aws/config, so
# credentials must be in the environment before it runs.
set -euo pipefail
cd "$(dirname "$0")"

if ! aws configure export-credentials >/dev/null 2>&1; then
  echo "No usable AWS session. Run: aws login" >&2
  exit 1
fi

eval "$(aws configure export-credentials --format env)"
: "${AWS_ACCESS_KEY_ID:?credential export produced nothing}"

exec packer build -var-file=variables.pkrvars.hcl "$@" .
