




local _pack = table.pack or function(...)
   local t = { ... }
   t.n = select('#', ...)
   return t
end
local _unpack = unpack or table.unpack

local doubles = { DoubleCall = {}, TestDouble = {}, Spy = {}, StubPartial = {}, Stub = {}, Fake = {} }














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

local function safe_concat(t, seperator)
   local out = {}
   for i, value in ipairs(t) do out[i] = tostring(value) end
   return table.concat(out, seperator)
end




function doubles.TestDouble:init(module, fn, kind, assert_fn)
   self.module = module
   self.fn = fn
   self.kind = kind
   self.called = {}
   self.assert_fn = assert_fn

   self.original_method = (package.loaded[module])[fn]
end

local called_meta = { __index = doubles.DoubleCall }
function doubles.DoubleCall.new(args, returns, exception, test_double)
   local self = setmetatable({}, called_meta)
   self.args = args
   self.returns = returns
   self.exception = exception
   self.test_double = test_double
   return self
end

function doubles.DoubleCall:assert_called_with(...)
   local packed_args = _pack(...)
   self.test_double.assert_fn({
      given = ("the test double %s.%s"):format(self.test_double.module, self.test_double.fn),
      should = ("be called with %s"):format(safe_concat(packed_args, ", ")),
      expected = packed_args,
      actual = self.args,
   })
end

function doubles.DoubleCall:assert_returned(...)
   local packed_return = _pack(...)
   self.test_double.assert_fn({
      given = ("the test double %s.%s"):format(self.test_double.module, self.test_double.fn),
      should = ("be returned with %s"):format(safe_concat(packed_return, ", ")),
      expected = packed_return,
      actual = self.returns,
   })
end

function doubles.DoubleCall:threw_error()
   self.test_double.assert_fn({
      given = ("the test double %s.%s"):format(self.test_double.module, self.test_double.fn),
      should = "throws an error",
      expected = true,
      actual = not not self.exception,
      debug_var = { called = self },
   })
end

function doubles.TestDouble:update_called(arguments, returns, exception)
   local call_result = doubles.DoubleCall.new(arguments, returns, exception, self)
   table.insert(self.called, call_result)
end

function doubles.TestDouble:clear()
   self.called = {}
end

function doubles.TestDouble:revert()
   (package.loaded[self.module])[self.fn] = self.original_method
end

