#!/bin/sh
# Makes abap2go use the integration branch of abaplint, `abap2go` of the author's fork as pushed: compiles it, packs it as
# npm would, attaches the package to a release of the fork, and installs that. The branch is upstream main plus one commit
# per fix that upstream does not have yet, see "How a fix gets in" in docs/abaplint_roadmap.md. No tests are run here:
# abaplint's belong before the push of the branch, and CI runs abap2go's on the PR.
#
# usage: scripts/abaplint-package.sh [<abaplint checkout>]   default ../abaplint-abap2go
# needs: git, gh, node, npm
set -e
root=$(cd "$(dirname "$0")/.." && pwd)
repo=$(cd "${1:-$root/../abaplint-abap2go}" && pwd)
fork=arcanist123/abaplint
git -C "$repo" fetch -q "https://github.com/$fork.git" abap2go
commit=$(git -C "$repo" rev-parse FETCH_HEAD)
tag=abap2go-$(git -C "$repo" rev-parse --short=9 "$commit")

if ! gh release view "$tag" -R "$fork" >/dev/null 2>&1; then
  work=$(mktemp -d)
  trap 'git -C "$repo" worktree remove --force "$work/abaplint" 2>/dev/null; rm -rf "$work"' EXIT
  git -C "$repo" worktree add -q --detach "$work/abaplint" "$commit"
  cd "$work/abaplint/packages/core"
  npm install --no-audit --no-fund -s
  npm version --no-git-tag-version "$(node -p "require('./package.json').version")-$(echo "$tag" | sed 's/-/.g/')" >/dev/null
  npm run compile -s
  npx api-extractor run --local >/dev/null
  npm pack -s --pack-destination "$work" >/dev/null
  mv "$work"/abaplint-core-*.tgz "$work/abaplint-core.tgz"
  gh release create "$tag" "$work/abaplint-core.tgz" -R "$fork" --target "$commit" --prerelease --title "$tag" \
    --notes "@abaplint/core compiled from the branch abap2go, for abap2go. Not an official abaplint release."
fi
cd "$root"
npm install --no-audit --no-fund --save-exact "@abaplint/core@https://github.com/$fork/releases/download/$tag/abaplint-core.tgz"
