--!strict
local World = require(game:GetService("ServerScriptService").Server.Core.World)
local Shared = game:GetService("ReplicatedStorage").Shared
local Actions = require(Shared.Actions)
local Registry = require(Shared.Items.Registry)

return function(t: any)
	local store = World.New()
	local bag: { [string]: number } = {}
	local room = 99
	local function give(id: string, count: number): boolean
		if count > room then
			return false
		end
		room -= count
		bag[id] = (bag[id] or 0) + count
		return true
	end
	-- two players reach for one bottle
	local bottle = World.Add(store, "Loose", "SS642", 1, "Family Home 01")
	local ok, action = World.Reserve(store, bottle.Id, 1, 0, 2)
	t.ok("first player reaches", ok)
	t.eq("second player waits", select(2, World.Reserve(store, bottle.Id, 2, 0.1, 2)), "Busy")
	t.eq("somebody else's action takes nothing", World.PickUp(store, bottle.Id, 2, action, 0.2, give).Why, "Expired")
	local got = World.PickUp(store, bottle.Id, 1, action, 0.3, give)
	t.ok("picked up", got.Ok)
	t.eq("one soda", bag.SS642, 1)
	t.eq("same action again gives the same answer", World.PickUp(store, bottle.Id, 1, action, 0.4, give), got)
	t.eq("and no second soda", bag.SS642, 1)
	t.eq("the shelf is empty", select(2, World.Reserve(store, bottle.Id, 2, 0.5, 2)), "Gone")

	-- interrupted, expired, full bag, part of a stack
	local pack = World.Add(store, "Loose", "AmmoLight", 5)
	ok, action = World.Reserve(store, pack.Id, 1, 10, 2)
	World.Release(store, pack.Id, action)
	t.ok("an interrupted reach frees it", (World.Reserve(store, pack.Id, 2, 10.5, 2)))
	t.ok("a forgotten reservation ends", (World.Reserve(store, pack.Id, 1, 13, 2)))
	World.Release(store, pack.Id)
	room = 0
	_, action = World.Reserve(store, pack.Id, 1, 20, 2)
	t.eq("full bag", World.PickUp(store, pack.Id, 1, action, 20.2, give).Why, "Full")
	t.eq("it stays there", pack.Where .. pack.Count, "World5")
	room = 3
	_, action = World.Reserve(store, pack.Id, 1, 30, 2)
	local part = World.PickUp(store, pack.Id, 1, action, 30.2, give)
	t.eq("takes what fits", part.Count .. "/" .. part.Left, "3/2")

	-- cargo: one place at a time
	local crate = World.Add(store, "Cargo", "SS520", 1, "Sigma Supply")
	local other = World.Add(store, "Cargo", "SS521")
	_, action = World.Reserve(store, crate.Id, 1, 40, 2)
	t.eq("cargo never enters a bag", World.PickUp(store, crate.Id, 1, action, 40.1, give).Why, "Cargo")
	_, action = World.Reserve(store, crate.Id, 1, 40.2, 2)
	t.ok("lifted", World.Lift(store, crate.Id, 1, action, 40.5).Ok)
	t.eq("in the hands", crate.Where .. crate.Holder, "Hands1")
	t.eq("nobody can take it out of the hands", select(2, World.Reserve(store, crate.Id, 2, 41, 2)), "Busy")
	t.eq("one crate per player", select(2, World.Reserve(store, other.Id, 1, 41, 2)), "HandsFull")
	t.ok("into the trunk", World.Stow(store, 1, "car1", 1).Ok)
	t.eq("trunk holds one", World.Load(store, "car1"), 1)
	t.eq("hands are free", World.Of(store, 1), nil)
	_, action = World.Reserve(store, other.Id, 1, 42, 2)
	World.Lift(store, other.Id, 1, action, 42.1)
	t.eq("full trunk refuses", World.Stow(store, 1, "car1", 1).Why, "TrunkFull")
	t.eq("the bag stays in the hands", other.Where, "Hands")
	t.eq("leaving puts it down", World.Leave(store, 1), other.Id)
	t.eq("on the ground", other.Where, "World")
	_, action = World.Reserve(store, crate.Id, 2, 50, 2)
	t.ok("another player unloads the trunk", World.Lift(store, crate.Id, 2, action, 50.1).Ok)
	t.eq("trunk is empty", World.Load(store, "car1"), 0)
	World.Stow(store, 2, "car1", 4)
	t.eq("a removed car spills its cargo", #World.Spill(store, "car1"), 1)
	_, action = World.Reserve(store, crate.Id, 2, 60, 2)
	World.Lift(store, crate.Id, 2, action, 60.1)
	local sold = World.Consume(store, 2)
	t.eq("sold once with its origin", sold.Source, "Sigma Supply")
	t.eq("not twice", World.Consume(store, 2).Why, "Empty")

	-- random play: the number of crates never changes
	local rng = Random.new(3)
	store = World.New()
	for index = 1, 12 do
		World.Add(store, "Cargo", "SS520")
	end
	for step = 1, 4000 do
		local user = rng:NextInteger(1, 5)
		local id = "c" .. rng:NextInteger(1, 12)
		local pick = rng:NextInteger(1, 5)
		if pick <= 2 then
			local good, act = World.Reserve(store, id, user, step, 1)
			if good and rng:NextNumber() < 0.8 then
				World.Lift(store, id, user, act, step + 0.5)
			end
		elseif pick == 3 then
			World.Stow(store, user, "v" .. rng:NextInteger(1, 2), 4)
		elseif pick == 4 then
			World.PutDown(store, user)
		else
			World.Leave(store, user)
		end
	end
	local places, held = 0, 0
	for _, thing in store.Things do
		if thing.Where == "World" or thing.Where == "Slot" or thing.Where == "Hands" then
			places += 1
		end
		if thing.Where == "Hands" then
			held += 1
			t.eq("hands and cargo agree", store.Hands[tonumber(thing.Holder) :: number], thing.Id)
		end
	end
	local hands = 0
	for _ in store.Hands do
		hands += 1
	end
	t.eq("12 crates after 4,000 random moves", places, 12)
	t.eq("as many full hands as held crates", hands, held)

	-- clips
	local by = Registry.ById
	t.eq("bottle clip", Actions.PickClip(by.SS642, 0.4), "PickBottle")
	t.eq("medicine clip", Actions.PickClip(by.SS278, 0.4), "PickMedicine")
	t.eq("floor clip", Actions.PickClip(by.SS642, -2.2), "PickLow")
	t.eq("top shelf clip", Actions.PickClip(by.SS278, 2.4), "PickHigh")
	t.eq("wide clip", Actions.PickClip(by.VestCommon, 0), "PickWide")

	-- Street Kid's root part sits 4.6 studs over the ground: heights still count from the middle of the body
	local body, root = Instance.new("Humanoid"), Instance.new("Part")
	body.RigType = Enum.HumanoidRigType.R15
	root.Size = Vector3.new(2, 2, 1)
	root.Position = Vector3.new(0, 3, 0)
	body.HipHeight = 2
	t.eq("standard body: the middle is the root part", Actions.Middle(body, root), root.Position)
	body.HipHeight = 3.614
	root.Position = Vector3.new(0, 4.614, 0)
	t.ok("Street Kid: the middle is 3 studs over the ground", math.abs(Actions.Middle(body, root).Y - 3) < 0.001)
	t.eq("a bottle on a cabinet is no floor item", Actions.PickClip(by.SS642, 3.05 - Actions.Middle(body, root).Y), "PickBottle")
	local size = Vector3.new(2, 1.5, 1.6)
	t.ok("cargo hangs at the same height over the ground", math.abs(4.614 + Actions.CarryFrame(size, Actions.Rise(body, root)).Y - 3 - Actions.CarryFrame(size).Y) < 0.001)
	body:Destroy()
	root:Destroy()
	for name, action2 in Actions do
		if typeof(action2) == "table" then
			t.ok(name .. " has a contact inside its time", (action2 :: any).Contact >= 0 and (action2 :: any).Contact < 1)
		end
	end
end
