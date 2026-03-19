#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="stage-module-release-assets.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/lib/common.sh"

ARTIFACTS_DIR=""
RELEASE_DIR="${RELEASE_DIR:-$ROOT/.out/module-release}"
REPO_SLUG="${REPO_SLUG:-cue2keys/v2_module_fw}"
RELEASE_TAG=""
RELEASE_URL=""
TIMESTAMP=""
GITHUB_OUTPUT_PATH="${GITHUB_OUTPUT:-}"
MODULES=(key4 magKey4 re)

usage() {
  cat <<'EOF'
Usage: v2_module_fw/tools/stage-module-release-assets.sh [options]

Options:
  --artifact-dir <path>
  --release-dir <path>
  --repo <owner/name>
  --release-tag <value>
  --release-url <url>
  --timestamp <value>
  --github-output <path>
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --artifact-dir)
      ARTIFACTS_DIR="$2"
      shift 2
      ;;
    --release-dir)
      RELEASE_DIR="$2"
      shift 2
      ;;
    --repo)
      REPO_SLUG="$2"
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

[ -n "$ARTIFACTS_DIR" ] || die "--artifact-dir is required"
[ -n "$RELEASE_TAG" ] || die "--release-tag is required"
[ -n "$RELEASE_URL" ] || die "--release-url is required"
[ -n "$TIMESTAMP" ] || TIMESTAMP="$(iso_utc_now)"

ARTIFACTS_DIR="$(resolve_path "$ARTIFACTS_DIR")"
RELEASE_DIR="$(resolve_path "$RELEASE_DIR")"
[ -d "$ARTIFACTS_DIR" ] || die "artifact dir does not exist: $ARTIFACTS_DIR"

artifact_root="$ARTIFACTS_DIR"
if [ ! -d "$artifact_root/key4" ] && [ -d "$artifact_root/module-ci-build" ]; then
  artifact_root="$artifact_root/module-ci-build"
fi

ensure_dir "$RELEASE_DIR"
find "$RELEASE_DIR" -mindepth 1 -maxdepth 1 -type f -delete

for module in "${MODULES[@]}"; do
  module_dir="$artifact_root/$module"
  [ -d "$module_dir" ] || die "module artifact dir does not exist: $module_dir"

  bin_source="$module_dir/$module.bin"
  elf_source="$module_dir/$module.elf"
  [ -f "$bin_source" ] || die "missing flashable bin artifact for $module: $bin_source"
  [ -f "$elf_source" ] || die "missing elf artifact for $module: $elf_source"

  cp "$bin_source" "$RELEASE_DIR/${module}_${RELEASE_TAG}.bin"
  cp "$elf_source" "$RELEASE_DIR/${module}_${RELEASE_TAG}.elf"
done

manifest_name="manifest.json"
"$ROOT/tools/generate-release-manifest.sh" \
  --artifact-dir "$RELEASE_DIR" \
  --output "$RELEASE_DIR/$manifest_name" \
  --repo "$REPO_SLUG" \
  --release-tag "$RELEASE_TAG" \
  --release-url "$RELEASE_URL" \
  --timestamp "$TIMESTAMP"

if [ -n "$GITHUB_OUTPUT_PATH" ]; then
  {
    printf 'release_tag=%s\n' "$RELEASE_TAG"
    printf 'release_url=%s\n' "$RELEASE_URL"
    printf 'manifest_name=%s\n' "$manifest_name"
  } >>"$GITHUB_OUTPUT_PATH"
fi

log "release assets staged in $RELEASE_DIR from $artifact_root"
