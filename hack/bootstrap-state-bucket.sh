#!/usr/bin/env bash
# Creates the state buckets of every region. Terragrunt first creates the bucket that holds the state of each buckets
# unit, which the module then adopts. Extra arguments go to apply.
#
# The first apply creates the versioned buckets only: replication needs the replica in the other region to exist.
#
# Usage: hack/bootstrap-state-bucket.sh [apply arguments]
set -euo pipefail

root=$(git rev-parse --show-toplevel)
run=(terragrunt run --all --working-dir "$root/systems" --filter './state/*/*/*')

"${run[@]}" --backend-bootstrap -- apply -target=aws_s3_bucket_versioning.this "$@"
"${run[@]}" -- apply "$@"
