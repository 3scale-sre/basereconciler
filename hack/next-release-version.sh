#!/usr/bin/env bash
#
# Prints the release tag that a merged pull request should create, or the word
# "skip" when the merge must not be released.
#
# The bump level comes from the pull request labels:
#
#   release/skip    nothing is tagged (docs-only, CI-only merges)
#   release/major   vX+1.0.0
#   release/minor   vX.Y+1.0
#   release/patch   vX.Y.Z+1 (the default when no release label is set)
#
# If several labels are present the most severe one wins: skip, then major,
# then minor, then patch.
#
# The next version is derived from the highest stable tag reachable from the
# ref being released, so it never reuses an existing tag.

set -euo pipefail

labels=""
ref=HEAD

usage() {
  cat <<'EOF'
usage: next-release-version.sh [--labels CSV] [--ref REF]

  --labels CSV  Comma separated pull request labels.
  --ref REF     Ref to compute the next tag for (default: HEAD).

Prints the next tag (vX.Y.Z) or "skip".
EOF
}

while (($# > 0)); do
  case $1 in
    --labels)
      labels=${2:-}
      shift 2
      ;;
    --ref)
      ref=${2:-}
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      printf 'unknown argument: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

# Rank the labels so the result does not depend on label order.
level="patch"
rank=1
IFS=, read -ra names <<<"$labels"
for name in "${names[@]}"; do
  case $name in
    release/skip) candidate_rank=9 candidate_level="skip" ;;
    release/major) candidate_rank=3 candidate_level="major" ;;
    release/minor) candidate_rank=2 candidate_level="minor" ;;
    release/patch) candidate_rank=1 candidate_level="patch" ;;
    *) continue ;;
  esac
  if ((candidate_rank > rank)); then
    rank=$candidate_rank
    level=$candidate_level
  fi
done

if [[ $level == skip ]]; then
  printf 'skip\n'
  exit 0
fi

current=$(git tag --list 'v[0-9]*' --merged "$ref" --sort=-v:refname |
  grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -n 1 || true)
current=${current:-v0.0.0}

version=${current#v}
major=${version%%.*}
rest=${version#*.}
minor=${rest%%.*}
patch=${rest#*.}

case $level in
  patch) patch=$((patch + 1)) ;;
  minor)
    minor=$((minor + 1))
    patch=0
    ;;
  major)
    major=$((major + 1))
    minor=0
    patch=0
    ;;
esac

# A tag for the computed version may already exist when two merges are released
# close together; advance within the chosen bump level instead of reusing it.
while git rev-parse -q --verify "refs/tags/v${major}.${minor}.${patch}" >/dev/null 2>&1; do
  patch=$((patch + 1))
done

printf 'v%s.%s.%s\n' "$major" "$minor" "$patch"
