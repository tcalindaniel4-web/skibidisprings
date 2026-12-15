--!strict
-- Remotes: creates the RemoteEvents the client and server talk through.
-- Lives in ReplicatedStorage.Remotes so the client can WaitForChild it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = Instance.new("Folder")
folder.Name = "Remotes"

local function makeEvent(name: string): RemoteEvent
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = folder
	return event
end

local Remotes = {
	OpenWorldMap = makeEvent("OpenWorldMap"), -- server -> client: show the world map
	Travel = makeEvent("Travel"), -- client -> server: (destination, mode)
	Notify = makeEvent("Notify"), -- server -> client: (text, kind?) message on screen; kind: info/success/error/money/warning
	OpenTitleOffice = makeEvent("OpenTitleOffice"), -- server -> client: show the Settlement title window at the office
	BuyTitle = makeEvent("BuyTitle"), -- client -> server: buy the next Settlement title (only right after the office was opened)
	Catapult = makeEvent("Catapult"), -- client -> server: (pad) asks to launch; server -> client: (pad) go
}

folder.Parent = ReplicatedStorage

return Remotes
