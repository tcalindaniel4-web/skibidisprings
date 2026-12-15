--!strict
-- Format helpers shared by server and client.

local Format = {}

-- 1234567 -> "$1.234.567"
function Format.Money(amount: number): string
	local digits = tostring(math.floor(math.abs(amount)))
	local grouped = (digits:reverse():gsub("(%d%d%d)", "%1.")):reverse()
	grouped = (grouped:gsub("^%.", ""))
	return (if amount < 0 then "-$" else "$") .. grouped
end

return Format
