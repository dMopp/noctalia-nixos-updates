--!nonstrict
-- Tests for when the service checks and measures, with a stand-in for Noctalia
-- and its clock. The service is a script, not a module, so tests/scheduler.sh
-- puts it between the two halves of this file. Run from the repo root:
--   nix shell nixpkgs#luau -c sh tests/scheduler.sh

local docs, files, cfg, mtimes, published = {}, {}, {}, {}, {}
local now = 1000000
local stream, checks, measurements = nil, 0, 0
local measured = nil
local function encode(value)
	table.insert(docs, value)
	return "#" .. #docs
end
local os = { time = function() return now end }
local noctalia = {
	getConfig = function(key) return cfg[key] end,
	pluginDataDir = function() return "/d" end,
	pluginDir = function() return "/p" end,
	expandPath = function(path) return (path:gsub("^~", "/home/u")) end,
	string = { trim = function(s) return s:match("^%s*(.-)%s*$") end },
	fileExists = function(path) return files[path] ~= nil end,
	readFile = function(path) return files[path] end,
	writeFile = function(path, text) files[path] = text end,
	removeFile = function(path) files[path] = nil end,
	fileInfo = function(path) return mtimes[path] and { mtime = mtimes[path] } or nil end,
	json = { encode = encode, decode = function(text) return docs[tonumber(text:sub(2))] end },
	state = {
		set = function(key, value) published[key] = value end,
		get = function(key) return published[key] end,
		watch = function() end,
	},
	tr = function(key) return key end,
	trp = function(key) return key end,
	notify = function() end,
	log = print,
	commandExists = function() return true end,
	runAsync = function() return true end,
	runStream = function(command, onLine)
		if command:find("check.sh", 1, true) then
			checks += 1
			stream = onLine
		elseif command:find("/nix/store", 1, true) then
			measurements += 1
			measured = onLine
		end
		return true
	end,
	getSetting = function() return false end,
	nowMs = function() return now * 1000 end,
	setUpdateInterval = function() end,
	listDir = function() return {} end,
	diskStats = function() return { availableBytes = 1, totalBytes = 2 } end,
}

local function lock(rev)
	return encode({ root = "root", nodes = {
		root = { inputs = { n = "n" } },
		n = { locked = { narHash = rev, rev = rev, lastModified = 1 }, original = { type = "github", owner = "a", repo = "b" } },
	} })
end
local OLD, NEW = lock("old1111"), lock("new2222")
cfg.flake_dir = "/f"
cfg.store_size = false
files["/f/flake.nix"] = ""
files["/f/flake.lock"] = OLD
mtimes["/f/flake.lock"] = 1
mtimes["/nix/store"] = 1

--SERVICE--

local failures = 0
local function expect(name, got, want)
	if got ~= want then
		failures += 1
		print("FAIL " .. name .. ": got " .. tostring(got) .. ", want " .. tostring(want))
	end
end
local function tick(minutes)
	for _ = 1, minutes do
		now += 60
		update()
	end
end
local function start()
	for _ = 1, 2000 do
		if running then
			return
		end
		tick(1)
	end
	error("no check started")
end
local function packages(old, new)
	files["/d/packages-old.json"] = encode({ { n = "x", v = old } })
	files["/d/packages-new.json"] = encode({ { n = "x", v = new } })
end
local function finishCheck(...)
	for _, line in ipairs({ ... }) do
		stream(line)
	end
	stream("done")
end
-- Checks started in the six hours after one that ended with these lines.
local function sixHours(...)
	start()
	finishCheck(...)
	local before = checks
	for _ = 1, 359 do
		tick(1)
		if running then
			finishCheck(...)
		end
	end
	return checks - before
end

files["/d/new.lock"] = OLD
packages("1", "1")
expect("no errors", sixHours(), 0)
expect("refused token alone", sixHours("fail token mode"), 0)
-- After 15, 30, 60 and 120 minutes
expect("lasting failure", sixHours("fail eval-new broken"), 4)
start()
finishCheck()
expect("success resets the failures", result.failures, nil)
expect("first failure after a success", sixHours("fail eval-new broken"), 4)
start()
finishCheck()

-- flake.lock changes while a check runs
start()
files["/d/new.lock"] = NEW
packages("1", "2")
files["/f/flake.lock"] = NEW
mtimes["/f/flake.lock"] = 2
finishCheck()
local before = checks
tick(3)
expect("update during a check", checks - before, 1)
packages("2", "2")
finishCheck()
expect("nothing pending after it", result.count, 0)

-- The estimate goes with the update it was made for
files["/f/flake.lock"] = OLD
mtimes["/f/flake.lock"] = 3
start()
packages("1", "2")
finishCheck()
expect("update pending", result.updatePending, true)
result.estimate = { fetch = 1 }
files["/d/estimate.lock"] = NEW
now += 6 * 3600
start()
finishCheck()
expect("estimate stays for the same lock", result.estimate ~= nil, true)
files["/f/flake.lock"] = NEW
mtimes["/f/flake.lock"] = 4
start()
packages("2", "2")
files["/d/flatpak-updates.tsv"] = "user\torg.a\tstable\t2"
finishCheck()
expect("Flatpak still pending", result.count, 1)
expect("estimate gone after the update", result.estimate, nil)
expect("nothing to estimate", result.updatePending, false)

-- Settings
before = checks
cfg.notify = false
tick(5)
expect("unrelated setting", checks - before, 0)
cfg.check_flatpak = false
tick(1)
expect("setting of the check", checks - before, 1)
finishCheck()
expect("rows of a check turned off", result.flatpak, nil)
tick(5)
expect("only once", checks - before, 1)

-- Store size, off until here
cfg.store_size = true
tick(1)
expect("first measurement", measurements, 1)
measured("done") -- failed, no size
tick(5)
expect("failed measurement waits", measurements, 1)
local function day(minutes)
	for _ = 1, minutes do
		tick(1)
		if running then
			finishCheck()
		end
	end
end
measurements = 0
day(24 * 60)
expect("again after a day", measurements, 1)
measured("1000\t/nix/store")
measured("done")
day(24 * 60 + 5)
expect("unchanged store", measurements, 1)
mtimes["/nix/store"] = 2
tick(1)
expect("changed store after a day", measurements, 2)
measured("2000\t/nix/store")
measured("done")
mtimes["/nix/store"] = 3
day(60 * 5)
expect("changed store within a day", measurements, 2)
files["/d/cleanup.done"] = ""
tick(1)
expect("right after a cleanup", measurements, 3)
expect("mark removed", files["/d/cleanup.done"], nil)

print(failures == 0 and "all tests passed" or (failures .. " failed"))
