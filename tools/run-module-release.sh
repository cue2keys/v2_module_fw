#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="run-module-release.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/lib/common.sh"

REPO_SLUG="${REPO_SLUG:-cue2keys/v2_module_fw}"
ARTIFACTS_DIR="${ARTIFACTS_DIR:-$ROOT/.out/module-build}"
RELEASE_DIR="${RELEASE_DIR:-$ROOT/.out/module-release}"
RELEASE_TAG=""
RELEASE_URL=""
TIMESTAMP=""
GITHUB_OUTPUT_PATH="${GITHUB_OUTPUT:-}"
DRY_RUN="false"

usage() {
  cat <<'EOF'
Usage: v2_module_fw/tools/run-module-release.sh [options]

Options:
  --repo <owner/name>
  --artifacts-dir <path>
  --release-dir <path>
  --release-tag <value>
  --release-url <url>
  --timestamp <value>
  --github-output <path>
  --dry-run
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --repo)
      REPO_SLUG="$2"
      shift 2
      ;;
    --artifacts-dir)
      ARTIFACTS_DIR="$2"
      shift 2
      ;;
    --release-dir)
      RELEASE_DIR="$2"
      shift 2
      ;;
    --release-tag)
      RELEASE_TAG="$2"
      shift 2
      ;;
    --release-url)
      RELEASE_URL="$2"
      shift 2
      ;;
    --timestamp)
      TIMESTAMP="$2"
      shift 2
      ;;
    --github-output)
      GITHUB_OUTPUT_PATH="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN="true"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

resolve_path() {
  case "$1" in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s\n' "$ROOT/$1" ;;
  esac
}

ARTIFACTS_DIR="$(resolve_path "$ARTIFACTS_DIR")"
RELEASE_DIR="$(resolve_path "$RELEASE_DIR")"
[ -n "$RELEASE_TAG" ] || RELEASE_TAG="$(compact_utc_now)"
[ -n "$RELEASE_URL" ] || RELEASE_URL="https://github.com/${REPO_SLUG}/releases/tag/${RELEASE_TAG}"
[ -n "$TIMESTAMP" ] || TIMESTAMP="$(iso_utc_now)"

[ -x "$ROOT/tools/build-local.sh" ] || die "missing module build entrypoint: $ROOT/tools/build-local.sh"
[ -x "$ROOT/tools/generate-release-manifest.sh" ] || die "missing manifest entrypoint: $ROOT/tools/generate-release-manifest.sh"
[ -x "$ROOT/tools/prepare-vendor.sh" ] || die "missing vendor preparation entrypoint: $ROOT/tools/prepare-vendor.sh"
[ -x "$ROOT/tools/stage-module-release-assets.sh" ] || die "missing stage entrypoint: $ROOT/tools/stage-module-release-assets.sh"
[ -f "$ROOT/common.mk" ] || die "missing common build configuration: $ROOT/common.mk"
[ -f "$ROOT/vendor/ch32fun/README.md" ] || die "missing vendored ch32fun dependency; run $ROOT/tools/prepare-vendor.sh first"
[ -f "$ROOT/vendor/flatcc/include/flatcc/flatcc_builder.h" ] || die "missing vendored flatcc headers; run $ROOT/tools/prepare-vendor.sh first"

if [ "$DRY_RUN" = "true" ]; then
  log "module dir: $ROOT"
  log "artifacts dir: $ARTIFACTS_DIR"
  log "release dir: $RELEASE_DIR"
  log "release tag: $RELEASE_TAG"
  log "release url: $RELEASE_URL"
  log "would build key4, magKey4, re and stage release assets"
  exit 0
fi

log "building module firmware"
"$ROOT/tools/build-local.sh" \
  --ci \
  --artifact-dir "$ARTIFACTS_DIR"

"$ROOT/tools/stage-module-release-assets.sh" \
  --repo "$REPO_SLUG" \
  --artifact-dir "$ARTIFACTS_DIR" \
  --release-dir "$RELEASE_DIR" \
  --release-tag "$RELEASE_TAG" \
  --release-url "$RELEASE_URL" \
  --timestamp "$TIMESTAMP" \
  --github-output "$GITHUB_OUTPUT_PATH"
