--!nonstrict
-- Tests for the pure comparisons, run from the repo root:
--   nix shell nixpkgs#luau -c luau tests/diff.luau

local diff = require("../nixos-updates/lib/diff")

local failed = 0
local function check(name, got, want)
	if got ~= want then
		failed += 1
		print("FAIL " .. name .. ": got " .. tostring(got) .. ", want " .. tostring(want))
	end
end

-- safeUrl
for _, url in ipairs({
	"https://github.com/cli/cli/releases/tag/v2.103.2",
	"https://downloads.isc.org/isc/bind9/cur/9.20/doc/arm/html/notes.html#notes-for-bind-9-20-30",
	"https://github.com/brave/brave-browser/blob/master/CHANGELOG_DESKTOP.md#19860",
	"https://gitlab.freedesktop.org/upower/upower/-/blob/v1.91.5/NEWS",
	"http://example.org",
	"https://host:8443/x",
	"https://host:8443",
	"https://example.org?a=1&b=2",
	"https://mastodon.social/@user",
	"https://example.org/a%20b",
}) do
	check("allow " .. url, diff.safeUrl(url), url)
end
for _, url in ipairs({
	"file:///etc/passwd",
	"/home/x/evil.desktop",
	"--help",
	"-x",
	"javascript:alert(1)",
	"https://",
	"https://a b",
	"https://a.org/b c",
	"https://github.com@evil.org/",
	"https://user:pw@evil.org/",
	"https://a.org:evil",
	"https://-a.org/",
	"https://a.org/$(id)",
	"https://a.org/`id`",
	"https://a.org/;id",
	"https://a.org/'x",
	'https://a.org/"x',
	"https://a.org/x\ny",
	"https://a.org/|x",
	"https://a.org/<x>",
	"https://a.org/\\x",
	"HTTPS://a.org",
	"https://a.org/" .. string.rep("x", 2100),
	"",
}) do
	check("deny " .. url, diff.safeUrl(url), nil)
end
check("deny non-string", diff.safeUrl(5), nil)
check("deny nil", diff.safeUrl(nil), nil)

