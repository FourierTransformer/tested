local type types = require("tested.types")
local _doubles = require("tested.doubles")
local assert_table = require("tested.assert_table")
local inspect = require("tested.libs.inspect")
local logging = require("tested.libs.logging")
local shared = require("tested.libs.shared")
local tested = require("tested_object")

local logger = logging.get_logger("tested")

local tested_class: types.TestedClass = {install_doubles_early = true, loaded_modules = {}}

-- all the tested class methods
function tested_class.new(options?: types.InitializerOptions): types.Tested
   local filename: string
   tested_class.source = debug.getinfo(2, "S").short_src
   if options and options.filename ~= nil then
      assert(type(options.filename) == "string", "The option 'filename' must be a string, it currently appears to be a '" .. type(options.filename) .. "'")
      filename = options.filename
   else
      filename = tested_class.source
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
               if doubles[bagged_double.module][bagged_double.fn] ~= nil then error("A test double '".. bagged_double.fn .. "' on '" .. bagged_double.module .. "' already exists. Only one test double can be installed on a function at a time.", 2) end
               doubles[bagged_double.module][bagged_double.fn] = bagged_double
            end
         else
            if doubles[double.module] == nil then doubles[double.module] = {} end
            if doubles[double.module][double.fn] ~= nil then error("A test double '".. double.fn .. "' on '" .. double.module .. "' already exists. Only one test double can be installed on a function at a time.", 2) end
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

   if tested_class.install_doubles_early == true then
      -- ordering of all of this is _very_ important. Check first, do the requires, install the doubles.
      -- tries to ensure that modules have only been loaded once
      assert(next(tested_class.loaded_modules) == nil, "prolly use tested.install_doubles_early=false")

      for module, doubles_bundle in pairs(doubles) do
         -- a slightly leaky, but somewhat convenient abstraction
         if tested_class.loaded_modules[module] == nil then
            if shared.is_c_package(module) == false then
               assert(package.loaded[module] == nil, "test doubles should be initialized within 'tested.new' and initialization should occur before the module has been required")
            end

            local ok, err = pcall(require, module)
            if not ok then error("In '" .. debug.getinfo(3, "S").short_src .. "':' Unable to require module: " ..  module .. ". Error: " .. tostring(err), 0) end
         end
         tested_class.loaded_modules[module] = shared.is_c_package(module) and "c" or "lua"

         assert(type(package.loaded[module]) == "table", "The module '" .. module .. "' must be a table, but appears to be a '" .. type(package.loaded[module]) .. "'")
         for fn, _double in pairs(doubles_bundle) do
            assert(type((package.loaded[module] as {string:any})[fn]) == "function", "Test doubles can only be installed on functions, " .. tostring(module) .. "." .. tostring(fn) .. " appears to be: " .. type((package.loaded[module] as {string:any})[fn]))
         end
      end

      self:_install_test_doubles()
   end

   return self
end

-- because things occasionally get wrapped (assert_truthy and all the doubles assertions),
-- we need to be able to get the original line numbers
local function get_line_number(): integer
   for i = 2, 10 do
      local info = debug.getinfo(i, "Sl")
      if info then
         if info.short_src == tested_class.source then return info.currentline end
         if info.short_src == "[C]" then return debug.getinfo(i-1, "l").currentline end
      else
         break
      end
   end
   return -1
end

-- this used to live in tested_object.tl, and it wrapped the assert and replaced it
-- but it turns out wrapping the asserts results in the same issue that Lua has
-- with spies/stubs of _not_ being able to capture local versions of tested.assert
-- or those passed by value. So, instead we are swapping context tables between
-- tested.tl and tested_object.tl. This feels better and works, but there are still some
-- oddities (namely around getting back line numbers)
local function record_result(ok: boolean, err: string, assertion: types.BaseAssertion, line_number: integer)
   local counters = tested_class.test_context.counters
   counters.total = counters.total + 1
   local assertion_result: types.AssertionResult = {
      filename = tested_class.test_context.filename,
      line_number = line_number,
      given = assertion.given,
      should = assertion.should,
   }
   if ok == false then
      counters.failed = counters.failed + 1
      assertion_result.result = "FAIL"
      assertion_result.error_message = err
      if assertion.debug_var ~= nil then
         if type(assertion.debug_var) == "table" then
            assertion_result.error_message = "debug_var: " .. inspect.inspect(assertion.debug_var, {})
         else
            assertion_result.error_message = "debug_var: " .. tostring(assertion.debug_var)
         end
      end
   else
      assertion_result.result = "PASS"
   end
   table.insert(tested_class.test_context.output.assertion_results, assertion_result)
end

local function tested_assert<T>(assertion: types.Assertion<T>): boolean, string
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


function tested_class.assert<T>(assertion: types.Assertion<T>): boolean, string
   local line_number = get_line_number()
   logger:debug("%s (%s): Running assertion on line: %d", tested_class.test_context.filename, tested_class.test_context.name, line_number)
   local ok, err = tested_assert(assertion)
   record_result(ok, err, assertion, line_number)
   return ok, err
end

-- slightly special because of what it is doing. No nil checking nor type checking, so we can skip all the way to this:
local function assert_nil(assertion: types.BaseAssertion): boolean, string
   assertion.should = assertion.should or "be nil"
   if assertion.actual == nil then
      return true, ""
   end

   return false, "Actual: " .. tostring(assertion.actual) .. "\nExpected: nil"
end

function tested_class.assert_nil(assertion: types.BaseAssertion): boolean, string
   local line_number = get_line_number()
   logger:debug("%s (%s): Running assertion on line: %d", tested_class.test_context.filename, tested_class.test_context.name, line_number)
   local ok, err = assert_nil(assertion)
   record_result(ok, err, assertion, line_number)
   return ok, err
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
   if tested_class.test_context ~= nil then
      error("It appears as if the test double '" .. tostring(module) .. "." .. tostring(fn) .. "'' has been initialized during a test. Test doubles can only be initialized within 'tested.new'.")
   end
end


function tested_class.spy(module: string, fn: string): types.Spy
   validate_double_is_installable(module, fn)
   return _doubles.Spy.new(module, fn, tested_class.assert)
end

function tested_class.spies(module: string, functions: {string}): types.Bag
   local spies: {types.Spy} = {}
   for i, fn in ipairs(functions) do
      spies[i] = tested_class.spy(module, fn)
   end
   return {kind="bag", bag=spies}
end

function tested_class.stub(module: string, fn: string): types.Stub
   validate_double_is_installable(module, fn)
   return _doubles.Stub.new(module, fn, tested_class.assert)
end

function tested_class.stubs(module: string, functions: {string}): types.Bag
   local stubs: {types.Stub} = {}
   for i, fn in ipairs(functions) do
      stubs[i] = tested_class.stub(module, fn)
   end
   return {kind="bag", bag=stubs}
end

-- function tested_class.fake(module: string, fn: string, replacement: function): types.Fake
--    validate_double_is_installable(module, fn)
--    return _doubles.Fake.new(module, fn, replacement, tested_class.assert)
-- end

function tested_class.run_tests(tests: {types.Tested}, options?: types.TestedAPIOptions): types.TestRunnerOutput
   local test_options = shared.convert_to_test_options(options)

   local tests_output: {types.TestedOutput} = {}
   if options and options.random then shared.fisher_yates_shuffle(tests) end
   for i, test in ipairs(tests) do
      if tested_class.install_doubles_early == false then test:_install_test_doubles() end
      tests_output[i] = test:_run(test_options)
      -- test doubles are automatically cleaned up at the end of _run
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
