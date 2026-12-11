-- Manual clock for tests.

return function(start)
	local now = start or 0
	local clock = {}

	function clock.read()
		return now
	end

	function clock.advance(seconds)
		now += seconds
	end

	return clock
end
