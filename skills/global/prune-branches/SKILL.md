---
name: prune-branches
description: Safely delete merged branches locally and on the remote while keeping long-lived branches (main, dev, staging, production, release/*, and similar). Use when asked to prune, clean up, or delete old, stale, or merged branches.
---

# Prune Branches

Use `scripts/prune-branches` from this skill's directory (use its absolute path) and run it from inside the target repo. Do not delete branches with hand-written `git branch -D` or `git push --delete` loops. The script holds the safety rules.

## Steps

1. Run the dry run: `prune-branches`. It fetches with `--prune` and prints a plan without deleting anything.
2. Show the user the `DELETE` and `SKIP` rows, plus the summary line.
3. Get the user's confirmation before step 4. Deleting a remote branch affects everyone using the repo, so approval from an earlier run does not carry over.
4. Run `prune-branches --apply`.
5. Report what was deleted, and tell the user that restore commands were appended to `.git/prune-branches.log`.

Use `--local` or `--remote` to prune only one side, `--remote-name <name>` for a remote other than `origin`, and `--no-gh` when GitHub isn't available. With `--no-gh`, squash-merged branches are skipped.

## What it deletes

A branch is deleted only if one of these is true:

- A merged GitHub PR's head commit is exactly the branch's tip. This covers squash and rebase merges.
- The branch's tip was merged into the default branch through a merge commit.

Everything else is kept or skipped:

- **Long-lived names, always kept.** `main`, `master`, `trunk`, `dev`, `develop`, `development`, `staging`, `stage`, `production`, `prod`, `live`, `release`, `stable`, `lts`, `qa`, `uat`, `preview`, `canary`, `nightly`, and variants such as `release/1.2`, `staging-eu`, `prod_us`. Also `test`, `sandbox`, `demo`, `env/*`, `deploy/*`, `support/*`, `gh-pages`, names ending in `-stable`, `-lts`, `-release`, `-prod`, `-staging`, and version names such as `v2`, `1.x`, `2.3`.
- **The default branch**, branches protected on GitHub, and the base branch of any open PR (deleting a base closes stacked PRs).
- **Branches with an open PR**, the current branch, and branches checked out in a worktree.
- **Branches with no commits of their own.** A new branch and a fast-forward merge look the same in git, so these are skipped rather than guessed at.
- **Branches whose remote was deleted but whose merge can't be confirmed.**
- **Remote deletions are skipped entirely when GitHub PR data can't be read**, unless `--no-gh` is passed. Without that data the script can't rule out open PRs.

Remote deletes use `--force-with-lease`, so a branch someone pushed to after the plan was made is not deleted.

To protect more names in one repo: `git config --add branch-prune.protect '<glob>'` (for example `'client/*'`).

## Never

- Never delete a protected or skipped branch through another route to finish the job. If the user explicitly asks to delete a specific one, confirm that branch by name, then use plain `git` for that one branch only.
- Never pass `--apply` without showing the user the dry-run plan first.

## Restore

Each `--apply` run appends one command per deleted branch to `.git/prune-branches.log`:

- Local: `git branch <name> <sha>`
- Remote: `git push origin <sha>:refs/heads/<name>`
