local type types = require("tested.types")

global pack: function
global unpack: function
-- for Lua 5.1/LuaJIT
local _pack = table.pack or function<T> (...:T): table.PackTable<T>
    local t: table.PackTable<T> = { ... }
    t.n = select('#', ...)
    return t
end
local _unpack = unpack or table.unpack

local record doubles
   record DoubleCall is types.DoubleCall end
   record TestDouble is types.TestDouble end
   record Spy is types.Spy end
   record StubPartial is types.StubPartial end
   record Stub is types.Stub end
   -- record Fake is types.Fake end
end

-- MIT licensed from https://gist.github.com/sapphyrus/fd9aeb871e3ce966cc4b0b969f62f539
-- only used for stub table argument comparison. Should double check it works with cycles...
-- could use the assert tables with a little bit of effort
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

local function safe_concat<T>(t: table.PackTable<T>, seperator: string): string
   local out: {string} = {}
   for i = 1, t.n do out[i] = tostring(t[i]) end
   return table.concat(out, seperator)
end

--
-- ALL Test doubles inherit these
--
function doubles.TestDouble:init(module: string, fn: string, kind: types.Doubles, assert_fn: types.AssertFn)
   self.module = module
   self.fn = fn
   self.kind = kind
   self.called = {}
   self.assert_fn = assert_fn
end

local called_meta: metatable<types.DoubleCall> = {__index = doubles.DoubleCall}
function doubles.DoubleCall.new(args: {any}, returns: {any}, exception: any, test_double: types.TestDouble): types.DoubleCall
   local self: types.DoubleCall = setmetatable({}, called_meta)
   self.args = args
   self.returns = returns
   self.exception = exception
   self.test_double = test_double
   return self
end

function doubles.DoubleCall:assert_called_with(...)
   local packed_args = _pack(...)
   self.test_double.assert_fn{
      given = ("the test double %s.%s"):format(self.test_double.module, self.test_double.fn),
      should = ("be called with %s"):format(safe_concat(packed_args, ", ")),
      expected = packed_args,
      actual = self.args,
   }
end

function doubles.DoubleCall:assert_returned(...)
   local packed_return = _pack(...)
   self.test_double.assert_fn{
      given = ("%s.%s"):format(self.test_double.module, self.test_double.fn),
      should = ("return with %s"):format(safe_concat(packed_return, ", ")),
      expected = packed_return,
      actual = self.returns,
   }
end

function doubles.DoubleCall:assert_threw_error()
   self.test_double.assert_fn{
      given = ("the test double %s.%s"):format(self.test_double.module, self.test_double.fn),
      should = "throws an error",
      expected = true,
      actual = not not self.exception,
      debug_var = {called = self}
   }
end

function doubles.TestDouble:update_called(arguments: {any}, returns: {any}, exception?: any)
   local call_result: types.DoubleCall = doubles.DoubleCall.new(arguments, returns, exception, self)
   table.insert(self.called, call_result)
end

function doubles.TestDouble:clear()
   self.called = {}
end

function doubles.TestDouble:_uninstall()
   (package.loaded[self.module] as {string: function})[self.fn] = self.original_method
end

