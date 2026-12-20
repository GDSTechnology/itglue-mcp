# GDS itglue-mcp — Fork Changelog

This file records how this fork (`GDSTechnology/itglue-mcp`) diverges from upstream
(`WYRE-AI/itglue-mcp`). It is kept by hand (the automated `CHANGELOG.md` belongs
to upstream's semantic-release), so the "what shipped and why" survives
independently of GitHub PR pages.

---

## Unreleased — 2026-12-20 — Peel: our own image, no private registry, conditional S2S

- **Why:** GDS stops running vendor (WYRE) MCP images and stops waiting on WYRE for
  fixes. kvm1 ran `ghcr.io/wyre-ai/itglue-mcp@sha256:c80af6a0…` (package 1.5.3,
  31 tools, no S2S). Upstream's newer code fails closed without
  `CONDUIT_S2S_SECRET`, which kvm1's callers (n8n and the OpenAI tunnel-client)
  cannot sign.
- **What:**
  - **Upstream merged.** The branch carries the Dec 2026 security sweep (PR #1) plus
    upstream `main` up to `1257072`: the rate-limit retry, the `get_document` and
    `search_documents` fixes, untrusted-content handling, the malformed Host header
    400 (WYREAI-741), Node 26, the runtime devDependency prune and the busybox CVE
    upgrade.
  - **Nothing private to peel.** itglue-mcp talks to the IT Glue API directly. It has
    no `@wyre-*` dependency (the lockfile has no `npm.pkg.github.com` entries), so
    `GDSTechnology/node-it-glue` is not needed. The `.npmrc` and `.npmrc.template`
    lines for `npm.pkg.github.com` and the GitHub Packages `publishConfig` are gone.
    The package is renamed `@gdstechnology/itglue-mcp` and marked private.
  - **Conditional S2S auth** (`src/index.ts`):
    - `CONDUIT_S2S_SECRET` set → enforced exactly as upstream: known placeholders refuse
      to start, and every `/mcp` request needs a valid `X-Gateway-S2S` header.
    - `CONDUIT_S2S_SECRET` unset or empty → behaves like the image kvm1 ran: no S2S
      check, `MCP_HTTP_HOST` honored (unset keeps `0.0.0.0`), and `AUTH_MODE`
      unchanged (image default `env`). One warning is logged at startup (never the
      secret). Exposure is unchanged because the host publishes the port on loopback
      only.
    - Upstream's `MCP_ALLOW_INSECURE_DEV` bypass, which forced a 127.0.0.1 bind, is
      removed.
  - **Image.** `FROM node:26.15.1-alpine` in both stages, non-root `mcp` user,
    `linux/amd64`. `scripts/build-image.sh` (adapted from psarelay) refuses a dirty
    tree, tags `ghcr.io/gdstechnology/itglue-mcp:<version>` and `:<short-sha>`, and
    bakes VERSION / COMMIT_SHA / BUILD_DATE into OCI labels, `GDS_*` env vars and
    `package.json`.
- **Tool parity:** at least the 31 tools of the kvm1 image (see the PR for the diff).
