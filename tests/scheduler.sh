#!/bin/sh
# Puts service.luau into tests/scheduler.luau and runs it, see there.
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/lib"
# The luau command line adds the extension itself.
for f in diff view; do
	sed 's/\.luau")/")/' "nixos-updates/lib/$f.luau" >"$tmp/lib/$f.luau"
done
{
	sed '/^--SERVICE--$/,$d' tests/scheduler.luau
	sed 's/\.luau")/")/' nixos-updates/service.luau
	sed '1,/^--SERVICE--$/d' tests/scheduler.luau
} >"$tmp/test.luau"
luau "$tmp/test.luau"
