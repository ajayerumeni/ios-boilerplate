#!/bin/bash
# Claude Code PostToolUse hook for Edit|Write: format, then lint, the Swift file just
# changed, with the versions pinned in mise.toml. Exit 2 shows stderr to Claude, so a
# violation surfaces at the edit instead of at commit or in CI. Anything that is not a
# finding about the file (no mise, a missing tool, an excluded path) exits 0: a broken
# hook must not block editing.
set -uo pipefail

file="$(jq -r '.tool_input.file_path // empty' 2>/dev/null)"
[[ "$file" == *.swift && -f "$file" ]] || exit 0
command -v mise >/dev/null || exit 0
# SwiftLint matches `excluded` against the resolved path, so resolve symlinks (/var, /tmp).
file="$(cd "$(dirname "$file")" && pwd -P)/$(basename "$file")"

# Resolve the repo from the edited file, not the session, so a worktree uses its own
# checkout. Files in any other repository are left alone.
here="$(cd "$(dirname "$0")" && git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || exit 0
dir="$(dirname "$file")"
[[ "$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" == "$here" ]] || exit 0
root="$(git -C "$dir" rev-parse --show-toplevel)" || exit 0
cd "$root" || exit 0

# SwiftFormat exits 70 when it cannot parse the file; other failures are not about the edit.
out="$(mise exec -- swiftformat --quiet "$file" 2>&1)"
if [[ $? -eq 70 ]]; then
    printf 'SwiftFormat could not parse %s:\n%s\n' "$file" "$out" >&2
    exit 2
fi
# SwiftLint exits 2 for violations. It exits 1 when --force-exclude leaves nothing to lint,
# which happens for a path the config excludes.
out="$(mise exec -- swiftlint lint --strict --quiet --force-exclude "$file" 2>&1)"
if [[ $? -eq 2 ]]; then
    printf 'SwiftLint violations in %s:\n%s\n' "$file" "$out" >&2
    exit 2
fi
exit 0
