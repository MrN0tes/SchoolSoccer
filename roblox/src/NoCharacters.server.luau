-- School Soccer is a 2D game on the screen: nobody needs a character walking around the 3D world
local Players = game:GetService("Players")
Players.CharacterAutoLoads = false
for _, p in Players:GetPlayers() do
	if p.Character then p.Character:Destroy() end
end
