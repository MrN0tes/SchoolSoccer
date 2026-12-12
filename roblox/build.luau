-- Builds SchoolSoccer.rbxlx: open it in Roblox Studio
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Instance = roblox.Instance

local game = Instance.new("DataModel")
local function script(class, name, file, parent)
	local s = Instance.new(class)
	s.Name = name
	s.Source = fs.readFile("src/" .. file)
	s.Parent = parent
	return s
end

local players = game:GetService("Players")
players.CharacterAutoLoads = false

local rs = game:GetService("ReplicatedStorage")
script("ModuleScript", "SoccerSim", "SoccerSim.luau", rs)

local starterPlayer = game:GetService("StarterPlayer")
local sps = Instance.new("StarterPlayerScripts")
sps.Parent = starterPlayer
script("LocalScript", "SchoolSoccerClient", "SchoolSoccerClient.client.luau", sps)

local sss = game:GetService("ServerScriptService")
script("Script", "NoCharacters", "NoCharacters.server.luau", sss)

local ws = game:GetService("Workspace")
local lighting = game:GetService("Lighting")
game:GetService("StarterGui")

fs.writeFile("SchoolSoccer.rbxlx", roblox.serializePlace(game, true))
print("wrote SchoolSoccer.rbxlx", #fs.readFile("SchoolSoccer.rbxlx"), "bytes")

-- Read it back to check it opens
local back = roblox.deserializePlace(fs.readFile("SchoolSoccer.rbxlx"))
for _, d in back:GetDescendants() do
	if d:IsA("LuaSourceContainer") then print(" ", d:GetFullName(), d.ClassName, #d.Source, "chars") end
end
print("  CharacterAutoLoads =", back:GetService("Players").CharacterAutoLoads)
