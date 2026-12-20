--!strict

export type RateLimiterInstance = {
	Check: (
		self: RateLimiterInstance,
		userId: number,
		action: string,
		maxCalls: number,
		windowSeconds: number,
		nowTime: number?
	) -> boolean,
	ClearPlayer: (self: RateLimiterInstance, userId: number) -> (),
}

local RateLimiter = {}

function RateLimiter.New(): RateLimiterInstance
	local buckets: { [string]: { number } } = {}

	local instance = {} :: any

	function instance:Check(
		userId: number,
		action: string,
		maxCalls: number,
		windowSeconds: number,
		nowTime: number?
	): boolean
		local now = nowTime or os.clock()
		local key = string.format("%d:%s", userId, action)
		local timestamps = buckets[key]
		if not timestamps then
			timestamps = {}
			buckets[key] = timestamps
		end

		local cutoff = now - windowSeconds
		local writeIdx = 1
		for i = 1, #timestamps do
			local ts = timestamps[i]
			if ts > cutoff then
				timestamps[writeIdx] = ts
				writeIdx += 1
			end
		end
		for i = #timestamps, writeIdx, -1 do
			timestamps[i] = nil
		end

		if #timestamps >= maxCalls then
			return false
		end

		table.insert(timestamps, now)
		return true
	end

	function instance:ClearPlayer(userId: number)
		local prefix = tostring(userId) .. ":"
		for key in buckets do
			if string.sub(key, 1, #prefix) == prefix then
				buckets[key] = nil
			end
		end
	end

	return instance :: RateLimiterInstance
end

return RateLimiter
