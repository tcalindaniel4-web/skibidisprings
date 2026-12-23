--!strict
-- LayoutService: saved plans of the plot. The rules are in Core.Layouts; here are names, places and the remotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Kits = require(ReplicatedStorage.Shared.Kits)
local Layouts = require(script.Parent.Parent.Core.Layouts)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local Remotes = require(script.Parent.Remotes)

local LayoutService = {}

local last: { [Player]: number } = {}
local named: { [Player]: number } = {}

local function list(data: any): any
	local out = {}
	for slot, plan in data.Layouts or {} do
		local kinds = { Structure = 0, Furniture = 0 }
		for _, piece in plan.Items do
			local kit = Kits.ByKey[piece.K]
			kinds[if kit and kit.Kind == "prop" then "Furniture" else "Structure"] += 1
		end
		out[slot] = { Name = plan.Name, Rev = plan.Rev, Structure = kinds.Structure, Furniture = kinds.Furniture }
	end
	return out
end

local function push(player: Player, data: any, extra: any?)
	local state = extra or {}
	state.Slots = list(data)
	Remotes.LayoutState:FireClient(player, state)
end

-- A name goes through the text filter, at most once a minute. nil = keep the old name.
local function clean(player: Player, name: any): string?
	if typeof(name) ~= "string" or name == "" or #name > 200 then
		return nil
	end
	if os.clock() - (named[player] or -100) < (if RunService:IsStudio() then 0 else 60) then
		Remotes.Notify:FireClient(player, "You can name one layout per minute.", "info")
		return nil
	end
	named[player] = os.clock()
	local ok, text = pcall(function()
		return TextService:FilterStringAsync(Layouts.Name(name, ""), player.UserId):GetNonChatStringForUserAsync(player.UserId)
	end)
	if not ok then
		Remotes.Notify:FireClient(player, "The name could not be checked. Try again in a moment.", "error")
	end
	return if ok then text else nil
end

local function choice(mode: any, picks: any, yard: any): any
	local wanted = nil
	if mode == "Selected" and typeof(picks) == "table" then
		wanted = {}
		for index = 1, Layouts.Most do
			local pick = picks[index]
			if typeof(pick) ~= "number" then
				break
			end
			wanted[pick] = true
		end
	end
	return {
		Mode = if mode == "Structure" or mode == "Furniture" or mode == "Selected" then mode else "All",
		Picks = wanted,
		Free = function(piece: any): boolean
			return PlotService.Clear(yard, piece.K, piece.X, piece.Y, piece.R)
		end,
	}
end

local function act(player: Player, action: any, slot: any, a: any, b: any, c: any, d: any, e: any)
	local data = DataService.Get(player)
	if not data or typeof(action) ~= "string" or os.clock() - (last[player] or 0) < 0.15 then
		return
	end
	last[player] = os.clock()
	local yard = PlotService.Of(player)
	local result: any = nil
	local extra: any = {}
	if action == "sync" then
		result = { Ok = true }
	elseif action == "save" then
		-- checked before the name is filtered: filtering takes a moment
		local old = data.Layouts and data.Layouts[slot]
		if old and b ~= true then
			result = { Ok = false, Why = "Confirm", Reason = "This slot already holds a layout." }
		else
			local name = clean(player, a)
			result = Layouts.Save(data, slot, name, b)
		end
	elseif action == "rename" then
		local name = clean(player, a)
		if name then
			result = Layouts.Rename(data, slot, name)
		end
	elseif action == "copy" then
		result = Layouts.Copy(data, slot, a, b)
	elseif action == "delete" then
		result = Layouts.Delete(data, slot, a)
	elseif action == "code" then
		local code = Layouts.Export(data, slot)
		result = if code then { Ok = true } else { Ok = false, Reason = "This layout slot does not exist." }
		extra.Code = code
	elseif action == "import" then
		result = Layouts.Import(data, slot, a, b)
	elseif action == "show" or action == "build" then
		if not yard or not PlotService.CanBuildNow(player) then
			result = { Ok = false, Reason = "Go to your own plot to build." }
		elseif action == "show" then
			local quote = Layouts.Quote(data, yard.Land, slot, os.time(), choice(a, b, yard))
			result = { Ok = true }
			if quote.Status then
				extra.Show = { Slot = slot, Mode = a, Items = data.Layouts[slot].Items, Status = quote.Status, Cost = quote.Cost, Pieces = quote.Pieces, Count = quote.Count }
			else
				result = quote
			end
		elseif typeof(e) == "string" then
			result = Layouts.Build(data, yard.Land, slot, os.time(), choice(a, b, yard), c, d, e)
			if result.Ok and not result.Again then
				DataService.Refresh(player)
				PlotService.Refresh(player)
				Remotes.Notify:FireClient(player, result.Built .. (if result.Built == 1 then " piece" else " pieces") .. " placed.", "success")
			end
			extra.Built = result.Ok == true
		end
	end
	if not result or player.Parent == nil then
		return
	end
	if result.Ok and action ~= "sync" and action ~= "show" and action ~= "code" then
		DataService.Save(player)
	elseif result.Reason and result.Why ~= "Confirm" then
		Remotes.Notify:FireClient(player, result.Reason, "error")
	end
	extra.Result = { Ok = result.Ok, Why = result.Why, Action = action, Slot = slot }
	push(player, data, extra)
end
LayoutService.Act = act

function LayoutService.Start()
	Remotes.LayoutAction.OnServerEvent:Connect(act)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		last[player], named[player] = nil, nil
	end)
end

return LayoutService
