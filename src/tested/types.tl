-- exporting all the shared types

local record types

   -- file loader
   interface FileLoader
      load_file: function(filepath: string): any
      loader: {string: function(filepath: string): function()}
      setups: {string: function}
   end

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

   interface TestedBaseOptions
      random: boolean
      filter: string
      tags: string
   end

   interface TestedAPIOptions is TestedBaseOptions
      clock_s: function(): number
      sleep_s: function(seconds: number)
   end

   -- test running types
   interface TestOptions
      random: boolean
      filter: string
      tags_filter: function(tags: {string:boolean}): boolean
      clock_s: function(): number
      sleep_s: function(seconds: number)
   end

   interface TestRunnerOptions
      coverage: boolean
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

   enum ExpectedTestResult
      "FAIL"
      "EXCEPTION"
      "UNKNOWN"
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

   -- needed for result handling
   interface ResultFormatter
      format: string
      supports_show: boolean
      header: function(version: string, filepaths: {string}, comments: {string}): string
      results: function(tested_result: TestedOutput, test_types_to_display: {TestResult: boolean}): string
      summary: function(runner_output: TestRunnerOutput): string
   end

   -- needed for registering new file types
   interface LanguageHandler
      extension: string
      loader: function(filepath: string): function(): any
      setup: function  -- optional: registers language support for require()
   end

   -- needed for tested
   enum TestType
      "test"
      "skip"
      "only"
      "filtered"
   end

   interface Test
      kind: TestType
      name: string
      fn: function()
      options: TestedOptions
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

   interface TestedOptions
      expected: ExpectedTestResult
      run_when: boolean
      tags: {string}
      retries: integer
      retry_delay: number
   end

   enum ModuleType
      "c"
      "lua"
   end

   interface DoubleCall
      args: {any}
      returns: {any}
      exception: any
      test_double: TestDouble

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
      assert_fn: AssertFn
      original_method: function

      called: {DoubleCall}
      clear: function(self)
      _install: function(self)
      _uninstall: function(self)
      init: function(self, module: string, fn: string, kind: types.Doubles, tested: AssertFn)

      update_called: function(self, arguments: {any}, returns: {any}, exception?: any)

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

      -- moved for pre-test, then re-installed after
      _default_returns_pre: {any}
      _canned_values_pre: {types.StubArgsResponses}

      -- not sure if these should maybe be privatized.
      backup_pre_test: function(self)
      restore_pre_test: function(self)

      default: function(self, ...:any): Stub
      called_with: function(self, ...:any): StubPartial
      reset: function(self): Stub
      clone: function(self): Stub
   end
   -- interface Fake is TestDouble where self.kind == "fake" end
   interface Bag is TestDouble where self.kind == "bag" bag: {TestDouble} end

   interface InitializerOptions
      filename: string
      doubles: {TestDouble}
   end

   interface AssertCounters
      total: integer
      failed: integer
   end

   interface TestContext
      filename: string
      name: string
      counters: AssertCounters
      output: TestOutput
   end

   type AssertFn = function<T>(assertion: Assertion<T>): boolean, string

   interface TestedClass
      -- the one module level option
      install_doubles_early: boolean

      -- context helper
      test_context: TestContext
      source: string

      -- asserts
      assert: AssertFn
      assert_nil: function(assertion: BaseAssertion): boolean, string
      assert_truthy: function(assertion: BaseAssertion): boolean, string
      assert_falsy: function(assertion: BaseAssertion): boolean, string
      assert_throws_exception: function(assertion: ExceptionAssertion): boolean, string

      -- initializer
      new: function(options?: InitializerOptions): Tested

      -- Test Doubles
      loaded_modules: {string: ModuleType}
      spy: function(module: string, fn: string): Spy
      spies: function(module: string, functions: {string}): Bag
      stub: function(module: string, fn: string): Stub
      stubs: function(module: string, functions: {string}): Bag
      --fake: function(module: string, fn: string, replacement: function): Fake
      --fake_module: function(module: string, replacement: table): Bag

      -- API for running tests
      run_tests: function(tests: {Tested}, options?: TestedAPIOptions): TestRunnerOutput
      combine_results: function(tests_output: {TestedOutput}): TestRunnerOutput
      format_results: function(output: TestRunnerOutput, display_format?: DisplayFormat, show?: {DisplayOptions}): string
   end

   interface Tested
      -- properties needed to run tests
      tests: {Test}
      run_only_tests: boolean
      filename: string
      _class: TestedClass
      before_fn: function
      after_fn: function
      before_each_fn: function
      after_each_fn: function

      _install_test_doubles: function(self: Tested)
      doubles: {string: {string: TestDouble}}

      -- doubles helpers
      double: function(self, module: string, fn: string): TestDouble
      stub: function(self, module: string, fn: string): Stub

      -- actual tests
      -- teal currently doesn't support polymorphism, so we gotta kinda handle it ourselves
      test: function(self: Tested, name: string, fn_or_options: function() | TestedOptions, fn?: function())
      skip: function(self: Tested, name: string, fn_or_options: function() | TestedOptions, fn?: function())
      only: function(self: Tested, name: string, fn_or_options: function() | TestedOptions, fn?: function())

      -- lifecycle
      before: function(self: Tested, fn: function())
      after: function(self: Tested, fn: function())
      before_each: function(self: Tested, fn: function())
      after_each: function(self: Tested, fn: function())

      -- test running
      run: function(self: Tested, options?: TestedAPIOptions): TestedOutput
      _run: function(self: Tested, options?: TestOptions): TestedOutput
   end
end

return types