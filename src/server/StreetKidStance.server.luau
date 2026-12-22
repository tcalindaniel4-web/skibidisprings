-- Cosmetic replication only. This never grants damage protection or changes physics.
local event = Instance.new("RemoteEvent")
event.Name = "StreetKidStance"
local last = {}
event.OnServerEvent:Connect(function(player,mode)
	local c = player.Character
	if not c or not c:GetAttribute("StreetKidV7") then return end
	if mode ~= nil and mode ~= "Crouch" and mode ~= "LowCover" and mode ~= "Cover" and mode ~= "Slide" then return end
	local now = os.clock()
	if mode and now-(last[player] or -1)<0.06 then return end
	last[player] = now
	c:SetAttribute("MotionStance",mode)
	if mode=="Slide" then
		task.delay(0.85,function()
			if c.Parent and c:GetAttribute("MotionStance")=="Slide" and last[player]==now then
				c:SetAttribute("MotionStance",nil)
			end
		end)
	end
end)
game.Players.PlayerRemoving:Connect(function(p) last[p]=nil end)
event.Parent = game:GetService("ReplicatedStorage")
