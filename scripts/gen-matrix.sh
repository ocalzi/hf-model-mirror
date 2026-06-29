#!/usr/bin/env bash
# gen-matrix.sh — emit a GitHub Actions / Gitea Actions JSON matrix from
# models.yaml. The workflow consumes the output via `jobs.<job>.strategy.matrix`
# expanded from a `fromJSON()` expression on a previous job's output.
#
# Usage: gen-matrix.sh <models.yaml> > matrix.json
#
# Output shape:
#   {"include":[{"id":"...","revision":"...","tag":"...","license":"...","gated":"true"},...]}
set -euo pipefail

FILE="${1:?models.yaml path required}"

# Single yq invocation — produce the include array. Quoting JSON keys avoids
# yq emitting bare-word keys that some downstream parsers reject.
yq -o=json '{"include": [.models[] | {
  "id":       .id,
  "revision": .revision,
  "tag":      .tag,
  "license":  .license,
  "gated":    (.gated | tostring)
}]}' "${FILE}"
