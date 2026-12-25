#!/bin/sh
# Tests for scripts/check.sh with a fake nix, offline and without touching the
# Nix store. Run from the repo root:
#   sh tests/check.sh
set -u
script=$PWD/nixos-updates/scripts/check.sh
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/flake"
echo old >"$tmp/flake/flake.lock"
failed=0

# Prints $FAKE_ERR and writes $FAKE_LOCK as the updated lock; every nix eval is
# recorded and answers with a list.
cat >"$tmp/bin/nix" <<'EOF'
#!/bin/sh
sub=
while [ $# -gt 0 ]; do
	case $1 in
	flake | eval) sub=$1 ;;
	--output-lock-file) lockfile=$2 ;;
	esac
	shift
done
if [ "$sub" = eval ]; then
	echo eval >>"$FAKE_LOG"
	echo '[{"n":"x","v":"1"}]'
	exit 0
fi
printf '%s\n' "$FAKE_ERR" >&2
echo "$FAKE_LOCK" >"$lockfile"
exit "${FAKE_RC:-0}"
EOF
chmod +x "$tmp/bin/nix"

# expect <name> <pattern of the events on one line> <number of evaluations>
expect() {
	rm -rf "$tmp/out"
	mkdir "$tmp/out"
	: >"$tmp/log"
	got=$(FAKE_LOG=$tmp/log FAKE_ERR=$err FAKE_LOCK=$lock FAKE_RC=${code:-0} PATH="$tmp/bin:$PATH" \
		sh "$script" "$tmp/out" "$tmp/flake" host 1 0 "" "${home:-}" git | tr '\n' ';')
	evals=$(grep -c eval "$tmp/log")
	if [ "$got" != "$2" ] || [ "$evals" != "$3" ]; then
		failed=1
		printf 'FAIL %s: got %s (%s evaluations)\n' "$1" "$got" "$evals"
	fi
}
both="step lock;step eval-old;step eval-new;done;"

lock=new
err=""
expect "new lock" "$both" 2
err="warning: unable to download 'https://a.org/x.tar.gz': HTTP error 503; retrying in 2473 ms (attempt 1/5)"
expect "retry that worked" "$both" 2
err="warning: unable to download 'https://a.org/x.tar.gz': Could not resolve hostname; using cached version"
expect "cached tarball" "step lock;fail lock stale;done;" 0
err="warning: could not get HEAD ref for repository 'https://a.org/g.git'; using expired cached ref 'refs/heads/master'"
expect "cached git ref" "step lock;fail lock stale;done;" 0
err="warning: could not update local clone of Git repository 'https://a.org/g.git'; continuing with the most recent version"
expect "cached git clone" "step lock;fail lock stale;done;" 0
err="warning: unable to download 'https://api.github.com/repos/a/b/commits/HEAD': HTTP error 403

       response body:

       {\"message\":\"API rate limit exceeded\"}; using cached version"
expect "rate limit" "step lock;fail lock rate-limit;done;" 0
err="warning: unable to download 'https://api.github.com/repos/a/b/commits/HEAD': HTTP error 401; using cached version"
expect "bad token" "step lock;fail lock bad-token;done;" 0
err="error: something broke"
code=1
expect "nix fails" "step lock;fail lock error: something broke ;done;" 0
code=0
err=""
lock=old
expect "same lock evaluates nothing" "step lock;done;" 0
[ "$(cat "$tmp/out/packages-old.json" "$tmp/out/packages-new.json" | tr -d '\n')" = "[][]" ] || {
	failed=1
	echo "FAIL same lock: no empty lists"
}
lock=new
home=me
expect "home manager" "step lock;step eval-old;step eval-new;step home;done;" 4

# cleanup.sh leaves its mark only when it really ran.
mkdir "$tmp/clean"
for c in systemctl nix-collect-garbage flatpak; do
	printf '#!/bin/sh\n[ "$1" != cat ]\n' >"$tmp/clean/$c"
	chmod +x "$tmp/clean/$c"
done
cleanup=$PWD/nixos-updates/scripts/cleanup.sh
(cd "$tmp" && PATH="$tmp/clean:$PATH" sh "$cleanup" --dry-run </dev/null >/dev/null)
[ ! -e "$tmp/--dry-run" ] || { failed=1; echo "FAIL dry run left a mark"; }
PATH="$tmp/clean:$PATH" sh "$cleanup" "$tmp/done" </dev/null >/dev/null
[ -e "$tmp/done" ] || { failed=1; echo "FAIL cleanup left no mark"; }

[ "$failed" = 0 ] && echo "all tests passed"
exit "$failed"
