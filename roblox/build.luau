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

-- Shared by the server and the screen
local rs = game:GetService("ReplicatedStorage")
script("ModuleScript", "SoccerSim", "SoccerSim.luau", rs)
script("ModuleScript", "ClubCore", "ClubCore.luau", rs)
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = rs
for _, r in { { "RemoteFunction", "ClubRequest" }, { "RemoteEvent", "ClubPush" }, { "RemoteEvent", "Room" }, { "UnreliableRemoteEvent", "RoomInput" }, { "UnreliableRemoteEvent", "RoomSnap" } } do
	local o = Instance.new(r[1])
	o.Name = r[2]
	o.Parent = remotes
end

-- The screen: one LocalScript with its parts as ModuleScripts inside it
local starterPlayer = game:GetService("StarterPlayer")
local sps = Instance.new("StarterPlayerScripts")
sps.Parent = starterPlayer
local client = script("LocalScript", "SchoolSoccerClient", "client/SchoolSoccerClient.client.luau", sps)
for _, m in { "Ui", "Cards", "ClubClient", "ClubScreen", "MarketScreen", "PackScene" } do
	script("ModuleScript", m, "client/" .. m .. ".luau", client)
end

-- The server: clubs and the Market, online rooms
local sss = game:GetService("ServerScriptService")
script("Script", "NoCharacters", "NoCharacters.server.luau", sss)
script("Script", "ClubServer", "ClubServer.server.luau", sss)
script("Script", "RoomServer", "RoomServer.server.luau", sss)

game:GetService("Workspace")
game:GetService("Lighting")
game:GetService("StarterGui")

fs.writeFile("SchoolSoccer.rbxlx", roblox.serializePlace(game, true))
print("wrote SchoolSoccer.rbxlx", #fs.readFile("SchoolSoccer.rbxlx"), "bytes")

-- Read it back to check it opens
local back = roblox.deserializePlace(fs.readFile("SchoolSoccer.rbxlx"))
for _, d in back:GetDescendants() do
	if d:IsA("LuaSourceContainer") or d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d.ClassName == "UnreliableRemoteEvent" then
		print(" ", d:GetFullName(), d.ClassName, if d:IsA("LuaSourceContainer") then #d.Source .. " chars" else "")
	end
end
print("  CharacterAutoLoads =", back:GetService("Players").CharacterAutoLoads)
