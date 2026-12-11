#!/bin/bash
set -euo pipefail
base=${YUNZIT_TEST_BASE:-/home_c/cyzhang/test_yunzit}
Y=${YUNZIT_BIN:-$(cd "$(dirname "$0")/.." && pwd -P)/yunzit}
w=$(mktemp -d "$base/branch-regression.XXXXXX")
echo "test dir: $w"
mk_repo() {
  git init -q -b main "$1"
  git -C "$1" config user.name Test
  git -C "$1" config user.email test@example.invalid
  echo base > "$1/f"; git -C "$1" add f; git -C "$1" commit -qm base
}
cd "$w"
mk_repo a; mk_repo b
# Tag points to old commit, original branch points to a different commit.
git -C a tag main
"$Y" init; "$Y" csnap old
for r in a b; do echo second > "$r/f"; git -C "$r" commit -qam second; done
orig=$(git -C a rev-parse HEAD)
echo index > a/f; git -C a add f; echo working > a/f; echo untracked > a/u
"$Y" applysnap old
record=$(sed -n 's/^record=//p' .yunzit/status)
grep -Fx 'branch_format=full-ref' "$record"
grep -F 'a|refs/heads/main|' "$record"
"$Y" outsnap
[ "$(git -C a symbolic-ref HEAD)" = refs/heads/main ]
[ "$(git -C a rev-parse HEAD)" = "$orig" ]
[ "$(git -C a show :f)" = index ]; [ "$(cat a/f)" = working ]; [ "$(cat a/u)" = untracked ]
# Bad branch in the second repository: creation and apply preflight must fail without side effects.
git -C b checkout -qb 'release|next'
if "$Y" csnap broken; then echo 'unexpected snapshot success'; exit 1; fi
[ ! -e .yunzit/oh_snap/broken ]
before_a=$(git -C a status --porcelain); before_b=$(git -C b status --porcelain)
if "$Y" applysnap old; then echo 'unexpected apply success'; exit 1; fi
[ ! -s .yunzit/status ]; [ "$(git -C a symbolic-ref HEAD)" = refs/heads/main ]; [ "$(git -C a rev-parse HEAD)" = "$orig" ]; [ "$(git -C b symbolic-ref HEAD)" = 'refs/heads/release|next' ]
[ "$(git -C a status --porcelain)" = "$before_a" ]; [ "$(git -C b status --porcelain)" = "$before_b" ]; [ "$(git -C a show :f)" = index ]; [ "$(cat a/f)" = working ]; [ -z "$(git -C a stash list)" ]
# Reject old records before processing any repo, even when the only remaining
# candidate for a's old heads/main spelling points to the recorded commit.
git -C b checkout -q main
"$Y" applysnap old
record=$(sed -n 's/^record=//p' .yunzit/status)
cp "$record" full-record
status_before=$(cksum < .yunzit/status)
a_detached=$(git -C a rev-parse HEAD)
b_detached=$(git -C b rev-parse HEAD)
a_stash=$(git -C a rev-parse refs/stash)
git -C a branch heads/main "$orig"
git -C a branch -D main
for old_branch in main heads/main refs/heads/main; do
  printf 'snapshot=old\nbranch_format=full-ref\n1|a|%s|%s|-|%s|%s\n' "$old_branch" "$orig" "$a_stash" "$a_detached" > "$record"
  record_before=$(cksum < "$record")
  if "$Y" outsnap; then echo 'unexpected legacy recovery'; exit 1; fi
  [ "$(cksum < .yunzit/status)" = "$status_before" ]; [ "$(cksum < "$record")" = "$record_before" ]
  [ "$(git -C a rev-parse HEAD)" = "$a_detached" ]; [ "$(git -C b rev-parse HEAD)" = "$b_detached" ]
  if git -C a symbolic-ref -q HEAD || git -C b symbolic-ref -q HEAD; then exit 1; fi
  [ "$(git -C a rev-parse refs/stash)" = "$a_stash" ]; [ -z "$(git -C a status --porcelain)" ]
done
# Restore the actual full-format fixture; a missing original branch still blocks recovery.
cp full-record "$record"
if "$Y" outsnap; then echo 'unexpected recovery without original branch'; exit 1; fi
[ -s .yunzit/status ]
if git -C a symbolic-ref -q HEAD; then exit 1; fi
[ "$(git -C a rev-parse refs/stash)" = "$a_stash" ]
git -C a branch main "$orig"
"$Y" outsnap
[ "$(git -C a symbolic-ref HEAD)" = refs/heads/main ]; [ "$(git -C a show :f)" = index ]
[ "$(cat a/f)" = working ]; [ "$(cat a/u)" = untracked ]; [ ! -s .yunzit/status ]
# Real branch name heads/main must not be misinterpreted as main in new format.
git -C b checkout -q main
git -C b checkout -qb heads/main
"$Y" applysnap old; "$Y" outsnap
[ "$(git -C b symbolic-ref HEAD)" = refs/heads/heads/main ]
[ "$(git -C a symbolic-ref HEAD)" = refs/heads/main ]
echo PASS
