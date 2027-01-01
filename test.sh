#!/bin/sh
# Tests run only inside directories made with mktemp. Nothing else is touched.
HERE=$(cd "$(dirname "$0")" && pwd)
NJ="python3 $HERE/night-janitor"
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fail=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fail=1; }
has() { echo "$2" | grep -q -- "$3" && ok "$1" || { bad "$1"; echo "$2" | sed 's/^/     | /'; }; }
lacks() { echo "$2" | grep -q -- "$3" && { bad "$1"; echo "$2" | sed 's/^/     | /'; } || ok "$1"; }
# age FILE HOURS: set mtime of FILE to HOURS hours ago
age() { python3 -c 'import os,sys,time; t=time.time()-float(sys.argv[2])*3600; os.utime(sys.argv[1],(t,t),follow_symlinks=False)' "$1" "$2"; }

R="$W/a/b/root"
mkdir -p "$R/stale" "$R/live" "$R/empty" "$R/keep-me" "$R/future" "$R/target"
echo x > "$R/stale/f";   age "$R/stale/f" 72
echo x > "$R/live/old";  age "$R/live/old" 72
echo x > "$R/live/new"
echo x > "$R/keep-me/f"; age "$R/keep-me/f" 72
echo x > "$R/future/f";  age "$R/future/f" -48
echo x > "$R/target/precious"
ln -s "$R/target" "$R/linked"
age "$R/empty" 72

out=$($NJ "$R")
has "dry run lists the stale child" "$out" "$R/stale"
has "dry run says it is a dry run" "$out" "dry run"
[ -d "$R/stale" ] && ok "dry run deletes nothing" || bad "dry run deletes nothing"

out=$($NJ --apply --exclude 'keep-*' "$R")
[ ! -e "$R/stale" ] && ok "--apply removes the stale child" || bad "--apply removes the stale child"
[ ! -e "$R/empty" ] && ok "--apply removes the old empty child" || bad "--apply removes the old empty child"
[ -f "$R/live/new" ] && [ -f "$R/live/old" ] && ok "--apply keeps a child with a fresh file" || bad "--apply keeps a child with a fresh file"
[ -d "$R/keep-me" ] && ok "--exclude keeps a matching child" || bad "--exclude keeps a matching child"
[ -d "$R/future" ] && ok "future mtime child is kept" || bad "future mtime child is kept"
[ -L "$R/linked" ] && [ -f "$R/target/precious" ] && ok "symlinked child and its target survive" || bad "symlinked child and its target survive"
[ -d "$R" ] && ok "ROOT itself is never removed" || bad "ROOT itself is never removed"
has "summary says removed" "$out" "removed 2 dirs"

# links inside a stale child are removed as links, not followed
mkdir -p "$R/s2"; echo x > "$R/s2/f"; ln -s "$R/target" "$R/s2/ln"
age "$R/s2/f" 72; age "$R/s2/ln" 72
$NJ --apply "$R" >/dev/null
[ ! -e "$R/s2" ] && [ -f "$R/target/precious" ] && ok "links inside a stale child are not followed" || bad "links inside a stale child are not followed"

# refusals
out=$($NJ / 2>&1); rc=$?
[ $rc = 2 ] && has "refuses /" "$out" "REFUSED" || bad "refuses / (exit $rc)"
out=$(HOME="$W/a/b" $NJ "$W/a/b" 2>&1); rc=$?
[ $rc = 2 ] && has "refuses the home directory" "$out" "home directory" || bad "refuses home (exit $rc)"
ln -s "$R" "$W/a/b/rootlink"
out=$($NJ "$W/a/b/rootlink" 2>&1); rc=$?
[ $rc = 2 ] && has "refuses a symlink ROOT" "$out" "symlink" || bad "refuses a symlink ROOT (exit $rc)"
out=$($NJ /nonexistent 2>&1); rc=$?
[ $rc = 2 ] && has "refuses a shallow ROOT" "$out" "too shallow" || bad "refuses a shallow ROOT (exit $rc)"

out=$($NJ /usr/local/bin 2>&1); rc=$?
[ $rc = 2 ] && has "refuses a system directory" "$out" "system directory" || bad "refuses a system directory (exit $rc)"

# --min-age parsing
out=$($NJ --min-age 5x "$R" 2>&1); [ $? -ne 0 ] && ok "bad --min-age is rejected" || bad "bad --min-age is rejected"

out=$($NJ -v "$R")
has "-v explains a kept child" "$out" "keep .*live (touched"
mkdir "$R/keep-2"; echo x > "$R/keep-2/f"; age "$R/keep-2/f" 72
has "-v explains an excluded child" "$($NJ -v --exclude 'keep-*' "$R")" "keep-2 (excluded)"
out=$($NJ "$R"); lacks "quiet by default about kept children" "$out" "^keep "

M="$W/m/n/root"; mkdir -p "$M/d1" "$M/d2" "$M/d3"
for d in d1 d2 d3; do echo x > "$M/$d/f"; age "$M/$d/f" 72; done
out=$($NJ --apply --max-delete 2 "$M")
left=$(ls "$M" | wc -l | tr -d ' ')
[ "$left" = 1 ] && ok "--max-delete 2 removes exactly two of three" || bad "--max-delete left $left"
has "--max-delete says it stopped" "$out" "stopping: --max-delete 2 reached"
$NJ --apply --max-delete 0 "$M" >/dev/null
[ -d "$M/$(ls "$M" | head -1)" ] && ok "--max-delete 0 removes nothing" || bad "--max-delete 0 removes nothing"

