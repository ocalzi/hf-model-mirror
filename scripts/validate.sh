#!/usr/bin/env bash
# validate.sh — sanity-check models.yaml schema.
set -euo pipefail

FILE="${1:?models.yaml path required}"

if ! yq -e '.models | type == "!!seq"' "${FILE}" >/dev/null; then
  echo "FAIL: ${FILE} must have a top-level 'models' list." >&2
  exit 1
fi

count=$(yq '.models | length' "${FILE}")
if [[ "${count}" -eq 0 ]]; then
  echo "FAIL: 'models' is empty." >&2
  exit 1
fi

required=(id revision tag license gated)
for i in $(seq 0 $((count - 1))); do
  for field in "${required[@]}"; do
    val=$(yq ".models[${i}].${field}" "${FILE}")
    if [[ "${val}" == "null" || -z "${val}" ]]; then
      echo "FAIL: models[${i}] missing field '${field}'." >&2
      exit 1
    fi
  done
  id=$(yq ".models[${i}].id" "${FILE}")
  if ! [[ "${id}" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
    echo "FAIL: models[${i}].id '${id}' is not a valid HF org/repo path." >&2
    exit 1
  fi
done

echo "OK: ${count} model(s) validated."
