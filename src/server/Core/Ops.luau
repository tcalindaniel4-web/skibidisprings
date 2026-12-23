--!strict
-- Ops: remembers the last requests of a profile, so a repeated or late request is answered with
-- the first result and never charges or pays twice.

local Ops = {}
local KEEP = 40

function Ops.Seen(data: any, op: any): any?
	if typeof(op) ~= "string" or #op == 0 or #op > 64 then
		return nil
	end
	for _, entry in data.Ops do
		if entry.Op == op then
			return entry.Result
		end
	end
	return nil
end

function Ops.Keep(data: any, op: any, result: any): any
	if typeof(op) == "string" and #op > 0 and #op <= 64 then
		table.insert(data.Ops, { Op = op, Result = result })
		if #data.Ops > KEEP then
			table.remove(data.Ops, 1)
		end
	end
	return result
end

return Ops
