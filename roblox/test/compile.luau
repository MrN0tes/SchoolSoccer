-- Compiles every script, so syntax errors show up here instead of in Studio
local fs = require("@lune/fs")
local luau = require("@lune/luau")
for _, f in fs.readDir("src") do
	local ok, err = pcall(luau.compile, fs.readFile("src/" .. f))
	print(if ok then "ok  " else "FAIL", f, if ok then "" else tostring(err))
end
