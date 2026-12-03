local tested = require("tested")

local t = tested.new({doubles = {
   tested.stub("tests.doubles.fixture", "greet"),
   tested.stub("tests.doubles.fixture", "add"),
   tested.stub("tests.doubles.fixture", "multi"),
   -- tested.stub("tests.doubles.fixture", "fail"),
   -- tested.stub("tests.doubles.fixture", "farewell"),
   -- tested.stub("tests.doubles.fixture", "resettable"),
}})

local fixture = require("tests.doubles.fixture")

t:test("a stub with no configuration returns nil", function()
  tested.assert_nil{
    given = "a freshly created stub",
    actual = fixture.add(1, 2),
  }
end)

t:test("default returns the configured value for any arguments", function()
   t:stub("tests.doubles.fixture", "greet"):default("hi")
   tested.assert{
      given = "a stub with a default return",
      should = "return it for the first argument set",
      expected = "hi",
      actual = fixture.greet("alice"),
   }
   tested.assert{
      given = "a stub with a default return",
      should = "return it for a different argument set too",
      expected = "hi",
      actual = fixture.greet("bob"),
   }
end)

t:test("default returns are not persisted", function()
   tested.assert_nil{
      given = "a blank stub",
      should = "return nil as a default",
      actual = fixture.greet("carol"),
   }
end)

return t