function doubles.TestDouble:assert_called()
   self.assert_fn({
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = "be called at least once",
      expected = true,
      actual = #self.called > 0,
      debug_var = { ["times called"] = #self.called, called = self.called },
   })
end

function doubles.TestDouble:assert_called_times(times)
   self.assert_fn({
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = ("be called %d times"):format(times),
      expected = times,
      actual = #self.called,
      debug_var = { ["times called"] = #self.called, called = self.called },
   })
end

function doubles.TestDouble:assert_called_with(...)
   local packed_args = _pack(...)
   local success = false
   for _, test_call in ipairs(self.called) do
      local matched_args = deep_compare(test_call.args, packed_args)
      if matched_args == true then success = true; break end
   end
   self.assert_fn({
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = ("be called with %s"):format(safe_concat(packed_args, ", ")),
      expected = true,
      actual = success,
      debug_var = { ["times called"] = #self.called, called = self.called },
   })
end

function doubles.TestDouble:assert_returned(...)
   local packed_returns = _pack(...)
   local success = false
   for _, test_call in ipairs(self.called) do
      local matched_args = deep_compare(test_call.returns, packed_returns)
      if matched_args == true then success = true; break end
   end
   self.assert_fn({
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = ("return %s"):format(safe_concat(packed_returns, ", ")),
      expected = true,
      actual = success,
      debug_var = { ["times called"] = #self.called, called = self.called },
   })
end

function doubles.TestDouble:threw_error()
   local success = false
   for _, test_call in ipairs(self.called) do
      if test_call.exception then success = true; break end
   end
   self.assert_fn({
      given = ("the test double %s.%s"):format(self.module, self.fn),
      should = "throws an error",
      expected = true,
      actual = success,
      debug_var = { ["times called"] = #self.called, called = self.called },
   })
end


function doubles.TestDouble:first()
   assert(self.called[1] ~= nil, string.format("Attempted to get first call on %s.%s, but no calls were made", self.module, self.fn))
   return self.called[1]
end

function doubles.TestDouble:last()
   assert(self.called[#self.called] ~= nil, string.format("Attempted to get last call %s.%s, but no calls were made", self.module, self.fn))
   return self.called[#self.called]
end

function doubles.TestDouble:call(i)
   assert(self.called[i] ~= nil, string.format("Attempted to get the %d call on %s.%s, but only %d %s made", i, self.module, self.fn, #self.called, (#self.called == 1 and "call was" or "calls were")))
   return self.called[i]
end



local spy_meta = { __index = doubles.TestDouble }
function doubles.Spy.new(module, fn, assert_fn)
   local self = setmetatable({}, spy_meta)
   self:init(module, fn, "spy", assert_fn);
   (package.loaded[module])[fn] = function(...)
      local packed_result = _pack(pcall(self.original_method, ...))
      local err = packed_result[1] == false and packed_result[2] or nil
      self:update_called(_pack(...), packed_result, err)
      if err then error(err) end
      return _unpack(packed_result, 2, packed_result.n)
   end
   return self
end




local stub_partial_meta = { __index = doubles.StubPartial }
function doubles.StubPartial.new(stub, called_with)
   local self = setmetatable({}, stub_partial_meta)
   self.stub = stub
   self.called_with = called_with
   return self
end

function doubles.StubPartial:returns(...)
   local canned_value = {
      arguments = self.called_with,
      returns = _pack(...),
   }
   table.insert(self.stub.canned_values, canned_value)
   return self.stub
end

function doubles.StubPartial:throws_exception(exception)
   local canned_value = {
      arguments = self.called_with,
      exception = exception,
   }
   table.insert(self.stub.canned_values, canned_value)
   return self.stub
end

local stub_meta = { __index = doubles.Stub }
setmetatable(doubles.Stub, { __index = doubles.TestDouble })
function doubles.Stub.new(module, fn, assert_fn)
   local self = setmetatable({}, stub_meta)
   self:init(module, fn, "stub", assert_fn)
   self.default_returns = _pack(nil)
   self.canned_values = {}


   self._default_returns_pre = _pack(nil)
   self._canned_values_pre = {};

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



local function is_iterable(val)
   if type(val) == 'table' then return true end
   local mt = getmetatable(val)
   return mt and mt.__pairs and true
end

local function assert_arg_iterable(val)
   if not is_iterable(val) then
      error("iterable")
   end
end

local function cycle_aware_copy(t, cache)
   if type(t) ~= 'table' then return t end
   if cache[t] then return cache[t] end
   assert_arg_iterable(t)
   local res = {}
   cache[t] = res
   local mt = getmetatable(t)
   for k, v in pairs(t) do
      res[cycle_aware_copy(k, cache)] = cycle_aware_copy(v, cache)
   end
   setmetatable(res, mt)
   return res
end

local function deepcopy(t)
   return cycle_aware_copy(t, {})
end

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

function doubles.Stub:default(...)
   self.default_returns = _pack(...)
   return self
end

function doubles.Stub:called_with(...)
   return doubles.StubPartial.new(self, _pack(...))
end

function doubles.Stub:reset()
   self.default_returns = _pack(nil)
   self.canned_values = {}
end




local fake_meta = { __index = doubles.TestDouble }
function doubles.Fake.new(module, fn, replacement, assert_fn)
   local self = setmetatable({}, fake_meta)
   self:init(module, fn, "fake", assert_fn);

   (package.loaded[module])[fn] = function(...)
      local packed_result = _pack(pcall(replacement, ...))
      local err = packed_result[1] == false and packed_result[2] or nil
      self:update_called(_pack(...), packed_result, err)
      if err then error(err) end
      return _unpack(packed_result, 2, packed_result.n)
   end

   return self
end










return doubles
