local type types = require("tested.types")
local assert_table = require("tested.assert_table")
local shared = require("tested.libs.shared")
local tested = require("tested_object")

global pack: function
global unpack: function
-- for Lua 5.1/LuaJIT
local _pack = table.pack or function<T> (...:T): table.PackTable<T>
    local t: table.PackTable<T> = { ... }
    t.n = select('#', ...)
    return t
end
local _unpack = unpack or table.unpack

local tested_class: types.TestedClass = {loaded_modules = {}}

-- all the tested class methods
function tested_class.new(options?: types.InitializerOptions): types.Tested
   tested_class.loaded_modules = {}

   local filename: string
   if options and options.filename ~= nil then
      assert(type(options.filename) == "string", "The option 'filename' must be a string, it currently appears to be a '" .. type(options.filename) .. "'")
      filename = options.filename
   else
      filename = debug.getinfo(2, "S").short_src
   end

   local doubles: {string: {string: types.TestDouble}} = {}
   if options and options.doubles ~= nil then
      for _, double in ipairs(options.doubles) do
         local bag_double_or_double = double
         -- a little bit of regret with the "bag" of doubles...
         -- hopefully the devex returns make it worth it!
         if bag_double_or_double is types.Bag then
            for _, bagged_double in ipairs(bag_double_or_double.bag) do
               if doubles[bagged_double.module] == nil then doubles[bagged_double.module] = {} end
               -- TODO: update error message
               assert(doubles[bagged_double.module][bagged_double.fn] == nil, "should not exist")
               doubles[bagged_double.module][bagged_double.fn] = bagged_double
            end
         else
            if doubles[double.module] == nil then doubles[double.module] = {} end
            -- TODO: update error message
            assert(doubles[double.module][double.fn] == nil, "should not exist")
            doubles[double.module][double.fn] = double
         end
      end
   end

   local self: types.Tested = {
      tests = {},
      doubles = doubles,
      run_only_tests = false,
      filename = filename,
      _class = tested_class
   }
   setmetatable(self, {__index = tested})

   return self
end

function tested_class.assert<T>(assertion: types.Assertion<T>): boolean, string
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
      actual_type .."'). Expected: " .. tostring(assertion.expected) .. " (as '" .. expected_type .. "')"
   end

   -- perform table comparison first, so we can explicitly handle __eq
   -- as opposed to it being handles in the assertion compare below
   if actual_type == "table" and expected_type == "table" then
      return assert_table(assertion.expected as table, assertion.actual as table)
   end

   if assertion.actual == assertion.expected then
      return true, ""
   end

   return false, "Actual: " .. tostring(assertion.actual) .. "\nExpected: " .. tostring(assertion.expected)
end

-- slightly special because of what it is doing. No nil checking nor type checking, so we can skip all the way to this:
function tested_class.assert_nil(assertion: types.BaseAssertion): boolean, string
   assertion.should = assertion.should or "be nil"
   if assertion.actual == nil then
      return true, ""
   end

   return false, "Actual: " .. tostring(assertion.actual) .. "\nExpected: nil"
end

function tested_class.assert_truthy(assertion: types.BaseAssertion): boolean, string
   return tested_class.assert({given=assertion.given, should=assertion.should or "be truthy", expected=true, actual=(not not (assertion.actual)), debug_var=assertion.debug_var })
end

function tested_class.assert_falsy(assertion: types.BaseAssertion): boolean, string
   return tested_class.assert({given=assertion.given, should=assertion.should or "be falsy", expected=false, actual=(not not (assertion.actual)), debug_var=assertion.debug_var })
end

function tested_class.assert_throws_exception(assertion: types.ExceptionAssertion): boolean, string
   if assertion.expected then
      local function wrapped_pcall(): {boolean, string | any}
         local ok, err: boolean, string | any = pcall(function() assertion.actual() end)
         if err is string then
            return {ok, err:match("^.+:%d+: (.+)$") or err}
         else
            return {ok, err}
         end
      end

      return tested_class.assert({
         given=assertion.given,
         should=assertion.should or "throw exception with error message",
         expected={false, assertion.expected},
         actual=wrapped_pcall(),
         debug_var=assertion.debug_var
      })
   else
      return tested_class.assert({
         given=assertion.given,
         should=assertion.should or "throw exception",
         expected=false,
         actual=pcall(function() assertion.actual() end),
         debug_var=assertion.debug_var
      })
   end
