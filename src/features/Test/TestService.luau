const TestService = {}
TestService.__index = TestService

function TestService.on_init(self: TestService)
end

function TestService.on_start(self: TestService)
end

export type TestService = typeof(TestService)
return Service.new(TestService, { "otherService" }) :: TestService
