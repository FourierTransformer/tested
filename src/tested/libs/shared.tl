-- the couple of things that get shared between the tested standalone and the tested cli

local types = require("tested.types")

local record shared
   version: string
   create_tags_function: function(tags: string): function
   display_types: function(options: {types.DisplayOptions}): {types.TestResult: boolean}
   blocking_sleep: function(seconds: number)
   combine_results: function(tests_output: {types.TestedOutput}): types.TestRunnerOutput
   fisher_yates_shuffle: function(t: {any})
   convert_to_test_options: function(options: types.TestedAPIOptions): types.TestOptions
   is_c_package: function(module_name: string): boolean
end

local cli_to_display: {types.DisplayOptions:types.TestResult} = {
   ["skip"] = "SKIP",
   ["pass"] = "PASS",
   ["fail"] = "FAIL",
   ["exception"] = "EXCEPTION",
   ["unknown"] = "UNKNOWN",
   ["unexpected"] = "UNEXPECTED",
   -- ["timeout"] = "TIMEOUT"
}

shared.version = "tested v0.7.0"

shared.blocking_sleep = function(s: number) local end_time = os.clock() + s; repeat until os.clock() > end_time end

function shared.fisher_yates_shuffle(t: {any})
   for i = #t, 2, -1 do
      local j = math.random(i)
      t[i], t[j] = t[j], t[i]
   end
end

function shared.create_tags_function(tags: string): function
   if tags:match("[^a-zA-Z0-9_ ()]") then
      error("Invalid --tags expression: only letters, digits, underscores, spaces, and parentheses are allowed", 0)
   end
   local lua_expr = (tags:gsub("([a-zA-Z_][a-zA-Z0-9_]*)", function(word: string): string
      if word == "and" or word == "or" or word == "not" then return word end
      return 'tags["' .. word .. '"]'
   end))
   local tag_filter = "local tags = ... \nreturn " .. lua_expr

   global loadstring: function(string): function(), string
   local string_loader = loadstring or load
   local loaded = string_loader(tag_filter)
   if not loaded then
      error("Invalid --tags expression '" .. tags .. "': Be sure to use boolean expressions ('or', 'and', 'not', etc) when combining tags", 0)
   end
   return loaded
end

function shared.display_types(options: {types.DisplayOptions}): {types.TestResult: boolean}
   local to_display: {types.TestResult: boolean} = {}
   for _, cli_option in ipairs(options) do
      if cli_to_display[cli_option] then
         to_display[cli_to_display[cli_option]] = true
         if cli_option == "skip" then
            to_display["SKIP"] = true
         end
      else
         if cli_option == "invalid" then
            to_display["EXCEPTION"] = true
            to_display["UNKNOWN"] = true
            to_display["TIMEOUT"] = true
            to_display["UNEXPECTED"] = true
         elseif cli_option == "valid" then
            to_display["PASS"] = true
            to_display["SKIP"] = true
            to_display["FILTERED"] = true
            to_display["FAIL"] = true
            to_display["EXPECTED_FAIL"] = true
            to_display["EXPECTED_EXCEPTION"] = true
            to_display["EXPECTED_UNKNOWN"] = true
         elseif cli_option == "expected" then
            to_display["EXPECTED_FAIL"] = true
            to_display["EXPECTED_EXCEPTION"] = true
            to_display["EXPECTED_UNKNOWN"] = true
         end
      end
   end
   return to_display
end

function shared.combine_results(tests_output: {types.TestedOutput}): types.TestRunnerOutput
   local output: types.TestRunnerOutput = {
      total_time = 0,
      total_tests = 0,
      all_fully_tested = true,
      total_counts = {passed=0, failed=0, expected=0, skipped=0, filtered=0, invalid=0},
      module_results = {},
   }

   for i, test_output in ipairs(tests_output) do
      output.module_results[i] = test_output

      if test_output.fully_tested == false then output.all_fully_tested = false end
      output.total_counts.passed = output.total_counts.passed + test_output.counts.passed
      output.total_counts.failed = output.total_counts.failed + test_output.counts.failed
      output.total_counts.expected = output.total_counts.expected + test_output.counts.expected
      output.total_counts.skipped = output.total_counts.skipped + test_output.counts.skipped
      output.total_counts.filtered = output.total_counts.filtered + test_output.counts.filtered
      output.total_counts.invalid = output.total_counts.invalid + test_output.counts.invalid
      output.total_time = output.total_time + test_output.total_time
      output.total_tests = output.total_tests + #test_output.tests
   end

   return output
end

function shared.convert_to_test_options(options: types.TestedAPIOptions): types.TestOptions
   local test_options: types.TestOptions
   if options then
      assert(type(options) == "table", "The tested options should be a 'table', you have passed in a '" .. type(options) .. "'")
      if options.random then assert(type(options.random) == "boolean", "The tested option 'random' should be a 'boolean', but you passed in a '" .. type(options.random) .. "'") end
      if options.filter then assert(type(options.filter) == "string", "The tested option 'filter' should be a 'string', but you passed in a '" .. type(options.filter) .. "'") end
      if options.tags then assert(type(options.tags) == "string", "The tested option 'tags' should be a 'string', but you passed in a '" .. type(options.tags) .. "'") end
      if options.clock_s then assert(type(options.clock_s) == "function", "The tested option 'clock_s' should be a 'function', but you passed in a '" .. type(options.clock_s) .. "'") end
      if options.sleep_s then assert(type(options.sleep_s) == "function", "The tested option 'sleep_s' should be a 'function', but you passed in a '" .. type(options.sleep_s) .. "'") end
      test_options = {
         random = options.random,
         filter = options.filter,
         clock_s = options.clock_s or os.clock,
         sleep_s = options.sleep_s or shared.blocking_sleep
      }
      if options.tags then test_options.tags_filter = shared.create_tags_function(options.tags) end
   else
      test_options = {
         clock_s = os.clock,
         sleep_s = shared.blocking_sleep
      }
   end
   return test_options
end

-- from the indomitable Penlight - MIT
-- turned into an upvalue so it can be available in Lanes properly
local _searchpath = package.searchpath or function (name: string, path: string, sep: string, rep: string): string, string
     sep = sep or "."
     rep = rep or _G.package.config:sub(1,1)
     do
       local s, e = name:find(sep, nil, true)
       while s do
         name = name:sub(1, s-1) .. rep .. name:sub(e+1, -1)
         s, e = name:find(sep, s + #rep + 1, true)
       end
     end
     local tried = {}
     for m in path:gmatch('[^;]+') do
         local nm = m:gsub('?', name)
         tried[#tried+1] = nm
         local f = io.open(nm,'r')
         if f then f:close(); return nm end
     end
     return nil, "\tno file '" .. table.concat(tried, "'\n\tno file '") .. "'"
 end

function shared.is_c_package(module_name: string): boolean
   if _searchpath(module_name, package.cpath) then return true end
   return false
end

return shared
