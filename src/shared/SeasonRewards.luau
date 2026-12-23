--!strict
-- SeasonRewards: what the 50 levels of the season give. Free: clean cash, useful supplies and one Recovery Ticket every
-- ten levels. Premium: looks only, plus tickets; nothing in it makes a player stronger. Kinds: Money, Item, Ticket, Look.
-- Looks are names of rights in the account (data.Cosmetics); their art is still to be made, so they are marked.

local Rewards = {}

export type Reward = { Kind: string, Name: string, Amount: number, Id: string? }

local SUPPLIES = { "Bandage", "AmmoLight", "SS642", "SS641", "AmmoMedium" }
local COUNTS = { Bandage = 3, AmmoLight = 3, SS642 = 3, SS641 = 1, AmmoMedium = 2 }

-- Premium looks: levels without a ticket, in this order.
local LOOKS = {
	"Neon Getaway Title", "Pink Skid Trail", "Palm Night Banner", "Cyan Tyre Smoke", "Getaway Driver Emote", "Sunset Weapon Wrap", "Motel Neon Sign", "Purple Hoodie Tint",
	"Flamingo Plate Frame", "Bridge Lights Banner", "Chrome Goose Charm", "Victory Honk Emote", "Miami Dash Wrap", "Neon Palm Lamp", "Runner Profile Card", "Magenta Underglow",
	"Coin Rain Finish", "Skyline Garage Wall", "Tralala Wave Emote", "Cyan Bag Trim", "Night Shift Title", "Arcade Carpet", "Laser Milk Wrap", "Golden Exhaust Pop",
	"Drip Mask Tint", "Neon Flamingo Statue", "Vault Door Banner", "Slow Clap Emote", "Pearl Car Wrap", "Holo Name Plate", "Sigma Sunset Wrap", "Dancing Cactus",
	"Escape Artist Title", "Rainbow Skid Trail", "Capybara Hood Charm", "City Lights Floor", "Moonwalk Emote", "Ultraviolet Wrap", "Neon Crown Banner", "Getaway Legend Outfit",
}

local FREE: { [number]: Reward }, PREMIUM: { [number]: Reward } = {}, {}
do
	local money = { 250, 500, 750, 1000, 1500 } -- the five rewards of the first pass keep their value
	local look = 0
	for level = 1, 50 do
		if level % 10 == 0 then
			FREE[level] = { Kind = "Ticket", Name = "Recovery Ticket", Amount = 1, Id = "SS645" }
		elseif level > 5 and level % 3 == 0 then
			local id = SUPPLIES[(level // 3 - 1) % #SUPPLIES + 1]
			FREE[level] = { Kind = "Item", Name = "", Amount = COUNTS[id], Id = id }
		else
			FREE[level] = { Kind = "Money", Name = "Cash", Amount = money[level] or 1000 + level * 100 }
		end
		if level % 5 == 0 then
			PREMIUM[level] = { Kind = "Ticket", Name = "Recovery Ticket", Amount = 1, Id = "SS645" }
		else
			look += 1
			PREMIUM[level] = { Kind = "Look", Name = LOOKS[look], Amount = 1, Id = "S1-" .. look }
		end
	end
end

function Rewards.Get(level: number, lane: string): Reward?
	return if lane == "Free" then FREE[level] elseif lane == "Premium" then PREMIUM[level] else nil
end

return Rewards