function doubles.TestDouble:assert_called()
   self.assert_fn{
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = "be called at least once",
      expected = true,
      actual = #self.called > 0,
      debug_var = {["times called"] = #self.called, called = self.called}
   }
end

function doubles.TestDouble:assert_called_times(times: integer)
   self.assert_fn{
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = ("be called %d times"):format(times),
      expected = times,
      actual = #self.called,
      debug_var = {["times called"] = #self.called, called = self.called}
   }
end

function doubles.TestDouble:assert_called_with(...)
   local packed_args = _pack(...)
   local success: boolean = false
   for _, test_call in ipairs(self.called) do
      local matched_args = deep_compare(test_call.args, packed_args as table)
      if matched_args == true then success = true break end
   end
   self.assert_fn{
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = ("be called with %s"):format(safe_concat(packed_args, ", ")),
      expected = true,
      actual = success,
      debug_var = {["times called"] = #self.called, called = self.called}
   }
end

function doubles.TestDouble:assert_returned(...)
   local packed_returns = _pack(...)
   local success: boolean = false
   for _, test_call in ipairs(self.called) do
      local matched_args = deep_compare(test_call.returns, packed_returns as table)
      if matched_args == true then success = true break end
   end
   self.assert_fn{
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = ("return %s"):format(safe_concat(packed_returns, ", ")),
      expected = true,
      actual = success,
      debug_var = {["times called"] = #self.called, called = self.called}
   }
end

function doubles.TestDouble:assert_threw_error()
   local success: boolean = false
   for _, test_call in ipairs(self.called) do
      if test_call.exception then success = true break end
   end
   self.assert_fn{
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = "throw an error",
      expected = true,
      actual = success,
      debug_var = {["times called"] = #self.called, called = self.called}
   }
end


function doubles.TestDouble:first(): types.DoubleCall
   assert(self.called[1] ~= nil, string.format("Attempted to get first call on %s.%s, but no calls were made", self.module, self.fn))
   return self.called[1]
end

function doubles.TestDouble:last(): types.DoubleCall
   assert(self.called[#self.called] ~= nil, string.format("Attempted to get last call %s.%s, but no calls were made", self.module, self.fn))
   return self.called[#self.called]
end

function doubles.TestDouble:call(i: integer): types.DoubleCall
   assert(self.called[i] ~= nil, string.format("Attempted to get the %d call on %s.%s, but only %d %s made", i, self.module, self.fn, #self.called, (#self.called == 1 and "call was" or "calls were")))
   return self.called[i]
end
--
-- Spy
--
local spy_meta: metatable<types.Spy> = {__index = doubles.Spy}
setmetatable(doubles.Spy, {__index=doubles.TestDouble})
function doubles.Spy.new(module: string, fn: string, assert_fn: types.AssertFn): types.Spy
   local self: types.Spy = setmetatable({}, spy_meta)
   self:init(module, fn, "spy", assert_fn)
   return self
end

function doubles.Spy:_install()
   self.original_method = (package.loaded[self.module] as {string: function})[self.fn]
   (package.loaded[self.module] as {string: function})[self.fn] = function(...: any): any
      local packed_result: table = _pack(pcall(self.original_method, ...) as any) as table
      local err = packed_result[1] == false and packed_result[2] or nil
      local return_result = _pack(_unpack(packed_result, 2, packed_result.n as integer))
      self:update_called(_pack(...), return_result, err)
      if err then error(err) end
      return _unpack(return_result)
   end
end

--
-- Stub
--
local stub_partial_meta: metatable<types.StubPartial> = {__index = doubles.StubPartial}
function doubles.StubPartial.new(stub: types.Stub, called_with: table): types.StubPartial
   local self: types.StubPartial = setmetatable({}, stub_partial_meta)
   self.stub = stub
   self.called_with = called_with
   return self
end

function doubles.StubPartial:returns(...): types.Stub
   local canned_value = {
      arguments = self.called_with,
      returns = _pack(...)
   }
   table.insert(self.stub.canned_values, canned_value)
   return self.stub
end

function doubles.StubPartial:throws_exception(exception: string): types.Stub
   local canned_value: types.StubArgsResponses = {
      arguments = self.called_with,
      exception = exception
   }
   table.insert(self.stub.canned_values, canned_value)
   return self.stub
end

local stub_meta: metatable<types.Stub> = {__index = doubles.Stub}
setmetatable(doubles.Stub, {__index=doubles.TestDouble})
function doubles.Stub.new( module: string, fn: string, assert_fn: types.AssertFn): types.Stub
   local self: types.Stub = setmetatable({}, stub_meta)
   self:init(module, fn, "stub", assert_fn)
   self.default_returns = _pack(nil)
   self.canned_values = {}

   -- storage for the "pre-test" values
   self._default_returns_pre = _pack(nil)
   self._canned_values_pre = {}

   return self
end

function doubles.Stub:_install()
   self.original_method = (package.loaded[self.module] as {string: function})[self.fn]
   (package.loaded[self.module] as {string: function})[self.fn] = function(...: any): any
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
end

-- is_iterable, assert_arg_iterable, cycle_aware_copy, and deepcopy are from Penlight - MIT
-- they have been slightly modified to be shifted out, but all functionality should remain
local function is_iterable (val): boolean
   if type(val) == 'table' then return true end
    local mt = getmetatable(val)
    return mt and mt.__pairs and true
end

local function assert_arg_iterable (val)
    if not is_iterable(val) then
        error("iterable")
    end
end

local function cycle_aware_copy<T>(t: T, cache: table): T
    if type(t) ~= 'table' then return t end
    if cache[t] then return cache[t] as T end
    assert_arg_iterable(t)
    local res: table = {}
    cache[t] = res
    local mt = getmetatable(t)
    for k,v in pairs(t as {any:any}) do
        res[cycle_aware_copy(k, cache)] = cycle_aware_copy(v, cache)
    end
    setmetatable(res as T, mt)
    return res as T
end

local function deepcopy<T>(t: T): T
    return cycle_aware_copy(t,{})
end

-- allow manipulation of stub _during_ a test
function doubles.Stub:backup_pre_test()
   self._default_returns_pre = deepcopy(self.default_returns)
   self._canned_values_pre = deepcopy(self.canned_values)
end

function doubles.Stub:restore_pre_test()
   self.default_returns = self._default_returns_pre
   self._default_returns_pre = nil

   self.canned_values = self._canned_values_pre
   self._canned_values_pre = nil
end

function doubles.Stub:default(...: any): types.Stub
   self.default_returns = _pack(...)
   return self
end

function doubles.Stub:called_with(...): types.StubPartial
   return doubles.StubPartial.new(self, _pack(...) as table)
end

function doubles.Stub:reset(): types.Stub
   self.default_returns = _pack(nil)
   self.canned_values = {}
end

--
-- Fakes
-- these honestly still just need to bake a little...
--
-- local fake_meta: metatable<types.Fake> = {__index = doubles.TestDouble}
-- function doubles.Fake.new(module: string, fn: string, replacement: function, assert_fn: types.AssertFn): types.Fake
--    local self: types.Fake = setmetatable({}, fake_meta)
--    self:init(module, fn, "fake", assert_fn)

--    (package.loaded[module] as {string: function})[fn] = function(...: any): any
--       local packed_result = _pack(pcall(replacement, ...) as any)
--       local err = packed_result[1] == false and packed_result[2] or nil
--       self:update_called(_pack(...), packed_result, err)
--       if err then error(err) end
--       return _unpack(packed_result, 2, packed_result.n as integer)
--    end

--    return self
-- end

-- function doubles.Fake.module(module: string, replacement: table): types.Bag
--    package.loaded[module] = replacement
--    local functions: {string} = {}
--    for k, v in pairs(package.loaded[module] as {string: any}) do
--       if type(v) == "function" then table.insert(functions, k) end
--    end
--    return doubles.Spy.new(module, functions)
-- end

return doubles