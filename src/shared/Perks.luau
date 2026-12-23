--!strict
-- Perks: what a player keeps from every Rebirth, as plain numbers. Used by the server rules and by the windows.
-- Each bonus is added up first and counts once, where value is earned. Moving, refunding or counting money never gets one.

local Rules = require(script.Parent.Rules)

local Perks = {}

-- The token tree: one token per Rebirth, five steps per branch. The text is what the window shows.
Perks.Tree = {
	{ Id = "Economy", Name = "Economy", Step = 0.02, Max = 5, Text = "+%d%% pay from Day jobs" },
	{ Id = "Construction", Name = "Construction", Step = 0.05, Max = 5, Text = "+%d%% building speed" },
	{ Id = "Production", Name = "Production", Step = 0.04, Max = 5, Text = "+%d%% machine and farm speed" },
	{ Id = "Luck", Name = "Luck", Step = 0.03, Max = 5, Text = "+%d%% better chance for keys and decoders" },
	{ Id = "Security", Name = "Security", Step = 0.04, Max = 5, Text = "+%d%% strength of walls and doors" },
}
Perks.ById = {} :: { [string]: any }
for _, branch in Perks.Tree do
	Perks.ById[branch.Id] = branch
end

local function count(data: any): number
	return math.clamp(math.floor(data.Rebirths or 0), 0, Rules.Rebirth.Max)
end

function Perks.Steps(data: any, id: string): number
	local tree = data.Tree
	return if tree then math.clamp(math.floor(tree[id] or 0), 0, Perks.ById[id].Max) else 0
end

local function branch(data: any, id: string): number
	return Perks.Steps(data, id) * Perks.ById[id].Step
end

-- Multiplier for earned pay.
function Perks.Income(data: any): number
	return 1 + count(data) * Rules.Rebirth.Income + branch(data, "Economy")
end

-- Seconds are divided by these, so ten Rebirths halve a time and nothing ever takes zero seconds.
function Perks.Speed(data: any): number
	return 1 + count(data) * Rules.Rebirth.Speed + branch(data, "Production")
end

function Perks.BuildSpeed(data: any): number
	return 1 + count(data) * Rules.Rebirth.Speed + branch(data, "Construction")
end

-- How much more often a search turns up a key or a decoder: 1.5 means one and a half times as often.
function Perks.Keys(data: any): number
	return 1 + count(data) * Rules.Rebirth.Keys + branch(data, "Luck")
end

function Perks.Defense(data: any): number
	return 1 + branch(data, "Security")
end

function Perks.TokensUsed(data: any): number
	local used = 0
	for _, entry in Perks.Tree do
		used += Perks.Steps(data, entry.Id)
	end
	return used
end

function Perks.Tokens(data: any): number
	return math.max(0, count(data) * Rules.Rebirth.Token - Perks.TokensUsed(data))
end

return Perks
