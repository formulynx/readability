#!/bin/sh
# Usage: evals/run.sh <label> [case ...]
# Writes evals/out/<label>/<case>.with.md (skill invoked).
# Set BASELINE=1 to also write <case>.without.md (skills disabled).
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
label=${1:?label required}
shift
[ $# -gt 0 ] || set -- $(ls "$root/evals/cases")
for c in "$@"; do
  [ -f "$root/evals/cases/$c/prompt.md" ] || { echo "unknown case: $c" >&2; exit 2; }
done
out="$root/evals/out/$label"
mkdir -p "$out"
# Run from an empty directory with user settings excluded, so the model cannot read
# checks.md or earlier outputs, and an installed copy of the plugin cannot shadow $root.
# --add-dir lets the skill read its own references/ from outside the working directory.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
jobs=""
for c in "$@"; do
  prompt=$(cat "$root/evals/cases/$c/prompt.md")
  claude -p "/readability:readability $prompt" --plugin-dir "$root" --add-dir "$root/skills" --setting-sources project < /dev/null > "$out/$c.with.md" &
  jobs="$jobs $!:$c.with"
  if [ "${BASELINE:-0}" = 1 ]; then
    claude -p "$prompt" --disable-slash-commands --setting-sources project < /dev/null > "$out/$c.without.md" &
    jobs="$jobs $!:$c.without"
  fi
done
failed=""
for j in $jobs; do
  wait "${j%%:*}" || failed="$failed ${j#*:}"
done
if [ -n "$failed" ]; then
  echo "failed:$failed" >&2
  exit 1
fi
