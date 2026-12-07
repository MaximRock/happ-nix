#!/usr/bin/env bash
# Create an annotated Git tag and a GitHub release for the version in happ.nix.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

dry_run=false
assume_yes=false
skip_build=false

usage() {
  cat <<'EOF'
Usage: scripts/release.sh [options]

Create tag happ-<version> and a GitHub release for the version pinned in
happ.nix. The script must be run from a clean, up-to-date main branch.

Options:
  --dry-run      Show what would be done without changing anything
  --yes          Do not ask for confirmation
  --skip-build   Skip `nix build .#happ --no-link`
  -h, --help     Show this help
EOF
}

die() {
  echo "error: $*" >&2
  exit 1
}

for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --yes) assume_yes=true ;;
    --skip-build) skip_build=true ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "unknown argument: $arg"
      ;;
  esac
done

for cmd in git gh nix sed; do
  command -v "$cmd" >/dev/null 2>&1 || die "$cmd is required"
done

[[ -f happ.nix ]] || die "happ.nix not found; run from the repository root"

version="$(sed -n -E 's/^[[:space:]]*version = "(.*)";$/\1/p' happ.nix)"
[[ -n "$version" ]] || die "could not parse version from happ.nix"

tag="happ-${version}"

branch="$(git symbolic-ref --short HEAD 2>/dev/null || true)"
[[ "$branch" == "main" ]] || die "current branch is '${branch}', expected 'main'"

[[ -z "$(git status --porcelain)" ]] ||
  die "working tree is not clean; commit or stash changes first"

git fetch origin main --quiet

head_commit="$(git rev-parse HEAD)"
remote_commit="$(git rev-parse origin/main)"
[[ "$head_commit" == "$remote_commit" ]] ||
  die "local main is not in sync with origin/main; run: git pull"

head_short="$(git rev-parse --short HEAD)"

gh auth status >/dev/null 2>&1 || die "gh is not authenticated; run: gh auth login"
repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"

local_tag_commit="$(git rev-parse -q --verify "refs/tags/${tag}^{commit}" || true)"
remote_tag_commit="$(
  git ls-remote --tags origin "refs/tags/${tag}^{}" | awk '{ print $1 }'
)"
if [[ -z "$remote_tag_commit" ]]; then
  remote_tag_commit="$(
    git ls-remote --tags origin "refs/tags/${tag}" | awk '{ print $1 }'
  )"
fi

if [[ -n "$local_tag_commit" && "$local_tag_commit" != "$head_commit" ]]; then
  die "tag ${tag} exists locally at ${local_tag_commit}, expected ${head_commit}"
fi
if [[ -n "$remote_tag_commit" && "$remote_tag_commit" != "$head_commit" ]]; then
  die "tag ${tag} exists on origin at ${remote_tag_commit}, expected ${head_commit}"
fi

if gh release view "$tag" -R "$repo" >/dev/null 2>&1; then
  echo "Release ${tag} already exists: https://github.com/${repo}/releases/tag/${tag}"
  exit 0
fi

echo "Repository: ${repo}"
echo "Version:    ${version}"
echo "Tag:        ${tag}"
echo "Commit:     ${head_short}"

if $skip_build; then
  echo "Build:      skipped (--skip-build)"
elif $dry_run; then
  echo "Build:      would run 'nix build .#happ --no-link'"
else
  echo "Build:      running 'nix build .#happ --no-link'"
  nix build .#happ --no-link
fi

notes_file="$(mktemp)"
cleanup() {
  rm -f "$notes_file"
}
trap cleanup EXIT

sed \
  -e "s|__VERSION__|${version}|g" \
  -e "s|__COMMIT__|${head_short}|g" \
  -e "s|__REPO__|${repo}|g" \
  scripts/release-notes.md >"$notes_file"

if $dry_run; then
  echo
  echo "Dry run: no changes made."
  echo "Would create and push annotated tag ${tag}."
  echo "Would create GitHub release 'Happ ${version} for NixOS' and mark it Latest."
  exit 0
fi

if ! $assume_yes; then
  echo
  echo "About to create:"
  echo "  tag     ${tag} -> ${head_short}"
  echo "  release Happ ${version} for NixOS (Latest)"
  read -r -p "Continue? [y/N] " answer
  case "$answer" in
    y | Y | yes | YES) ;;
    *)
      echo "Aborted."
      exit 1
      ;;
  esac
fi

if [[ -n "$remote_tag_commit" ]]; then
  echo "Tag ${tag} already exists on origin at ${head_short}; skipping tag creation"
else
  if [[ -z "$local_tag_commit" ]]; then
    git tag -a "$tag" -m "Working Happ ${version} package and module"
  fi
  git push origin "$tag"
fi

gh release create "$tag" -R "$repo" \
  --title "Happ ${version} for NixOS" \
  --notes-file "$notes_file" \
  --latest

release_url="$(gh release view "$tag" -R "$repo" --json url --jq .url)"
latest_tag="$(gh api "repos/${repo}/releases/latest" --jq .tag_name)"

echo "Release created: ${release_url}"
if [[ "$latest_tag" != "$tag" ]]; then
  echo "warning: latest release is '${latest_tag}', expected '${tag}'" >&2
  exit 1
fi
