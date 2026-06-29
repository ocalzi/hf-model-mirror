#!/usr/bin/env bash
# sign.sh — keyless cosign signature for the pushed OCI artifact.
#
# Uses the CI runner's workload OIDC token (SIGSTORE_ID_TOKEN — exposed by
# GitHub Actions `id-token: write` permission, or by Gitea Actions when the
# instance issues OIDC tokens) to obtain a short-lived Fulcio certificate.
# The signature is uploaded to Rekor.
#
# Usage: sign.sh <harbor_host> <harbor_project> <tag> <revision>
set -euo pipefail

HARBOR_HOST="${1:?harbor_host required}"
HARBOR_PROJECT="${2:?harbor_project required}"
TAG="${3:?tag required}"
REVISION="${4:?revision required}"

: "${SIGSTORE_ID_TOKEN:?SIGSTORE_ID_TOKEN missing — runner OIDC not configured? (GH Actions: id-token: write; Gitea: instance OIDC issuer enabled)}"

# Install cosign on-demand so disabled-sign runs stay slim.
if ! command -v cosign >/dev/null 2>&1; then
  COSIGN_VERSION="${COSIGN_VERSION:-2.4.1}"
  curl -fsSL "https://github.com/sigstore/cosign/releases/download/v${COSIGN_VERSION}/cosign-linux-amd64" -o /usr/local/bin/cosign
  chmod +x /usr/local/bin/cosign
fi

REF="${HARBOR_HOST}/${HARBOR_PROJECT}/${TAG}:${REVISION}"

# Resolve to immutable digest so the signature binds bytes, not a mutable tag.
DIGEST=$(oras resolve "${REF}")
echo "Signing ${REF} (digest=${DIGEST})"

cosign sign --yes "${HARBOR_HOST}/${HARBOR_PROJECT}/${TAG}@${DIGEST}"

# Also sign the :latest tag's current digest if it points at the same revision.
if oras resolve "${HARBOR_HOST}/${HARBOR_PROJECT}/${TAG}:latest" >/dev/null 2>&1; then
  LATEST_DIGEST=$(oras resolve "${HARBOR_HOST}/${HARBOR_PROJECT}/${TAG}:latest")
  if [[ "${LATEST_DIGEST}" == "${DIGEST}" ]]; then
    echo ":latest already points at signed digest ${DIGEST} — no extra sign call needed."
  fi
fi

# Print a verify hint. SIGSTORE_OIDC_ISSUER (set by the calling workflow) is
# the forge URL; the cert-identity regex pins both the issuer and the repo path
# so verifiers reject signatures that originated from a different repo.
ISSUER="${SIGSTORE_OIDC_ISSUER:-https://<your-forge>}"
REPO_PATH="${GITHUB_REPOSITORY:-${GITEA_REPOSITORY:-<owner>/hf-model-mirror}}"

echo "Signed. Verify with:"
echo "  cosign verify \\"
echo "    --certificate-identity-regexp '${ISSUER}/${REPO_PATH}.*' \\"
echo "    --certificate-oidc-issuer    '${ISSUER}' \\"
echo "    ${HARBOR_HOST}/${HARBOR_PROJECT}/${TAG}@${DIGEST}"
