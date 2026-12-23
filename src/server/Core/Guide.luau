--!strict
-- Guide: the first steps of a new player. The steps may be done in any order, none of them hands out goods, and the
-- season XP of a step is paid once per account, also when somebody replays the guide. Pure: works on plain data.

local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)

local Guide = {}

function Guide.Of(data: any): any
	local record = data.Tutorial
	if typeof(record) ~= "table" then
		-- somebody who already owns a title or started a new cycle knows the way
		record = { Done = {}, Paid = {}, Skip = (data.SettlementLevel or 0) > 0 or (data.Rebirths or 0) > 0 or nil }
		data.Tutorial = record
	end
	return record
end

-- The step to show now, its number, or nil when the guide is over.
function Guide.Next(data: any): (any?, number)
	local record = Guide.Of(data)
	for index, step in Rules.Guide do
		if not record.Done[step.Id] then
			return if record.Skip then nil else step, index
		end
	end
	return nil, #Rules.Guide
end

-- Something happened. Returns the steps it finished with the XP that is still to be paid.
function Guide.Count(data: any, goal: string): { any }
	local record, done = Guide.Of(data), {}
	if record.Skip then
		return done
	end
	for _, step in Rules.Guide do
		if step.Goal == goal and not record.Done[step.Id] then
			record.Done[step.Id] = true
			table.insert(done, { Id = step.Id, Name = step.Name, XP = if record.Paid[step.Id] then 0 else step.XP, Kind = "Guide" })
			record.Paid[step.Id] = true
		end
	end
	return done
end

function Guide.Skip(data: any)
	Guide.Of(data).Skip = true
end

function Guide.Replay(data: any)
	local record = Guide.Of(data)
	record.Done, record.Skip = {}, nil
end

return Guide
