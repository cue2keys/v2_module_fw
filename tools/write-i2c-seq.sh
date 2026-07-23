#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="${SCRIPT_NAME:-$(basename "$0")}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# shellcheck source=tools/lib/common.sh
. "$ROOT/tools/lib/common.sh"

SELECTOR="$ROOT/tools/select-i2c-address.sh"

MINICHLINK_BIN=""
FIRMWARE=""
WRITE_SECTION="flash"
ADDR=""
MODE=""
RESERVED_FILE=""
STATE_FILE=""
INTERVAL=5
ONCE=0

usage() {
  cat <<'EOF'
Usage: write-i2c-seq.sh --minichlink <path> <address-source> [options]

Writes an I2C address to the option bytes, optionally flashing firmware in the
same minichlink connection (firmware first, then the option byte, then reboot).

Address source (exactly one):
  --addr <hex>                          fixed address (e.g. 15 or 0x15)
  --mode random --reserved-file <path>  random address excluding the reserved list
  --mode next   --reserved-file <path> --state-file <path>
                                        smallest available address greater than
                                        the last one recorded in the state file

Options:
  --firmware <path>        flash this raw .bin alongside the option byte
  --write-section <sec>    firmware flash section (default: flash)
  --interval <seconds>     retry interval when looping (default: 5)
  --once                   attempt a single write and exit

With --mode next, each successful write appends the address to the state file
so the next write advances. Without --once, retries every <interval> seconds; a
failed write changes nothing and the same address is retried on the next attempt.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --minichlink)
      MINICHLINK_BIN="$2"
      shift 2
      ;;
    --firmware)
      FIRMWARE="$2"
      shift 2
      ;;
    --write-section)
      WRITE_SECTION="$2"
      shift 2
      ;;
    --addr)
      ADDR="$2"
      shift 2
      ;;
    --mode)
      MODE="$2"
      shift 2
      ;;
    --reserved-file)
      RESERVED_FILE="$2"
      shift 2
      ;;
    --state-file)
      STATE_FILE="$2"
      shift 2
      ;;
    --interval)
      INTERVAL="$2"
      shift 2
      ;;
    --once)
      ONCE=1
      shift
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

[ -n "$MINICHLINK_BIN" ] || die "--minichlink is required"
[ -x "$MINICHLINK_BIN" ] || die "minichlink not found or not executable: $MINICHLINK_BIN"
printf '%s' "$INTERVAL" | grep -Eq '^[0-9]+$' || die "invalid interval: $INTERVAL"

if [ -n "$FIRMWARE" ]; then
  [ -f "$FIRMWARE" ] || die "firmware not found: $FIRMWARE"
  [ -n "$WRITE_SECTION" ] || die "--write-section must not be empty"
fi

# Exactly one address source: --addr or --mode.
if [ -n "$ADDR" ] && [ -n "$MODE" ]; then
  die "use either --addr or --mode, not both"
fi

normalize_addr() {
  local token="$1"

  token="$(printf '%s' "$token" | tr '[:upper:]' '[:lower:]')"
  token="${token#0x}"
  printf '%s' "$token" | grep -Eq '^[0-9a-f]{1,2}$' || die "invalid I2C address: $1"
  printf '%02x\n' "$((16#$token))"
}

if [ -n "$ADDR" ]; then
  ADDR="$(normalize_addr "$ADDR")"
elif [ -n "$MODE" ]; then
  case "$MODE" in
    random)
      [ -n "$RESERVED_FILE" ] || die "--reserved-file is required for --mode random"
      ;;
    next)
      [ -n "$RESERVED_FILE" ] || die "--reserved-file is required for --mode next"
      [ -n "$STATE_FILE" ] || die "--state-file is required for --mode next"
      ;;
    *)
      die "unsupported mode: $MODE"
      ;;
  esac
else
  die "an address source is required: --addr or --mode"
fi

