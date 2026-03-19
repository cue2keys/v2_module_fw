#!/usr/bin/env bash

SCRIPT_NAME="${SCRIPT_NAME:-$(basename "$0")}"

log() {
  printf '[%s] %s\n' "$SCRIPT_NAME" "$*"
}

warn() {
  printf '[%s] warning: %s\n' "$SCRIPT_NAME" "$*" >&2
}

die() {
  printf '[%s] error: %s\n' "$SCRIPT_NAME" "$*" >&2
  exit 1
}

ensure_dir() {
  mkdir -p "$1"
}

remove_dir() {
  rm -rf "$1"
}

iso_utc_now() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}

compact_utc_now() {
  date -u +"%Y%m%dT%H%M%SZ"
}
