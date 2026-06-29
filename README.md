# hf-model-mirror

Mirror HuggingFace models into Harbor as OCI artifacts. Ships pipelines for Gitea Actions and GitHub Actions; the same shell scripts back both runners.

## How it works

1. `models.yaml` declares the set of models to mirror (id, revision, target tag, license).
2. The pipeline downloads each model from HuggingFace with `huggingface-cli`.
3. Files are pushed to Harbor as an OCI artifact with `oras`, one artifact per `(model, revision)`.
4. *(Disabled by default)* Signed with `cosign` keyless — short-lived Fulcio cert via the runner's OIDC token, signature in Sigstore Rekor. Activated by setting `SIGN_ENABLED=true` (requires a self-hosted Sigstore stack, or your forge federated on public Fulcio).

```mermaid
flowchart LR
    subgraph Trigger
        A1[workflow_dispatch<br/>MODEL_ID input]
        A2[Schedule<br/>nightly/weekly]
        A3[PR / push to main]
    end

    subgraph Pipeline [Gitea Actions · GitHub Actions]
        V[validate<br/>scripts/validate.sh]
        M1[mirror-single]
        M2[mirror-all<br/>matrix per model]
    end

    subgraph Job [mirror job steps]
        F[fetch.sh<br/>huggingface-cli download]
        L[oras login Harbor]
        P[push.sh<br/>oras push + annotations]
        S[cosign sign<br/>optional]
    end

    HF[(HuggingFace Hub)]
    H[(Harbor<br/>HARBOR_PROJECT)]
    CFG[[models.yaml]]

    A3 --> V
    A1 --> M1
    A2 --> M2
    CFG -. read .-> V
    CFG -. read .-> M2

    M1 --> F
    M2 --> F
    F -->|model weights| HF
    HF -->|files| F
    F --> L --> P
    P -->|OCI artifact<br/>tag = revision<br/>+ :latest| H
    P --> S
    S -->|signature| H
```

## Triggering

- **Manual (single model)**: run `mirror-single` via `workflow_dispatch` with inputs `model_id`, `revision`, `target_tag`, `license`, `gated`.
- **Scheduled (all models)**: `mirror-all` iterates `models.yaml` via a matrix and refreshes every entry.
- **Push to `main` / PR**: `validate` runs `scripts/validate.sh` only — no mirroring.

## Required CI secrets / variables

Set as repository secrets (GitHub: *Settings → Secrets and variables → Actions*, Gitea: *Settings → Actions → Secrets*):

| Name | Purpose |
|---|---|
| `HF_TOKEN` | HuggingFace token for gated models (Gemma, etc.) |
| `HARBOR_HOST` | e.g. `registry.example.com` |
| `HARBOR_PROJECT` | Harbor project slug holding the artifacts |
| `HARBOR_USERNAME` | Robot account scoped to `HARBOR_PROJECT` |
| `HARBOR_PASSWORD` | Robot secret |

### Enabling signing (currently off)

`SIGN_ENABLED` defaults to `false`. Flip it to `true` once Sigstore is reachable. With GitHub Actions, the workflow's `id-token: write` permission lets cosign exchange a workload OIDC token for a Fulcio cert; on Gitea, the runner must be configured to issue OIDC tokens (Gitea Actions ≥ 1.22 supports `id-token` permissions when the federation is wired up).

## Adding a new model

1. Edit `models.yaml`, append an entry:
   ```yaml
   - id: org/repo
     revision: main          # pin to a commit SHA after first successful mirror
     tag: org-repo-shortname
     license: <spdx-or-name>
     gated: false
   ```
2. Open PR. CI validates schema.
3. After merge, trigger `mirror-single` manually (or wait for the next scheduled run).

## Layout

```
.
├── .github/workflows/        # GitHub Actions pipelines
├── .gitea/workflows/         # Gitea Actions pipelines (same logic)
├── models.yaml
├── README.md
└── scripts/
    ├── fetch.sh      # huggingface-cli download wrapper
    ├── push.sh       # oras push wrapper
    ├── sign.sh       # cosign keyless sign (optional)
    ├── gen-matrix.sh # emit JSON matrix from models.yaml
    └── validate.sh   # yaml schema check
```

## Verifying a mirrored artifact

```bash
cosign verify \
  --certificate-identity-regexp '<your forge URL>/<owner>/hf-model-mirror.*' \
  --certificate-oidc-issuer '<your forge URL>' \
  ${HARBOR_HOST}/${HARBOR_PROJECT}/<tag>@<digest>
```

Bind verification to the **digest**, not the tag — tags are mutable. Get the digest with `oras resolve ${HARBOR_HOST}/${HARBOR_PROJECT}/<tag>:<revision>`.

### Privacy caveat — public Rekor log

The default Sigstore Rekor instance is **public**. Each signature creates a log entry containing the artifact digest and the signer identity (forge URL + repo path + ref). The model bytes are not uploaded, but the existence of the artifact and your repo path become public-searchable.

If that is unacceptable, two options:
- Run a private Sigstore stack (Fulcio + Rekor) and set `SIGSTORE_FULCIO_URL` / `SIGSTORE_REKOR_URL` / `SIGSTORE_OIDC_ISSUER` in CI.
- Switch to key-based signing — see `scripts/sign.sh` for the cosign keyless flow and adapt it to `cosign sign --key`.

## License notes

Mirroring upstream models does not relicense them. Each artifact carries the upstream license as an OCI annotation (`org.opencontainers.image.licenses`). Gated models (e.g. Gemma) require the HF token owner to have accepted the upstream Terms of Use — redistribution outside the org may breach them.
