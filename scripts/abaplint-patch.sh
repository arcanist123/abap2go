#!/bin/sh
# Regenerates patches/@abaplint+core+<version>.patch: the abaplint release abap2go depends on, plus every
# abaplint PR by the abap2go author that the release does not contain yet (open PRs, and merged PRs that are
# not released), plus the open waiting PRs on the author's fork (fixes that need the code of an open upstream PR
# and so cannot go upstream yet, see docs/abaplint_roadmap.md, "Waiting PRs on the fork"). Each one is merged into
# a scratch worktree of a throwaway clone of abaplint, or of the given abaplint checkout, which then only saves
# downloading the history and is otherwise left alone. The upstream PRs are merged
# first, then the waiting PRs in the order they were opened. A PR listed in patches/abaplint-skipped.txt is left
# out. When both lists come out empty, the patch and the list are deleted, and package.json needs neither the
# postinstall hook nor patch-package; when a patch is needed again, add them back.
#
# usage: scripts/abaplint-patch.sh [<abaplint checkout>] [<version>]
#   <abaplint checkout> is optional: without it the script clones abaplint into its scratch directory.
#   <version> defaults to the @abaplint/core version in package.json; to move to a newer release,
#   set it in package.json first (exact version), run npm install, then run this script.
# needs: git, gh, node, npm
set -e
author=arcanist123
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
repo=
if [ -n "$1" ] && [ -d "$1" ]; then repo=$(cd "$1" && pwd); shift; fi
version=${1:-$(cd "$root" && node -p "require('./package.json').dependencies['@abaplint/core']")}
trap '[ -z "$repo" ] || git -C "$repo" worktree remove --force "$work/abl" 2>/dev/null; rm -rf "$work"' EXIT

# whether patches/abaplint-skipped.txt names the PR, as the first word of a line
skipped() { grep -qE "^$1([[:space:]]|$)" "$root/patches/abaplint-skipped.txt"; }

upstream=https://github.com/abaplint/abaplint.git
if [ -z "$repo" ]; then
  # blobless: the full commit history (to merge PRs and test ancestry), file contents fetched as needed
  git clone -q --bare --filter=blob:none "$upstream" "$work/clone"
  repo=$work/clone
fi
git -C "$repo" fetch -q "$upstream" --tags
git -C "$repo" worktree add -q --detach "$work/abl" "v$version"
cd "$work/abl/packages/core"
npm install --no-audit --no-fund -s >/dev/null

build() { rm -rf build && npm run compile -s >/dev/null && npx api-extractor run --local >/dev/null && cp -r build "$work/$1"; }
build pristine

prs=$(gh pr list -R abaplint/abaplint --author "$author" --state all --limit 500 \
  --json number,state,mergeCommit -q '.[] | select(.state != "CLOSED") | "\(.number) \(.mergeCommit.oid // "-")"' |
  while read -r n c; do
    if skipped "abaplint#$n"; then continue; fi
    if [ "$c" = "-" ] || ! git merge-base --is-ancestor "$c" "v$version" 2>/dev/null; then echo "$n $c"; fi
  done | sort -n)
echo "PRs not in $version: $(echo "$prs" | cut -d' ' -f1 | tr '\n' ' ')"
# a merged PR is taken as its commit on upstream main, not as its branch: an open PR whose branch was updated with
# main contains that commit, and the branch would conflict with it
echo "$prs" | while read -r n c; do
  [ -n "$n" ] || continue
  if [ "$c" = "-" ]; then
    git fetch -q "$upstream" "+pull/$n/head:abap2go-pr$n"
  else
    git branch -q -f "abap2go-pr$n" "$c"
  fi
  git -c user.name=abap2go -c user.email=abap2go@invalid merge -q --no-edit "abap2go-pr$n" ||
    { echo "PR $n does not merge cleanly onto $version"; exit 1; }
  git branch -q -D "abap2go-pr$n"
done
fork=https://github.com/$author/abaplint.git
waiting=$(gh pr list -R "$author/abaplint" --state open --limit 100 --json number -q '.[].number' | sort -n |
  while read -r n; do
    if ! skipped "$author/abaplint#$n"; then echo "$n"; fi
  done)
echo "waiting PRs on the fork: $(echo $waiting)"
for n in $waiting; do
  git fetch -q "$fork" "+pull/$n/head:abap2go-fork$n"
  git -c user.name=abap2go -c user.email=abap2go@invalid merge -q --no-edit "abap2go-fork$n" ||
    { echo "fork PR $n does not merge cleanly onto $version and the upstream PRs"; exit 1; }
  git branch -q -D "abap2go-fork$n"
done
[ -z "$prs$waiting" ] || npx mocha --reporter dot >/dev/null || { echo "abaplint tests fail with the PRs merged"; exit 1; }
build patched

cd "$root"
rm -rf node_modules/@abaplint/core && npm install --no-audit --no-fund --ignore-scripts -s
rm -f patches/@abaplint+core+*.patch
if [ -z "$prs$waiting" ]; then
  rm -f patches/abaplint-prs.txt
  echo "nothing to patch: package.json needs no postinstall hook and no patch-package"; exit 0
fi
node -e "process.exit(require('./package.json').scripts.postinstall ? 0 : 1)" ||
  echo "add \"postinstall\": \"patch-package --error-on-fail\" to package.json and patch-package to its devDependencies"
# copy only the published files the PRs change, so a local build's other differences stay out of the patch
(cd "$work/patched" && find src -name '*.js'; echo abaplint.d.ts) | while read -r f; do
  if ! cmp -s "$work/pristine/$f" "$work/patched/$f"; then
    mkdir -p "$(dirname "node_modules/@abaplint/core/build/$f")"
    cp "$work/patched/$f" "node_modules/@abaplint/core/build/$f"
  fi
done
npx patch-package @abaplint/core
{ [ -z "$prs" ] || echo "$prs" | cut -d' ' -f1 | sed 's/^/abaplint#/'
  [ -z "$waiting" ] || echo "$waiting" | sed "s|^|$author/abaplint#|"; } > patches/abaplint-prs.txt
