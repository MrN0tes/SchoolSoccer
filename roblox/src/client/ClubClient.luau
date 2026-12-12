-- Your club, as the server last sent it. Changes go to the server, which sends the new club back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = require(ReplicatedStorage:WaitForChild("ClubCore"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ClubRequest = Remotes:WaitForChild("ClubRequest")
local ClubPush = Remotes:WaitForChild("ClubPush")

local Club = {}
Club.Core = Core
Club.view = nil -- { club, pts, saved, uid }
local listeners = {}

function Club.onChange(fn: () -> ())
	table.insert(listeners, fn)
end

local function set(view)
	if type(view) ~= "table" or type(view.club) ~= "table" then return end
	Club.view = view
	for _, fn in listeners do task.spawn(fn) end
end

ClubPush.OnClientEvent:Connect(function(m)
	if type(m) ~= "table" then return end
	set(m.data)
	if type(m.toast) == "string" then Ui.toast(m.toast, m.good) end
end)

-- Ask the server to do something with your club: returns its answer (nil if it couldn't be reached)
function Club.request(action: string, a: any?, b: any?)
	local ok, out = pcall(function() return ClubRequest:InvokeServer(action, a, b) end)
	if not ok or type(out) ~= "table" then
		Ui.toast("Couldn't reach the server. Try again.")
		return nil
	end
	set(out.data)
	if type(out.toast) == "string" then Ui.toast(out.toast, out.good) end
	return out
end

function Club.ready(): boolean
	return Club.view ~= nil
end
function Club.data()
	return Club.view and Club.view.club
end
function Club.pts(): number
	return if Club.view then Club.view.pts else 0
end
function Club.name(): string
	return if Club.view then Club.view.club.name else "My Club"
end
function Club.teamOvr(): number
	return if Club.view then Core.teamOvr(Club.view.club) else 0
end
function Club.lineup()
	return if Club.view then Core.lineup(Club.view.club) else nil
end

-- Change the club on this screen straight away, before the server answers (squad swaps, formation)
function Club.edit(fn: (any) -> ())
	if not Club.view then return end
	fn(Club.view.club)
	for _, f in listeners do task.spawn(f) end
end

task.spawn(function() Club.request("get") end)

return Club
