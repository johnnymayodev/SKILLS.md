#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/prune-branches"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

fails=0
pass() { printf 'ok   %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1"; fails=$((fails + 1)); }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

for name in production prod dev develop staging staging-eu release/1.0 release-2.1 \
            main master qa uat 1.x-stable v2.1 test env/eu hotfix-prod gh-pages; do
  check "protected: $name" "'$script' --is-protected '$name'"
done
for name in feature/dev-tools fix-prod-bug devops feature/release-notes test-login mainline; do
  check "not protected: $name" "! '$script' --is-protected '$name'"
done

git init --quiet --bare -b main "$work/remote.git"
git clone --quiet "$work/remote.git" "$work/repo" 2>/dev/null
cd "$work/repo"
git commit --quiet --allow-empty -m init
git push --quiet origin main

merged_branch() {
  git switch --quiet -c "$1" main
  git commit --quiet --allow-empty -m "$1"
  git push --quiet origin "$1"
  git switch --quiet main
  git merge --quiet --no-ff -m "merge $1" "$1"
}

for b in feature/merged production dev release/1.0 staging-eu keep/me; do merged_branch "$b"; done
git push --quiet origin main
git config --add branch-prune.protect 'keep/*'

git switch --quiet -c feature/active main
git commit --quiet --allow-empty -m active
git push --quiet origin feature/active

git switch --quiet -c feature/fresh main
git push --quiet origin feature/fresh

git switch --quiet -c feature/gone main
git commit --quiet --allow-empty -m gone
git push --quiet -u origin feature/gone
git push --quiet origin --delete feature/gone

git switch --quiet main
git remote set-head origin --auto >/dev/null

before=$(git for-each-ref --format='%(refname) %(objectname)' refs/heads; git ls-remote origin)
plan=$("$script" --no-gh)
after=$(git for-each-ref --format='%(refname) %(objectname)' refs/heads; git ls-remote origin)

has() { printf '%s\n' "$plan" | grep -Eq "$1"; }
check "dry run changes nothing" '[ "$before" = "$after" ]'
check "plan: delete local merged" 'has "^DELETE +local +feature/merged "'
check "plan: delete remote merged" 'has "^DELETE +remote +origin/feature/merged "'
check "plan: skip fresh branch" 'has "^SKIP +remote +origin/feature/fresh "'
check "plan: skip gone unmerged" 'has "^SKIP +local +feature/gone "'
check "plan: keep current branch" 'has "^KEEP +local +main +current branch"'
for b in production dev release/1.0 staging-eu keep/me; do
  check "plan: keep remote $b" "has '^KEEP +remote +origin/$b +protected name'"
done
check "plan: active not deleted" '! has "feature/active"'

"$script" --no-gh --apply >/dev/null
remote_refs=$(git ls-remote --heads origin | sed 's|.*refs/heads/||')
local_refs=$(git for-each-ref --format='%(refname:short)' refs/heads)
in_remote() { printf '%s\n' "$remote_refs" | grep -Fxq "$1"; }
in_local() { printf '%s\n' "$local_refs" | grep -Fxq "$1"; }

check "apply: remote merged deleted" '! in_remote feature/merged'
check "apply: local merged deleted" '! in_local feature/merged'
for b in main production dev release/1.0 staging-eu keep/me feature/active feature/fresh; do
  check "apply: remote $b kept" "in_remote '$b'"
done
check "apply: local gone branch kept" 'in_local feature/gone'
check "apply: restore log written" 'grep -q "refs/heads/feature/merged" .git/prune-branches.log'

git switch --quiet -c feature/race main
git commit --quiet --allow-empty -m race
git push --quiet origin feature/race
git switch --quiet main
git merge --quiet --no-ff -m "merge race" feature/race
git push --quiet origin main
git branch -D --quiet feature/race
git clone --quiet "$work/remote.git" "$work/other" 2>/dev/null
(cd "$work/other" && git switch --quiet feature/race && git commit --quiet --allow-empty -m late && git push --quiet origin feature/race)
"$script" --no-gh --remote --apply >/dev/null
check "apply: branch pushed to after merge is kept" 'git ls-remote --heads origin feature/race | grep -q .'

printf '\n%s failed\n' "$fails"
[ $fails = 0 ]