# minichlink decides binary-vs-elf/hex purely by the ".bin" filename suffix, so
# the option-byte temp file must end in .bin to take the same flash path as the
# normal `write_i2c` target (which writes /tmp/i2c_ob.bin). A bare mktemp name
# would trip minichlink's "Minichlink can't flash elf or hex files" warning.
OB_DIR="$(mktemp -d)"
OB_FILE="$OB_DIR/i2c_ob.bin"
MC_LOG="$OB_DIR/minichlink.log"
trap 'rm -rf "$OB_DIR"' EXIT

resolve_address() {
  if [ -n "$ADDR" ]; then
    printf '%s\n' "$ADDR"
    return
  fi
  if [ "$MODE" = "next" ]; then
    bash "$SELECTOR" --reserved-file "$RESERVED_FILE" --mode next --state-file "$STATE_FILE"
  else
    bash "$SELECTOR" --reserved-file "$RESERVED_FILE" --mode random
  fi
}

# Run minichlink, teeing its output so we can both show progress and inspect it
# afterwards. Captures minichlink's own exit status regardless of tee.
mc_write() {
  local rc=0
  "$MINICHLINK_BIN" "$@" 2>&1 | tee "$MC_LOG" || rc="$?"
  return "$rc"
}

# minichlink only *warns* about read protection; it cannot program a locked part,
# so the last attempt's output is the signal that an unlock is required.
last_write_read_protected() {
  [ -f "$MC_LOG" ] && grep -qiE 'read protect|flash locked' "$MC_LOG"
}

# Clearing read protection erases the module's flash, which is fine here since we
# immediately reprogram it. `minichlink -p` asks for an interactive confirmation
# and then disables protection, so feed it a newline. Its exit status is
# unreliable, so the retried write is what actually confirms the unlock worked.
unlock_read_protection() {
  warn "module is read-protected; unlocking now (this erases the module's flash)"
  printf '\n' | "$MINICHLINK_BIN" -p || true
  sleep 1
}

record_success() {
  local addr="$1"
  if [ "$MODE" = "next" ]; then
    ensure_dir "$(dirname "$STATE_FILE")"
    printf '%s\n' "$addr" >> "$STATE_FILE"
    log "wrote 0x$addr; recorded in $STATE_FILE"
  else
    log "wrote 0x$addr"
  fi
}

attempt_write() {
  local addr
  local addr_dec
  local addr_comp
  local -a mc_args

  if ! addr="$(resolve_address)"; then
    die "failed to select I2C address"
  fi
  [ -n "$addr" ] || die "no available I2C address"

  addr_dec=$((16#$addr))
  addr_comp=$((255 - addr_dec))
  printf "\\x$(printf '%02x' "$addr_dec")\\x$(printf '%02x' "$addr_comp")" > "$OB_FILE"

  # Flash firmware and the option byte in one connection (firmware first), so a
  # single device hookup covers both. -b reboots once after the last write.
  mc_args=()
  if [ -n "$FIRMWARE" ]; then
    mc_args+=(-w "$FIRMWARE" "$WRITE_SECTION")
    log "writing firmware and I2C address 0x$addr..."
  else
    log "writing I2C address 0x$addr to option bytes..."
  fi
  mc_args+=(-w "$OB_FILE" option+4 -b)

  if mc_write "${mc_args[@]}"; then
    record_success "$addr"
    return 0
  fi

  # Retrying a read-protected part is futile: it must be unlocked first. Recover
  # once and retry the same address. If it is still locked afterwards the part is
  # unusable, so stop instead of looping on a write that can never succeed.
  if last_write_read_protected; then
    unlock_read_protection
    if mc_write "${mc_args[@]}"; then
      record_success "$addr"
      return 0
    fi
    if last_write_read_protected; then
      die "module still read-protected after unlock; replace it or run '$MINICHLINK_BIN -p' manually"
    fi
  fi

  return 1
}

if [ "$ONCE" = "1" ]; then
  attempt_write || die "write failed"
  exit 0
fi

log "retrying every ${INTERVAL}s; press Ctrl-C to stop"
while :; do
  if ! attempt_write; then
    warn "write failed; will retry the same address"
  fi
  sleep "$INTERVAL"
done
