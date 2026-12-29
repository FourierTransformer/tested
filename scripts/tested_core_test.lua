local lfs = require("lfs")
local tested = require("tested_core")
local tl = require("tl")

tested.install_doubles_early = false

-- allow tested_core to act as tested to run regular tests
package.preload["tested"] = function() return tested end

-- should stop the test doubles install steps during tested.new


-- local logging = require("tested.libs.logging")
-- logging.set_level("DEBUG")

-- since a lot of the tests are written in teal
tl.loader()

local function find_tests(files, test_path)
   for file in lfs.dir(test_path) do
      if not file:find("^%.") then
         local f = test_path..'/'..file
         local attr = lfs.attributes(f)
         if attr then
            if attr.mode == "directory" then
               find_tests(files, f)

            else
               local _, _, extension = file:find("^[^%.].-_test(%..-)$")
               if extension and attr.mode == "file" and (extension == ".lua" or extension == ".tl") then
                  table.insert(files, f)
               end
            end
         end
      end
   end
end

local files = {}
find_tests(files, "tests")

local tests = {}
for _, filename in ipairs(files) do
   local no_extension = filename:gsub(".lua$", "")
   no_extension = no_extension:gsub(".tl$", "")
   local lua_module = no_extension:gsub("/", ".")

   -- print(filename)

   local test = require(lua_module)
   table.insert(tests, test)
end

local test_results = tested.run_tests(tests, {tags="(not demo) and (not teal_loader) and (not run_tested)"})
print(tested.format_results(test_results, "terminal"))

if test_results.all_fully_tested then
   os.exit(0)
else
   os.exit(1)
end
