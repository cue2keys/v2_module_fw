#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="generate-release-manifest.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/lib/common.sh"

artifact_dir=""
output=""
repo_slug="cue2keys/v2_module_fw"
release_tag=""
release_url=""
timestamp=""

usage() {
  cat <<'EOF'
Usage: v2_module_fw/tools/generate-release-manifest.sh [options]

Options:
  --artifact-dir <path>
  --output <path>
  --repo <owner/name>
  --release-tag <value>
  --release-url <value>
  --timestamp <value>
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --artifact-dir)
      artifact_dir="$2"
      shift 2
      ;;
    --output)
      output="$2"
      shift 2
      ;;
    --repo)
      repo_slug="$2"
      shift 2
      ;;
    --release-tag)
      release_tag="$2"
      shift 2
      ;;
    --release-url)
      release_url="$2"
      shift 2
      ;;
    --timestamp)
      timestamp="$2"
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

[ -n "$artifact_dir" ] || die "--artifact-dir is required"
[ -d "$artifact_dir" ] || die "artifact dir does not exist: $artifact_dir"
[ -n "$release_tag" ] || die "--release-tag is required"
[ -n "$release_url" ] || die "--release-url is required"
[ -n "$timestamp" ] || timestamp="$(iso_utc_now)"

if [ -z "$output" ]; then
  output="$artifact_dir/manifest.json"
fi

python3 - "$ROOT" "$artifact_dir" "$output" "$repo_slug" "$release_tag" "$release_url" "$timestamp" <<'PY'
import hashlib
import json
import subprocess
import sys
from pathlib import Path

root = Path(sys.argv[1])
artifact_dir = Path(sys.argv[2])
output_path = Path(sys.argv[3])
repo_slug = sys.argv[4]
release_tag = sys.argv[5]
release_url = sys.argv[6]
timestamp = sys.argv[7]
modules = ("key4", "magKey4", "re")


def git_value(repo: Path, *args: str) -> str:
    return subprocess.check_output(["git", "-C", str(repo), *args], text=True).strip()


def dirty(repo: Path) -> bool:
    return bool(git_value(repo, "status", "--porcelain", "--ignore-submodules=none"))


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def artifact_record(path: Path) -> dict[str, object]:
    return {
        "name": path.name,
        "path": path.name,
        "size": path.stat().st_size,
        "sha256": sha256(path),
    }


artifacts = []
artifacts_by_name = {}
for candidate in sorted(path for path in artifact_dir.iterdir() if path.is_file()):
    if candidate.resolve() == output_path.resolve():
        continue
    record = artifact_record(candidate)
    artifacts.append(record)
    artifacts_by_name[candidate.name] = record

module_records = []
for module in modules:
    bin_name = f"{module}_{release_tag}.bin"
    elf_name = f"{module}_{release_tag}.elf"
    if bin_name not in artifacts_by_name:
        raise SystemExit(f"missing staged bin artifact for {module}: {bin_name}")
    if elf_name not in artifacts_by_name:
        raise SystemExit(f"missing staged elf artifact for {module}: {elf_name}")
    module_records.append(
        {
            "name": module,
            "flash_bin": artifacts_by_name[bin_name],
            "elf": artifacts_by_name[elf_name],
        }
    )

manifest = {
    "manifest_version": 1,
    "release": {
        "mode": "release",
        "version": release_tag,
        "timestamp": timestamp,
    },
    "inputs": {
        "v2_module_fw": {
            "commit": git_value(root, "rev-parse", "HEAD"),
            "dirty": dirty(root),
        }
    },
    "artifacts": artifacts,
    "module_firmware": {
        "repository": repo_slug,
        "release_tag": release_tag,
        "release_url": release_url,
        "flash_tool": "minichlink",
        "flash_format": "bin",
        "modules": module_records,
    },
}

output_path.parent.mkdir(parents=True, exist_ok=True)
output_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="ascii")
PY

log "manifest written to $output"
