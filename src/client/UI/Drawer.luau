-- Loot has its own compact window. The full inventory stays available on G.
local RS = game:GetService("ReplicatedStorage")
local player = game.Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui")
local Kit = require(script.Parent.Kit)
local Config = require(RS.Shared.Config)
local Icons = require(RS.Shared.Icons)
local Theme = require(script.Parent.Theme)
local State = require(script.Parent.InventoryState)
local C = Theme.Colors

return function(iconOf, rarityOf, looseCount, block, equipment)
	local remote = RS:WaitForChild("SearchDrawer")
	local window = Kit.window(Icons.UI.Bag .. "  Căutare", C.Red, Vector2.new(952, 594))
	local body = window.Body
	local active, selected, progress
	local items = {}
	local bagCells,kind={}, "SERTAR"
	local heading
	local chest, bag = {}, {}

	local function label(parent, caption, x, y, w, h, size, color)
		return Kit.label({
			Text = caption, Position = UDim2.fromOffset(x,y), Size = UDim2.fromOffset(w,h),
			FontFace = Theme.Fonts.Black, TextSize = size, TextColor3 = color or C.Text,
			TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
		},parent)
	end
	local function rect(parent,x,y,w,h,color)
		return Kit.make("Frame",{
			Position = UDim2.fromOffset(x,y), Size = UDim2.fromOffset(w,h),
			BackgroundColor3 = color, BorderSizePixel = 0,
		},parent)
	end
	local function column(name,x,accent)
		local caption=label(body,name,x,0,180,22,17)
		if x==0 then heading=caption end
		local counter = label(body,"",x+185,0,113,22,14,accent)
		counter.TextXAlignment = Enum.TextXAlignment.Right
		local card = rect(body,x,32,298,358,C.PanelLight)
		card.BackgroundTransparency = .44
		Kit.corner(card,14)
		Kit.stroke(card,accent,1.3,.55)
		local sub = label(card,"",16,7,265,30,15)
		local rail = rect(card,16,41,266,4,C.Slot)
		local fill = rect(rail,0,0,0,4,accent)
		local grid = Kit.make("ScrollingFrame",{
			Name = name, Position = UDim2.fromOffset(4,51), Size = UDim2.fromOffset(290,301),
			BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
			ScrollBarImageColor3 = accent, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y,
		},card)
		return grid,counter,sub,fill
	end
	local left, remaining, title, discovered = column("SERTAR",0,C.Magenta)
	local right, capacity, bagTitle, load = column("GHIOZDAN",318,C.Cyan)
	local preview = rect(left.Parent,14,272,270,78,C.Slot)
	preview.BackgroundTransparency=.22
	Kit.corner(preview,10)
	local badge=label(preview,"",10,5,250,16,11,C.Magenta)
	local summary=label(preview,"",10,22,250,20,15)
	local description=label(preview,"",10,44,250,30,12,C.Muted)
	description.TextWrapped=true
	description.TextTruncate=Enum.TextTruncate.None
	description.TextYAlignment=Enum.TextYAlignment.Top
	local function inspectItem(id,source)
		local item=id and Config.BlackMarketById[id]
		preview.Visible=true
		if item then
			local rarity,color=rarityOf(id)
			badge.Text=source.."   /   "..Kit.upper(rarity)
			badge.TextColor3=color
			summary.Text=item.Name
			description.Text=item.Text or ""
		else
			badge.Text=kind
			badge.TextColor3=C.Magenta
			summary.Text=if table.find(items,"?") then "Căutare în curs" else "Container gol"
			description.Text=if table.find(items,"?") then "Selectează un obiect descoperit pentru a vedea detaliile." else "Nu au mai rămas obiecte aici."
		end
	end
	local info = rect(body,0,404,616,82,C.PanelLight)
	Kit.corner(info,12)
	Kit.stroke(info,C.Edge,1,.4)
	local name = label(info,"",16,10,398,28,18)
	local hint = label(info,"",16,41,402,30,14,C.Muted)
	local take = Kit.make("TextButton",{
		Name="Take",Text="IA OBIECTUL",Position=UDim2.fromOffset(428,16),Size=UDim2.fromOffset(172,50),
		BackgroundColor3=C.Purple,TextColor3=C.Text,FontFace=Theme.Fonts.Black,TextSize=16,
	},info)
	Kit.corner(take,10)

	local function slotAt(grid,index)
		local slot = Kit.slot(36,grid)
		slot.Root.Name = "Slot"..index
		slot.Root.Position = UDim2.fromOffset(10+46*((index-1)%6),6+42*math.floor((index-1)/6))
		return slot
	end
	local function resize(slot,shape)
		slot.Root.Size=UDim2.fromOffset(46*math.floor(shape/10)-10,42*(shape%10)-6)
	end
	local function fill(slot,id,count)
		if id and Config.BlackMarketById[id] then
			local _,color = rarityOf(id)
			slot.Set(iconOf(id),count,color)
		else
			slot.Set(nil,nil,nil)
		end
	end
	local function describe()
		inspectItem(selected and items[selected],kind)
		local item = selected and Config.BlackMarketById[items[selected]]
		for i,entry in chest do entry.slot.Select(selected~=nil and entry.index==selected) end
		take.Active = item~=nil
		take.AutoButtonColor = item~=nil
		take.BackgroundColor3 = if item then C.Purple else C.Slot
		take.TextColor3 = if item then C.Text else C.Muted
		if item then
			name.Text = item.Name
			hint.Text = "Trage în ghiozdan sau pe echipament"
		elseif table.find(items,"?") then
			name.Text = "Se caută…"
			hint.Text = "Obiectele apar pe rând."
		else
			name.Text = "Container gol"
			hint.Text = "Închide fereastra pentru a continua."
		end
	end
	-- The same silhouette and item definitions as the full inventory.
	label(body,"ECHIPAMENT",636,0,268,22,17)
	local gear=rect(body,636,32,268,268,C.PanelLight)
	gear.Name="Equipment"
	gear.BackgroundTransparency=.44
	Kit.corner(gear,14)
	Kit.stroke(gear,C.Purple,1.3,.35)
	block(gear,114,15,40,38,10)
	block(gear,103,57,62,62,8)
	block(gear,80,57,19,62,7)
	block(gear,169,57,19,62,7)
	block(gear,104,123,29,44,7)
	block(gear,136,123,29,44,7)
	local positions={Mask={12,37},Armor={196,37},Weapon1={12,142},Weapon2={196,142},Backpack={104,198}}
	local slots={}

	local armorValue=label(gear,"",181,99,90,18,13,C.Cyan)
	armorValue.TextXAlignment=Enum.TextXAlignment.Center
	local pocket=rect(body,636,316,268,170,C.PanelLight)
	Kit.corner(pocket,14)
	Kit.stroke(pocket,C.Pocket,1.3,.35)
	local pocketTitle=label(pocket,"",14,12,242,22,14,C.Pocket)
	local pockets={}
	local note=label(pocket,"Nu ocupă loc în ghiozdan",10,128,248,22,13,C.Muted)
	note.TextXAlignment=Enum.TextXAlignment.Center

	local function worn(key)
		if key=="Weapon1" then return State.HotbarItem(1) end
		if key=="Weapon2" then return State.HotbarItem(2) end
		return State.Current.Loadout[key]
	end
	for _,entry in equipment do
		local key=entry.Slot
		local pos=positions[key]
		local slot=Kit.slot(60,gear)
		slot.Root.Position=UDim2.fromOffset(pos[1],pos[2])
		local tag=label(gear,Kit.upper(entry.Name),pos[1]-10,pos[2]-22,80,20,12,C.Muted)
		tag.TextXAlignment=Enum.TextXAlignment.Center

		slot.Root.Name=key
		slots[key]=slot
		slot.Root.Activated:Connect(function()
			local id=worn(key)
			if not id then return end
			selected=nil
			describe()
			inspectItem(id,"ECHIPAT")
			name.Text=Config.BlackMarketById[id].Name
			hint.Text=entry.Name.."   •   Echipat"
		end)
	end
	local bindDrag,cancelDrag=require(script.Parent.ItemDrag)(right,slots,State.Act,left,function(origin,id,index,target)
		if not active then return end
		if origin=="box" then
			if items[index]~=id then return end
			remote:FireServer("take",active,index,if target=="bag" then nil else target,id)
		else
			remote:FireServer("put",active,id)
		end
	end)
	for _,key in {"Armor","Backpack"} do
		bindDrag(slots[key].Root,key,function() return State.Current.Loadout[key] end)
	end
	local function updateEquipment()
		local state=State.Current
		local used=0
		for i=1,state.PocketSlots do
			local slot=pockets[i]
			if not slot then
				slot=Kit.slot(52,pocket,nil,true)
				pockets[i]=slot
				slot.Root.Activated:Connect(function()
					local id=State.Current.Loadout.Pocket[tostring(i)]
					if not id then return end
					selected=nil
					describe()
					inspectItem(id,"BUZUNAR")
					name.Text=Config.BlackMarketById[id].Name
					hint.Text="În buzunar"
				end)
			end
			slot.Root.Visible=true
			slot.Root.Position=UDim2.fromOffset(134-state.PocketSlots*31+5+(i-1)*62,56)
			local id=state.Loadout.Pocket[tostring(i)]
			if id then used+=1 end
			fill(slot,id,nil)
		end
		for i=state.PocketSlots+1,#pockets do pockets[i].Root.Visible=false end
		pocketTitle.Text="BUZUNAR • PATCH       "..used.." / "..state.PocketSlots
		for _,entry in equipment do
			local key=entry.Slot
			local id=worn(key)
			local slot=slots[key]
			if id then
				fill(slot,id,nil)
			else
				slot.Set(Icons.Item(entry.Hint),nil,nil)
				slot.Root.Picture.ImageTransparency=.82
			end

		end
		local max=player:GetAttribute("ArmorMax") or 0
		armorValue.Text=if max>0 then tostring(math.ceil(player:GetAttribute("Armor") or 0)).." / "..max else ""
	end
	player:GetAttributeChangedSignal("Armor"):Connect(updateEquipment)
	player:GetAttributeChangedSignal("ArmorMax"):Connect(updateEquipment)
	local function updateBag()
		if not active then return end
		updateEquipment()
		local state = State.Current
		local size = state.Capacity
		local equipped = state.Loadout.Backpack and Config.BlackMarketById[state.Loadout.Backpack]
		bagTitle.Text = if equipped then equipped.Name else "Fără rucsac"
		local packed,used,last=Config.Pack(state.Stacks)
		bagCells=packed
		capacity.Text = used.." / "..size
		load.Size = UDim2.fromScale(used/math.max(size,1),1)
		load.BackgroundColor3 = if used>=size then C.Red else C.Cyan
		local total = math.max(last, if size<42 then size+6 else size)
		right.CanvasSize = UDim2.fromOffset(0,math.ceil(total/6)*42+6)
		for index=1,total do
			if not bag[index] then
				local slot = slotAt(right,index)
				bag[index]=slot
				bindDrag(slot.Root,"bag",function() return State.Current.Stacks[bagCells[index] or 0] end)
				slot.Root.Activated:Connect(function()
					local id = State.Current.Stacks[bagCells[index] or 0]
					if id then
						selected=nil
						describe()
						inspectItem(id,"GHIOZDAN")
						name.Text = Config.BlackMarketById[id].Name
						hint.Text = "În ghiozdan   ×"..looseCount(id).."    •    Trage în container."
					end
				end)
			end
			local slot=bag[index]
			local id=state.Stacks[packed[index] or 0]
			local area=id and Config.Area(id) or 1
			resize(slot,if id then Config.Shape(id) else 11)
			slot.Root.Visible=packed[index]~=-1
			local locked=index>size and not id
			slot.Root.Picture.Size=UDim2.fromScale(if locked then .3 else .8,if locked then .3 else .8)
			slot.Root.BackgroundTransparency=if locked then .65 else .2
			if locked then slot.Set(Icons.UI.Lock,nil,nil)
			else
				fill(slot,id,if id and area==1 then looseCount(id) else nil)
			end
		end
		for i=total+1,#bag do bag[i].Root.Visible=false end
	end
	local function reveal(box,values,deadline,duration,caption,limit,sizes)
		if not active or active~=box then
			selected=nil
			left.CanvasPosition=Vector2.zero
			right.CanvasPosition=Vector2.zero
		end
		active=box
		items=values
		title.Text=box
		local searching=table.find(items,"?")
		local known=0
		if progress then progress:Cancel() progress=nil end
		if not selected or not Config.BlackMarketById[items[selected]] then selected=nil end
		kind=Kit.upper(caption)
		heading.Text=kind
		local cells,used=Config.Pack(items,sizes)
		local height=limit/6*42+8
		left.Size=UDim2.fromOffset(290,height)
		left.CanvasSize=UDim2.fromOffset(0,height)
		preview.Position=UDim2.fromOffset(14,56+height)
		preview.Size=UDim2.fromOffset(270,291-height)
		for i=1,limit do
			local source=cells[i]
			local id=items[source or 0] or "-"
			if not chest[i] then
				local slot=slotAt(left,i)
				local rail=rect(slot.Root,4,29,28,3,C.PanelLight)
				local line=rect(rail,0,0,0,5,C.Magenta)
				chest[i]={slot=slot,rail=rail,line=line}
				bindDrag(slot.Root,"box",function()
					local key=chest[i].index
					return items[key or 0],key
				end)
				slot.Root.Activated:Connect(function()
					local key=chest[i].index
					if key and Config.BlackMarketById[items[key]] then selected=key describe() end
				end)
			end
			local entry=chest[i]
			entry.index=source
			entry.slot.Root.Visible=source~=-1
			resize(entry.slot,sizes[source or 0] or 11)
			entry.rail.Position=UDim2.new(0,4,1,-7)
			entry.rail.Size=UDim2.new(1,-8,0,3)
			entry.rail.Visible=id=="?" and source==searching

			if source and source>0 and id~="?" then known+=1 end
			if id=="?" then
				entry.slot.Set("?",nil,nil)
				if source==searching then
					local seconds=math.max(.01,deadline-workspace:GetServerTimeNow())
					entry.line.Size=UDim2.fromScale(1-math.clamp(seconds/duration,0,1),1)
					progress=game:GetService("TweenService"):Create(entry.line,TweenInfo.new(seconds,Enum.EasingStyle.Linear),{Size=UDim2.fromScale(1,1)})
					progress:Play()
				end
			else
				fill(entry.slot,id,1)
				if not selected and Config.BlackMarketById[id] then selected=source end
			end
		end
		for i=limit+1,#chest do chest[i].slot.Root.Visible=false end
		remaining.Text=used.." / "..limit
		discovered.Size=UDim2.fromScale(known/math.max(#items,1),1)
		updateBag()
		describe()
		window.Open()
	end
	take.Activated:Connect(function()
		if active and selected and Config.BlackMarketById[items[selected]] then remote:FireServer("take",active,selected,nil,items[selected]) end
	end)
	State.Changed:Connect(updateBag)
	window.OnClose(function()
		cancelDrag()
		if active then remote:FireServer("close",active) end
		active=nil
		if progress then progress:Cancel() progress=nil end
	end)
	remote.OnClientEvent:Connect(function(action,box,values,deadline,duration,caption,limit,sizes)
		if action=="close" then window.Close()
		elseif action=="error" then hint.Text=box
		elseif action=="full" then hint.Text="Spațiu insuficient în ghiozdan."
		elseif action=="show" then
			if gui:GetAttribute("SeasonOpen") or not player:GetAttribute("Playing") then remote:FireServer("close",box) return end
			reveal(box,values,deadline,duration,caption,limit,sizes)
		end
	end)
end