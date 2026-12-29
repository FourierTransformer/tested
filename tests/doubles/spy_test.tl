-- tests/doubles/spy_test.tl
local tested = require("tested")

local t = tested.new({
  doubles = {
    tested.spies("tests.doubles.fixture", {"add", "multi", "explode", "echo"}),
    tested.spy("cjson", "encode"),
  },
})

local fixture = require("tests.doubles.fixture")
local cjson = require("cjson")

t:test("spy passes through arguments and return values", function()
  tested.assert{
    given = "a spied add(2, 3)",
    should = "return the real result",
    expected = 5,
    actual = fixture.add(2, 3),
  }
end)

t:test("spy passes through multiple returns, including nil holes", function()
  fixture.multi("x")
  t:double("tests.doubles.fixture", "multi"):first():assert_returned('x', nil, 'third')
end)

t:test("spy records the arguments of each call in order", function()
  tested.assert{
    given = "number of times called",
    should = "be 0 at the beginning of the test",
    expected = 0,
    actual = #t:double("tests.doubles.fixture", "add").called
  }

  t:double("tests.doubles.fixture", "add"):assert_called_times(0)

  fixture.add(1, 2)
  fixture.add(3, 4)

  t:double("tests.doubles.fixture", "add"):assert_called_times(2)
  t:double("tests.doubles.fixture", "add"):assert_returned(3)
  t:double("tests.doubles.fixture", "add"):assert_returned(7)

  t:double("tests.doubles.fixture", "add"):first():assert_returned(3)
  t:double("tests.doubles.fixture", "add"):last():assert_returned(7)

end)

t:test("spy records the arguments of each call in order with reference", function()
  local d = t:double("tests.doubles.fixture", "add")

  tested.assert{
    given = "number of times called",
    should = "be 0 at the beginning of the test",
    expected = 0,
    actual = #t:double("tests.doubles.fixture", "add").called
  }

  d:assert_called_times(0)

  fixture.add(1, 2)
  fixture.add(3, 4)

  d:assert_called_times(2)
  d:assert_returned(3)
  d:assert_returned(7)

  d:first():assert_returned(3)
  d:last():assert_returned(7)

end)

t:test("spy re-raises the original error and records the failed call", function()
  local ok, err = pcall(fixture.explode) as (boolean, string)
  local d = t:double("tests.doubles.fixture", "explode")
  d:assert_called()
  d:assert_threw_error()

  t:double("tests.doubles.fixture", "explode"):assert_called()

  tested.assert{
    given = "a spied function that errors",
    should = "propagate the failure (pcall reports false)",
    expected = false,
    actual = ok,
  }
  tested.assert{
    given = "the propagated message",
    should = "contain the original error text",
    expected = true,
    actual = tostring(err):find("error-superfun", 1, true) ~= nil,
  }
end)

t:test("clear removes recorded calls", function()
  fixture.echo(1)
  local d = t:double("tests.doubles.fixture", "echo")
  d:assert_called()
  d:clear()
  d:assert_called_times(0)
end)

t:test("revert restores the original function", function()
  local d = t.doubles["tests.doubles.fixture"]["echo"]
  local original = d.original_method
  d:_uninstall()
  tested.assert{
    given = "a reverted spy",
    should = "put the original function back on the module",
    expected = true,
    actual = fixture.echo == original,
  }
end)

t:test("spy errors when the target member is not a function", function()
  -- these last two were used to evaluate the error messaging
  local ok = pcall(function()
    tested.spy("cjson", "_VERSION")
  end)
  -- print(err)
  tested.assert{
    given = "spying on a string field",
    should = "error",
    expected = false,
    actual = ok,
  }
end)

t:test("spy errors when the module is not a table", function()
  local ok = pcall(function()
    tested.spy("cjson", "definitely_not_here")
  end)
  -- print(err)
  tested.assert{
    given = "spying on a missing function",
    should = "error",
    expected = false,
    actual = ok,
  }
  -- print(err)
end)

t:test("simple spying on a c module", function()
  cjson.encode({})
  t:double("cjson", "encode"):assert_called()
end)

return t