S="$W/s/t/root"; mkdir -p "$S/big" "$S/small"
python3 -c 'open("'$S'/big/f","wb").write(b"x"*3000000)'; echo x > "$S/small/f"
age "$S/big/f" 72; age "$S/small/f" 72
$NJ --apply --min-size 1M "$S" >/dev/null
{ [ -d "$S/small" ] && [ ! -e "$S/big" ]; } && ok "--min-size keeps small stale children" || bad "--min-size keeps small stale children"
out=$($NJ --min-size lots "$S" 2>&1); [ $? -ne 0 ] && ok "bad --min-size is rejected" || bad "bad --min-size is rejected"

out=$($NJ --version); has "--version prints the version" "$out" "night-janitor [0-9]"

# a child that cannot be removed is reported and makes the exit code 1
if [ "$(id -u)" != 0 ]; then
    E="$W/e/f/root"; mkdir -p "$E/locked/inner" "$E/fine"
    echo x > "$E/locked/inner/f"; echo x > "$E/fine/f"
    age "$E/locked/inner/f" 72; age "$E/fine/f" 72
    chmod 555 "$E/locked/inner"
    out=$($NJ --apply "$E" 2>&1); rc=$?
    chmod 755 "$E/locked/inner"
    [ $rc = 1 ] && ok "exit 1 when a removal fails" || bad "exit 1 when a removal fails (got $rc)"
    [ ! -e "$E/fine" ] && ok "a failed child does not stop the others" || bad "a failed child does not stop the others"
    has "the failure is reported" "$out" "errors 1"
fi

Q="$W/q/r/root"; mkdir -p "$Q/old"; echo x > "$Q/old/f"; age "$Q/old/f" 72
out=$($NJ -q "$Q"); [ "$(echo "$out" | wc -l | tr -d ' ')" = 1 ] && ok "-q prints only the summary" || bad "-q prints only the summary"
has "-q summary still counts the stale child" "$out" "would remove 1 dirs"
$NJ -q -v "$Q" >/dev/null 2>&1; [ $? -ne 0 ] && ok "-q with -v is rejected" || bad "-q with -v is rejected"

# --config
C="$W/c/d/root"; mkdir -p "$C/old" "$C/keep-old"
echo x > "$C/old/f"; echo x > "$C/keep-old/f"; age "$C/old/f" 72; age "$C/keep-old/f" 72
printf '# nightly\nmin-age = 2d\nexclude = keep-*\nroot = %s\n' "$C" > "$W/nj.conf"
out=$($NJ --config "$W/nj.conf")
has "--config supplies the root and lists the stale child" "$out" "$C/old"
[ -d "$C/old" ] && ok "--config alone never deletes" || bad "--config alone never deletes"
$NJ --config "$W/nj.conf" --apply >/dev/null
{ [ ! -e "$C/old" ] && [ -d "$C/keep-old" ]; } && ok "--config with --apply honours exclude" || bad "--config with --apply honours exclude"
printf 'apply = yes\nroot = %s\n' "$C" > "$W/bad.conf"
out=$($NJ --config "$W/bad.conf" 2>&1); rc=$?
{ [ $rc != 0 ] && echo "$out" | grep -q "command line"; } && ok "apply is refused as a config key" || bad "apply is refused as a config key"
out=$($NJ 2>&1); [ $? -ne 0 ] && ok "no ROOT is an error" || bad "no ROOT is an error"

# --json
J=$($NJ --json "$Q"); echo "$J" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["apply"] is False and d["count"]==1 and d["would_remove"][0]["path"].endswith("/old") and d["exit"]==0 and 71*3600 < d["would_remove"][0]["idle_seconds"] < 73*3600' \
    && ok "--json prints a parseable would_remove list" || bad "--json prints a parseable would_remove list"
J=$($NJ --json --apply "$Q"); echo "$J" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["apply"] is True and len(d["removed"])==1' \
    && ok "--json --apply lists what was removed" || bad "--json --apply lists what was removed"
$NJ --json -q "$Q" >/dev/null 2>&1; [ $? -ne 0 ] && ok "--json with -q is rejected" || bad "--json with -q is rejected"

# the example config parses (the command line ROOT replaces the roots in the file)
out=$($NJ --config "$HERE/examples/night-janitor.conf" "$Q" 2>&1); rc=$?
[ $rc = 0 ] && has "the example config parses" "$out" "night-janitor: would remove" || bad "the example config parses (exit $rc)"

# completions must mention every long option the CLI has
for opt in $($NJ --help | grep -o -- '--[a-z-]*' | sort -u); do
    grep -q -- "$opt" "$HERE/completions/night-janitor.bash" && grep -q -- "$opt" "$HERE/completions/_night-janitor" \
        && ok "completions know $opt" || bad "completions know $opt"
done

[ $fail = 0 ] && echo "ALL PASSED" || echo "SOME FAILED"
exit $fail
