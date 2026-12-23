--!strict
-- GuideCard: the first steps of a new player, one at a time, at the right edge. It makes room for a contract, a heist or
-- a patrol. "Skip" ends it; the settings page starts it again.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Theme)

local GuideCard = {}

function GuideCard.Mount(gui: ScreenGui)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local playerGui = gui.Parent :: Instance
	local card = Parts.panel(gui, "GuideCard", Vector2.new(270, 118), Vector2.new(1, 0), UDim2.new(1, -18, 0, 250), Theme.Colors.Cyan)
	local title = Parts.at(card, "", 13, Theme.Colors.Cyan, 14, 8, 180, 18)
	local name = Parts.at(card, "", 16, Theme.Colors.Text, 14, 28, 242, 20)
	local words = Parts.at(card, "", 13, Theme.Colors.Muted, 14, 50, 242, 60)
	words.TextYAlignment = Enum.TextYAlignment.Top
	Parts.button(card, "Skip", false, true, UDim2.fromOffset(54, 24), UDim2.fromOffset(204, 6), function()
		(remotes:WaitForChild("MissionAction") :: RemoteEvent):FireServer("skip")
	end)
	local step: number? = nil
	local others: { GuiObject } = {}
	local function refresh()
		local free = step ~= nil and playerGui:GetAttribute("ShowGuide") ~= false
		for _, other in others do
			free = free and not other.Visible
		end
		card.Visible = free
	end
	for _, id in { "JobCard", "HeistCard", "DutyCard", "IncidentCard" } do
		local other = gui:FindFirstChild(id)
		if other then
			table.insert(others, other :: GuiObject);
			(other :: GuiObject):GetPropertyChangedSignal("Visible"):Connect(refresh)
		end
	end
	playerGui:GetAttributeChangedSignal("ShowGuide"):Connect(refresh)
	local function show(state: any)
		step = state and state.Guide
		if step then
			local entry = Rules.Guide[step]
			title.Text = "FIRST STEPS  " .. step .. " / " .. #Rules.Guide
			name.Text = entry.Name
			words.Text = entry.Text
		end
		refresh()
	end
	(remotes:WaitForChild("MissionState") :: RemoteEvent).OnClientEvent:Connect(show)
	show(require(script.Parent.MissionsPage).State)
end

return GuideCard
