#!/bin/bash
set -euo pipefail
base=${YUNZIT_TEST_BASE:-/home_c/cyzhang/test_yunzit}
Y=${YUNZIT_BIN:-$(cd "$(dirname "$0")/.." && pwd -P)/yunzit}
base=$(cd "$base" && pwd -P)
work=$(mktemp -d "$base/recovery-integrity.XXXXXX")
trap 'cd "$base"; rm -rf -- "$work"' EXIT

reject() {
  if "$Y" "$@"; then echo "Unexpected success: $*" >&2; exit 1; fi
}

make_repo() {
  git init -q -b main "$1"
  git -C "$1" config user.name Test
  git -C "$1" config user.email test@example.invalid
  printf 'base\n' > "$1/f"
  git -C "$1" add f
  git -C "$1" commit -qm base
}

mkdir "$work/merge"; cd "$work/merge"
make_repo a
make_repo "$work/linked-origin"
git -C "$work/linked-origin" worktree add -qb verify "$PWD/b"
"$Y" init; "$Y" csnap baseline
printf 'dirty\n' > a/f

git -C b switch -qc empty-change
git -C b commit --allow-empty -qm empty-change
git -C b switch -q verify
git -C b merge --no-ff --no-commit empty-change
[ -z "$(git -C b status --porcelain)" ]
merge_head=$(git -C b rev-parse --verify MERGE_HEAD)
reject applysnap baseline
[ "$(git -C b rev-parse --verify MERGE_HEAD)" = "$merge_head" ]
[ "$(git -C b symbolic-ref HEAD)" = refs/heads/verify ]
[ "$(cat a/f)" = dirty ]; [ -z "$(git -C a stash list)" ]; [ ! -s .yunzit/status ]

mkdir "$work/integrity"; cd "$work/integrity"
make_repo a; make_repo b
"$Y" init; "$Y" csnap baseline
for repo in a b; do
  printf 'next\n' > "$repo/f"
  git -C "$repo" commit -qam next
done
printf 'index\n' > a/f; git -C a add f; printf 'working\n' > a/f
"$Y" applysnap baseline
record=$(sed -n 's/^record=//p' .yunzit/status)
cp "$record" record.saved
cp .yunzit/status status.saved
stash=$(git -C a rev-parse refs/stash)
for variant in headers short-row missing-row no-final-newline; do
  case "$variant" in
    headers) sed -n '1,3p' record.saved > "$record";;
    short-row) sed '/^b|/s/|[^|]*$//' record.saved > "$record";;
    missing-row) sed '/^b|/d' record.saved > "$record";;
    no-final-newline) printf '%s' "$(<record.saved)" > "$record";;
  esac
  cp "$record" record.truncated
  reject outsnap
  cmp "$record" record.truncated; cmp .yunzit/status status.saved
  if git -C a symbolic-ref -q HEAD || git -C b symbolic-ref -q HEAD; then exit 1; fi
  [ "$(git -C a rev-parse refs/stash)" = "$stash" ]; [ "$(cat a/f)" = base ]
  [ ! -e ".yunzit/Azathoth/baseline/${record##*/}" ]
done
cp record.saved "$record"
"$Y" outsnap
[ "$(git -C a show :f)" = index ]; [ "$(cat a/f)" = working ]; [ ! -s .yunzit/status ]

mkdir "$work/retry"; cd "$work/retry"
make_repo a; make_repo b
"$Y" init; "$Y" csnap baseline
printf 'original\n' > a/u
"$Y" applysnap baseline
stash=$(git -C a rev-parse refs/stash)
printf 'u\n' >> a/.git/info/exclude
printf 'new\n' > a/u
reject outsnap
record=$(sed -n 's/^record=//p' .yunzit/status)
grep -q "|applying|$stash$" "$record"
[ "$(cat a/u)" = new ]; [ "$(git -C a show "$stash^3:u")" = original ]
[ "$(git -C b symbolic-ref HEAD)" = refs/heads/main ]
mv a/u saved-new-file
reject outsnap
reject outsnap --retry-stash b
printf 'tracked change\n' > a/f
reject outsnap --retry-stash a
[ "$(cat a/f)" = 'tracked change' ]; [ "$(git -C a rev-parse refs/stash)" = "$stash" ]
git -C a restore f
"$Y" outsnap --retry-stash a
[ "$(cat a/u)" = original ]; [ "$(cat saved-new-file)" = new ]; [ ! -s .yunzit/status ]

mkdir "$work/status-write"; cd "$work/status-write"
make_repo a
"$Y" init; "$Y" csnap baseline
printf 'dirty\n' > a/f
real_mv=$(command -v mv)
export real_mv
mkdir fake-bin
cat > fake-bin/mv <<'EOF'
#!/bin/bash
if [[ "${@: -1}" = */.yunzit/status ]]; then exit 1; fi
exec "$real_mv" "$@"
EOF
chmod +x fake-bin/mv
PATH="$PWD/fake-bin:$PATH" reject applysnap baseline
[ "$(cat a/f)" = dirty ]; [ -z "$(git -C a stash list)" ]; [ ! -s .yunzit/status ]
shopt -s nullglob
leftovers=(.yunzit/.status.* .yunzit/oh_snap/baseline/great_old_ones-*)
[ "${#leftovers[@]}" -eq 0 ]

