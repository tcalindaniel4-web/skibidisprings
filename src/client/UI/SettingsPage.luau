--!strict
-- SettingsPage: the settings of the account, drawn inside the lobby dialog. A change works at once (attributes on
-- PlayerGui, read by the camera, Kit and the cards) and is saved a moment later.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Preferences = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Preferences"))
local Kit = require(script.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Theme)

local SettingsPage = {}
SettingsPage.Values = Preferences.Defaults()

local gui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local action = remotes:WaitForChild("SettingsAction") :: RemoteEvent
local shown: Frame? = nil
local place = Vector2.zero
local stamp = 0

local function apply()
	local values = SettingsPage.Values
	gui:SetAttribute("BaseFov", values.Fov)
	gui:SetAttribute("LookSpeed", values.Look / 100)
	gui:SetAttribute("AimSpeed", values.Aim / 100)
	gui:SetAttribute("InvertY", values.InvertY)
	gui:SetAttribute("LeftShoulder", values.LeftShoulder)
	gui:SetAttribute("InterfaceScale", values.Scale / 100)
	gui:SetAttribute("Calm", values.Calm)
	gui:SetAttribute("ShowGuide", values.Guide)
end

function SettingsPage.Set(key: string, value: any)
	local raw = table.clone(SettingsPage.Values)
	raw[key] = value
	SettingsPage.Values = Preferences.Clean(raw)
	apply()
	stamp += 1
	local mine = stamp
	task.delay(0.6, function()
		if stamp == mine then
			action:FireServer(SettingsPage.Values)
		end
	end)
	if shown and shown.Parent then
		SettingsPage.Fill(shown)
	end
end

function SettingsPage.Fill(body: Frame)
	shown = body
	body:ClearAllChildren()
	local list = Kit.make("ScrollingFrame", { Name = "Settings", Size = UDim2.new(1, 0, 1, -50), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.fromOffset(0, #Preferences.List * 60) }, body)
	for index, entry in Preferences.List do
		local value = SettingsPage.Values[entry.Key]
		local row = Kit.make("Frame", { Name = entry.Key, Position = UDim2.fromOffset(0, (index - 1) * 60), Size = UDim2.new(1, -10, 0, 54), BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, list)
		Kit.corner(row, 8)
		Parts.at(row, entry.Name, 16, Theme.Colors.Text, 12, 5, 380, 22)
		Parts.at(row, entry.Text, 12, Theme.Colors.Muted, 12, 27, 380, 18)
		if typeof(value) == "boolean" then
			Parts.button(row, if value then "On" else "Off", value, true, UDim2.fromOffset(140, 36), UDim2.fromOffset(418, 9), function()
				SettingsPage.Set(entry.Key, not value)
			end)
		else
			Parts.button(row, "–", false, value > entry.Min, UDim2.fromOffset(40, 36), UDim2.fromOffset(418, 9), function()
				SettingsPage.Set(entry.Key, value - entry.Step)
			end)
			Parts.at(row, tostring(value), 17, Theme.Colors.Text, 460, 9, 56, 36, Enum.TextXAlignment.Center)
			Parts.button(row, "+", false, value < entry.Max, UDim2.fromOffset(40, 36), UDim2.fromOffset(518, 9), function()
				SettingsPage.Set(entry.Key, value + entry.Step)
			end)
		end
	end
	list.CanvasPosition = place
	list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if list.Parent then
			place = list.CanvasPosition
		end
	end)
	-- only the settings go back; money, items and progress have nothing to do with this button
	Parts.button(body, "Reset settings", false, true, UDim2.fromOffset(180, 38), UDim2.new(0, 0, 1, -40), function()
		SettingsPage.Values = Preferences.Defaults()
		SettingsPage.Set("Guide", true)
	end)
	Parts.button(body, "Replay the first steps", false, true, UDim2.fromOffset(220, 38), UDim2.new(0, 190, 1, -40), function()
		SettingsPage.Set("Guide", true);
		(remotes:WaitForChild("MissionAction") :: RemoteEvent):FireServer("replay")
	end)
end

function SettingsPage.Hide()
	shown = nil
end

function SettingsPage.Mount()
	apply();
	(remotes:WaitForChild("SettingsState") :: RemoteEvent).OnClientEvent:Connect(function(values: any)
		SettingsPage.Values = Preferences.Clean(values)
		apply()
		if shown and shown.Parent then
			SettingsPage.Fill(shown)
		end
	end)
end

return SettingsPage
