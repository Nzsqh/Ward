-- Token bucket keyed by anything (usually a Player).

local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(rate, burst, clock)
	return setmetatable({
		rate = rate,
		burst = burst or rate,
		clock = clock or os.clock,
		buckets = {},
	}, RateLimiter)
end

function RateLimiter:take(key, cost)
	cost = cost or 1
	local now = self.clock()
	local bucket = self.buckets[key]

	if bucket then
		bucket.tokens = math.min(self.burst, bucket.tokens + (now - bucket.time) * self.rate)
		bucket.time = now
	else
		bucket = { tokens = self.burst, time = now }
		self.buckets[key] = bucket
	end

	if bucket.tokens < cost then
		return false
	end
	bucket.tokens -= cost
	return true
end

function RateLimiter:forget(key)
	self.buckets[key] = nil
end

return RateLimiter
