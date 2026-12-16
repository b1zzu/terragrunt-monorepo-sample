#!/usr/bin/env bash
# Creates the state buckets of every region and their replication. Terragrunt first creates the bucket that holds the
# state of each state-bucket unit, which the module then adopts. Extra arguments go to apply.
#
# Usage: hack/bootstrap-state-bucket.sh [apply arguments]
set -euo pipefail

root=$(git rev-parse --show-toplevel)

terragrunt run --all --working-dir "$root/live" --filter './*/*/*/state-bucket*' --backend-bootstrap -- apply "$@"
