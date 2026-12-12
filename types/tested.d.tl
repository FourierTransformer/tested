
local record tested

   enum ExpectedTestResult
      "FAIL"
      "EXCEPTION"
      "UNKNOWN"
   end

   interface TestedOptions
      expected: ExpectedTestResult
      run_when: boolean
      tags: {string}
      retries: integer
      retry_delay: number
   end

   interface TestedBaseOptions
      random: boolean
      filter: string
      tags: string
   end

   interface TestedAPIOptions is TestedBaseOptions
      clock_s: function(): number
      sleep_s: function(seconds: number)
   end

   interface BaseAssertion
      given: string
      should: string
      actual: any
      debug_var: any
   end

   interface Assertion<T> is BaseAssertion
      expected: T
      actual: T
   end

   interface ExceptionAssertion is BaseAssertion
      actual: function
      expected: any
   end

   enum ModuleType
      "c"
      "lua"
   end

   interface DoubleCall
      args: {any}
      returns: {any}
      exceptions: {any}

      assert_called_with: function(self, ...: any)
      assert_returned: function(self, ...: any)
      threw_error: function(self)
   end

   enum Doubles
      "spy"
      "stub"
      "fake"
      "bag"
   end

   interface TestDouble
      module: string
      fn: string
      kind: Doubles
      original_method: function

      called: {DoubleCall}
      clear: function(self)
      _install: function(self)
      _uninstall: function(self)

      -- asserts
      assert_called: function(self)
      assert_called_times: function(self, times: integer)
      assert_called_with: function(self, ...: any)
      assert_returned: function(self, ...: any)
      assert_threw_error: function(self)

      -- helpers
      first: function(self): DoubleCall
      last: function(self): DoubleCall
      call: function(self, i: integer): DoubleCall
   end

   interface StubArgsResponses
      arguments: {any}
      returns: {any}
      exception: any
   end

   interface StubPartial
      stub: Stub
      called_with: table
      returns: function(self, any): Stub
      throws_exception: function(self, exception: string): Stub
   end

   interface Spy is TestDouble where self.kind == "spy" end
   interface Stub is TestDouble where self.kind == "stub"
      default_returns: {any}
      canned_values: {StubArgsResponses}
      default: function(self, ...:any): Stub
      called_with: function(self, ...:any): StubPartial
      reset: function(self): Stub
   end
   -- interface Fake is TestDouble where self.kind == "fake" end
   interface Bag is TestDouble where self.kind == "bag" bag: {TestDouble} end

   enum DisplayFormat
      "plain"
      "terminal"
      "tap"
   end

   enum DisplayOptions
      "all"
      "valid"
      "invalid"
      "skip"
      "pass"
      "fail"
      "exception"
      "unknown"
      "expected"
      "unexpected"
      -- "timeout" -- NYI
   end

   interface Tested
      test: function(self: Tested, name: string, fn: function())
      test: function(self: Tested, name: string, options: TestedOptions, fn: function())
      skip: function(self: Tested, name: string, fn: function())
      skip: function(self: Tested, name: string, options: TestedOptions, fn: function())
      only: function(self: Tested, name: string, fn: function())
      only: function(self: Tested, name: string, options: TestedOptions, fn: function())

      -- lifecycle
      before: function(self: Tested, fn: function())
      after: function(self: Tested, fn: function())
      before_each: function(self: Tested, fn: function())
      after_each: function(self: Tested, fn: function())

      -- doubles
      doubles: {string: {string: TestDouble}}

      -- doubles helpers
      double: function(self, module: string, fn: string): TestDouble
      stub: function(self, module: string, fn: string): Stub

      -- test running
      run: function(self: Tested, options?: TestedAPIOptions): TestedOutput
   end

   enum TestResult
      "PASS"
      "FAIL"
      "SKIP"
      "FILTERED"
      "EXCEPTION"
      "TIMEOUT"
      "UNKNOWN"
      "EXPECTED_FAIL"
      "EXPECTED_EXCEPTION"
      "EXPECTED_UNKNOWN"
      "UNEXPECTED"
   end

   interface AssertionResult
      filename: string
      line_number: integer
      result: TestResult
      given: string
      should: string
      error_message: string
   end

   interface TestOutput
      name: string
      result: TestResult
      message: string
      time: number
      assertion_results: {AssertionResult}
      options: TestedOptions
      retry_attempts: {TestOutput}
   end

   interface TestCounts
      passed: integer
      failed: integer
      expected: integer
      skipped: integer
      filtered: integer
      invalid: integer
   end

   interface TestedOutput
      tests: {TestOutput}
      filename: string
      counts: TestCounts
      fully_tested: boolean
      total_time: number
   end

   interface TestRunnerOutput
      module_results: {TestedOutput}
      -- removing until we can safely retain all stats.
      -- coverage_results: {table}
      total_counts: TestCounts
      total_time: number
      total_tests: integer
      all_fully_tested: boolean
      tested_version: string
   end

   interface InitializerOptions
      filename: string
      doubles: {TestDouble}
   end

   assert: function<T>(assertion: Assertion<T>): boolean, string
   assert_nil: function(assertion: BaseAssertion): boolean, string
   assert_truthy: function(assertion: BaseAssertion): boolean, string
   assert_falsy: function(assertion: BaseAssertion): boolean, string
   assert_throws_exception: function(assertion: ExceptionAssertion): boolean, string

   -- initializer
   new: function(options?: InitializerOptions): Tested

   -- Test Doubles
   spy: function(module: string, fn: string): Spy
   spies: function(module: string, functions: {string}): Bag
   stub: function(module: string, fn: string): Stub
   stubs: function(module: string, functions: {string}): Bag
   -- fake: function(module: string, fn: string, replacement: function): Fake
   -- fake_module: function(module: string, replacement: table): Bag

   run_tests: function(tests: {Tested}, options?: TestedAPIOptions): TestRunnerOutput
   combine_results: function(tests_output: {TestedOutput}): TestRunnerOutput
   format_results: function(output: TestRunnerOutput, display_format?: DisplayFormat, show?: {DisplayOptions}): string
end

return tested
