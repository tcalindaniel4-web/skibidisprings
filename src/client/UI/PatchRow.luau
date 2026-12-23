--!strict
-- PatchRow: the Safe Patch, one row of six cells. The first two are always kept, the other four need a Recovery
-- Ticket. Wide items lie across their cells. Used by the inventory and by the search window.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Bag = require(Shared.Items.Bag)
local Icons = require(Shared.Icons)
local Registry = require(Shared.Items.Registry)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local PatchRow = {}

function PatchRow.New(parent: Instance, cell: number, gap: number, pick: (string) -> ())
	local row = Kit.make("Frame", { Name = "SafePatch", Size = UDim2.fromOffset(cell * 6 + gap * 5, cell), BackgroundTransparency = 1 }, parent)
	local slots: { Kit.Slot } = {}
	local shown: { [number]: string } = {}
	for index = 1, Bag.PocketSlots do
		local slot = Kit.slot(cell, row, nil, true)
		slot.Root.Position = UDim2.fromOffset((index - 1) * (cell + gap), 0)
		slot.Root.Activated:Connect(function()
			if shown[index] then
				pick(shown[index])
			end
		end)
		slot.Mark(if index <= Bag.PatchFree then Theme.Colors.Success else nil)
		slots[index] = slot
	end

	-- Returns how many cells are taken.
	local function render(state: any): number
		local cells = Bag.Patch(state.Loadout)
		local used = 0
		shown = cells
		for index, slot in slots do
			local id = cells[index]
			local start = id ~= nil and state.Loadout.Pocket[tostring(index)] == id
			local width = if start then Bag.PatchWidth(id) or 1 else 1
			if id then
				used += 1
			end
			slot.Root.Visible = id == nil or start
			slot.Root.Size = UDim2.fromOffset(cell * width + gap * (width - 1), cell)
			if start then
				local item = Registry.ById[id]
				local loose = (state.Inventory[id] or 0) - Bag.Equipped(state.Loadout, id)
				slot.Set(Icons.Of(item), math.min(loose, item.Stack), item.Tint)
			else
				slot.Set(nil, nil, nil)
			end
			slot.Mark(if index + width - 1 <= Bag.PatchFree then Theme.Colors.Success else nil)
		end
		return used
	end
	return { Root = row, Render = render }
end

return PatchRow
