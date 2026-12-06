local type types = require("tested.types")
local logging = require("tested.libs.logging")
local inspect = require("tested.libs.inspect")
local shared = require("tested.libs.shared")

local logger = logging.get_logger("tested")

local tested: types.Tested = {}

local options_set: {string: boolean} = {tags = true, expected = true, run_when = true, retries = true, retry_delay = true}

-- all the tested object methods
local tested_object_call_error = "on your tested object ensure you are calling ':test' and not '.test'"

local function validate_options(test_name: string, options: types.TestedOptions, filename: string)
   local error_prefix = filename .. " in \"" .. test_name .. "\": "

   for k, _ in pairs(options as {string: any}) do
      if not options_set[k] then
         error(error_prefix .. "options includes unknown value '" .. k .. "'. Options must be one of: " .. "'tags', 'expected', 'run_when', 'retries', or 'retry_delay'")
      end
   end

   if options.expected ~= nil then
      if type(options.expected) ~= "string" then
         error(error_prefix .. "options.expected takes in a 'string', but received '" .. type(options.expected) .. "'", 0)
      end
      if not (options.expected == "FAIL" or options.expected == "EXCEPTION" or options.expected == "UNKNOWN") then
         error(error_prefix .. "options.expected should be one of 'FAIL', 'EXCEPTION', or 'UNKNOWN'", 0)
      end
   end

   if options.run_when ~= nil then
      if type(options.run_when) ~= "boolean" then
         error(error_prefix .. "options.run_when takes in a 'boolean', but received '" .. type(options.run_when) .. "'", 0)
      end
   end

   if options.tags ~= nil then
      if type(options.tags) ~= "table" then
         error(error_prefix .. "options.tags takes in a '{string}', but received '" .. type(options.tags) .. "'", 0)
      end
      for i, tag in ipairs(options.tags as {string}) do
         if type(tag) ~= "string" then
            error(error_prefix .. "options.tags[" .. i .. "] should be a 'string', but received '" .. type(tag) .. "'", 0)
         end
         if tag == "and" or tag == "or" or tag == "not" then
            error(error_prefix .. "options.tags[" .. i .. "] appears to be a reserved keyword: 'and', 'or', or 'not'. Please change to a different tag name", 0)
         end
      end
   end

   if options.retries ~= nil then
      if type(options.retries) ~= "number" or (options.retries as number) ~= math.floor(options.retries as number) or (options.retries as number) < 0 then
         error(error_prefix .. "options.retries takes in a non-negative integer, but received '" .. tostring(options.retries) .. "'", 0)
      end
   end

   if options.retry_delay ~= nil then
      if type(options.retry_delay) ~= "number" or (options.retry_delay as number) < 0 then
         error(error_prefix .. "options.retry_delay takes in a non-negative number, but received '" .. tostring(options.retry_delay) .. "'", 0)
      end
   end
end

local function extract_fn_and_options(test_name: string, fn_or_options: function() | types.TestedOptions, fn?: function(), filename?: string): function(), types.TestedOptions
   local options: types.TestedOptions = {}
   if type(fn_or_options) == "function" then
      fn = fn_or_options as function()

   elseif type(fn_or_options) == "table" then
      options = fn_or_options as types.TestedOptions
      if not fn then error("a function must be provided to run a unit test") end
      fn = fn
   end

   validate_options(test_name, options, filename)

   return fn, options
end

-- teal currently doesn't support polymorphism, so we gotta kinda handle it ourselves
function tested:test(name: string, fn_or_options: function() | types.TestedOptions, fn?: function())
   assert(type(self) == "table", tested_object_call_error)
   local func, options = extract_fn_and_options(name, fn_or_options, fn, self.filename)
   table.insert(self.tests, {name=name, fn=func, options=options, kind="test"})
end

function tested:skip(name: string, fn_or_options: function() | types.TestedOptions, fn?: function())
   assert(type(self) == "table", tested_object_call_error)
   local func, options = extract_fn_and_options(name, fn_or_options, fn, self.filename)
   table.insert(self.tests, {name=name, fn=func, options=options, kind="skip"})
