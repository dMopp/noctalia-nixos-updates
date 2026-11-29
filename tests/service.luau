--!nonstrict
-- Tests for the command the Update button starts with `terminal` set, run from
-- the repo root:
--   nix shell nixpkgs#luau -c luau tests/service.luau

local diff = require("../nixos-updates/lib/diff")

local failed = 0
local function check(name, got, want)
	if got ~= want then
		failed += 1
		print("FAIL " .. name .. ": got " .. tostring(got) .. ", want " .. tostring(want))
	end
end

check("kitty class",
	diff.terminalCommand("kitty --class nixos-updates -e", "nrs --update"),
	"systemd-run --user --scope --collect --quiet kitty --class nixos-updates -e sh -lc 'nrs --update'")

-- All of it in the terminal, not `a` in it and `b` in the shell around it
check("&& stays inside the argument",
	diff.terminalCommand("alacritty -e", "nix flake update && sudo nixos-rebuild switch"),
	"systemd-run --user --scope --collect --quiet alacritty -e sh -lc 'nix flake update && sudo nixos-rebuild switch'")

check("single quotes in the update command",
	diff.terminalCommand("kitty -e", "sudo nixos-rebuild switch --flake '/etc/nixos#myconfig'"),
	"systemd-run --user --scope --collect --quiet kitty -e sh -lc 'sudo nixos-rebuild switch --flake '\\''/etc/nixos#myconfig'\\'''")

check("prefix keeps its own quoting",
	diff.terminalCommand("'/path/to/my terminal' --class test", "true"),
	"systemd-run --user --scope --collect --quiet '/path/to/my terminal' --class test sh -lc 'true'")

-- The update command runs in the flake directory only with tack pins.
check("update without tack", diff.updateCommand("nrs --update", "/etc/nixos", false), "nrs --update")
check("update with tack", diff.updateCommand("tack update && sudo nixos-rebuild switch", "/etc/nixos", true),
	"cd '/etc/nixos' || exit 1\ntack update && sudo nixos-rebuild switch")
check("update with tack, odd directory", diff.updateCommand("tack update", "/home/a/it's here", true),
	"cd '/home/a/it'\\''s here' || exit 1\ntack update")
check("update without flake", diff.updateCommand("flatpak update", "", true), "flatpak update")
check("update in terminal", diff.terminalCommand("kitty -e", diff.updateCommand("tack update", "/etc/nixos", true)),
	"systemd-run --user --scope --collect --quiet kitty -e sh -lc 'cd '\\''/etc/nixos'\\'' || exit 1\ntack update'")

print(failed == 0 and "all tests passed" or (tostring(failed) .. " failed"))
