const TestInterface = setmetatable(Interface(), {})
TestInterface.__index = Interface
-- Interface.new(steam)

function TestInterface.on_init()
end

function TestInterface.on_start()
end

function TestInterface.on_open()
end

function TestInterface.on_close()
end

return TestInterface
