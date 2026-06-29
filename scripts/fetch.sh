#!/usr/bin/env bash
# fetch.sh — download a HuggingFace model into a local directory.
#
# Usage: fetch.sh <model_id> <revision> <out_dir> <gated>
#   gated: "true" if HF_TOKEN required; else "false"
set -euo pipefail

MODEL_ID="${1:?model_id required}"
REVISION="${2:?revision required}"
OUT_DIR="${3:?out_dir required}"
GATED="${4:-false}"

mkdir -p "${OUT_DIR}"

args=(download "${MODEL_ID}" --revision "${REVISION}" --local-dir "${OUT_DIR}")

if [[ "${GATED}" == "true" ]]; then
  : "${HF_TOKEN:?HF_TOKEN required for gated model ${MODEL_ID}}"
  args+=(--token "${HF_TOKEN}")
fi

huggingface-cli "${args[@]}"

# Record the resolved commit SHA so the push step can stamp it as an annotation.
( cd "${OUT_DIR}" && huggingface-cli scan-cache 2>/dev/null || true )
echo "${REVISION}" > "${OUT_DIR}/.hf_revision"
