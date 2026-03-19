#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="local"
ARTIFACT_DIR=""
MODULES=(key4 re magKey4)

usage() {
  cat <<'EOF'
Usage: v2_module_fw/tools/build-local.sh [options]

Options:
  --ci
  --artifact-dir <path>
EOF
}

log() {
  printf '[build-local.sh] %s\n' "$*"
}

die() {
  printf '[build-local.sh] error: %s\n' "$*" >&2
  exit 1
}

require_dir() {
  local dir="$1"
  [ -d "$dir" ] || die "required directory not found: $dir; run $ROOT/tools/prepare-vendor.sh first"
}

has_libc_headers() {
  local dir="$1"
  [ -n "$dir" ] || return 1
  [ -f "$dir/stdio.h" ] && [ -f "$dir/string.h" ]
}

find_toolchain_prefix() {
  if command -v riscv64-unknown-elf-gcc >/dev/null 2>&1; then
    printf '%s\n' "riscv64-unknown-elf"
    return 0
  fi
  if command -v riscv-none-elf-gcc >/dev/null 2>&1; then
    printf '%s\n' "riscv-none-elf"
    return 0
  fi
  if command -v riscv64-elf-gcc >/dev/null 2>&1; then
    printf '%s\n' "riscv64-elf"
    return 0
  fi
  die "riscv gcc toolchain not found"
}

find_newlib_include() {
  local prefix="$1"
  local sysroot
  local include_dir
  local candidate
  local checked=()

  sysroot="$("$prefix-gcc" -print-sysroot)"
  for candidate in \
    "${sysroot:+$sysroot/include}" \
    "/usr/include/newlib" \
    "/usr/$prefix/include" \
    "/usr/local/$prefix/include"; do
    [ -n "$candidate" ] || continue
    checked+=("$candidate")
    if has_libc_headers "$candidate"; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done

  include_dir="$("$prefix-gcc" -print-file-name=include)"
  if [ -n "$include_dir" ]; then
    checked+=("$include_dir")
    if has_libc_headers "$include_dir"; then
      printf '%s\n' "$include_dir"
      return 0
    fi
  fi

  die "unable to locate libc headers for prefix $prefix; checked: ${checked[*]}"
}

copy_artifacts() {
  local module="$1"
  local module_dir="$ROOT/$module"
  local dest_dir="$2"
  local required_artifact="$module_dir/$module.bin"
  local copied="false"
  local artifact

  [ -f "$required_artifact" ] || die "expected firmware artifact not found: $required_artifact"

  mkdir -p "$dest_dir"
  for artifact in \
    "$module_dir/$module.bin" \
    "$module_dir/$module.elf" \
    "$module_dir/$module.hex" \
    "$module_dir/$module.lst" \
    "$module_dir/$module.map" \
    "$module_dir/${module}_ext.bin"; do
    if [ -f "$artifact" ]; then
      cp "$artifact" "$dest_dir/"
      copied="true"
    fi
  done

  [ "$copied" = "true" ] || die "no build artifacts were copied for $module"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --ci)
      MODE="ci"
      shift
      ;;
    --artifact-dir)
      ARTIFACT_DIR="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

case "$MODE" in
  local|ci) ;;
  *)
    die "unsupported mode: $MODE"
    ;;
esac

require_dir "$ROOT/generated/include"
require_dir "$ROOT/vendor/ch32fun/ch32fun"
require_dir "$ROOT/vendor/ch32fun/minichlink"
require_dir "$ROOT/vendor/flatcc/include/flatcc"

PREFIX="$(find_toolchain_prefix)"
NEWLIB_INCLUDE="$(find_newlib_include "$PREFIX")"

log "mode=$MODE"
log "root=$ROOT"
log "prefix=$PREFIX"
log "newlib_include=$NEWLIB_INCLUDE"

if [ -n "$ARTIFACT_DIR" ]; then
  mkdir -p "$ARTIFACT_DIR"
fi

for module in "${MODULES[@]}"; do
  log "building $module"
  make_args=(-C "$ROOT/$module" "PREFIX=$PREFIX" "NEWLIB=$NEWLIB_INCLUDE")

  if [ "$MODE" = "ci" ]; then
    make "${make_args[@]}" clean build
  else
    make "${make_args[@]}" build
  fi

  if [ -n "$ARTIFACT_DIR" ]; then
    copy_artifacts "$module" "$ARTIFACT_DIR/$module"
  fi
done

log "module firmware build complete"
