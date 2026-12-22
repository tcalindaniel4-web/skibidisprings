-- Mouse drag shared by the full inventory and the search window.
local input=game:GetService("UserInputService")
local playerGui=game.Players.LocalPlayer.PlayerGui
local Config=require(game.ReplicatedStorage.Shared.Config)

return function(grid,equipment,act,container,transfer)
	local drag,overlay,marker
	local function cancel()
		if marker then marker:Destroy() marker=nil end
		if overlay then overlay:Destroy() overlay=nil end
		drag=nil
	end
	local function inside(frame,pos)
		if not frame or not frame.Visible then return false end
		local screen=frame:FindFirstAncestorWhichIsA("ScreenGui")
		local delta=pos+screen.AbsolutePosition-frame.AbsolutePosition
		return delta.X>=0 and delta.Y>=0 and delta.X<frame.AbsoluteSize.X and delta.Y<frame.AbsoluteSize.Y
	end
	local function destination(pos)
		if inside(grid,pos) and drag.origin~="bag" then return "bag",grid end
		if inside(container,pos) and drag.origin=="bag" then return "box",container end
		local item=Config.ItemSlots[drag.id]
		local key=item and item.Slot
		if (key=="Armor" or key=="Backpack") and drag.origin~=key and inside(equipment[key].Root,pos) then
			return key,equipment[key].Root
		end
	end
	local function bind(root,origin,getItem)
		root.InputBegan:Connect(function(event)
			if event.UserInputType~=Enum.UserInputType.MouseButton1 then return end
			cancel()
			local id,index=getItem()
			if not id or not Config.BlackMarketById[id] then return end
			drag={root=root,origin=origin,id=id,index=index,start=input:GetMouseLocation()}
		end)
	end
	input.InputChanged:Connect(function(event)
		if not drag or event.UserInputType~=Enum.UserInputType.MouseMovement then return end
		local pos=input:GetMouseLocation()
		if not overlay then
			if (pos-drag.start).Magnitude<6 then return end
			overlay=Instance.new("ScreenGui")
			overlay.Name="ItemDrag"
			overlay.ScreenInsets=Enum.ScreenInsets.None
			overlay.DisplayOrder=500
			overlay.Parent=playerGui
			local ghost=drag.root:Clone()
			ghost.Name="Ghost"
			ghost.AnchorPoint=Vector2.new(.5,.5)
			ghost.Size=UDim2.fromOffset(drag.root.AbsoluteSize.X,drag.root.AbsoluteSize.Y)
			ghost.Active=false
			ghost.Interactable=false
			ghost.Parent=overlay
		end
		overlay.Ghost.Position=UDim2.fromOffset(pos.X+6,pos.Y+6)
		local _,frame=destination(pos)
		if marker and marker.Parent~=frame then marker:Destroy() marker=nil end
		if frame and not marker then
			marker=Instance.new("UIStroke")
			marker.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
			marker.Color=Color3.fromRGB(49,240,201)
			marker.Thickness=3
			marker.Parent=frame
		end
	end)
	input.InputEnded:Connect(function(event)
		if not drag or event.UserInputType~=Enum.UserInputType.MouseButton1 then return end
		local d=drag
		local target=overlay and destination(input:GetMouseLocation())
		cancel()
		if not target then return end
		if d.origin=="box" or target=="box" then
			transfer(d.origin,d.id,d.index,target)
		elseif target=="bag" then
			act("unequip",d.origin)
		else
			act("equip",target,d.id)
		end
	end)
	input.WindowFocusReleased:Connect(cancel)
	return bind,cancel
end