-- packages
local rows = diff.packages(
	{ { n = "gh", v = "1", c = "", h = "" }, { n = "gone", v = "1", c = "", h = "https://github.com/o/gone" }, { n = "same", v = "1" } },
	{ { n = "gh", v = "2", c = "https://x.org/r", h = "" }, { n = "fresh", v = "3", c = "file:///etc/passwd", h = "" }, { n = "same", v = "1" } }
)
check("packages count", #rows, 3)
check("added", rows[1].name .. rows[1].kind .. rows[1].new, "freshadded3")
check("unsafe changelog gets no link", rows[1].changes, nil)
check("changed", rows[2].name .. rows[2].kind .. rows[2].old .. rows[2].new, "ghchanged12")
check("changed link", rows[2].changes, "https://x.org/r")
check("removed", rows[3].name .. rows[3].kind, "goneremoved")
check("releases fallback", rows[3].changes, "https://github.com/o/gone/releases")
check("releases kind", rows[3].changesKind, "releases")

-- several versions of one name
rows = diff.packages({ { n = "fuse", v = "2.9.9" }, { n = "fuse", v = "3.18.2" } }, { { n = "fuse", v = "3.18.2" } })
check("multi version", rows[1].old .. ">" .. rows[1].new, "2.9.9, 3.18.2>3.18.2")

-- inputs
local function lock(nodes)
	return { root = "root", version = 7, nodes = nodes }
end
local old = lock({
	root = { inputs = { a = "a", ignored = "i", follows = { "a" }, tar = "t", private = "p", self = "s" } },
	a = { locked = { narHash = "h1", rev = "aaaaaaaaaa", lastModified = 100 }, original = { type = "github", owner = "o", repo = "r", ref = "main" } },
	i = { locked = { narHash = "h1", rev = "iiiiiiiiii" }, original = { type = "github", owner = "o", repo = "i" } },
	t = { locked = { narHash = "h1", url = "https://releases.nixos.org/nixos/unstable/nixos-1.a/nixexprs.tar.zst" }, original = { type = "tarball", url = "https://channels.nixos.org/x" } },
	p = { locked = { narHash = "h1", rev = "pppppppppp" }, original = { type = "git", url = "https://token123@git.example.org/r.git" } },
	s = { locked = { narHash = "h1", rev = "ssssssssss" }, original = { type = "github", owner = "o", repo = "s", host = "git.example.org" } },
})
local new = lock({
	root = { inputs = { a = "a", ignored = "i", follows = { "a" }, tar = "t", private = "p", self = "s" } },
	a = { locked = { narHash = "h2", rev = "bbbbbbbbbb", lastModified = 200 }, original = { type = "github", owner = "o", repo = "r", ref = "main" } },
	i = { locked = { narHash = "h2", rev = "jjjjjjjjjj" }, original = { type = "github", owner = "o", repo = "i" } },
	t = { locked = { narHash = "h2", url = "https://releases.nixos.org/nixos/unstable/nixos-2.b/nixexprs.tar.zst" }, original = { type = "tarball", url = "https://channels.nixos.org/x" } },
	p = { locked = { narHash = "h2", rev = "qqqqqqqqqq" }, original = { type = "git", url = "https://token123@git.example.org/r.git" } },
	s = { locked = { narHash = "h2", rev = "tttttttttt" }, original = { type = "github", owner = "o", repo = "s", host = "git.example.org" } },
})
local inputs = diff.inputs(old, new, { "ignored" })
local byName = {}
for _, row in ipairs(inputs) do
	byName[row.name] = row
end
check("input count (ignored, follows out)", #inputs, 4)
check("input revs", byName.a.oldRev .. ">" .. byName.a.newRev, "aaaaaaa>bbbbbbb")
check("input source", byName.a.source, "github:o/r/main")
check("input compare", byName.a.url, "https://github.com/o/r/compare/aaaaaaaaaa...bbbbbbbbbb")
check("tarball release name", byName.tar.newRev, "nixos-2.b")
check("tarball no compare", byName.tar.url, nil)
check("credentials stripped", byName.private.source, "https://git.example.org/r.git")
check("self-hosted compare", byName.self.url, "https://git.example.org/o/s/compare/ssssssssss...tttttttttt")
local hostile = lock({
	root = { inputs = { x = "x" } },
	x = { locked = { narHash = "h2", rev = "b;id" }, original = { type = "github", owner = "o$(id)", repo = "r" } },
})
local baseline = lock({
	root = { inputs = { x = "x" } },
	x = { locked = { narHash = "h1", rev = "a" }, original = { type = "github", owner = "o", repo = "r" } },
})
check("hostile lock gets no link", diff.inputs(baseline, hostile, {})[1].url, nil)
check("no lock", diff.inputs(nil, new, {}), nil)
check("same lock", #diff.inputs(old, old, {}), 0)

-- flatpak
local installed = "system\tcom.bambulab.BambuStudio\tstable\t2.8\tBambu Studio\tflathub\n"
	.. "system\torg.gnome.Platform\t50\t\tGNOME Platform\tflathub\n"
	.. "user\tcom.other.App\tstable\t1\tOther\tcustom\n"
local updates = "system\tcom.bambulab.BambuStudio\tstable\t2.9\n"
	.. "system\torg.gnome.Platform\t50\t\n"
	.. "user\tcom.other.App\tstable\t2\n"
	.. "system\tcom.unknown.App\tstable\t3\n"
rows = diff.flatpak(installed, updates)
byName = {}
for _, row in ipairs(rows) do
	byName[row.app] = row
end
check("flatpak count", #rows, 4)
check("flatpak name", byName["com.bambulab.BambuStudio"].name, "Bambu Studio")
check("flatpak versions", byName["com.bambulab.BambuStudio"].old .. ">" .. byName["com.bambulab.BambuStudio"].new, "2.8>2.9")
check("flathub link", byName["com.bambulab.BambuStudio"].changes, "https://flathub.org/apps/com.bambulab.BambuStudio")
check("runtime no link", byName["org.gnome.Platform"].changes, nil)
check("runtime no version", byName["org.gnome.Platform"].new, "")
check("other remote no link", byName["com.other.App"].changes, nil)
check("not in list falls back to id", byName["com.unknown.App"].name, "com.unknown.App")
check("flatpak empty", #diff.flatpak("", ""), 0)

-- credentials in an input URL stay out of what is shown
local function tarball(url, hash)
	return { root = "root", nodes = {
		root = { inputs = { t = "t" } },
		t = { locked = { type = "tarball", url = url, narHash = hash }, original = { type = "tarball", url = "https://u:SECRET@host.example/x.tar.gz?token=SECRET" } },
	} }
end
local secret = diff.inputs(tarball("https://u:SECRET@host.example/a.tar.gz", "1"), tarball("https://u:SECRET@host.example/b.tar.gz", "2"), {})[1]
check("no credentials in old rev", secret.oldRev:find("SECRET"), nil)
check("no credentials in new rev", secret.newRev:find("SECRET"), nil)
check("no credentials in source", secret.source, "https://host.example/x.tar.gz")
local release = diff.inputs(tarball("https://r.example/nixos/25.05/nixos-25.05.1/nixexprs.tar.xz", "1"), tarball("https://r.example/nixos/25.05/nixos-25.05.2/nixexprs.tar.xz", "2"), {})[1]
check("release name stays", release.newRev, "nixos-25.05.2")
-- pendingCount: a list is absent while its check is off or unavailable
check("pending all", diff.pendingCount({ packages = { 1, 2 }, flatpak = { 1 }, inputs = { 1 } }), 4)
check("pending without packages", diff.pendingCount({ flatpak = { 1 }, inputs = { 1, 2 } }), 3)
check("pending without flatpak", diff.pendingCount({ packages = {}, inputs = { 1 } }), 1)
check("pending only inputs", diff.pendingCount({ inputs = { 1 } }), 1)
check("pending nothing", diff.pendingCount({}), 0)

-- dry run
local e = diff.dryRun("these 19 derivations will be built:\n  /nix/store/a.drv\nthese 1877 paths will be fetched (1.21 GiB download, 4.50 GiB unpacked):\n  /nix/store/b\n")
check("dry build", e.build, 19)
check("dry fetch", e.fetch, 1877)
check("dry download", e.download, "1.21 GiB")
check("dry unpacked", e.unpacked, "4.50 GiB")
e = diff.dryRun("this derivation will be built:\n  /nix/store/a.drv\nthis path will be fetched (74.2 KiB download, 273.0 KiB unpacked):\n")
check("dry singular", e.build .. "/" .. e.fetch .. "/" .. e.download, "1/1/74.2 KiB")
check("dry nothing to do", diff.dryRun("") , nil)
e = diff.dryRun("warning: Git tree is dirty\n")
check("dry up to date", e.build + e.fetch, 0)
check("dry unknown format", diff.dryRun("these many things will be done\n"), nil)
e = diff.dryRun("these 2 paths will be fetched (1 GiB; rm -rf download, x unpacked):\n")
check("dry odd size dropped", e and e.download, "")

-- reboot
check("no reboot", diff.reboot({ "a", "a", "b", "b", "c", "c" }), nil)
local r = diff.reboot({ "/nix/store/x-linux-7.3.1/bzImage", "/nix/store/y-linux-7.3.2/bzImage", "i", "j", "m", "n" })
check("reboot kernels", r.running .. ">" .. r.installed, "7.3.1>7.3.2")
r = diff.reboot({ "k", "k", "/nix/store/i1-initrd", "/nix/store/i2-initrd", "m", "m" })
check("reboot initrd only", r.running .. "|" .. r.installed, "|")
check("reboot bad input", diff.reboot({ "a" }), nil)

-- concat
check("concat", #diff.concat({ 1, 2 }, { 3 }), 3)
check("concat missing", #diff.concat(nil, { 3 }), 1)

-- tack pins (.tack/pins.lock.json)
local oldPins = {
	["$declared"] = {
		nixpkgs = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.xz",
		tool = "github:o/tool/release-1",
		lab = "gitlab:g/lab",
		frozen = "github:o/frozen",
		root = "github:o/root",
	},
	nixpkgs = { type = "tarball", url = "https://releases.nixos.org/nixos/unstable/nixos-26.11pre1.aaaaaaa/nixexprs.tar.xz", rev = "aaaaaaaaaa", narHash = "h1", lastModified = 100 },
	tool = { type = "github", owner = "o", repo = "tool", rev = "1111111111", narHash = "h1", lastModified = 100 },
	lab = { type = "gitlab", owner = "g", repo = "lab", host = "git.example.org", rev = "3333333333", narHash = "h1" },
	frozen = { type = "github", owner = "o", repo = "frozen", rev = "5555555555", narHash = "h1" },
	root = { type = "github", owner = "o", repo = "root", rev = "7777777777", narHash = "h1" },
}
local newPins = {
	["$declared"] = oldPins["$declared"],
	nixpkgs = { type = "tarball", url = "https://releases.nixos.org/nixos/unstable/nixos-26.11pre2.bbbbbbb/nixexprs.tar.xz", rev = "bbbbbbbbbb", narHash = "h2", lastModified = 200 },
	tool = { type = "github", owner = "o", repo = "tool", rev = "2222222222", narHash = "h2", lastModified = 200 },
	lab = { type = "gitlab", owner = "g", repo = "lab", host = "git.example.org", rev = "4444444444", narHash = "h2" },
	frozen = oldPins.frozen,
	root = { type = "github", owner = "o", repo = "root", rev = "8888888888", narHash = "h2" },
}
local function rowsByName(rows)
	local out = {}
	for _, row in ipairs(rows or {}) do
		out[row.name] = row
	end
	return out
end
local pinRows = diff.pins(oldPins, newPins, { "lab" })
byName = rowsByName(pinRows)
check("pin count (unchanged and ignored out)", #pinRows, 3)
check("pin marked", byName.tool.tack, true)
check("pin source with ref", byName.tool.source, "tack · github:o/tool/release-1")
check("pin revs", byName.tool.oldRev .. ">" .. byName.tool.newRev, "1111111>2222222")
check("pin dates", byName.tool.oldDate .. ">" .. byName.tool.newDate, "100>200")
check("pin compare", byName.tool.url, "https://github.com/o/tool/compare/1111111111...2222222222")
check("pin tarball source", byName.nixpkgs.source, "tack · https://channels.nixos.org/nixos-unstable/nixexprs.tar.xz")
check("pin tarball rev", byName.nixpkgs.newRev, "bbbbbbb")
check("pin tarball no compare", byName.nixpkgs.url, nil)
check("pin named root", byName.root ~= nil and byName.root.newRev, "8888888")
check("pin self-hosted compare", rowsByName(diff.pins(oldPins, newPins, {})).lab.url,
	"https://git.example.org/g/lab/-/compare/3333333333...4444444444")
check("pins without lock", diff.pins(nil, newPins, {}), nil)
check("pins odd entries", #diff.pins({ x = "y", ["$declared"] = 1 }, { x = {} }, {}), 0)
local mixed = diff.mergeInputs({ { name = "nixpkgs" }, { name = "b" } }, { { name = "nixpkgs", tack = true }, { name = "a", tack = true } })
check("merge order", mixed[1].name .. " " .. mixed[2].name .. " " .. mixed[3].name .. " " .. mixed[4].name, "a b nixpkgs nixpkgs")
check("merge flake input before pin", tostring(mixed[3].tack) .. ">" .. tostring(mixed[4].tack), "nil>true")
check("merge one side", #diff.mergeInputs(nil, { { name = "a", tack = true } }), 1)
check("merge none", diff.mergeInputs(nil, nil), nil)
check("kind tack", #diff.inputsOfKind(mixed, true), 2)
check("kind flake", #diff.inputsOfKind(mixed, false), 2)
check("kind without rows", diff.inputsOfKind(nil, true), nil)

-- store facts
check("closure size", diff.closureSize("/nix/store/abc-nixos-system-host-26.05\t  25696120312\n"), 25696120312)
check("closure size, nothing", diff.closureSize(""), nil)
check("closure size, error", diff.closureSize("error: path '/run/current-system' is not valid"), nil)
check("generation", diff.generation("system-212-link\n"), 212)
check("generation, home manager", diff.generation("home-manager-267-link"), 267)
check("generation, absolute", diff.generation("/nix/var/nix/profiles/system-7-link"), 7)
check("generation, store path", diff.generation("/nix/store/abc-nixos-system"), nil)
check("du total", diff.duSize("118681122946\t/nix/store"), 118681122946)
check("du other line", diff.duSize("du: cannot read directory"), nil)
check("du done", diff.duSize("done"), nil)

print(failed == 0 and "all tests passed" or (tostring(failed) .. " failed"))
