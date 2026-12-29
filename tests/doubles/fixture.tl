local record test_fixture
    _VERSION: string
end

test_fixture._VERSION = "1.0"
function test_fixture.add(a: number, b: number): number return a + b end
function test_fixture.multi(a: any): any, any, string return a, nil, "third" end
function test_fixture.explode() error("error-superfun") end
function test_fixture.echo<T>(v: T): T return v end
function test_fixture.greet(name: string): string return "greetings " .. name end

  return test_fixture