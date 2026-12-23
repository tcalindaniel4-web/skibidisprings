--!strict
-- Ops: remembers the last requests of a profile, so a repeated or late request is answered with
-- the first result and never charges or pays twice. A request id counts for one kind of action only, and a
-- repeated answer carries Again = true, so a service never hands out the goods a second time.

local Ops = {}
local KEEP = 40

function Ops.Seen(data: any, op: any, kind: string): any?
	if typeof(op) ~= "string" or #op == 0 or #op > 64 then
		return nil
	end
	local key = kind .. ":" .. op
	for _, entry in data.Ops do
		if entry.Op == key then
			local again = table.clone(entry.Result)
			again.Again = true
			return again
		end
	end
	return nil
end

function Ops.Keep(data: any, op: any, result: any, kind: string): any
	if typeof(op) == "string" and #op > 0 and #op <= 64 then
		table.insert(data.Ops, { Op = kind .. ":" .. op, Result = result })
		if #data.Ops > KEEP then
			table.remove(data.Ops, 1)
		end
	end
	return result
end

return Ops
