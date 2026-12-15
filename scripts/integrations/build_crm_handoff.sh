#!/usr/bin/env bash
# Builds the zip handed to the CRM developer: public contract only.
# Never includes internal plans, SQL, app code or any secret.
# Usage: scripts/integrations/build_crm_handoff.sh <output.zip>
set -euo pipefail
out="${1:?output zip path}"
root="$(cd "$(dirname "$0")/../.." && pwd)"
src="$root/docs/integrations"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
pkg="$stage/SukunLife_CRM_Integration"
mkdir -p "$pkg"
cp "$src/README_CRM_START_HERE.md" "$src/API_CONTRACT.md" \
   "$src/API_CONTRACT_V2_BOOKING_REFERRAL.md" "$src/CRM_DEVELOPER_HANDOFF.md" "$pkg/"
cp -r "$src/schemas" "$src/fixtures" "$src/postman" "$pkg/"
# The collection must not carry a secret value.
python3 - "$pkg/postman" <<'PY'
import json, sys, pathlib
for f in pathlib.Path(sys.argv[1]).glob("*.json"):
    for v in json.loads(f.read_text())["variable"]:
        if v["key"] == "sukun_hmac_secret" and v["value"]:
            sys.exit(f"secret value present in {f}")
PY
rm -f "$out"
(cd "$stage" && zip -qr -X "$out" SukunLife_CRM_Integration)
echo "built $out"