end

function tested:only(name: string, fn_or_options: function() | types.TestedOptions, fn?: function())
   assert(type(self) == "table", tested_object_call_error)
   local func, options = extract_fn_and_options(name, fn_or_options, fn, self.filename)
   table.insert(self.tests, {name=name, fn=func, options=options, kind="only"})
   self.run_only_tests = true
end

function tested:before(fn: function())
   assert(type(self) == "table", tested_object_call_error)
   self.before_fn = fn
end

function tested:after(fn: function())
   assert(type(self) == "table", tested_object_call_error)
   self.after_fn = fn
end

function tested:before_each(fn: function())
   assert(type(self) == "table", tested_object_call_error)
   self.before_each_fn = fn
end

function tested:after_each(fn: function())
   assert(type(self) == "table", tested_object_call_error)
   self.after_each_fn = fn
end

function tested:double(module:string, fn: string): types.TestDouble
   assert(self.doubles[module] ~= nil, "")
   assert(self.doubles[module][fn] ~= nil, "")
   return self.doubles[module][fn]
end

function tested:stub(module: string, fn: string): types.Stub
   local double = self:double(module, fn)
   if double is types.Stub then
      return double
   end
   error("Not a stub bub")
end

local function should_skip_test(test: types.Test, run_only: boolean, options: types.TestOptions): types.TestResult, string
   if run_only and test.kind ~= "only" then
      return "SKIP", "Only running 'tested:only' tests"

   elseif test.kind == "skip" then
      return "SKIP", "Test marked with 'tested:skip'"

   elseif test.options.run_when ~= nil and test.options.run_when == false then
      return "SKIP", "Condition in `run_when` returned false. Skipping test."

   elseif options and options.filter ~= nil and not string.find(test.name, options.filter) then
      return "FILTERED", "Test name does not match filter pattern '" .. options.filter .. "'"

   elseif options and options.tags_filter ~= nil then
      -- only need to create if tags have been set
      local tag_set: {string: boolean} = {}
      if test.options.tags then
         for _, tag in ipairs(test.options.tags) do tag_set[tag] = true end
      end

      if not options.tags_filter(tag_set) then
         return "FILTERED", "Test tags do not match tag filter expression"
      end
   end
   return nil, nil  -- not a skip
end

local function captured_os_exit(code: integer | boolean | nil)
   local prefix = "os.exit()"
   if code then prefix = "os.exit(" .. tostring(code) .. ")" end
   error(prefix .. " intercepted — something tried to exit out of the process", 0)
end

local record AssertCounters
   total: integer
   failed: integer
end

