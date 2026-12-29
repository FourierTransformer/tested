local file_loader = require("tested.file_loader")
local logging = require("tested.libs.logging")
local type types = require("tested.types")
local shared = require("tested.libs.shared")

local logger = logging.get_logger("tested.test_runner")

local record test_runner end

-- Exclude anything installed into a luarocks tree and tested's own files.
local _coverage_exclude_patterns <const> = {
   "luarocks%/.+$",
   "share/lua/[%d%.]+/.+$",
   "build/tested%/.+$",
   "src/tested%/.+$",
   "tested$",
}

local function run_with_cleanup(test_file: string, options: types.TestOptions): types.TestedOutput

   logger:info("%s: keeping track of pre-loaded packages", test_file)
   local pre_test_loaded_packages: {string: boolean} = {}
   for package_name, _ in pairs(package.loaded) do pre_test_loaded_packages[package_name] = true end

   logger:info("%s: keeping track of pre-existing module searchers", test_file)
   local pre_test_searchers: {function(string): (function(? string, ? any): (any), any)} = {}
   for index, searcher in ipairs(package.searchers or package.loaders) do
      pre_test_searchers[index] = searcher
   end

   local test_module = file_loader.load_file(test_file) as types.Tested
   if not (type(test_module) == "table" and type(test_module.tests) == "table" and type(test_module.run_only_tests) == "boolean") then
      error(test_file ..": does not return a tested object at end of file - unable to run tests", 0)
   end

   logger:info("%s: Running test file", test_file)
   local test_results = test_module:_run(options)

   logger:info("%s: Clearing out any non-C packages that were loaded", test_file)
   for package_name, _ in pairs(package.loaded) do
      if not pre_test_loaded_packages[package_name] then
         if shared.is_c_package(package_name) then
            logger:debug("%s: NOT clearing out C module: %s", test_file, package_name)
         else
            logger:debug("%s: Clearing out package: %s", test_file, package_name)
            package.loaded[package_name] = nil
         end
      end
   end

   logger:info("%s: Restoring module searchers to their pre-test state", test_file)
   local searchers = package.searchers or package.loaders
   for index = #searchers, 1, -1 do searchers[index] = nil end
   for index, searcher in ipairs(pre_test_searchers) do searchers[index] = searcher end

   collectgarbage()

   return test_results

end

function test_runner.run_tests(
   test_files: {string},
   test_options: types.TestOptions,
   test_runner_options: types.TestRunnerOptions,
   display_func: function(to_display: types.TestedOutput)
): types.TestRunnerOutput
   local luacov_loaded, luacov_runner = pcall(require, "luacov.runner")
   if test_runner_options and test_runner_options.coverage and not luacov_loaded then
      error("Code coverage requires the luacov module to be installed")
   end

   if test_runner_options.coverage then
      logger:info("Initializing luacov")
      luacov_runner.init({exclude=_coverage_exclude_patterns})
      luacov_runner.pause()
   end

   local tests_output: {types.TestedOutput} = {}

   if test_options.random then shared.fisher_yates_shuffle(test_files) end

   for i, test_file in ipairs(test_files) do
      if test_runner_options.coverage then luacov_runner.resume() end
      local test_output = run_with_cleanup(test_file, test_options)
      if test_runner_options.coverage then luacov_runner.pause() end

      display_func(test_output)
      tests_output[i] = test_output
   end

   if test_runner_options.coverage then
      luacov_runner.save_stats()
   end

   local output: types.TestRunnerOutput = shared.combine_results(tests_output)

   return output

end

return test_runner
