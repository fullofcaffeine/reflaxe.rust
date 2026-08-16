#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
INSTALL_DIR="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/haxe-rust-gitleaks.XXXXXX")"
trap 'rm -rf "$INSTALL_DIR"' EXIT

bash "$ROOT_DIR/scripts/security/install-gitleaks.sh" --install-dir "$INSTALL_DIR"
PATH="$INSTALL_DIR:$PATH" bash "$ROOT_DIR/scripts/security/run-gitleaks.sh"
