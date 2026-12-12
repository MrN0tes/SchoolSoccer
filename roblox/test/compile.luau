-- Compiles every script, so syntax errors show up here instead of in Studio
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local function check(dir)
	for _, f in fs.readDir(dir) do
		local path = dir .. "/" .. f
		if fs.isDir(path) then
			check(path)
		else
			local ok, err = pcall(luau.compile, fs.readFile(path))
			print(if ok then "ok  " else "FAIL", path, if ok then "" else tostring(err))
		end
	end
end
check("src")
