#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(git rev-parse --show-toplevel)"
ALLOWLIST_FILE="$ROOT_DIR/scripts/lint/dynamic_allowlist.txt"
use_rg=0
if [[ "${REFLAXE_NO_RG:-0}" != "1" ]] && command -v rg >/dev/null 2>&1; then
  use_rg=1
fi

if [ ! -f "$ALLOWLIST_FILE" ]; then
  echo "[guard:dynamic] ERROR: allowlist not found at $ALLOWLIST_FILE" >&2
  exit 1
fi

allowlist_files_tmp="$(mktemp)"
allowlist_lines_tmp="$(mktemp)"
hits_tmp="$(mktemp)"
trap 'rm -f "$allowlist_files_tmp" "$allowlist_lines_tmp" "$hits_tmp"' EXIT

allowlist_parse_errors=0
while IFS= read -r raw || [ -n "$raw" ]; do
  trimmed_raw="$(printf '%s' "$raw" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  [ -z "$trimmed_raw" ] && continue
  if printf '%s' "$trimmed_raw" | grep -Eq '^#'; then
    continue
  fi

  line="${trimmed_raw%%#*}"
  line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  [ -z "$line" ] && continue
  if printf '%s' "$line" | grep -Eq '^.+:[0-9]+$'; then
    printf '%s\n' "$line" >> "$allowlist_lines_tmp"
  else
    if ! printf '%s' "$trimmed_raw" | grep -Eq '#[[:space:]]*FILE_SCOPE_JUSTIFICATION:[[:space:]]*.+$'; then
      if [ $allowlist_parse_errors -eq 0 ]; then
        echo "[guard:dynamic] ERROR: File-scoped allowlist entries require an inline justification comment." >&2
      fi
      echo "[guard:dynamic] $line (missing '# FILE_SCOPE_JUSTIFICATION: ...')" >&2
      allowlist_parse_errors=$((allowlist_parse_errors + 1))
    fi
    printf '%s\n' "$line" >> "$allowlist_files_tmp"
  fi
done < "$ALLOWLIST_FILE"

if [ $allowlist_parse_errors -ne 0 ]; then
  exit 1
fi

echo "[guard:dynamic] Scanning Haxe source files (.hx / .cross.hx) for Dynamic usage..."

# Find candidate files quickly, then run a lightweight comment-aware scan per file so
# comment-only mentions (including block-doc text) don't churn the allowlist.
if [[ "$use_rg" -eq 1 ]]; then
  CANDIDATE_FILES="$(
    rg -l --no-heading --color never '\bDynamic\b' \
      --glob '*.hx' \
      --glob '!vendor/**' \
      --glob '!**/out*/**' \
      --glob '!**/intended/**' \
      --glob '!**/native/**' \
      "$ROOT_DIR" || true
  )"
else
  CANDIDATE_FILES="$(
    find "$ROOT_DIR" \
      \( -path '*/vendor/*' -o -path '*/out*/*' -o -path '*/intended/*' -o -path '*/native/*' \) -prune -o \
      -type f \( -name '*.hx' -o -name '*.cross.hx' \) -print \
      | while IFS= read -r file || [ -n "$file" ]; do
        [ -z "$file" ] && continue
        if grep -Eq '(^|[^[:alnum:]_])Dynamic([^[:alnum:]_]|$)' "$file"; then
          printf '%s\n' "$file"
        fi
      done
  )"
fi

if [ -z "$CANDIDATE_FILES" ]; then
  echo "[guard:dynamic] OK (no Dynamic usage found)"
  exit 0
fi

while IFS= read -r file || [ -n "$file" ]; do
  [ -z "$file" ] && continue

  awk '
    BEGIN {
      in_block = 0;
      in_regex = 0;
      in_str = 0;
      str_ch = "";
      single_quote = sprintf("%c", 39);
      interpolation_depth = 0;
    }
    {
      line = $0;
      code = "";
      i = 1;
      approved = 0;

      while (i <= length(line)) {
        c = substr(line, i, 1);
        two = substr(line, i, 2);

        if (in_block) {
          if (two == "*/") {
            in_block = 0;
            i += 2;
            continue;
          }
          i++;
          continue;
        }

        if (in_regex) {
          code = code c;
          if (c == "\\") {
            if (i < length(line)) code = code substr(line, i + 1, 1);
            i += 2;
            continue;
          }
          if (c == "/") in_regex = 0;
          i++;
          continue;
        }

        if (in_str) {
          code = code c;
          # Haxe interpolation contains expressions with their own quoted strings.
          # Keep their braces separate so nested quotes cannot expose a fake comment.
          if (str_ch == single_quote && two == "$$") {
            code = code "$";
            i += 2;
            continue;
          }
          if (str_ch == single_quote && two == "${") {
            code = code "{";
            interpolation_depth++;
            interpolation_braces[interpolation_depth] = 1;
            in_str = 0;
            str_ch = "";
            i += 2;
            continue;
          }
          if (c == "\\") {
            if (i < length(line)) {
              code = code substr(line, i + 1, 1);
              i += 2;
              continue;
            }
          }
          if (c == str_ch) {
            in_str = 0;
            str_ch = "";
          }
          i++;
          continue;
        }

        if (two == "~/") {
          code = code two;
          in_regex = 1;
          i += 2;
          continue;
        }
        if (two == "/*") {
          in_block = 1;
          i += 2;
          continue;
        }
        if (two == "//") {
          # Only a real trailing line comment can approve this exact source line.
          # Strings and block comments have already been handled above.
          comment = substr(line, i + 2);
          if (comment ~ /^[[:space:]]*dynamic-usage-guard: allow[[:space:]]+[^[:space:]]/) {
            approved = 1;
          }
          break;
        }
        if (c == "\"" || c == "'\''") {
          in_str = 1;
          str_ch = c;
          code = code c;
          i++;
          continue;
        }

        if (interpolation_depth > 0) {
          if (c == "{") interpolation_braces[interpolation_depth]++;
          if (c == "}") {
            interpolation_braces[interpolation_depth]--;
            if (interpolation_braces[interpolation_depth] == 0) {
              delete interpolation_braces[interpolation_depth];
              interpolation_depth--;
              in_str = 1;
              str_ch = single_quote;
            }
          }
        }
        code = code c;
        i++;
      }

      if (!approved && code ~ /(^|[^[:alnum:]_])Dynamic([^[:alnum:]_]|$)/) {
        print FNR;
      }
    }
  ' "$file" | while IFS= read -r line || [ -n "$line" ]; do
    [ -z "$line" ] && continue
    rel="${file#$ROOT_DIR/}"
    printf '%s:%s\n' "$rel" "$line" >> "$hits_tmp"
  done
done <<< "$CANDIDATE_FILES"

sort -u "$hits_tmp" -o "$hits_tmp"

violations=0
while IFS= read -r hit || [ -n "$hit" ]; do
  [ -z "$hit" ] && continue
  rel="${hit%:*}"
  if ! grep -Fxq "$rel" "$allowlist_files_tmp" && ! grep -Fxq "$hit" "$allowlist_lines_tmp"; then
    if [ $violations -eq 0 ]; then
      echo "[guard:dynamic] ERROR: Non-allowlisted Dynamic usage detected:" >&2
    fi
    echo "[guard:dynamic] $hit" >&2
    violations=$((violations + 1))
  fi
done < "$hits_tmp"

if [ $violations -ne 0 ]; then
  echo "[guard:dynamic] Remove Dynamic or justify this exact line with a trailing // dynamic-usage-guard: allow REASON comment." >&2
  exit 1
fi

echo "[guard:dynamic] OK"
