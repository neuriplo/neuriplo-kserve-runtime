#!/usr/bin/env bash
set -euo pipefail

# Trunk-based patch release procedure.
# Usage: scripts/release-patch.sh [--dry-run]
#
# Steps:
#  1. Verify main is checked out, clean, and in sync with origin/main
#  2. Bump VERSION (patch increment) and CHANGELOG.md
#  3. Commit the release, tag vX.Y.Z, and push main plus tags

DRY_RUN=false
if [[ "${1:-}" == "--dry-run" ]]; then
    DRY_RUN=true
    echo "[DRY RUN] No files or remotes will be modified"
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

require_branch() {
    local current
    current="$(git branch --show-current)"
    if [[ "$current" != "$1" ]]; then
        echo "ERROR: must be on branch '$1', currently on '$current'"
        exit 1
    fi
}

require_clean() {
    if ! git diff-index --quiet HEAD --; then
        echo "ERROR: working tree is dirty. Commit or stash changes first."
        exit 1
    fi
}

CUR="$(cat VERSION)"
if [[ ! "$CUR" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
    echo "ERROR: VERSION must be semver X.Y.Z, got '$CUR'"
    exit 1
fi
MAJOR="${BASH_REMATCH[1]}"
MINOR="${BASH_REMATCH[2]}"
PATCH="${BASH_REMATCH[3]}"
NEXT="${MAJOR}.${MINOR}.$((PATCH + 1))"
TODAY="$(date +%Y-%m-%d)"

echo "Current:  v${CUR}"
echo "Next:     v${NEXT}  ($TODAY)"
echo

require_branch main
require_clean

if git rev-parse -q --verify "refs/tags/v${NEXT}" >/dev/null; then
    echo "ERROR: tag v${NEXT} already exists"
    exit 1
fi

if [[ "$DRY_RUN" != "true" ]]; then
    if ! git fetch origin main --tags 2>/dev/null; then
        echo "WARNING: could not fetch from origin - continuing with local state"
    fi
    LOCAL="$(git rev-parse HEAD)"
    REMOTE="$(git rev-parse origin/main 2>/dev/null || echo "$LOCAL")"
    if [[ "$LOCAL" != "$REMOTE" ]]; then
        echo "ERROR: local main is not in sync with origin/main"
        echo "  local:  $LOCAL"
        echo "  remote: $REMOTE"
        exit 1
    fi
fi

if [[ "$DRY_RUN" == "true" ]]; then
    echo "[DRY RUN] Would set VERSION to ${NEXT}"
    echo "[DRY RUN] Would add [${NEXT}] section to CHANGELOG.md"
    echo "[DRY RUN] Would commit Release v${NEXT}"
    echo "[DRY RUN] Would tag v${NEXT} and push main plus tags"
    echo
    echo "[DRY RUN] Release v${NEXT} complete (no changes made)"
    exit 0
fi

echo "$NEXT" > VERSION
echo "VERSION -> $NEXT"

CHANGELOG="CHANGELOG.md"
if grep -q "## \[Unreleased\]" "$CHANGELOG"; then
    sed -i "s/## \[Unreleased\]/## [Unreleased]\n\n## [${NEXT}] - ${TODAY}/" "$CHANGELOG"
    echo "CHANGELOG.md -> [${NEXT}] section added"
else
    echo "WARNING: [Unreleased] header not found in CHANGELOG.md - skipping"
fi

if grep -q "^\[Unreleased\]:.*" "$CHANGELOG"; then
    sed -i "s|^\[Unreleased\]:.*|[Unreleased]: https://github.com/neuriplo/neuriplo-kserve-runtime/compare/v${NEXT}...HEAD|" "$CHANGELOG"
else
    echo "[Unreleased]: https://github.com/neuriplo/neuriplo-kserve-runtime/compare/v${NEXT}...HEAD" >> "$CHANGELOG"
fi

if ! grep -q "^\[${NEXT}\]: " "$CHANGELOG"; then
    echo "[${NEXT}]: https://github.com/neuriplo/neuriplo-kserve-runtime/compare/v${CUR}...v${NEXT}" >> "$CHANGELOG"
fi

git add VERSION CHANGELOG.md
git commit -m "Release v${NEXT}"
git tag -a "v${NEXT}" -m "Release v${NEXT}"
git push origin main --tags
echo
echo "Release v${NEXT} complete"
