#!/bin/bash
set -euo pipefail
Y=${YUNZIT_BIN:-$(cd "$(dirname "$0")/.." && pwd -P)/yunzit}
base=$(cd "${YUNZIT_TEST_BASE:-/home_c/cyzhang/test_yunzit}" && pwd -P)
w=$(mktemp -d "$base/scan-test.XXXXXX")
trap 'cd "$base"; rm -rf -- "$w"' EXIT
cd "$w"
repo() {
  git init -q -b main "$1"
  git -C "$1" -c user.name=test -c user.email=t@example.invalid commit --allow-empty -qm base
}
reject() { if "$Y" "$@"; then echo "unexpected success: $*"; exit 1; fi; }
mkdir -p opensource/.git proj/application/.git
repo opensource/kernel; repo 'proj/application/中文 sample'; repo .repo/manifests
repo other; repo other/nested; repo other2; git init -q .repo/projects/external
git -C other worktree add -q --detach "$w/linked"
"$Y" init
[ "$(wc -l < .yunzit/map)" = 6 ]
grep -Fxq 'proj/application/中文 sample' .yunzit/map
grep -Fxq linked .yunzit/map
grep -Fxq opensource/kernel .yunzit/map
"$Y" doctor; "$Y" csnap before
cp .yunzit/oh_snap/before/info before.saved
printf '# comment\n\nother/\nproj/application/中文 sample\n' > .yunzit/ignore
repo added
reject doctor
(cd opensource/kernel && "$Y" rescan)
grep -Fxq other2 .yunzit/map; grep -Fxq added .yunzit/map
[ "$(wc -l < .yunzit/map)" = 5 ]; cmp before.saved .yunzit/oh_snap/before/info
"$Y" doctor; "$Y" csnap after; cp .yunzit/map saved
"$Y" applysnap after; reject rescan; reject doctor
record=$(sed -n 's/^record=//p' .yunzit/status)
cp "$record" intact; printf 'bad\n' >> "$record"; reject doctor 2> diag; grep -q '活动恢复记录校验失败' diag
cp intact "$record"; "$Y" outsnap; "$Y" doctor
mkdir .yunzit/.lock; reject doctor; reject rescan; rmdir .yunzit/.lock
printf '../bad\n' > .yunzit/ignore; reject rescan; cmp .yunzit/map saved
printf 'other/\nproj/application/中文 sample\n' > .yunzit/ignore
git init -q empty; reject rescan; cmp .yunzit/map saved
printf 'empty\n' >> .yunzit/ignore
mkdir -p broken/.git; touch broken/.git/objects; reject rescan; cmp .yunzit/map saved
printf 'broken\n' >> .yunzit/ignore
"$Y" rescan; cmp .yunzit/map saved
printf '.repo/manifests\n' >> .yunzit/map
reject csnap invalid; [ ! -e .yunzit/oh_snap/invalid ]; "$Y" rescan; cmp .yunzit/map saved
"$Y" doctor; echo PASS
