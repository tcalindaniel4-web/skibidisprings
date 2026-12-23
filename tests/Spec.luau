--!strict
-- Small test runner: each spec returns a function(t). Used only in the local test place.
local Spec = {}

function Spec.Run(folder: Instance): (string, number)
	local lines, passed, failed = {}, 0, 0
	local modules = folder:GetChildren()
	table.sort(modules, function(a, b)
		return a.Name < b.Name
	end)
	for _, module in modules do
		if module:IsA("ModuleScript") and module.Name ~= "Spec" then
			local t: any = { Name = module.Name }
			local function fail(name: string, info: any?)
				failed += 1
				table.insert(lines, "FAIL " .. module.Name .. ": " .. name .. (if info ~= nil then "  -> " .. tostring(info) else ""))
			end
			function t.ok(name: string, value: any, info: any?)
				if value then
					passed += 1
				else
					fail(name, info)
				end
			end
			function t.eq(name: string, got: any, want: any)
				if got == want then
					passed += 1
				else
					fail(name, tostring(got) .. ", expected " .. tostring(want))
				end
			end
			function t.note(text: string)
				table.insert(lines, "     " .. module.Name .. ": " .. text)
			end
			local ok, err = pcall(function()
				(require(module) :: any)(t)
			end)
			if not ok then
				fail("stopped", err)
			end
		end
	end
	table.insert(lines, 1, passed .. " passed, " .. failed .. " failed")
	return table.concat(lines, "\n"), failed
end

return Spec
