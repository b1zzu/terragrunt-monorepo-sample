#!/usr/bin/env bash
# Moves the global units to another region: their state to its buckets and their provider calls to it, and
# re-initializes the global units of this checkout against the buckets.
#
# Usage: hack/switch-global-state-region.sh <region>
set -euo pipefail

region=${1:?usage: $0 <region>}
root=$(git rev-parse --show-toplevel)

if ! grep -q "\"$region\"" "$root/live/accounts.hcl"; then
  echo "error: $region is not one of the regions in live/accounts.hcl" >&2
  exit 1
fi

sed -i -E "s/^(  global_region = )\"[^\"]*\"$/\1\"$region\"/" "$root/live/state.hcl"
grep -q "^  global_region = \"$region\"$" "$root/live/state.hcl" || {
  echo "error: could not set global_region in live/state.hcl" >&2
  exit 1
}

terragrunt run --all --non-interactive --working-dir "$root/live" --filter './*/*/_global/*' -- init -reconfigure

cat <<MSG
global_region is now $region in live/state.hcl: the global units of this checkout use its buckets and call AWS there.
Commit live/state.hcl and open a merge request: apply the global units only after it is merged.
MSG
