#!/bin/bash
set -euo pipefail
base=/home_c/cyzhang/test_yunzit
Y=${YUNZIT_BIN:-$(cd "$(dirname "$0")/.." && pwd -P)/yunzit}
w=$(mktemp -d "$base/extra.XXXXXX")
echo "test dir: $w"
mk_repo() {
  git init -q -b main "$1"
  git -C "$1" config user.name Test; git -C "$1" config user.email test@example.invalid
  echo base > "$1/f"; git -C "$1" add f; git -C "$1" commit -qm base
}
cd "$w"
mk_repo a; mk_repo b
echo target > b/ignored; git -C b add ignored; git -C b commit -qm target
"$Y" init; "$Y" csnap old
echo new > a/f; git -C a commit -qam new
git -C b rm ignored; git -C b commit -qm new
echo ignored >> b/.git/info/exclude; echo keep > b/ignored
head_a=$(git -C a rev-parse HEAD)
echo index > a/f; git -C a add f; echo working > a/f
if "$Y" applysnap old; then exit 1; fi
[ "$(git -C a symbolic-ref --short HEAD)" = main ]; [ "$(git -C a rev-parse HEAD)" = "$head_a" ]; [ "$(git -C a show :f)" = index ]; [ "$(cat a/f)" = working ]; [ "$(cat b/ignored)" = keep ]; [ ! -s .yunzit/status ]
rm b/ignored
# preserve preexisting and later user stash
printf 'user stash\n' > b/f; git -C b stash push -qm user
user_sha=$(git -C b rev-parse refs/stash)
"$Y" applysnap old
printf 'later stash\n' > b/f; git -C b stash push -qm later
later_sha=$(git -C b rev-parse refs/stash)
cd "$base"; moved="$w-moved"; mv "$w" "$moved"; cd "$moved"
"$Y" outsnap
[ "$(git -C a show :f)" = index ]; [ "$(cat a/f)" = working ]; [ "$(git -C b rev-parse refs/stash)" = "$later_sha" ]; [ "$(git -C b rev-parse 'stash@{1}')" = "$user_sha" ]
mkdir .yunzit/.lock
if "$Y" applysnap old; then exit 1; fi
rmdir .yunzit/.lock
"$Y" applysnap old
# new changes prevent exit without overwriting
echo newer > b/f
if "$Y" outsnap; then exit 1; fi
[ "$(cat b/f)" = newer ]; [ -s .yunzit/status ]
git -C b restore f
"$Y" outsnap
[ "$(git -C a show :f)" = index ]
echo PASS
