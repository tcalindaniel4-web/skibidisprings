--!strict
-- TitleService: buying the next Settlement title at the Biroul de Titluri (Triple T Motel).
-- The office's prompt opens the title window on the client; its Buy button sends BuyTitle,
-- which is accepted only shortly after the server opened the window and while the player is
-- still near the office.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(script.Parent.Remotes)
local DataService = require(script.Parent.DataService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local TitleService = {}

local officeOpenedAt: { [Player]: number } = {}

local function tryBuyNextTitle(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local nextLevel = data.SettlementLevel + 1
	local title = Config.SettlementTitles[nextLevel]
	if not title then
		Remotes.Notify:FireClient(player, "Ai deja cel mai mare titlu!", "info")
		return
	end
	if data.Rebirths < title.RebirthsRequired then
		Remotes.Notify:FireClient(
			player,
			"„" .. title.Name .. "” cere Rebirth " .. title.RebirthsRequired .. ".",
			"error"
		)
		return
	end
	-- TODO: check the stolen deed (title.DeedRarity) once the loot system exists.
	if not DataService.Spend(player, title.Price) then
		Remotes.Notify:FireClient(
			player,
			"„" .. title.Name .. "” costă " .. Format.Money(title.Price) .. ". Nu ai destui bani.",
			"error"
		)
		return
	end
	DataService.Set(player, "SettlementLevel", nextLevel)
	DataService.Save(player)
	Remotes.Notify:FireClient(
		player,
		"Felicitări! Ai cumpărat titlul „" .. title.Name .. "” (nivel " .. nextLevel .. ").",
		"success"
	)
end

local function isNear(player: Player, office: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	return (root.Position - office.Position).Magnitude <= Config.TitleOfficeReach + office.Size.Magnitude / 2
end

function TitleService.Start()
	local motel = WorldBuilder.GetMap("Motel")
	local office = motel and motel:FindFirstChild("TitleOffice", true)
	local prompt = office and office:FindFirstChildOfClass("ProximityPrompt")
	if not (office and office:IsA("BasePart") and prompt) then
		warn("[TitleService] Motel.TitleOffice is missing, is not a part, or has no ProximityPrompt")
		return
	end
	prompt.ActionText = "Deschide biroul"

	prompt.Triggered:Connect(function(player: Player)
		if not DataService.Get(player) then
			return
		end
		officeOpenedAt[player] = os.clock()
		Remotes.OpenTitleOffice:FireClient(player)
	end)

	Remotes.BuyTitle.OnServerEvent:Connect(function(player: Player)
		local openedAt = officeOpenedAt[player]
		if not openedAt or os.clock() - openedAt > Config.TitleOfficeWindow then
			return
		end
		if not isNear(player, office) then
			Remotes.Notify:FireClient(player, "Întoarce-te la Biroul de Titluri ca să cumperi.", "warning")
			return
		end
		tryBuyNextTitle(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		officeOpenedAt[player] = nil
	end)
end

return TitleService
