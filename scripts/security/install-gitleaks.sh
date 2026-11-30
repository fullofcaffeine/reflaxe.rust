#!/usr/bin/env bash
set -euo pipefail

script_source="${BASH_SOURCE[0]:-$PWD/scripts/security/install-gitleaks.sh}"
ROOT_DIR="$(cd "$(dirname "$script_source")/../.." && pwd -P)"
policy_file="$ROOT_DIR/.github/ci-supply-chain-policy.json"
install_dir=""
provided_archive=""
verify_only=0

usage() {
	cat <<'EOF'
Usage: scripts/security/install-gitleaks.sh --install-dir DIR [--archive FILE] [--policy FILE]
       scripts/security/install-gitleaks.sh --verify-only --archive FILE [--policy FILE]

Install the approved Linux x64 Gitleaks binary. The script compares the archive
with the SHA-256 value in the policy before it extracts or runs the binary.
Use --archive for an offline installation or a policy test.
Use --verify-only to compare an archive without extraction.
EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
	--install-dir)
		[[ $# -ge 2 ]] || { echo "[gitleaks-install] ERROR: --install-dir requires a value" >&2; exit 2; }
		install_dir="$2"
		shift 2
		;;
	--archive)
		[[ $# -ge 2 ]] || { echo "[gitleaks-install] ERROR: --archive requires a value" >&2; exit 2; }
		provided_archive="$2"
		shift 2
		;;
	--policy)
		[[ $# -ge 2 ]] || { echo "[gitleaks-install] ERROR: --policy requires a value" >&2; exit 2; }
		policy_file="$2"
		shift 2
		;;
	--verify-only)
		verify_only=1
		shift
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		echo "[gitleaks-install] ERROR: unknown argument: $1" >&2
		usage >&2
		exit 2
		;;
	esac
done

if [[ "$verify_only" -eq 0 && -z "$install_dir" ]]; then
	echo "[gitleaks-install] ERROR: --install-dir is required" >&2
	exit 2
fi
if [[ "$verify_only" -eq 1 && -z "$provided_archive" ]]; then
	echo "[gitleaks-install] ERROR: --verify-only requires --archive" >&2
	exit 2
fi
if [[ -n "${GITLEAKS_APPROVED_VERSION:-}" || -n "${GITLEAKS_APPROVED_ASSET:-}" || -n "${GITLEAKS_APPROVED_SHA256:-}" ]]; then
	[[ -n "${GITLEAKS_APPROVED_VERSION:-}" && -n "${GITLEAKS_APPROVED_ASSET:-}" && "${GITLEAKS_APPROVED_SHA256:-}" =~ ^[0-9a-f]{64}$ ]] || {
		echo "[gitleaks-install] ERROR: incomplete trusted Gitleaks values" >&2
		exit 2
	}
	gitleaks_version="$GITLEAKS_APPROVED_VERSION"
	gitleaks_asset="$GITLEAKS_APPROVED_ASSET"
	gitleaks_sha256="$GITLEAKS_APPROVED_SHA256"
else
	[[ -f "$policy_file" ]] || { echo "[gitleaks-install] ERROR: policy does not exist: $policy_file" >&2; exit 2; }
	IFS=$'\t' read -r gitleaks_version gitleaks_asset gitleaks_sha256 < <(node - "$policy_file" <<'NODE'
const fs = require('node:fs')
const policy = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'))
const tool = policy.downloads && policy.downloads.gitleaks
const artifact = tool && tool.artifacts && tool.artifacts.linux_x64
if (!tool || !artifact || !/^[0-9a-f]{64}$/.test(artifact.sha256 || '')) process.exit(1)
process.stdout.write(`${tool.version}\t${artifact.file}\t${artifact.sha256}\n`)
NODE
	)
fi

[[ -n "$gitleaks_version" && -n "$gitleaks_asset" && -n "$gitleaks_sha256" ]] || {
	echo "[gitleaks-install] ERROR: invalid Gitleaks policy" >&2
	exit 2
}
readonly gitleaks_version
readonly gitleaks_asset
readonly gitleaks_sha256
readonly download_url="https://github.com/gitleaks/gitleaks/releases/download/v${gitleaks_version}/${gitleaks_asset}"

umask 077
tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/haxe-rust-gitleaks.XXXXXX")"
trap 'rm -rf "$tmp_dir"' EXIT

archive="$provided_archive"
if [[ -z "$archive" ]]; then
	archive="$tmp_dir/$gitleaks_asset"
	curl --proto '=https' --tlsv1.2 -fsSL --connect-timeout 15 --max-time 180 \
		--retry 5 --retry-all-errors --retry-delay 2 -o "$archive" "$download_url"
elif [[ ! -f "$archive" ]]; then
	echo "[gitleaks-install] ERROR: archive does not exist: $archive" >&2
	exit 2
fi

node_bin="${GITLEAKS_NODE_BIN:-}"
if [[ -z "$node_bin" ]]; then
	node_bin="$(command -v node || true)"
fi
[[ "$node_bin" == /* && -x "$node_bin" ]] || {
	echo "[gitleaks-install] ERROR: an absolute executable Node path is required" >&2
	exit 2
}

actual_sha256="$("$node_bin" - "$archive" "$gitleaks_sha256" "$tmp_dir" "$verify_only" <<'NODE'
const crypto = require('node:crypto')
const fs = require('node:fs')
const { spawnSync } = require('node:child_process')

const [archivePath, expected, outputDirectory, verifyOnly] = process.argv.slice(2)
const archive = fs.readFileSync(archivePath)
const actual = crypto.createHash('sha256').update(archive).digest('hex')
if (actual !== expected) {
  process.stdout.write(actual)
  process.exit(3)
}
if (verifyOnly !== '1') {
  const extracted = spawnSync('/usr/bin/tar', ['-xzf', '-', '-C', outputDirectory, 'gitleaks'], {
    input: archive,
    stdio: ['pipe', 'ignore', 'inherit']
  })
  if (extracted.error) throw extracted.error
  if (extracted.status !== 0) process.exit(extracted.status || 1)
}
process.stdout.write(actual)
NODE
)" || {
	status=$?
	if [[ "$status" -eq 3 ]]; then
		echo "[gitleaks-install] ERROR: checksum mismatch for $gitleaks_asset" >&2
		echo "[gitleaks-install] expected: $gitleaks_sha256" >&2
		echo "[gitleaks-install] actual:   $actual_sha256" >&2
	fi
	exit "$status"
}

if [[ "$verify_only" -eq 1 ]]; then
	echo "[gitleaks-install] Verified archive for Gitleaks $gitleaks_version ($gitleaks_sha256)"
	exit 0
fi

[[ "$(uname -s)" == "Linux" && "$(uname -m)" == "x86_64" ]] || {
	echo "[gitleaks-install] ERROR: the approved CI binary supports Linux x64 only" >&2
	exit 2
}

# Extraction consumed the same retained archive bytes whose SHA-256 was accepted.
chmod 0755 "$tmp_dir/gitleaks"
reported_version="$("$tmp_dir/gitleaks" version | tr -d '\r\n')"
if [[ "$reported_version" != "$gitleaks_version" ]]; then
	echo "[gitleaks-install] ERROR: expected Gitleaks $gitleaks_version, binary reported $reported_version" >&2
	exit 1
fi

mkdir -p "$install_dir"
install -m 0755 "$tmp_dir/gitleaks" "$install_dir/gitleaks"
echo "[gitleaks-install] Verified Gitleaks $gitleaks_version ($gitleaks_sha256)"