end

local function validate_double_is_installable(module: string, fn: string)
   -- if package is not loaded via tested, see if it has already been loaded and error accordingly
   if tested_class.loaded_modules[module] == nil then
      if shared.is_c_package(module) == false then
         assert(package.loaded[module] == nil, "tested.spy should be called with the module to spy on before it has been loaded")
      end

      require(module)
   end
   tested_class.loaded_modules[module] = shared.is_c_package(module) and "c" or "lua"

   assert(type(package.loaded[module]) == "table", "The module '" .. module .. "' must be a table, but appears to be a '" .. type(package.loaded[module]) .. "'")
   assert(type((package.loaded[module] as {string:any})[fn]) == "function", "Test doubles can only be installed on functions, and " .. module .. "." .. fn .. " appears to be a " .. type((package.loaded[module] as {string:any})[fn]))
end

local record TestDoubleImpl is types.TestDouble
end

function TestDoubleImpl.new<T is types.TestDouble>(module: string, fn: string, kind: types.Doubles): T
   validate_double_is_installable(module, fn)
   local self: types.TestDouble = setmetatable({}, {__index = TestDoubleImpl})

   self.module = module
   self.fn = fn
   self.kind = kind
   self.called = {}

   self.original_method = (package.loaded[module] as {string: function})[fn]

   return self
end


function TestDoubleImpl:update_called(arguments: {any}, returns: {any}, exception?: any)
   local call_result: types.DoubleCall = {
      args = arguments,
      returns = returns,
      exception = exception
   }
   table.insert(self.called, call_result)
end

function TestDoubleImpl:clear()
   self.called = {}
end

function TestDoubleImpl:revert()
   (package.loaded[self.module] as {string: function})[self.fn] = self.original_method
end

function tested_class.spy(module: string, fn: string): types.Spy
   local self: types.Spy = TestDoubleImpl.new(module, fn, "spy")
   (package.loaded[module] as {string: function})[fn] = function(...: any): any
      local packed_result = _pack(pcall(self.original_method, ...) as any)
      local err = packed_result[1] == true and packed_result[2] or nil
      self:update_called(_pack(...), packed_result, err)
      return _unpack(packed_result, 2, packed_result.n as integer)
   end
   return self
end

function tested_class.spies(module: string, functions: {string}): types.Bag
   local spies: {types.Spy} = {}
   for i, fn in ipairs(functions) do
      spies[i] = tested_class.spy(module, fn)
   end
   return {kind="bag", bag=spies}
end

local record StubPartialImpl is types.StubPartial

end

function StubPartialImpl.new(stub: types.Stub, called_with: table): types.StubPartial
   local self: types.StubPartial = setmetatable({}, {__index = StubPartialImpl})
   self.stub = stub
   self.called_with = called_with
   return self
end

function StubPartialImpl:returns(...): types.Stub
   local canned_value = {
      arguments = self.called_with,
      returns = _pack(...)
   }
   table.insert(self.stub.canned_values, canned_value)
   return self.stub
end

function StubPartialImpl:throws_exception(exception: string): types.Stub
   local canned_value: types.StubArgsResponses = {
      arguments = self.called_with,
      exception = exception
   }
   table.insert(self.stub.canned_values, canned_value)
   return self.stub
end

-- MIT licensed from https://gist.github.com/sapphyrus/fd9aeb871e3ce966cc4b0b969f62f539
-- only used for stub table argument comparison. Should double check it works with cycles...
local function deep_compare(tbl1: table, tbl2: table): boolean
   if tbl1 == tbl2 then
      return true
   elseif type(tbl1) == "table" and type(tbl2) == "table" then
      for key1, value1 in pairs(tbl1) do
         local value2 = tbl2[key1]

         if value2 == nil then
            -- avoid the type call for missing keys in tbl2 by directly comparing with nil
            return false
         elseif value1 ~= value2 then
            if type(value1) == "table" and type(value2) == "table" then
               if not deep_compare(value1 as table, value2 as table) then
                  return false
               end
            else
               return false
            end
         end
      end

      -- check for missing keys in tbl1
      for key2, _ in pairs(tbl2) do
         if tbl1[key2] == nil then
            return false
         end
      end

      return true
   end

   return false
