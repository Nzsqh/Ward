-- Roblox datatypes (Vector3, CFrame, Instance) aren't available in the
-- standalone CLI, so only the plain Lua types are covered here.

local Validate = require("../src/Validate")

local function check(schema, ...)
	return (Validate.args(schema, table.pack(...)))
end

return function(test, eq)
	test("accepts matching arguments", function()
		eq(check({ "number", "string", "boolean" }, 1, "a", true), true)
	end)

	test("rejects NaN and infinity", function()
		eq(check({ "number" }, 0 / 0), false)
		eq(check({ "number" }, math.huge), false)
		eq(check({ "number" }, -math.huge), false)
	end)

	test("checks number ranges and integers", function()
		local schema = { { type = "number", min = 1, max = 10, integer = true } }
		eq(check(schema, 5), true)
		eq(check(schema, 0), false)
		eq(check(schema, 11), false)
		eq(check(schema, 2.5), false)
	end)

	test("checks string length, utf8 and allowed values", function()
		eq(check({ { type = "string", maxLength = 3 } }, "abcd"), false)
		eq(check({ "string" }, string.rep("a", 201)), false)
		eq(check({ "string" }, "\255\254"), false)
		eq(check({ { type = "string", oneOf = { "Sword" } } }, "Sword"), true)
		eq(check({ { type = "string", oneOf = { "Sword" } } }, "Admin"), false)
	end)

	test("rejects wrong types", function()
		eq(check({ "number" }, "1"), false)
		eq(check({ "string" }, 1), false)
		eq(check({ "boolean" }, nil), false)
		eq(check({ "number" }, {}), false)
	end)

	test("rejects extra arguments, including trailing nils", function()
		eq(check({ "number" }, 1, 2), false)
		eq(check({ "number" }, 1, nil), false)
		eq(check({}, nil), false)
		eq(check({}), true)
	end)

	test("allows optional arguments to be missing", function()
		local schema = { "number", { type = "string", optional = true } }
		eq(check(schema, 1), true)
		eq(check(schema, 1, "x"), true)
		eq(check(schema, 1, 2), false)
	end)

	test("checks arrays", function()
		local schema = { { type = "array", of = "number", maxLength = 3 } }
		eq(check(schema, { 1, 2, 3 }), true)
		eq(check(schema, { 1, 2, 3, 4 }), false)
		eq(check(schema, { 1, "2" }), false)
		eq(check(schema, { 1, x = 2 }), false)
		eq(check(schema, { [1] = 1, [3] = 3 }), false)
	end)

	test("checks tables with fixed fields", function()
		local schema = {
			{
				type = "table",
				fields = {
					item = "string",
					amount = { type = "number", integer = true, min = 1 },
					note = { type = "string", optional = true },
				},
			},
		}
		eq(check(schema, { item = "Apple", amount = 2 }), true)
		eq(check(schema, { item = "Apple", amount = 0 }), false)
		eq(check(schema, { item = "Apple" }), false)
		eq(check(schema, { item = "Apple", amount = 1, admin = true }), false)
		eq(check(schema, { [1] = "Apple", item = "Apple", amount = 1 }), false)
	end)

	test("reports which argument failed", function()
		local _, reason = Validate.args({ "number", "number" }, table.pack(1, "x"))
		assert(string.find(reason, "argument 2", 1, true), reason)
	end)

	test("errors on a typo in the schema", function()
		eq(pcall(check, { "numbr" }, 1), false)
	end)
end
