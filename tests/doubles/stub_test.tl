local tested = require("tested")

local t = tested.new({doubles = {
   tested.stub("tests.doubles.fixture", "greet"),
   tested.stub("tests.doubles.fixture", "add"),
   tested.stub("tests.doubles.fixture", "multi"),
   tested.stub("tests.doubles.fixture", "echo"),
}})

local fixture = require("tests.doubles.fixture")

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

t:test("default supports multiple returns", function()
   t:stub("tests.doubles.fixture", "multi"):default("a", "b", "c")
   fixture.multi("hello")
   t:stub("tests.doubles.fixture", "multi"):assert_returned("a", "b", "c")
   t:stub("tests.doubles.fixture", "multi"):assert_called_times(1)
end)

t:test("unmatched arguments fall back to the default", function()
   t:stub("tests.doubles.fixture", "greet"):default("fallback")
   t:stub("tests.doubles.fixture", "greet"):called_with("carol"):returns("hi carol")
   tested.assert{
      given = "a stub configured for 'carol' with a default",
      should = "return the default for 'dave'",
      expected = "fallback",
      actual = fixture.greet("dave"),
   }
end)


t:test("called_with deep-compares table arguments", function()
   t:stub("tests.doubles.fixture", "multi"):called_with({ id = 1, tags = {"a"} }):returns("matched")
   tested.assert{
      given = "a stub configured for a nested table",
      should = "match an equal-but-distinct table",
      expected = "matched",
      actual = fixture.multi({ id = 1, tags = {"a"} }),
   }
   tested.assert_nil{
      given = "a stub configured for a nested table",
      should = "not match a different table",
      actual = fixture.multi({ id = 1, tags = {"b"} }),
   }
end)

t:test("throws_exception raises the canned error", function()
   t:stub("tests.doubles.fixture", "echo"):called_with("world"):throws_exception("foobarbaz")
   tested.assert_throws_exception{
      actual = function() fixture.echo("world") end,
      expected = "foobarbaz"
   }
end)

t:test("default returns are not persisted", function()
   tested.assert_nil{
      given = "a blank stub",
      should = "return nil as a default",
      actual = fixture.greet("carol"),
   }
end)

t:test("reset clears the default and all canned values", function()
   t:stub("tests.doubles.fixture", "echo"):default("canned")
   t:stub("tests.doubles.fixture", "echo"):called_with("x"):returns("matched")
   tested.assert{
      given = "a configured stub",
      should = "return the canned value before reset",
      expected = "canned",
      actual = fixture.echo("could be anything"),
   }
   tested.assert{
      given = "a configured stub",
      should = "return the canned value before reset",
      expected = "matched",
      actual = fixture.echo("x"),
   }
   t:stub("tests.doubles.fixture", "echo"):reset()
   tested.assert_nil{
      given = "a stub after reset",
      should = "return nil again",
      actual = fixture.echo("world"),
   }
   tested.assert_nil{
      given = "a stub after reset",
      should = "return nil again",
      actual = fixture.echo("x"),
   }
end)

t:test("revert restores the original function", function()
   -- stub is in place
   tested.assert_nil{
      given = "a reverted stub",
      should = "put the original function back",
      actual = fixture.add(1, 2),
   }

   local d = t:stub("tests.doubles.fixture", "add")
   local original = d.original_method
   d:_uninstall()
   tested.assert{
      given = "a reverted stub",
      should = "put the original function back",
      expected = original,
      actual = fixture.add,
   }
   tested.assert{
      given = "a reverted stub",
      should = "run the real implementation again",
      expected = 3,
      actual = fixture.add(1, 2),
   }
end)

return t