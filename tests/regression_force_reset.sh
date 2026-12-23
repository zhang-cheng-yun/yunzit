#!/bin/bash
set -euo pipefail
Y=${YUNZIT_BIN:-$(cd "$(dirname "$0")/.." && pwd -P)/yunzit}
base=$(cd "${YUNZIT_TEST_BASE:-/home_c/cyzhang/test_yunzit}" && pwd -P)
w=$(mktemp -d "$base/force-test.XXXXXX")
[[ $(realpath -- "$w") == "$base"/force-test.?????? ]]
trap 'cd "$base"; rm -rf -- "$w"' EXIT
cd "$w"
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
repo() {
  git init -q -b main "$1"
  echo base > "$1/f"; echo ignored > "$1/.gitignore"
  git -C "$1" add .; git -C "$1" commit -qm base
}
terminal() {
  python3 - "$Y" "$@" <<'PY'
import errno, os, pty, signal, sys
from pathlib import Path
exe, action, expected = sys.argv[1:4]
pid, fd = pty.fork()
if pid == 0:
    os.execl(exe, exe, 'force-reset', *sys.argv[4:])
output = b''
answers = {'yes': b'yes\n', 'no': b'no\n', 'invalid': b'y\nno\n', 'interrupt': b'\x03', 'eof': b'\x04', 'change': b'yes\n'}
signal.alarm(25)
asked = False
while True:
    try:
        chunk = os.read(fd, 8192)
    except OSError as exc:
        if exc.errno == errno.EIO: break
        raise
    if not chunk: break
    output += chunk
    if not asked and b'[yes/no]' in output:
        asked = True
        if action == 'change':
            path = Path('r/ignored')
            old = path.stat()
            path.write_bytes(b'after!')
            os.utime(path, ns=(old.st_atime_ns,old.st_mtime_ns))
        os.write(fd, answers.get(action, b'no\n'))
_, status = os.waitpid(pid, 0)
signal.alarm(0)
text = output.decode(errors='replace')
print(text)
assert asked == (action != 'none'), action
assert os.WIFEXITED(status) and os.WEXITSTATUS(status) == int(expected), status
if action == 'invalid':
    assert text.count('[yes/no]') == 2 and '请输入 yes 或 no' in text
if action == 'no':
    assert '待清理' in text and '未跟踪' in text and '忽略' in text
PY
}
repo a; repo '中文 repo'; repo error; repo gone; repo locked
mkdir a/.repo a/.yunzit; echo keep > a/.repo/x; echo keep > a/.yunzit/x
echo stash > a/f; git -C a stash push -qm user
stash=$(git -C a rev-parse refs/stash); head=$(git -C a rev-parse HEAD)
git -C '中文 repo' checkout -q --detach HEAD
"$Y" init
echo staged > a/f; git -C a add f; echo working > a/f
echo added > a/new; git -C a add new
mkdir a/temp; echo gone > a/temp/u; echo local > a/ignored
echo dirty > '中文 repo/f'
terminal none 2 --yes; terminal none 2 --yes extra; terminal none 2 --force
rc=0; "$Y" force-reset <<< yes || rc=$?; [ "$rc" = 2 ]
terminal no 0; terminal invalid 0; terminal eof 1; terminal interrupt 130
[ ! -e .yunzit/.lock ]
[ "$(git -C a show :f)" = staged ]; [ "$(cat a/f)" = working ]; [ -f a/ignored ]
mkdir .yunzit/.lock; terminal none 1; rmdir .yunzit/.lock
echo active > .yunzit/status; terminal none 1; : > .yunzit/status
[ "$(cat a/f)" = working ]; [ -e a/new ]
echo dirty > error/f; git -C error rev-parse HEAD > error/.git/MERGE_HEAD
echo dirty > locked/f; touch locked/.git/index.lock
mv gone gone-away; echo keep > gone-away/f
terminal yes 1
[ "$(cat a/f)" = base ]; [ "$(git -C a show :f)" = base ]; [ ! -e a/new ]; [ ! -e a/temp ]; [ ! -e a/ignored ]
[ "$(git -C a rev-parse refs/stash)" = "$stash" ]; [ "$(git -C a rev-parse HEAD)" = "$head" ]; [ "$(git -C a symbolic-ref HEAD)" = refs/heads/main ]
[ "$(cat a/.repo/x)" = keep ]; [ "$(cat a/.yunzit/x)" = keep ]; [ "$(cat '中文 repo/f')" = base ]
if git -C '中文 repo' symbolic-ref -q HEAD; then exit 1; fi
[ "$(cat error/f)" = dirty ]; [ "$(cat locked/f)" = dirty ]; [ "$(cat gone-away/f)" = keep ]
mkdir "$w/root"; cd "$w/root"; repo .
echo .yunzit/ >> .git/info/exclude
"$Y" init; "$Y" csnap before; cp .yunzit/map "$w/map.saved"
mkdir .repo; echo keep > .repo/x; echo dirty > f; echo gone > ignored
terminal yes 0
cmp .yunzit/map "$w/map.saved"; [ -f .yunzit/oh_snap/before/info ]; [ -f .repo/x ]; [ ! -e ignored ]; [ "$(cat f)" = base ]
"$Y" applysnap before; echo keep > ignored; terminal none 1; [ -f ignored ]; "$Y" outsnap
mkdir "$w/empty"; cd "$w/empty"; git init -qb main .; git commit -qm base --allow-empty
"$Y" init; echo untracked > u; terminal yes 0; [ ! -e u ]; [ -f .yunzit/map ]
mkdir "$w/protected"; cd "$w/protected"; repo .
mkdir .repo; echo keep > .repo/x; git add .repo/x; git commit -qm metadata
"$Y" init; git rm -q --cached .repo/x; echo dirty > f
terminal none 1
[ "$(cat f)" = dirty ]; [ "$(cat .repo/x)" = keep ]
mkdir "$w/more"; cd "$w/more"; repo r; repo s
"$Y" init; mkdir -p r/sub/.yunzit; echo keep > r/sub/.yunzit/data; echo gone > r/sub/junk
git -C r rm -q f; echo dirty > s/f
(cd s && terminal yes 0)
[ "$(cat r/f)" = base ]; [ "$(cat s/f)" = base ]; [ ! -e r/sub/junk ]; [ -f r/sub/.yunzit/data ]
terminal none 0
printf before > r/ignored; echo dirty > s/f
terminal change 1
[ "$(cat r/ignored)" = 'after!' ]; [ "$(cat s/f)" = base ]
terminal yes 0; [ ! -e r/ignored ]
# A failed restore must not be followed by clean in the same worktree.
real_git=$(command -v git); export real_git
mkdir fake-bin
cat > fake-bin/git <<'EOF'
#!/bin/bash
if [[ "$PWD" == */more/r && "$1" == restore ]]; then exit 1; fi
exec "$real_git" "$@"
EOF
chmod +x fake-bin/git
echo keep > r/untracked; echo dirty > s/f
PATH="$PWD/fake-bin:$PATH" terminal yes 1
[ -f r/untracked ]; [ "$(cat s/f)" = base ]
echo PASS
