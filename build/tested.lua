
local assert_table = require("tested.assert_table")
local shared = require("tested.libs.shared")
local tested = require("tested_object")




local _pack = table.pack or function(...)
   local t = { ... }
   t.n = select('#', ...)
   return t
end
local _unpack = unpack or table.unpack

local tested_class = { loaded_modules = {} }


function tested_class.new(options)
   tested_class.loaded_modules = {}

   local filename
   if options and options.filename ~= nil then
      assert(type(options.filename) == "string", "The option 'filename' must be a string, it currently appears to be a '" .. type(options.filename) .. "'")
      filename = options.filename
   else
      filename = debug.getinfo(2, "S").short_src
   end

   local doubles = {}
   if options and options.doubles ~= nil then
      for _, double in ipairs(options.doubles) do
         local bag_double_or_double = double


         if bag_double_or_double.kind == "bag" then
            for _, bagged_double in ipairs(bag_double_or_double.bag) do
               if doubles[bagged_double.module] == nil then doubles[bagged_double.module] = {} end

               assert(doubles[bagged_double.module][bagged_double.fn] == nil, "should not exist")
               doubles[bagged_double.module][bagged_double.fn] = bagged_double
            end
         else
            if doubles[double.module] == nil then doubles[double.module] = {} end

            assert(doubles[double.module][double.fn] == nil, "should not exist")
            doubles[double.module][double.fn] = double
         end
      end
   end

   local self = {
      tests = {},
      doubles = doubles,
      run_only_tests = false,
      filename = filename,
      _class = tested_class,
   }
   setmetatable(self, { __index = tested })

   return self
end

function tested_class.assert(assertion)
   local errors = {}
   if assertion.expected == nil then table.insert(errors, "In assertion table, 'expected' is currently 'nil'.") end
   if assertion.actual == nil then table.insert(errors, "In assertion table, 'actual' is currently 'nil'.") end
   if #errors ~= 0 then return false, table.concat(errors, "\n") .. "\nCannot perform comparisons with 'nil' - use 'tested.assert_nil' for 'nil' comparison." end
   if assertion.given and type(assertion.given) ~= "string" then
      table.insert(errors, "In assertion table, 'given' should be a 'string'. It appears to be a '" .. type(assertion.given) .. "' with value: '" .. tostring(assertion.given) .. "'.")
   end
   if assertion.should and type(assertion.should) ~= "string" then
      table.insert(errors, "In assertion table, 'should' should be a 'string'. It appears to be a '" .. type(assertion.should) .. "' with value: " .. tostring(assertion.should) .. "'.")
   end
   if #errors ~= 0 then return false, table.concat(errors, "\n") end
   local expected_type = type(assertion.expected)
   local actual_type = type(assertion.actual)

   if actual_type ~= expected_type then
      return false, "Actual: " .. tostring(assertion.actual) .. " (as '" ..
      actual_type .. "'). Expected: " .. tostring(assertion.expected) .. " (as '" .. expected_type .. "')"
   end



   if actual_type == "table" and expected_type == "table" then
      return assert_table(assertion.expected, assertion.actual)
   end

   if assertion.actual == assertion.expected then
      return true, ""
   end

   return false, "Actual: " .. tostring(assertion.actual) .. "\nExpected: " .. tostring(assertion.expected)
end


function tested_class.assert_nil(assertion)
   assertion.should = assertion.should or "be nil"
   if assertion.actual == nil then
      return true, ""
   end

   return false, "Actual: " .. tostring(assertion.actual) .. "\nExpected: nil"
end

function tested_class.assert_truthy(assertion)
   return tested_class.assert({ given = assertion.given, should = assertion.should or "be truthy", expected = true, actual = (not not (assertion.actual)), debug_var = assertion.debug_var })
end

function tested_class.assert_falsy(assertion)
   return tested_class.assert({ given = assertion.given, should = assertion.should or "be falsy", expected = false, actual = (not not (assertion.actual)), debug_var = assertion.debug_var })
end

function tested_class.assert_throws_exception(assertion)
   if assertion.expected then
      local function wrapped_pcall()
         local ok, err = pcall(function() assertion.actual() end)
         if type(err) == "string" then
            return { ok, err:match("^.+:%d+: (.+)$") or err }
         else
            return { ok, err }
         end
      end

      return tested_class.assert({
         given = assertion.given,
         should = assertion.should or "throw exception with error message",
         expected = { false, assertion.expected },
         actual = wrapped_pcall(),
         debug_var = assertion.debug_var,
      })
   else
      return tested_class.assert({
         given = assertion.given,
         should = assertion.should or "throw exception",
         expected = false,
         actual = pcall(function() assertion.actual() end),
         debug_var = assertion.debug_var,
      })
   end
end

local function validate_double_is_installable(module, fn)

   if tested_class.loaded_modules[module] == nil then
      if shared.is_c_package(module) == false then
         assert(package.loaded[module] == nil, "tested.spy should be called with the module to spy on before it has been loaded")
      end

      require(module)
   end
   tested_class.loaded_modules[module] = shared.is_c_package(module) and "c" or "lua"

   assert(type(package.loaded[module]) == "table", "The module '" .. module .. "' must be a table, but appears to be a '" .. type(package.loaded[module]) .. "'")
   assert(type((package.loaded[module])[fn]) == "function", "Test doubles can only be installed on functions, and " .. module .. "." .. fn .. " appears to be a " .. type((package.loaded[module])[fn]))
end

local TestDoubleImpl = {}


