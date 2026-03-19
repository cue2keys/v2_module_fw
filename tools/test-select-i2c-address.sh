#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HELPER="$ROOT/tools/select-i2c-address.sh"
FIXTURE="$ROOT/i2c_reserved_addrs.txt"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

fail() {
  printf '[test-select-i2c-address.sh] error: %s\n' "$*" >&2
  exit 1
}

assert_contains() {
  local needle="$1"
  local haystack_file="$2"

  if ! grep -Fxq "$needle" "$haystack_file"; then
    fail "expected $needle in $(basename "$haystack_file")"
  fi
}

assert_not_contains() {
  local needle="$1"
  local haystack_file="$2"

  if grep -Fxq "$needle" "$haystack_file"; then
    fail "did not expect $needle in $(basename "$haystack_file")"
  fi
}

LIST_OUT="$TMPDIR/list.txt"
bash "$HELPER" --reserved-file "$FIXTURE" --mode list > "$LIST_OUT"

for value in 27 18 19 1a 1b 1c 1d 1e 1f 20 21 22 23 24 25 26 28 38 39 3a 3b 3c; do
  assert_not_contains "$value" "$LIST_OUT"
done

for value in 11 17 29 37 3d 6f; do
  assert_contains "$value" "$LIST_OUT"
done

PREFIX_FIXTURE="$TMPDIR/prefix.txt"
cat > "$PREFIX_FIXTURE" <<'EOF'
# optional 0x prefixes should work too
0x1a
0x20-0x22
EOF

PREFIX_OUT="$TMPDIR/prefix-list.txt"
bash "$HELPER" --reserved-file "$PREFIX_FIXTURE" --mode list > "$PREFIX_OUT"
for value in 1a 20 21 22; do
  assert_not_contains "$value" "$PREFIX_OUT"
done
for value in 19 1b 23; do
  assert_contains "$value" "$PREFIX_OUT"
done

for _ in $(seq 1 100); do
  RANDOM_OUT="$(bash "$HELPER" --reserved-file "$FIXTURE" --mode random)"
  assert_contains "$RANDOM_OUT" "$LIST_OUT"
done

INVALID_HEX_FIXTURE="$TMPDIR/invalid-hex.txt"
cat > "$INVALID_HEX_FIXTURE" <<'EOF'
2G
EOF
if bash "$HELPER" --reserved-file "$INVALID_HEX_FIXTURE" --mode list > /dev/null 2>"$TMPDIR/invalid-hex.err"; then
  fail "expected invalid hex fixture to fail"
fi
grep -Fq "invalid reserved I2C address" "$TMPDIR/invalid-hex.err" || fail "expected invalid hex error message"

INVALID_RANGE_FIXTURE="$TMPDIR/invalid-range.txt"
cat > "$INVALID_RANGE_FIXTURE" <<'EOF'
28-20
EOF
if bash "$HELPER" --reserved-file "$INVALID_RANGE_FIXTURE" --mode list > /dev/null 2>"$TMPDIR/invalid-range.err"; then
  fail "expected descending range fixture to fail"
fi
grep -Fq "invalid reserved I2C range" "$TMPDIR/invalid-range.err" || fail "expected invalid range error message"

MALFORMED_RANGE_FIXTURE="$TMPDIR/malformed-range.txt"
cat > "$MALFORMED_RANGE_FIXTURE" <<'EOF'
20-
EOF
if bash "$HELPER" --reserved-file "$MALFORMED_RANGE_FIXTURE" --mode list > /dev/null 2>"$TMPDIR/malformed-range.err"; then
  fail "expected malformed range fixture to fail"
fi
grep -Fq "invalid reserved I2C range" "$TMPDIR/malformed-range.err" || fail "expected malformed range error message"

printf '[test-select-i2c-address.sh] ok\n'