mkdir "$work/record-write"; cd "$work/record-write"
make_repo a
"$Y" init; "$Y" csnap baseline
printf 'dirty\n' > a/f
mkdir fake-bin
cat > fake-bin/mv <<'EOF'
#!/bin/bash
if [[ "${@: -1}" = */great_old_ones-* ]] && grep -qF '|ready|' "${@: -2:1}"; then exit 1; fi
exec "$real_mv" "$@"
EOF
chmod +x fake-bin/mv
PATH="$PWD/fake-bin:$PATH" reject applysnap baseline
record=$(sed -n 's/^record=//p' .yunzit/status)
grep -qF '|saving|-' "$record"
grep -Fxq 'end=1' "$record"
stash=$(git -C a rev-parse refs/stash)
[ "$(git -C a show "$stash:f")" = dirty ]
reject outsnap
[ -s .yunzit/status ]; [ "$(git -C a rev-parse refs/stash)" = "$stash" ]

for count in 1 2; do
  mkdir "$work/tamper-$count"; cd "$work/tamper-$count"
  make_repo a
  if [ "$count" = 2 ]; then make_repo b; fi
  "$Y" init; "$Y" csnap baseline
  echo next > a/f; git -C a commit -qam next
  echo original-change > a/f
  "$Y" applysnap baseline
  record=$(sed -n 's/^record=//p' .yunzit/status)
  cp "$record" record.saved; cp .yunzit/status status.saved
  stash=$(git -C a rev-parse refs/stash)
  for phase in done planned; do
    case "$phase" in
      done) sed '/^a|/s/|ready|/|done|/' record.saved > "$record";;
      planned) sed '/^a|/s/|ready|.*/|planned|-/' record.saved > "$record";;
    esac
    reject outsnap
    cmp .yunzit/status status.saved
    [ "$(git -C a rev-parse refs/stash)" = "$stash" ]; [ "$(cat a/f)" = base ]
    if git -C a symbolic-ref -q HEAD; then exit 1; fi
    if [ "$count" = 2 ] && git -C b symbolic-ref -q HEAD; then exit 1; fi
    [ ! -e ".yunzit/Azathoth/baseline/${record##*/}" ]
  done
  # Even with a recomputed checksum, done cannot bypass branch and HEAD verification.
  sed -e '/^a|/s/|ready|/|done|/' -e '$d' record.saved > "$record"
  digest=$(sha256sum < "$record")
  printf 'sha256=%s\n' "${digest%% *}" >> "$record"
  if "$Y" outsnap > diagnostic 2>&1; then exit 1; fi
  grep -Fq '仓库 a 的 done 状态不一致' diagnostic
  cmp .yunzit/status status.saved
  [ "$(git -C a rev-parse refs/stash)" = "$stash" ]
  if git -C a symbolic-ref -q HEAD; then exit 1; fi
  if [ "$count" = 2 ] && git -C b symbolic-ref -q HEAD; then exit 1; fi
  cp record.saved "$record"
  "$Y" outsnap
  [ "$(cat a/f)" = original-change ]; [ ! -s .yunzit/status ]
done

mkdir "$work/done-retry"; cd "$work/done-retry"
make_repo a
"$Y" init; "$Y" csnap baseline
printf 'index\n' > a/f; git -C a add f; printf 'working\n' > a/f
"$Y" applysnap baseline
record=$(sed -n 's/^record=//p' .yunzit/status)
stash=$(git -C a rev-parse refs/stash)
touch .yunzit/Azathoth/baseline
real_git=$(command -v git); export real_git
mkdir fake-bin
cat > fake-bin/git <<'EOF'
#!/bin/bash
if [ "$#" -ge 4 ] && [ "$3" = stash ] && [ "$4" = drop ]; then exit 1; fi
exec "$real_git" "$@"
EOF
chmod +x fake-bin/git
PATH="$PWD/fake-bin:$PATH" reject outsnap
grep -Fq "|done|$stash" "$record"
[ "$(git -C a rev-parse refs/stash)" = "$stash" ]
[ "$(git -C a show :f)" = index ]; [ "$(cat a/f)" = working ]
rm .yunzit/Azathoth/baseline
git -C a switch -qc elsewhere
reject outsnap
[ -s .yunzit/status ]; [ ! -e ".yunzit/Azathoth/baseline/${record##*/}" ]
git -C a switch -q main
"$Y" outsnap
[ ! -s .yunzit/status ]; [ "$(git -C a rev-parse refs/stash)" = "$stash" ]
[ "$(git -C a show :f)" = index ]; [ "$(cat a/f)" = working ]
echo PASS
