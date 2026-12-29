-- A shared module: require("greeting") finds it here when server/ has no greeting.luau.
local function greeting(name: string): string
    return `Welcome to the server, {name}! Drive safe.`
end

return greeting
