-- Argument checking for remotes. A spec is either a type name ("number")
-- or a table like { type = "number", min = 0, max = 10, integer = true }.
-- Every spec accepts `optional = true`.

local Validate = {}

local function finite(n)
	return n == n and n > -math.huge and n < math.huge
end

local checks = {}

function checks.number(value, spec)
	if type(value) ~= "number" or not finite(value) then
		return "expected a finite number"
	end
	if spec.integer and value % 1 ~= 0 then
		return "expected an integer"
	end
	if spec.min and value < spec.min then
		return `below minimum {spec.min}`
	end
	if spec.max and value > spec.max then
		return `above maximum {spec.max}`
	end
	return nil
end

function checks.string(value, spec)
	if type(value) ~= "string" then
		return "expected a string"
	end
	if #value > (spec.maxLength or 200) then
		return "string too long"
	end
	if not utf8.len(value) then
		return "invalid utf8"
	end
	if spec.oneOf and not table.find(spec.oneOf, value) then
		return `unexpected value "{value}"`
	end
	return nil
end

function checks.boolean(value)
	if type(value) ~= "boolean" then
		return "expected a boolean"
	end
	return nil
end

function checks.Vector3(value, spec)
	if typeof(value) ~= "Vector3" then
		return "expected a Vector3"
	end
	if not (finite(value.X) and finite(value.Y) and finite(value.Z)) then
		return "Vector3 has NaN or inf"
	end
	if spec.maxMagnitude and value.Magnitude > spec.maxMagnitude then
		return "Vector3 too long"
	end
	return nil
end

function checks.CFrame(value)
	if typeof(value) ~= "CFrame" then
		return "expected a CFrame"
	end
	for _, n in { value:GetComponents() } do
		if not finite(n) then
			return "CFrame has NaN or inf"
		end
	end
	return nil
end

function checks.Instance(value, spec)
	if typeof(value) ~= "Instance" then
		return "expected an Instance"
	end
	if spec.className and not value:IsA(spec.className) then
		return `expected a {spec.className}`
	end
	if spec.within and not value:IsDescendantOf(spec.within) then
		return "instance is outside the allowed container"
	end
	return nil
end

function checks.array(value, spec)
	if type(value) ~= "table" then
		return "expected an array"
	end
	local count = #value
	if count > (spec.maxLength or 50) then
		return "array too long"
	end
	local seen = 0
	for key, item in value do
		if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
			return "expected an array"
		end
		local err = Validate.value(item, spec.of)
		if err then
			return `[{key}] {err}`
		end
		seen += 1
	end
	if seen ~= count then
		return "array has holes"
	end
	return nil
end

function checks.table(value, spec)
	if type(value) ~= "table" then
		return "expected a table"
	end
	for key in value do
		if type(key) ~= "string" or spec.fields[key] == nil then
			return `unexpected key {tostring(key)}`
		end
	end
	for key, field in spec.fields do
		local err = Validate.value(value[key], field)
		if err then
			return `{key}: {err}`
		end
	end
	return nil
end

-- Returns an error message, or nil if the value matches.
function Validate.value(value, spec)
	if type(spec) == "string" then
		spec = { type = spec }
	end
	if value == nil then
		return if spec.optional then nil else "missing value"
	end

	local check = checks[spec.type]
	if not check then
		error(`unknown type "{spec.type}" in remote schema`, 2)
	end
	return check(value, spec)
end

-- `args` is the result of table.pack(...), so trailing nils are counted.
function Validate.args(schema, args)
	if args.n > #schema then
		return false, "too many arguments"
	end
	for i, spec in schema do
		local err = Validate.value(args[i], spec)
		if err then
			return false, `argument {i}: {err}`
		end
	end
	return true
end

return Validate
