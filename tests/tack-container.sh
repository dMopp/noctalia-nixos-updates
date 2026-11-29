#!/usr/bin/env bash
# End-to-end test of the tack support in a throwaway container, so the host's
# Nix store and configuration stay untouched. Run from the repo root:
#   podman run --rm -v "$PWD":/plugin:ro,Z -v "$PWD"/tests/tack-container.sh:/run.sh:ro,Z docker.io/nixos/nix:latest bash /run.sh
set -u
export NIX_CONFIG="experimental-features = nix-command flakes
sandbox = false
warn-dirty = false"
P=/plugin/nixos-updates/scripts
W=/work
mkdir -p $W && cd $W || exit 1
say() { printf '\n===== %s\n' "$*"; }

say "Werkzeuge"
TACK=$(nix build --no-link --print-out-paths nixpkgs#tack 2>/dev/null)/bin
LUAU=$(nix build --no-link --print-out-paths nixpkgs#luau 2>/dev/null)/bin
for p in diffutils gnused gnugrep coreutils; do
	PATH="$(nix build --no-link --print-out-paths nixpkgs#$p 2>/dev/null)/bin:$PATH"
done
export PATH
"$TACK/tack" --version
for c in sh git cmp timeout sed grep readlink stat; do command -v $c >/dev/null || echo "FEHLT: $c"; done

say "Unit-Tests"
(cd /plugin && "$LUAU/luau" tests/diff.luau && "$LUAU/luau" tests/service.luau)

say "Testflake mit tack-Pin auf altem nixpkgs (20.11.)"
mkdir -p $W/repo && cd $W/repo && git init -q
PATH="$TACK:$PATH" tack init >/dev/null && PATH="$TACK:$PATH" tack add nixpkgs github:NixOS/nixpkgs/nixos-unstable
OLD=6f3b5534db9e37a625641d90d22d23f0e18d2844
PF=$(nix flake prefetch --json github:NixOS/nixpkgs/$OLD 2>/dev/null)
H=$(printf '%s' "$PF" | sed -n 's/.*"hash":"\([^"]*\)".*/\1/p')
LM=$(printf '%s' "$PF" | sed -n 's/.*"lastModified":\([0-9]*\).*/\1/p')
cat >.tack/pins.lock.json <<EOF
{
  "\$declared": {
    "nixpkgs": "github:NixOS/nixpkgs/nixos-unstable"
  },
  "nixpkgs": {
    "type": "github",
    "owner": "NixOS",
    "repo": "nixpkgs",
    "rev": "$OLD",
    "narHash": "$H",
    "lastModified": $LM,
    "public": true
  }
}
EOF
cat >flake.nix <<'EOF'
{
  outputs =
    { self, ... }:
    let
      inputs = (import ./.tack) { };
    in
    {
      nixosConfigurations.t = import (inputs.nixpkgs + "/nixos/lib/eval-config.nix") {
        system = "x86_64-linux";
        modules = [
          ({ pkgs, ... }: {
            boot.isContainer = true;
            system.stateVersion = "26.05";
            environment.systemPackages = [ pkgs.hello pkgs.jq pkgs.git ];
          })
        ];
      };
    };
}
EOF
git add -A && git -c user.name=t -c user.email=t@t commit -qm init
mkdir -p /etc && ln -sfn $W/repo /etc/nixos
cp .tack/pins.lock.json $W/pins-before.json
echo "flake.lock vorhanden: $([ -f flake.lock ] && echo ja || echo nein)"

say "Check ohne tack im PATH"
mkdir -p $W/out0 && sh $P/check.sh $W/out0 /etc/nixos t 1 0 "" "" git

say "Check mit tack (Git-Modus, /etc/nixos als Symlink)"
mkdir -p $W/out1 && PATH="$TACK:$PATH" sh $P/check.sh $W/out1 /etc/nixos t 1 0 "" "" git
ls $W/out1
echo "Pin neu: $(sed -n 's/.*"rev": "\([0-9a-f]\{7\}\).*/\1/p' $W/out1/pins-new.lock.json)"
echo "Versionen alt: $(tr -d '\n' <$W/out1/packages-old.json | grep -o '"n":"[a-z]*","v":"[^"]*"' | tr '\n' ' ')"
echo "Versionen neu: $(tr -d '\n' <$W/out1/packages-new.json | grep -o '"n":"[a-z]*","v":"[^"]*"' | tr '\n' ' ')"
cmp -s .tack/pins.lock.json $W/pins-before.json && echo "Eigene pins.lock.json unveraendert: ja"
echo "git status der Flake: $(git status --short | wc -l) Aenderungen"

say "Check mit tack (path:-Modus)"
mkdir -p $W/out2 && PATH="$TACK:$PATH" sh $P/check.sh $W/out2 /etc/nixos t 1 0 "" "" path
ls $W/out2

say "Download-Schaetzung mit neuen Pins"
PATH="$TACK:$PATH" sh $P/estimate.sh $W/out1 /etc/nixos t git
ls $W/out1; head -c 300 $W/out1/dry-run.txt 2>/dev/null; echo

say "Update-Knopf: Befehl wie bisher aus dem Home-Verzeichnis"
cd ~ && PATH="$TACK:$PATH" sh -lc 'tack update && echo REBUILD-WUERDE-LAUFEN'
say "Update-Knopf: Befehl, wie das Plugin ihn jetzt startet"
cd ~ && PATH="$TACK:$PATH" sh -lc "cd '/etc/nixos' || exit 1
tack update && echo REBUILD-WUERDE-LAUFEN"
cd $W/repo && echo "Pin in der Flake jetzt: $(sed -n 's/.*"rev": "\([0-9a-f]\{7\}\).*/\1/p' .tack/pins.lock.json)"

say "Fertig"
