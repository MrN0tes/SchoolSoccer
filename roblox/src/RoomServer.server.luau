-- School Soccer: online 1v1 and 2v2. The host gets a 5-character code to send to friends, like the
-- browser game. The server runs the match and sends everyone snapshots; each player's screen draws them
-- and sends back their controls. A code from another server takes you to that server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local TeleportService = game:GetService("TeleportService")

local Sim = require(ReplicatedStorage:WaitForChild("SoccerSim"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Room = Remotes:WaitForChild("Room")
local RoomInput = Remotes:WaitForChild("RoomInput")
local RoomSnap = Remotes:WaitForChild("RoomSnap")

local CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local CODE_LIFE = 3 * 3600

local codes = nil -- code -> server, so a friend in another server can find your game
do
	local ok, m = pcall(function() return MemoryStoreService:GetHashMap("SchoolSoccerRooms_v1") end)
	if ok then codes = m end
end

-- rooms[code] = { code, size, people = { { player, sid, team } }, match, nextSid, ticks }
local rooms = {}
local roomOf: { [Player]: any } = {}
local pendingJoin: { [Player]: string } = {}

local function makeCode(): string
	local t = {}
	for i = 1, 5 do
		local n = math.random(1, #CODE_CHARS)
		t[i] = string.sub(CODE_CHARS, n, n)
	end
	return table.concat(t)
end

local function send(player: Player, m)
	if player.Parent then Room:FireClient(player, m) end
end
local function broadcast(room, m)
	for _, h in room.people do send(h.player, m) end
end
local function personOf(room, player: Player)
	for _, h in room.people do
		if h.player == player then return h end
	end
	return nil
end
local function teamCount(room, team: string): number
	local n = 0
	for _, h in room.people do
		if h.team == team then n += 1 end
	end
	return n
end

local function lobbyChanged(room)
	local people = {}
	for _, h in room.people do
		table.insert(people, { sid = h.sid, team = h.team, name = h.player.DisplayName })
	end
	broadcast(room, { t = "lobby", people = people, code = room.code, size = room.size })
end

local function closeRoom(room)
	rooms[room.code] = nil
	for _, h in room.people do
		if roomOf[h.player] == room then roomOf[h.player] = nil end
	end
	if codes then task.spawn(pcall, function() codes:RemoveAsync(room.code) end) end
end

local function startMatch(room)
	room.match = room.match or Sim.new()
	local people = {}
	for _, h in room.people do table.insert(people, { sid = h.sid, team = h.team }) end
	room.match:startOnline(people)
	room.ticks = 0
	for _, h in room.people do
		send(h.player, { t = "start", sid = h.sid, size = room.size, team = h.team })
	end
	if codes then task.spawn(pcall, function() codes:RemoveAsync(room.code) end) end
end

-- Someone left: the match goes on with the computer in their place, unless nobody else is left
local function leave(player: Player, why: string?)
	local room = roomOf[player]
	pendingJoin[player] = nil
	if not room then return end
	roomOf[player] = nil
	local h = personOf(room, player)
	if not h then return end
	table.remove(room.people, table.find(room.people, h))
	if room.match then
		for i, q in room.match.people do
			if q.sid == h.sid then table.remove(room.match.people, i); break end
		end
	end
	local size = room.size
	if h.sid == 0 or #room.people == 0 then
		-- The host left, or nobody's left to play
		local text = if h.sid == 0 then (if size == 2 then "Your friend left the game." else "The host left the game.")
			else (if size == 4 then "Everyone left the game." else "Your friend left the game.")
		for _, q in room.people do send(q.player, { t = "closed", text = text }) end
		closeRoom(room)
		return
	end
	if room.match then
		if #room.people == 1 and room.people[1].sid == 0 then
			-- The host is alone now
			send(room.people[1].player, { t = "closed", text = if size == 4 then "Everyone left the game." else "Your friend left the game." })
			closeRoom(room)
			return
		end
		broadcast(room, { t = "note", text = `{player.DisplayName} left. The computer takes over their player.` })
	else
		lobbyChanged(room)
	end
end

local function host(player: Player, size: number)
	leave(player)
	local code
	for _ = 1, 20 do
		code = makeCode()
		local taken = rooms[code] ~= nil
		if not taken and codes then
			local ok, v = pcall(function() return codes:GetAsync(code) end)
			taken = ok and v ~= nil
		end
		if not taken then break end
	end
	local room = { code = code, size = size, people = { { player = player, sid = 0, team = "home" } }, match = nil, nextSid = 1, ticks = 0 }
	rooms[code] = room
	roomOf[player] = room
	if codes then
		task.spawn(pcall, function()
			codes:SetAsync(code, { job = game.JobId, place = game.PlaceId }, CODE_LIFE)
		end)
	end
	send(player, { t = "hosted", code = code, size = size })
	if size == 4 then lobbyChanged(room) end
end

local function join(player: Player, code: any)
	if type(code) ~= "string" then return end
	code = string.upper(string.gsub(code, "[^%w]", ""))
	if #code < 5 then
		send(player, { t = "error", text = "Enter the 5-character code your friend sent you." })
		return
	end
	local room = rooms[code]
	if room and personOf(room, player) then return end
	if not room then
		-- Not in this server: maybe your friend is in another one
		local where = nil
		if codes then
			local ok, v = pcall(function() return codes:GetAsync(code) end)
			if ok then where = v end
		end
		if type(where) == "table" and where.job ~= game.JobId then
			send(player, { t = "status", text = "That game is in another server. Taking you there…" })
			local ok = pcall(function()
				local opts = Instance.new("TeleportOptions")
				opts.ServerInstanceId = where.job
				opts:SetTeleportData({ join = code })
				TeleportService:TeleportAsync(where.place, { player }, opts)
			end)
			if not ok then send(player, { t = "error", text = "Couldn't connect to that game. Check the code and try again." }) end
			return
		end
		send(player, { t = "error", text = "No game found with that code. Check it and try again." })
		return
	end
	if room.match or #room.people >= room.size then
		send(player, { t = "error", text = if room.match then "That game has already started." else "That game is full." })
		return
	end
	leave(player)
	local team = if room.size == 2 then "away" elseif teamCount(room, "home") <= teamCount(room, "away") then "home" else "away"
	local h = { player = player, sid = room.nextSid, team = team }
	room.nextSid += 1
	table.insert(room.people, h)
	roomOf[player] = room
	send(player, { t = "welcome", sid = h.sid, size = room.size, code = room.code })
	if room.size == 2 then
		startMatch(room) -- 1v1: the match starts straight away
	else
		lobbyChanged(room)
	end
end

local function switchTeam(room, h)
	local to = Sim.other(h.team)
	if teamCount(room, to) >= 2 then return end -- that team is full
	h.team = to
	lobbyChanged(room)
end

Room.OnServerEvent:Connect(function(player: Player, m: any)
	if type(m) ~= "table" then return end
	local t = m.t
	if t == "ready" then
		local code = pendingJoin[player]
		pendingJoin[player] = nil
		if code then join(player, code) end
		return
	elseif t == "host" then
		host(player, if m.size == 4 then 4 else 2)
		return
	elseif t == "join" then
		join(player, m.code)
		return
	elseif t == "leave" then
		leave(player)
		return
	end
	local room = roomOf[player]
	if not room then return end
	local h = personOf(room, player)
	if not h then return end
	local match = room.match
	if t == "team" and not match then
		switchTeam(room, h)
	elseif t == "start" and h.sid == 0 and not match and #room.people > 1 then
		startMatch(room)
	elseif t == "skip" and match then
		match:requestSkip()
	elseif t == "again" and match and match.state == "over" then
		startMatch(room)
	elseif t == "ev" and match then
		for _, q in match.people do
			if q.sid == h.sid then
				if type(m.sh) == "number" then q.inp.shoot = true; q.inp.shootCharge = Sim.clamp(m.sh, 0, 1) end
				if m.pa then q.inp.pass = true end
				if m.sw then q.inp.switch = true end
			end
		end
	end
end)

-- Movement, about 60 times a second. Numbered, so an old one arriving late is ignored.
RoomInput.OnServerEvent:Connect(function(player: Player, b: any)
	local room = roomOf[player]
	if not room or not room.match then return end
	local h = personOf(room, player)
	local q, x, y, sprint = Sim.unpackInput(b)
	if not h or not q then return end
	for _, p in room.match.people do
		if p.sid == h.sid and q >= (p.seq or 0) then
			p.seq = q
			p.inp.x, p.inp.y, p.inp.sprint = x, y, sprint
		end
	end
end)

-- Every match in this server: 60 steps a second, about 30 snapshots a second
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += math.min(0.25, math.max(0, dt))
	local n = 0
	while acc >= 1 / 60 and n < 20 do
		n += 1
		for _, room in rooms do
			local match = room.match
			if match then
				match:step(nil)
				table.clear(match.events)
				room.ticks += 1
				local every = if match.state == "over" then 20 else 2
				if room.ticks % every == 0 then
					local snap = match:snapshot()
					for _, h in room.people do
						if h.player.Parent then RoomSnap:FireClient(h.player, snap) end
					end
				end
			end
		end
		acc -= 1 / 60
	end
	if acc > 1 / 60 then acc = 0 end
end)

Players.PlayerAdded:Connect(function(player)
	-- Arrived from another server to join a friend's game
	local ok, data = pcall(function() return player:GetJoinData() end)
	local td = ok and type(data) == "table" and data.TeleportData
	if type(td) == "table" and type(td.join) == "string" then pendingJoin[player] = td.join end
end)
Players.PlayerRemoving:Connect(function(player)
	leave(player)
	pendingJoin[player] = nil
end)