end

function tested_class.stub(module: string, fn: string): types.Stub
   local self: types.Stub = TestDoubleImpl.new(module, fn, "stub")
   self.default_returns = _pack(nil)
   self.canned_values = {}

   function self:default(...: any): types.Stub
      self.default_returns = _pack(...)
      return self
   end

   function self:called_with(...): types.StubPartial
      return StubPartialImpl.new(self, _pack(...) as table)
   end

   function self:reset(): types.Stub
      self.default_returns = _pack(nil)
      self.canned_values = {}
   end

   (package.loaded[module] as {string: function})[fn] = function(...: any): any
      local returns = self.default_returns
      local arguments = _pack(...)

      local exception: any
      for _, value in ipairs(self.canned_values) do
         if deep_compare(value.arguments, arguments as table) then
            if value.exception ~= nil then exception = value.exception end
            returns = value.returns
            break
         end
      end

      self:update_called(arguments, returns, exception)

      if exception then error(exception, 0) end
      return _unpack(returns) as any
   end

   return self
end

function tested_class.fake(module: string, fn: string, replacement: function): types.Fake
   local self: types.Fake = TestDoubleImpl.new(module, fn, "fake")

   (package.loaded[module] as {string: function})[fn] = function(...: any): any
      local packed_result = _pack(pcall(replacement, ...) as any)
      local err = packed_result[1] == true and packed_result[2] or nil
      self:update_called(_pack(...), packed_result, err)
      return _unpack(packed_result, 2, packed_result.n as integer)
   end

   return self
end

function tested_class.fake_module(module: string, replacement: table): types.Bag
   package.loaded[module] = replacement
   local functions: {string} = {}
   for k, v in pairs(package.loaded[module] as {string: any}) do
      if type(v) == "function" then table.insert(functions, k) end
   end
   return tested_class.spies(module, functions)
end

function tested_class.run_tests(tests: {types.Tested}, options?: types.TestedAPIOptions): types.TestRunnerOutput
   local test_options = shared.convert_to_test_options(options)

   local tests_output: {types.TestedOutput} = {}
   if options and options.random then shared.fisher_yates_shuffle(tests) end
   for i, test in ipairs(tests) do
      tests_output[i] = test:_run(test_options)
   end

   return shared.combine_results(tests_output)
end

function tested_class.combine_results(tests_output: {types.TestedOutput}): types.TestRunnerOutput
   return shared.combine_results(tests_output)
end

function tested_class.format_results(tested_output: types.TestRunnerOutput, display_format?: types.DisplayFormat, show?: {types.DisplayOptions}): string
   display_format = display_format or "plain"
   assert(type(display_format) == "string", "The 'display_format' must be a string. It appears to be '" .. type(display_format) .. "'")
   assert(display_format == "plain" or display_format == "terminal" or display_format == "tap", "The display_format must be one of 'plain', 'terminal', or 'tap'. It appears to be '" .. display_format .. "'")
   if show then
      assert(type(show) == "table", "The 'show' argument must be a table. It currently appears to be a: " .. type(show))
   end
   local formatter = require("tested.results." .. display_format) as types.ResultFormatter

   -- handle the show arg
   if not show then
      show = {"fail", "exception", "unknown", "unexpected"}
   end
   local show_all = false
   for _, display_option in ipairs(show) do if display_option == "all" then show_all = true break end end
   if show_all then show = {"skip", "pass", "fail", "exception", "unknown", "expected", "unexpected"} end
   local to_display = shared.display_types(show)

   local output: {string} = {}

   output[1] = formatter.header(shared.version .. " (core)", {}, {})

   for i, test_result in ipairs(tested_output.module_results) do
      output[i+1] = formatter.results(test_result, to_display)
   end

   table.insert(output, formatter.summary(tested_output))
   return table.concat(output)
end

return tested_class
