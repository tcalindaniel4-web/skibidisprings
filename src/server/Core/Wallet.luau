--!strict
-- Wallet: the three kinds of money. data.Money is clean cash (the balance every price uses), data.Bank is the
-- account, data.Dirty is Dirty Cash. Cash items in the bag are Dirty Cash too. Pure: works on plain data.

local Shared = game:GetService("ReplicatedStorage").Shared
local Registry = require(Shared.Items.Registry)
local Ops = require(script.Parent.Ops)

local Wallet = {}
local HISTORY = 20

local function no(why: string, reason: string): any
	return { Ok = false, Why = why, Reason = reason }
end

local function amountOf(value: any): number?
	if typeof(value) ~= "number" or value ~= value or value < 1 or value > 1e12 then
		return nil
	end
	return math.floor(value)
end

function Wallet.Dirty(data: any): number
	local total = data.Dirty or 0
	for id, count in data.Inventory do
		local item = Registry.ById[id]
		if item and item.Dirty then
			total += item.Dirty * count
		end
	end
	return total
end

function Wallet.AddDirty(data: any, amount: number)
	data.Dirty = (data.Dirty or 0) + math.max(0, math.floor(amount))
end

-- Loose Dirty Cash first, then the smallest bundles; change of a bundle stays Dirty Cash.
function Wallet.TakeDirty(data: any, amount: number): boolean
	if amount < 1 or Wallet.Dirty(data) < amount then
		return false
	end
	local bundles = {}
	for id, count in data.Inventory do
		local item = Registry.ById[id]
		if item and item.Dirty then
			table.insert(bundles, { Id = id, Count = count, Worth = item.Dirty })
		end
	end
	table.sort(bundles, function(a: any, b: any)
		return a.Worth < b.Worth
	end)
	local loose = data.Dirty or 0
	for _, bundle in bundles do
		while loose < amount and bundle.Count > 0 do
			bundle.Count -= 1
			loose += bundle.Worth
			local left = data.Inventory[bundle.Id] - 1
			data.Inventory[bundle.Id] = if left > 0 then left else nil
		end
	end
	data.Dirty = loose - amount
	return true
end

local function log(data: any, kind: string, amount: number, now: number)
	table.insert(data.BankLog, 1, { K = kind, A = amount, T = now })
	data.BankLog[HISTORY + 1] = nil
end

-- The account is opened once, in person, during a Day Shift.
function Wallet.Open(data: any, mode: string?): any
	if data.Bank then
		return no("Owned", "You already have an account.")
	end
	if mode ~= "Day" then
		return no("Mode", "The bank desk is open during the Day Shift.")
	end
	data.Bank = 0
	data.BankLog = {}
	return { Ok = true }
end

function Wallet.Deposit(data: any, value: any, now: number, op: any): any
	local seen = Ops.Seen(data, op, "deposit")
	if seen then
		return seen
	end
	local amount = amountOf(value)
	if not data.Bank then
		return no("Account", "Open an account at Skibidi Springs Bank first.")
	end
	if not amount then
		return no("Amount", "Enter an amount.")
	end
	if data.Money < amount then
		return no("Money", "Not enough clean cash.")
	end
	data.Money -= amount
	data.Bank += amount
	log(data, "Deposit", amount, now)
	return Ops.Keep(data, op, { Ok = true, Amount = amount }, "deposit")
end

function Wallet.Withdraw(data: any, value: any, now: number, op: any): any
	local seen = Ops.Seen(data, op, "withdraw")
	if seen then
		return seen
	end
	local amount = amountOf(value)
	if not data.Bank then
		return no("Account", "Open an account at Skibidi Springs Bank first.")
	end
	if not amount then
		return no("Amount", "Enter an amount.")
	end
	if data.Bank < amount then
		return no("Money", "Your account does not hold that much.")
	end
	data.Bank -= amount
	data.Money += amount
	log(data, "Withdrawal", amount, now)
	return Ops.Keep(data, op, { Ok = true, Amount = amount }, "withdraw")
end

return Wallet
