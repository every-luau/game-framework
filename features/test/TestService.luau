--!nonstrict

--[=[
    @class TestService
    @server

    TestService was generated using modulify.
]=]

--[ Dependencies ]--
const Service = require("@shared/Lifecycles/Service")

--[ Types ]--

--[ Constants ]--

--[ TestService ]--
const TestService = Service.new({
	enabled = true,
	priority = 1,
})

function TestService.OnInit(self: TestService)
	print("Hello OnInit!")
end

function TestService.OnStart(self: TestService)
	print("Hello OnStart!")
end

export type TestService = typeof(TestService)
return TestService
