--!strict
-- Downs: players who are down but not out. One thing at a time can happen to them: a revive, cuffs, or the end.
-- Whoever starts first holds the claim; the others wait for it to finish or to be broken off. Pure.

local Downs = {}

export type State = { [number]: any }

function Downs.New(): State
	return {}
end

function Downs.Begin(state: State, user: number, now: number, seconds: number): any
	if state[user] then
		return nil
	end
	state[user] = { Since = now, Until = now + seconds }
	return state[user]
end

-- kind: Revive or Cuff.
function Downs.Claim(state: State, user: number, by: number, kind: string, seconds: number, now: number): boolean
	local down = state[user]
	if not down or now >= down.Until or by == user then
		return false
	end
	local claim = down.Claim
	if claim and now < claim.Expires and claim.By ~= by then
		return false
	end
	down.Claim = { By = by, Kind = kind, Ready = now + seconds, Expires = now + seconds + 1.5 }
	return true
end

function Downs.Release(state: State, user: number, by: number)
	local down = state[user]
	if down and down.Claim and down.Claim.By == by then
		down.Claim = nil
	end
end

-- Ends the downed state once. False for somebody who never held the claim, came early, or came second.
function Downs.Finish(state: State, user: number, by: number, kind: string, now: number): boolean
	local down = state[user]
	local claim = down and down.Claim
	if not claim or claim.By ~= by or claim.Kind ~= kind or now < claim.Ready - 0.1 or now > claim.Expires then
		return false
	end
	state[user] = nil
	return true
end

-- Whose time is up? A running revive or arrest is allowed to finish.
function Downs.Expired(state: State, now: number): { number }
	local list = {}
	for user, down in state do
		if now >= down.Until and not (down.Claim and now < down.Claim.Expires) then
			table.insert(list, user)
			state[user] = nil
		end
	end
	return list
end

function Downs.Clear(state: State, user: number)
	state[user] = nil
	for _, down in state do
		if down.Claim and down.Claim.By == user then
			down.Claim = nil
		end
	end
end

return Downs