function TestDoubleImpl.new(module, fn, kind)
   validate_double_is_installable(module, fn)
   local self = setmetatable({}, { __index = TestDoubleImpl })

   self.module = module
   self.fn = fn
   self.kind = kind
   self.called = {}

   self.original_method = (package.loaded[module])[fn]

   return self
end


function TestDoubleImpl:update_called(arguments, returns, exception)
   local call_result = {
      args = arguments,
      returns = returns,
      exception = exception,
   }
   table.insert(self.called, call_result)
end

function TestDoubleImpl:clear()
   self.called = {}
end

function TestDoubleImpl:revert()
   (package.loaded[self.module])[self.fn] = self.original_method
end

function tested_class.spy(module, fn)
   local self = TestDoubleImpl.new(module, fn, "spy");
   (package.loaded[module])[fn] = function(...)
      local packed_result = _pack(pcall(self.original_method, ...))
      local err = packed_result[1] == true and packed_result[2] or nil
      self:update_called(_pack(...), packed_result, err)
      return _unpack(packed_result, 2, packed_result.n)
   end
   return self
end

function tested_class.spies(module, functions)
   local spies = {}
   for i, fn in ipairs(functions) do
      spies[i] = tested_class.spy(module, fn)
   end
   return { kind = "bag", bag = spies }
end

local StubPartialImpl = {}



function StubPartialImpl.new(stub, called_with)
   local self = setmetatable({}, { __index = StubPartialImpl })
   self.stub = stub
   self.called_with = called_with
   return self
end

function StubPartialImpl:returns(...)
   local canned_value = {
      arguments = self.called_with,
      returns = _pack(...),
   }
   table.insert(self.stub.canned_values, canned_value)
   return self.stub
end

function StubPartialImpl:throws_exception(exception)
   local canned_value = {
      arguments = self.called_with,
      exception = exception,
   }
   table.insert(self.stub.canned_values, canned_value)
   return self.stub
end



local function deep_compare(tbl1, tbl2)
   if tbl1 == tbl2 then
      return true
   elseif type(tbl1) == "table" and type(tbl2) == "table" then
      for key1, value1 in pairs(tbl1) do
         local value2 = tbl2[key1]

         if value2 == nil then

            return false
         elseif value1 ~= value2 then
            if type(value1) == "table" and type(value2) == "table" then
               if not deep_compare(value1, value2) then
                  return false
               end
            else
               return false
            end
         end
      end


      for key2, _ in pairs(tbl2) do
         if tbl1[key2] == nil then
            return false
         end
      end

      return true
   end

   return false
end

function tested_class.stub(module, fn)
   local self = TestDoubleImpl.new(module, fn, "stub")
   self.default_returns = _pack(nil)
   self.canned_values = {}

   function self:default(...)
      self.default_returns = _pack(...)
      return self
   end

   function self:called_with(...)
      return StubPartialImpl.new(self, _pack(...))
   end

   function self:reset()
      self.default_returns = _pack(nil)
      self.canned_values = {}
   end

   (package.loaded[module])[fn] = function(...)
      local returns = self.default_returns
      local arguments = _pack(...)

      local exception
      for _, value in ipairs(self.canned_values) do
         if deep_compare(value.arguments, arguments) then
            if value.exception ~= nil then exception = value.exception end
            returns = value.returns
            break
         end
      end

      self:update_called(arguments, returns, exception)

      if exception then error(exception, 0) end
      return _unpack(returns)
   end

   return self
end

function tested_class.fake(module, fn, replacement)
   local self = TestDoubleImpl.new(module, fn, "fake");

   (package.loaded[module])[fn] = function(...)
      local packed_result = _pack(pcall(replacement, ...))
      local err = packed_result[1] == true and packed_result[2] or nil
      self:update_called(_pack(...), packed_result, err)
      return _unpack(packed_result, 2, packed_result.n)
   end

   return self
end

function tested_class.fake_module(module, replacement)
   package.loaded[module] = replacement
   local functions = {}
   for k, v in pairs(package.loaded[module]) do
      if type(v) == "function" then table.insert(functions, k) end
   end
   return tested_class.spies(module, functions)
end

function tested_class.run_tests(tests, options)
   local test_options = shared.convert_to_test_options(options)

   local tests_output = {}
   if options and options.random then shared.fisher_yates_shuffle(tests) end
   for i, test in ipairs(tests) do
      tests_output[i] = test:_run(test_options)
   end

   return shared.combine_results(tests_output)
end

function tested_class.combine_results(tests_output)
   return shared.combine_results(tests_output)
end

function tested_class.format_results(tested_output, display_format, show)
   display_format = display_format or "plain"
   assert(type(display_format) == "string", "The 'display_format' must be a string. It appears to be '" .. type(display_format) .. "'")
   assert(display_format == "plain" or display_format == "terminal" or display_format == "tap", "The display_format must be one of 'plain', 'terminal', or 'tap'. It appears to be '" .. display_format .. "'")
   if show then
      assert(type(show) == "table", "The 'show' argument must be a table. It currently appears to be a: " .. type(show))
   end
   local formatter = require("tested.results." .. display_format)


   if not show then
      show = { "fail", "exception", "unknown", "unexpected" }
   end
   local show_all = false
   for _, display_option in ipairs(show) do if display_option == "all" then show_all = true; break end end
   if show_all then show = { "skip", "pass", "fail", "exception", "unknown", "expected", "unexpected" } end
   local to_display = shared.display_types(show)

   local output = {}

   output[1] = formatter.header(shared.version .. " (core)", {}, {})

   for i, test_result in ipairs(tested_output.module_results) do
      output[i + 1] = formatter.results(test_result, to_display)
   end

   table.insert(output, formatter.summary(tested_output))
   return table.concat(output)
end

return tested_class