local function wrap_assert(self: types.Tested, test_output: types.TestOutput): AssertCounters, function()
   local original_assert = self._class.assert
   local original_assert_nil = self._class.assert_nil
   local counters: AssertCounters = {total = 0, failed = 0}

   local function record_result(ok: boolean, err: string, assertion: types.BaseAssertion, line_number: integer)
      counters.total = counters.total + 1
      local assertion_result: types.AssertionResult = {
         filename = self.filename,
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
      table.insert(test_output.assertion_results, assertion_result)
   end

   self._class.assert = function<T>(assertion: types.Assertion<T>): boolean, string
      local line_number = debug.getinfo(2, "l").currentline
      logger:debug("%s (%s): Running assertion on line: %d", self.filename, test_output.name, line_number)
      local ok, err = original_assert(assertion)
      record_result(ok, err, assertion, line_number)
      return ok, err
   end

   self._class.assert_nil = function(assertion: types.BaseAssertion): boolean, string
      local line_number = debug.getinfo(2, "l").currentline
      logger:debug("%s (%s): Running assertion on line: %d", self.filename, test_output.name, line_number)
      local ok, err = original_assert_nil(assertion)
      record_result(ok, err, assertion, line_number)
      return ok, err
   end

   local function restore()
      self._class.assert = original_assert
      self._class.assert_nil = original_assert_nil
   end

   return counters, restore
end


local function swap_os_exit(test_fn: function): function(code: integer | boolean | nil)
   local original_os_exit: function(code: integer | boolean | nil)
   if _VERSION == "Lua 5.1" then
      global getfenv: function(any): {string:{string:function}}
      original_os_exit = getfenv(test_fn).os.exit
      getfenv(test_fn).os.exit = captured_os_exit
   else
      original_os_exit = os.exit
      os.exit = captured_os_exit
   end
   return original_os_exit
end

local function clear_test_doubles_and_backup_stubs(self: types.Tested)
   for _module, doubles_bundle in pairs(self.doubles) do
      for _fn, double in pairs(doubles_bundle) do
         double:clear()
         if double is types.Stub then
            double:backup_pre_test()
         end
      end
   end
end

local function restore_stubs(self: types.Tested)
   for _module, doubles_bundle in pairs(self.doubles) do
      for _fn, double in pairs(doubles_bundle) do
         if double is types.Stub then
            double:restore_pre_test()
         end
      end
   end
end

local function revert_test_doubles(self: types.Tested)
   for _module, doubles_bundle in pairs(self.doubles) do
      for _function, double in pairs(doubles_bundle) do
         double:clear()
         double:revert()
      end
   end
end

local function xpcall_handler(e: any): string
   local msg = type(e) == "string" and (e as string) or tostring(e)
   return msg .. debug.traceback("", 2)
end

local function set_result(ok: boolean, err: string, total_assertions: integer, assert_failed_count: integer, test_output: types.TestOutput)
   if ok == false then
      test_output.result = "EXCEPTION"
      test_output.message = err

   elseif total_assertions == 0 then
      test_output.result = "UNKNOWN"
      test_output.message = "No assertions run during test"

   elseif assert_failed_count == 0 then
      test_output.result = "PASS"
      test_output.message = "All assertions have passed"

   else
      test_output.result = "FAIL"
      test_output.message = assert_failed_count .. " assertions have failed"
   end
end

local function restore_os_exit(test_fn: function, original: function(code: integer | boolean | nil))
   if _VERSION == "Lua 5.1" then
      getfenv(test_fn).os.exit = original
   else
      os.exit = original
   end
end


local function adjust_for_expected(expected: types.ExpectedTestResult, test_output: types.TestOutput)
   if expected ~= nil then
      if test_output.result == expected as types.TestResult then
         if expected == "EXCEPTION" then
            test_output.result = "EXPECTED_EXCEPTION"
         elseif expected == "UNKNOWN" then
            test_output.result = "EXPECTED_UNKNOWN"
         elseif expected == "FAIL" then
            test_output.result = "EXPECTED_FAIL"
         end
      else
         test_output.message = "Expected test result to be " .. expected .. ", but came back as " .. test_output.result .. "\n" .. test_output.message
         test_output.result = "UNEXPECTED"
      end
   end
end

local function add_up_test_results(test_output: types.TestOutput, test_counts: types.TestCounts)
   if test_output.result == "PASS" then
      test_counts.passed = test_counts.passed + 1

   elseif test_output.result == "FAIL" then
      test_counts.failed = test_counts.failed + 1

   elseif test_output.result == "EXPECTED_FAIL" or test_output.result == "EXPECTED_EXCEPTION" or test_output.result == "EXPECTED_UNKNOWN" then
      test_counts.expected = test_counts.expected + 1

   elseif test_output.result == "EXCEPTION" or test_output.result == "UNKNOWN" or test_output.result == "UNEXPECTED" then
      test_counts.invalid = test_counts.invalid + 1

   elseif test_output.result == "SKIP" then
      test_counts.skipped = test_counts.skipped + 1

   elseif test_output.result == "FILTERED" then
      test_counts.filtered = test_counts.filtered + 1

   end
end

local function run_test(self: types.Tested, test: types.Test, test_output: types.TestOutput)
   clear_test_doubles_and_backup_stubs(self)

   if self.before_each_fn then logger:debug("%s: Running before_each function", self.filename) self.before_each_fn() end

   local assertions, restore = wrap_assert(self, test_output)
   local original_os_exit = swap_os_exit(test.fn)

   local ok, err = xpcall(test.fn, xpcall_handler) as (boolean, string)
   set_result(ok, err, assertions.total, assertions.failed, test_output)
   logger:debug("%s (%s): Current Test Result: %s", self.filename, test.name, test_output.result)

   restore_os_exit(test.fn, original_os_exit)
   restore()
   restore_stubs(self)

   -- only adjust for tests that are run. Otherwise the skips when filtering or tested.skip will trigger
   adjust_for_expected(test.options.expected, test_output)

   if self.after_each_fn then logger:debug("%s: Running after_each function", self.filename) self.after_each_fn() end
end

function tested:_run(options?: types.TestOptions): types.TestedOutput
   if options and options.random then
      math.randomseed(os.time())
      shared.fisher_yates_shuffle(self.tests)
   end

   local test_results: types.TestedOutput = {
      counts = {passed=0, failed=0, expected=0, skipped=0, filtered=0, invalid=0},
      tests = {},
      -- test_runner passes the filename in, if no tests are declared in a file the filename will not be surmised
      -- this will at least allow tests run via test_runner without any tests in them to show up nicely.
      filename = self.filename,
      fully_tested = false,
      total_time = 0,
   }

   if self.before_fn then logger:debug("%s: Running before function", self.filename) self.before_fn() end

   for i, test in ipairs(self.tests) do
      -- setup
      local retry_attempts: {types.TestOutput} = {}

      -- crate a test_result, could become a "retry_attempt" if we end up retrying
      local test_result: types.TestOutput = {assertion_results = {}, name = test.name, options = test.options}

      local skip_result, skip_message = should_skip_test(test, self.run_only_tests, options)
      local start = options.clock_s()

      if skip_result then
         logger:debug("%s (%s): Determined test should be skipped", self.filename, test.name)
         test_result.result = skip_result
         test_result.message = skip_message

      else
         logger:debug("%s (%s): Running test", self.filename, test.name)
         run_test(self, test, test_result)
      end

      test_result.time = options.clock_s() - start

      local result = test_result.result
      local is_passing = result == "PASS" or result == "EXPECTED_FAIL" or result == "EXPECTED_EXCEPTION" or result == "EXPECTED_UNKNOWN"

      -- retry
      local retry_count = 0
      if test.options.retries and not skip_result and not is_passing and test.options.retries > 0 then -- retry_count < max_retries then
         while retry_count < test.options.retries do
            logger:debug("%s (%s): Retrying test %d/%d", self.filename, test.name, retry_count + 1, test.options.retries)
            table.insert(retry_attempts, test_result)
            retry_count = retry_count + 1
            if test.options.retry_delay and options.sleep_s then
               options.sleep_s(test.options.retry_delay)
            end
            test_result = {assertion_results = {}, name = test.name, options = test.options}
            run_test(self, test, test_result)
         end
      end

      -- use the "whole" time (with retries + sleeps) for the test time
      if retry_count > 0 then
         test_result.time = (options.clock_s() - start)
      end

      logger:debug("%s (%s): Final Test Result: %s", self.filename, test.name, test_result.result)

      -- always add up at the end!
      add_up_test_results(test_result, test_results.counts)

      -- insert test_result into test_results + increase total_time
      test_result.retry_attempts = retry_attempts
      test_results.tests[i] = test_result
      test_results.total_time = test_results.total_time + test_result.time
   end

   if self.after_fn then logger:debug("%s: Running after function", self.filename) self.after_fn() end
   revert_test_doubles(self)
   self.doubles = nil

   if test_results.counts.failed == 0 and test_results.counts.invalid == 0 then
      test_results.fully_tested = true
   end

   return test_results
end

function tested:run(options?: types.TestedAPIOptions): types.TestedOutput
   assert(type(self) == "table", tested_object_call_error)
   local test_options = shared.convert_to_test_options(options)
   return self:_run(test_options)
end

return tested