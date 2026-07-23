#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="${SCRIPT_NAME:-$(basename "$0")}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# shellcheck source=tools/lib/common.sh
. "$ROOT/tools/lib/common.sh"

MODE=""
RESERVED_FILE=""
STATE_FILE=""
EXCLUDED=()
CANDIDATES=()

usage() {
  cat <<'EOF'
Usage: select-i2c-address.sh --reserved-file <path> --mode <list|random|next> [--state-file <path>]

Parses reserved I2C addresses from a file containing:
- blank lines and comments
- single hex addresses like 3C
- inclusive hex ranges like 20-28
- optional 0x prefixes

Mode next requires --state-file and prints the smallest available address
strictly greater than the last address recorded in the state file
(or the smallest available address when the state file is missing or empty).
EOF
}

normalize_hex_token() {
  local token="$1"

  token="$(printf '%s' "$token" | tr '[:upper:]' '[:lower:]')"
  token="${token#0x}"

  if ! printf '%s' "$token" | grep -Eq '^[0-9a-f]{1,2}$'; then
    return 1
  fi

  printf '%02x\n' "$((16#$token))"
}

exclude_value() {
  local normalized="$1"
  local decimal

  decimal=$((16#$normalized))
  EXCLUDED[$decimal]=1
}

parse_reserved_line() {
  local token="$1"
  local start_token
  local end_token
  local start_normalized
  local end_normalized
  local normalized
  local start_decimal
  local end_decimal
  local value

  if [[ "$token" == *-* ]]; then
    start_token="${token%%-*}"
    end_token="${token#*-}"

    if [ -z "$start_token" ] || [ -z "$end_token" ] || [ "$end_token" = "$token" ] || [[ "$end_token" == *-* ]]; then
      die "invalid reserved I2C range: $token"
    fi

    start_normalized="$(normalize_hex_token "$start_token")" || die "invalid reserved I2C address: $token"
    end_normalized="$(normalize_hex_token "$end_token")" || die "invalid reserved I2C address: $token"

    start_decimal=$((16#$start_normalized))
    end_decimal=$((16#$end_normalized))

    if [ "$start_decimal" -gt "$end_decimal" ]; then
      die "invalid reserved I2C range: $token"
    fi

    for ((value = start_decimal; value <= end_decimal; value++)); do
      EXCLUDED[$value]=1
    done
    return
  fi

  normalized="$(normalize_hex_token "$token")" || die "invalid reserved I2C address: $token"
  exclude_value "$normalized"
}

load_reserved_file() {
  local line
  local token

  [ -f "$RESERVED_FILE" ] || die "reserved file not found: $RESERVED_FILE"

  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    token="$(printf '%s' "$line" | tr -d '[:space:]')"
    [ -n "$token" ] || continue
    parse_reserved_line "$token"
  done < "$RESERVED_FILE"
}

last_written_address() {
  local line
  local token
  local last=""

  [ -f "$STATE_FILE" ] || return 0

  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    token="$(printf '%s' "$line" | tr -d '[:space:]')"
    [ -n "$token" ] || continue
    last="$(normalize_hex_token "$token")" || die "invalid I2C address in state file: $token"
  done < "$STATE_FILE"

  printf '%s' "$last"
}

next_candidate() {
  local last
  local last_decimal
  local candidate

  last="$(last_written_address)"

  if [ -z "$last" ]; then
    printf '%s\n' "${CANDIDATES[0]}"
    return
  fi

  last_decimal=$((16#$last))
  for candidate in "${CANDIDATES[@]}"; do
    if [ "$((16#$candidate))" -gt "$last_decimal" ]; then
      printf '%s\n' "$candidate"
      return
    fi
  done

  die "no available I2C address greater than $last; reset the state file to start over"
}

build_candidates() {
  local value

  for ((value = 0x10; value <= 0x6f; value++)); do
    if [ "${EXCLUDED[$value]:-0}" != "1" ]; then
      CANDIDATES+=("$(printf '%02x' "$value")")
    fi
  done

  [ "${#CANDIDATES[@]}" -gt 0 ] || die "no available I2C addresses remain after applying reserved list"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --reserved-file)
      RESERVED_FILE="$2"
      shift 2
      ;;
    --mode)
      MODE="$2"
      shift 2
      ;;
    --state-file)
      STATE_FILE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

[ -n "$RESERVED_FILE" ] || die "--reserved-file is required"
[ -n "$MODE" ] || die "--mode is required"

case "$MODE" in
  list|random) ;;
  next)
    [ -n "$STATE_FILE" ] || die "--state-file is required for mode next"
    ;;
  *)
    die "unsupported mode: $MODE"
    ;;
esac

load_reserved_file
build_candidates

case "$MODE" in
  list)
    printf '%s\n' "${CANDIDATES[@]}"
    ;;
  random)
    printf '%s\n' "${CANDIDATES[$((RANDOM % ${#CANDIDATES[@]}))]}"
    ;;
  next)
    next_candidate
    ;;
esac
