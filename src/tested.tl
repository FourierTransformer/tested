local type types = require("tested.types")
local assert_table = require("tested.assert_table")
local shared = require("tested.libs.shared")
local tested = require("tested_object")

local tested_class: types.TestedClass = {}

-- all the tested class methods
function tested_class.new(filename?: string): types.Tested
   if filename == nil then
      filename = debug.getinfo(2, "S").short_src
   end

   local self: types.Tested = {
      tests = {},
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
