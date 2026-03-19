#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="prepare-vendor.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/lib/common.sh"

CH32FUN_REPO_URL="${CH32FUN_REPO_URL:-https://github.com/cnlohr/ch32fun.git}"
FLATCC_REPO_URL="${FLATCC_REPO_URL:-https://github.com/dvidelabs/flatcc.git}"
WORK_DIR="${WORK_DIR:-$ROOT/.work/vendor-src}"
VENDOR_DIR="${VENDOR_DIR:-$ROOT/vendor}"
CH32FUN_DIR="$VENDOR_DIR/ch32fun"
FLATCC_INCLUDE_DIR="$VENDOR_DIR/flatcc/include/flatcc"

usage() {
  cat <<'EOF'
Usage: v2_module_fw/tools/prepare-vendor.sh [options]

Options:
  --work-dir <path>
  --vendor-dir <path>
  --ch32fun-repo-url <url>
  --flatcc-repo-url <url>
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --work-dir)
      WORK_DIR="$2"
      shift 2
      ;;
    --vendor-dir)
      VENDOR_DIR="$2"
      shift 2
      ;;
    --ch32fun-repo-url)
      CH32FUN_REPO_URL="$2"
      shift 2
      ;;
    --flatcc-repo-url)
      FLATCC_REPO_URL="$2"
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

clone_head() {
  local repo_url="$1"
  local dest_dir="$2"

  remove_dir "$dest_dir"
  git clone --depth 1 "$repo_url" "$dest_dir"
}

WORK_DIR="$(resolve_path "$WORK_DIR")"
VENDOR_DIR="$(resolve_path "$VENDOR_DIR")"
CH32FUN_DIR="$VENDOR_DIR/ch32fun"
FLATCC_INCLUDE_DIR="$VENDOR_DIR/flatcc/include/flatcc"

remove_dir "$WORK_DIR"
ensure_dir "$WORK_DIR"
ensure_dir "$VENDOR_DIR"

ch32fun_src="$WORK_DIR/ch32fun"
flatcc_src="$WORK_DIR/flatcc"

log "cloning ch32fun HEAD from $CH32FUN_REPO_URL"
clone_head "$CH32FUN_REPO_URL" "$ch32fun_src"

log "cloning flatcc HEAD from $FLATCC_REPO_URL"
clone_head "$FLATCC_REPO_URL" "$flatcc_src"

remove_dir "$CH32FUN_DIR"
ensure_dir "$VENDOR_DIR"
mv "$ch32fun_src" "$CH32FUN_DIR"

remove_dir "$VENDOR_DIR/flatcc"
ensure_dir "$(dirname "$FLATCC_INCLUDE_DIR")"
cp -R "$flatcc_src/include/flatcc" "$FLATCC_INCLUDE_DIR"

[ -f "$CH32FUN_DIR/ch32fun/ch32fun.mk" ] || die "failed to prepare ch32fun vendor tree"
[ -f "$FLATCC_INCLUDE_DIR/flatcc_builder.h" ] || die "failed to prepare flatcc runtime headers"

remove_dir "$WORK_DIR"

log "vendor dependencies prepared under $VENDOR_DIR"
