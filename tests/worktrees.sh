#!/usr/bin/env bash
# Checks which worktrees `dot worktrees` removes and which it keeps, against
# scratch repositories in a temporary $HOME. A local bare repository stands in
# for GitHub (through url.insteadOf) and a stub gh answers the PR lookups.
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
busy_pid=""
# shellcheck disable=SC2329 # run by the EXIT trap
cleanup() {
  [[ -z "$busy_pid" ]] || kill "$busy_pid" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

export HOME="$tmp" GIT_CONFIG_NOSYSTEM=1 NO_COLOR=1
unset T3CODE_HOME XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE
git config --global user.name test
git config --global user.email test@example.invalid
git config --global commit.gpgsign false
git config --global init.defaultBranch main
cd "$tmp"

# gh pr list --head <branch> prints the file named after the branch, if any,
# as "<state> <head sha>" lines: what the real gh prints through dot's --jq.
mkdir -p .local/bin stubs
cat >.local/bin/gh <<'EOF'
#!/usr/bin/env bash
while [[ $# -gt 0 ]]; do
  [[ "$1" == --head ]] && branch="$2"
  shift
done
file="$HOME/stubs/${branch//\//_}"
[[ ! -f "$file" ]] || cat "$file"
EOF
chmod +x .local/bin/gh
pr() { printf '%s %s\n' "$2" "$(git -C "$3" rev-parse HEAD)" >>"stubs/${1//\//_}"; }

# new_repo <name> <origin url>
new_repo() {
  git init -q --bare "remotes/$1.git"
  git init -q "dev/$1"
  git -C "dev/$1" commit -q --allow-empty -m init
  git -C "dev/$1" remote add origin "$2"
  [[ "$2" == /* ]] || git -C "dev/$1" config "url.${tmp}/remotes/$1.git.insteadOf" "$2"
  git -C "dev/$1" push -q -u origin main
  git -C "dev/$1" remote set-head origin main
}

# worktree <repo> <dir> <branch> [commits]: a branch from origin/main, with
# that many commits pushed to origin.
worktree() {
  local repo="dev/$1" dir="$2" branch="$3" i
  git -C "$repo" worktree add -q -b "$branch" "$tmp/$dir" origin/main
  for ((i = 0; i < ${4:-0}; i++)); do
    git -C "$dir" commit -q --allow-empty -m "$branch $i"
  done
  (( ${4:-0} == 0 )) || git -C "$dir" push -q -u origin "$branch"
}

new_repo app https://github.com/test/app.git
worktree app wt/merged feat/merged 1 && pr feat/merged merged wt/merged
worktree app wt/closed feat/closed 1 && pr feat/closed closed wt/closed
worktree app wt/open feat/open 1 && pr feat/open open wt/open
worktree app wt/reopened feat/reopened 1 && pr feat/reopened closed wt/reopened && pr feat/reopened open wt/reopened
worktree app wt/dirty feat/dirty 1 && pr feat/dirty merged wt/dirty && touch wt/dirty/notes.txt
worktree app wt/unpushed feat/unpushed 1 && pr feat/unpushed merged wt/unpushed && git -C wt/unpushed commit -q --allow-empty -m more
worktree app wt/nopr feat/nopr 1
worktree app wt/recent feat/recent 1 && pr feat/recent merged wt/recent
worktree app wt/busy feat/busy 1 && pr feat/busy merged wt/busy
worktree app wt/locked feat/locked 1 && pr feat/locked merged wt/locked && git -C dev/app worktree lock "$tmp/wt/locked"
git -C dev/app worktree add -q --detach "$tmp/wt/detached" origin/main
worktree app wt/gone feat/gone 1 && rm -rf wt/gone
worktree app .t3/worktrees/app/t3-done t3/done 1 && pr t3/done merged .t3/worktrees/app/t3-done
# Squash merge: the PR is merged and the remote branch deleted, so only the
# PR's head commit shows that the local commits were pushed.
worktree app wt/squashed feat/squashed 1 && pr feat/squashed merged wt/squashed
git -C dev/app push -q origin --delete feat/squashed && git -C dev/app fetch -q --prune

new_repo lib "$tmp/remotes/lib.git"
worktree lib wt/landed feat/landed 1 && git -C wt/landed push -q origin HEAD:main
worktree lib wt/fresh feat/fresh

# Everything is a day old except wt/recent.
find wt .t3 -path wt/recent -prune -o -exec touch -h -t 202001010000 {} +
(cd wt/busy && exec sleep 300) &
busy_pid=$!

failed=0
pass() { echo "ok: $1"; }
fail() { echo "FAIL: $1" >&2; failed=1; }
check() { if grep -qF -- "$2" <<<"$output"; then pass "$1"; else fail "$1: no line with '$2'"; fi; }
present() { if [[ -e "$2" ]]; then pass "$1"; else fail "$1: $2 is gone"; fi; }
absent() { if [[ ! -e "$2" ]]; then pass "$1"; else fail "$1: $2 is still there"; fi; }
branch() {
  local state=deleted
  git -C dev/app rev-parse -q --verify "refs/heads/$2" >/dev/null && state=kept
  if [[ "$state" == "$3" ]]; then pass "$1"; else fail "$1: branch $2 was $state"; fi
}

run() { output="$("$repo_root/dot" worktrees "$@" 2>&1)" || { echo "$output"; fail "dot worktrees $* exited non-zero"; }; }

mkdir -p .t3/userdata
printf '{\n  "storageCleanup": {\n    "worktreeOnMerge": true\n  }\n}\n' >.t3/userdata/settings.json
run
check "defers to T3 Code's own cleanup" "keep ~/.t3/worktrees/app/t3-done (t3/done): T3 Code's worktree cleanup handles it"
rm .t3/userdata/settings.json

run
check "dry run says so" "dry run"
check "merged PR" "would remove ~/wt/merged (feat/merged): PR merged"
check "closed PR" "would remove ~/wt/closed (feat/closed): PR closed"
check "squash-merged PR" "would remove ~/wt/squashed (feat/squashed): PR merged"
check "T3 worktree with a merged PR" "would remove ~/.t3/worktrees/app/t3-done (t3/done): PR merged"
check "no PR, merged into origin/main" "would remove ~/wt/landed (feat/landed): merged into origin/main"
check "open PR" "keep ~/wt/open (feat/open): PR is open"
check "closed then reopened" "keep ~/wt/reopened (feat/reopened): PR is open"
check "untracked file" "keep ~/wt/dirty (feat/dirty): uncommitted or untracked files"
check "unpushed commit" "keep ~/wt/unpushed (feat/unpushed): 1 unpushed commit(s)"
check "no PR, not merged" "keep ~/wt/nopr (feat/nopr): no merged or closed PR, and not merged into origin/main"
check "no commits of its own" "keep ~/wt/fresh (feat/fresh): no merged or closed PR, and not merged into origin/main"
check "changed today" "keep ~/wt/recent (feat/recent): changed in the last 24 hours"
check "process inside" "keep ~/wt/busy (feat/busy): a process is running in it"
check "locked" "keep ~/wt/locked (feat/locked): locked"
check "detached HEAD" "keep ~/wt/detached: detached HEAD"
check "missing folder" "would prune ~/wt/gone (feat/gone): its folder is gone"
present "dry run removes nothing" wt/merged
present "dry run removes nothing (T3)" .t3/worktrees/app/t3-done

run --apply
check "apply removes merged" "removed ~/wt/merged (feat/merged) and its branch: PR merged"
check "apply keeps an unmerged branch" "removed ~/wt/squashed (feat/squashed): PR merged; kept branch feat/squashed"
for dir in wt/merged wt/closed wt/squashed wt/landed .t3/worktrees/app/t3-done; do
  absent "removed $dir" "$dir"
done
for dir in wt/open wt/reopened wt/dirty wt/unpushed wt/nopr wt/fresh wt/recent wt/busy wt/locked wt/detached; do
  present "kept $dir" "$dir"
done
present "kept the untracked file" wt/dirty/notes.txt
branch "deleted a merged branch" feat/merged deleted
branch "git branch -d kept a squash-merged branch" feat/squashed kept
if git -C dev/app worktree list --porcelain | grep -q wt/gone; then
  fail "git worktree prune did not run"
else
  pass "pruned the missing worktree"
fi

exit "$failed"
