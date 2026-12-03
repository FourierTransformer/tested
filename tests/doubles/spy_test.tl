local tested = require("tested")

-- for k, v in pairs(package.loaded) do print (k, v) end

local t = tested.new({
   doubles = {
      tested.spies("cjson", {"encode"})
   }
})

local cjson = require("cjson")

t:test("simple spying", function()
   cjson.encode({})

   tested.assert{
      given = "a simple cjson encode",
      should = "be called once",
      expected = 1,
      actual = #t.doubles["cjson"]["encode"].called
   }
end)

t:test("simple spying 2", function()
   cjson.encode({})

   tested.assert{
      given = "a simple cjson encode",
      should = "be called once",
      expected = 1,
      actual = #t.doubles["cjson"]["encode"].called
   }
end)

return t
