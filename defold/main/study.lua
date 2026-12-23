-- The bench's output lines (STUDY_...). A release build of Defold prints nothing, so on Android every line goes to
--  1. logcat, tag STUDY: one shell child started at launch reads lines from a pipe and calls Android's `log` tool;
--  2. a file in the app's external files folder: /sdcard/Android/data/<package>/files/study.log (new at each launch).
-- On the desktop the file is $STUDY_LOG; print() shows the lines in debug builds.
local M = {}

local info = sys.get_sys_info()
M.android = info.system_name == "Android"
M.web = info.system_name == "HTML5"
M.path = os.getenv and os.getenv("STUDY_LOG") or nil
if M.path == "" then M.path = nil end
M.logcat = "off"

local file, pipe

function M.open()
	if M.android then
		local dir = "/sdcard/Android/data/" .. sys.get_config_string("android.package") .. "/files"
		M.path = dir .. "/study.log"
		if io.popen then
			local ok, p = pcall(io.popen, "mkdir -p " .. dir .. "; while IFS= read -r l; do log -t STUDY \"$l\"; done", "w")
			if ok and p then
				pipe = p
				M.logcat = "pipe to /system/bin/log"
			end
		end
	end
end

function M.line(text)
	print(text)
	if M.web and html5 then html5.run("console.log(" .. string.format("%q", text) .. ")") end
	if pipe then pcall(function() pipe:write(text, "\n"); pipe:flush() end) end
	if M.path then
		if not file then file = io.open(M.path, "w") end
		if file then file:write(text, "\n"); file:flush() end
	end
end

-- cuts text into pieces of at most `size` bytes that neither start nor end with a space (loggers trim lines)
local function pieces(text, size)
	local out, i = {}, 1
	while i <= #text do
		local j = math.min(#text, i + size - 1)
		while j < #text and j > i and (string.sub(text, j, j) == " " or string.sub(text, j + 1, j + 1) == " ") do j = j - 1 end
		out[#out + 1] = string.sub(text, i, j)
		i = j + 1
	end
	return out
end

function M.result(minute, json_text)
	local p = pieces(json_text, 800)
	for i, s in ipairs(p) do M.line(string.format("STUDY_RESULT %d %d/%d %s", minute, i, #p, s)) end
end

function M.error(text)
	text = string.gsub(tostring(text), "\n", " | ")
	for _, s in ipairs(pieces(text, 800)) do M.line("STUDY_ERROR " .. s) end
end

-- JSON in the given key order: encode({ {"key", value}, ... }); a nested list of pairs is an object,
-- { array = {...} } is an array
local function encode(v)
	if type(v) == "table" then
		local t = {}
		if v.array then
			for i, x in ipairs(v.array) do t[i] = encode(x) end
			return "[" .. table.concat(t, ",") .. "]"
		end
		for i, kv in ipairs(v) do t[i] = json.encode(kv[1]) .. ":" .. encode(kv[2]) end
		return "{" .. table.concat(t, ",") .. "}"
	elseif type(v) == "number" then
		return v % 1 == 0 and string.format("%d", v) or string.format("%.2f", v)
	end
	return json.encode(v)
end
M.encode = encode

return M
