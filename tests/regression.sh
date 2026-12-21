#!/bin/bash
set -euo pipefail
base=/home_c/cyzhang/test_yunzit
Y=${YUNZIT_BIN:-$(cd "$(dirname "$0")/.." && pwd -P)/yunzit}
w=$(mktemp -d "$base/regression.XXXXXX")
echo "test dir: $w"
mk_repo() {
  git init -q -b main "$1"
  git -C "$1" config user.name Test
  git -C "$1" config user.email test@example.invalid
  echo base > "$1/f"
  git -C "$1" add f; git -C "$1" commit -qm initial
}
cd "$w"
mk_repo a; mk_repo b
"$Y" init; "$Y" csnap old
for r in a b; do echo second > "$r/f"; git -C "$r" commit -qam second; done
head_a=$(git -C a rev-parse HEAD)
echo index > a/f; git -C a add f; echo working > a/f; echo untracked > a/u
"$Y" applysnap old
mv b b-away
if "$Y" outsnap; then echo 'unexpected success'; exit 1; fi
[ "$(git -C a show :f)" = index ]; [ "$(cat a/f)" = working ]; [ "$(cat a/u)" = untracked ]; [ "$(git -C a symbolic-ref --short HEAD)" = main ]; [ "$(git -C a rev-parse HEAD)" = "$head_a" ]
mv b-away b
"$Y" outsnap
[ "$(git -C a show :f)" = index ]; [ "$(cat a/f)" = working ]; [ ! -s .yunzit/status ]
# missing repo preflight must not touch first repo
mv b b-away
if "$Y" applysnap old; then exit 1; fi
[ "$(git -C a symbolic-ref --short HEAD)" = main ]; [ "$(git -C a show :f)" = index ]
mv b-away b
# lock during checkout, then retry
"$Y" applysnap old
touch b/.git/index.lock
if "$Y" outsnap; then exit 1; fi
rm b/.git/index.lock
"$Y" outsnap
# branch movement must not be undone
"$Y" applysnap old
git -C b branch -f main HEAD
if "$Y" outsnap; then exit 1; fi
# leave isolated state for inspection
mkdir "$w/rootcase"; cd "$w/rootcase"; mk_repo .; echo .yunzit/ >> .git/info/exclude
"$Y" init; "$Y" csnap root; "$Y" applysnap root; "$Y" outsnap
mkdir "$w/emptycase"; cd "$w/emptycase"; git init -q empty
if "$Y" init; then exit 1; fi
[ ! -e .yunzit ]
mkdir "$w/nestedcase"; cd "$w/nestedcase"; mk_repo outer; mk_repo outer/inner; "$Y" init; [ "$(sed -n '2,$p' .yunzit/map)" = outer ]
if "$Y" csnap .hidden; then exit 1; fi
echo PASS
