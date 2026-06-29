#!/usr/bin/env bash
# push.sh — push a downloaded model directory as an OCI artifact via ORAS.
#
# Usage: push.sh <harbor_host> <harbor_project> <tag> <model_id> <revision> <license> <model_dir>
set -euo pipefail

HARBOR_HOST="${1:?harbor_host required}"
HARBOR_PROJECT="${2:?harbor_project required}"
TAG="${3:?tag required}"
MODEL_ID="${4:?model_id required}"
REVISION="${5:?revision required}"
LICENSE="${6:?license required}"
MODEL_DIR="${7:?model_dir required}"

# OCI repo names + tags must be lowercase. Normalize defensively so a
# stray uppercase trigger var (e.g. gemma-4-31B) can't fail the push.
TAG="${TAG,,}"
HARBOR_PROJECT="${HARBOR_PROJECT,,}"
HARBOR_HOST="${HARBOR_HOST,,}"

ARTIFACT_TYPE="application/vnd.huggingface.model.v1+json"
REF="${HARBOR_HOST}/${HARBOR_PROJECT}/${TAG}:${REVISION}"
REF_LATEST="${HARBOR_HOST}/${HARBOR_PROJECT}/${TAG}:latest"

cd "${MODEL_DIR}"

# Build a media-type-per-file list so ORAS pushes each file as its own layer.
files=()
while IFS= read -r -d '' f; do
  rel="${f#./}"
  case "${rel}" in
    *.safetensors) mt="application/vnd.huggingface.tensor.safetensors" ;;
    *.bin)         mt="application/vnd.huggingface.tensor.bin" ;;
    *.gguf)        mt="application/vnd.huggingface.tensor.gguf" ;;
    *.json)        mt="application/json" ;;
    *.txt|*.md)    mt="text/plain" ;;
    *)             mt="application/octet-stream" ;;
  esac
  files+=("${rel}:${mt}")
done < <(find . -type f ! -path '*/.cache/*' -print0)

oras push \
  --artifact-type "${ARTIFACT_TYPE}" \
  --annotation "org.opencontainers.image.source=https://huggingface.co/${MODEL_ID}" \
  --annotation "org.opencontainers.image.revision=${REVISION}" \
  --annotation "org.opencontainers.image.licenses=${LICENSE}" \
  --annotation "org.opencontainers.image.title=${MODEL_ID}" \
  "${REF}" \
  "${files[@]}"

# Move :latest to the new revision.
oras tag "${REF}" "latest"

echo "Pushed ${REF} (and updated ${REF_LATEST})."
