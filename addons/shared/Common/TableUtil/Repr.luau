--- repr - Version 1.2
-- Ozzypig - ozzypig.com - http://twitter.com/Ozzypig
--[[

local repr = require(path.to.Repr)

local myTable = {
	hello = "world",
	score = 5,
	isCool = true
}
print(repr(myTable)) --> {hello = "world", isCool = true, score = 5}

]]

const defaultSettings = {
	pretty = true,
	robloxFullName = false,
	robloxProperFullName = true,
	robloxClassName = true,
	tabs = false,
	semicolons = false,
	spaces = 3,
	sortKeys = true,
}

const keywords = {
	["and"] = true,
	["break"] = true,
	["do"] = true,
	["else"] = true,
	["elseif"] = true,
	["end"] = true,
	["false"] = true,
	["for"] = true,
	["function"] = true,
	["if"] = true,
	["in"] = true,
	["local"] = true,
	["nil"] = true,
	["not"] = true,
	["or"] = true,
	["repeat"] = true,
	["return"] = true,
	["then"] = true,
	["true"] = true,
	["until"] = true,
	["while"] = true,
}

local function isLuaIdentifier(str)
	if type(str) ~= "string" then
		return false
	end
	if #str == 0 then
		return false
	end
	if str:find("[^%d%a_]") then
		return false
	end
	if tonumber(str:sub(1, 1)) then
		return false
	end
	if keywords[str] then
		return false
	end
	return true
end

local function properFullName(object)
	if object == nil or object == game then
		return ""
	end
	local s = object.Name
	local usePeriod = true
	if not isLuaIdentifier(s) then
		s = ("[%q]"):format(s)
		usePeriod = false
	end
	if not object.Parent or object.Parent == game then
		return s
	else
		return properFullName(object.Parent) .. (usePeriod and "." or "") .. s
	end
end

local function reprImpl(v: any, settings: any, indent: string, depth: number, seen: { [any]: boolean }): string
	const tabs = indent:rep(depth)

	if type(v) == "string" then
		return ("%q"):format(v)
	elseif type(v) == "number" then
		if v == math.huge then
			return "math.huge"
		end
		if v == -math.huge then
			return "-math.huge"
		end
		return tostring(v)
	elseif type(v) == "boolean" then
		return tostring(v)
	elseif type(v) == "nil" then
		return "nil"
	elseif type(v) == "table" then
		if seen[v] then
			return "{CYCLIC}"
		end
		seen[v] = true

		-- True array: sequential integer keys starting at 1
		local count = 0
		for _ in pairs(v) do
			count += 1
		end
		const isArray = count == #v and #v > 0

		const sep = settings.semicolons and ";" or ","
		const newline = settings.pretty and ("\n" .. indent .. tabs) or " "
		-- Collected then concatenated once: growing a string per element is
		-- quadratic, and this runs over whole tables.
		local parts: { string } = { "{", (settings.pretty and ("\n" .. indent .. tabs) or "") }

		if isArray then
			for i = 1, #v do
				if i ~= 1 then
					table.insert(parts, sep .. newline)
				end
				table.insert(parts, reprImpl(v[i], settings, indent, depth + 1, seen))
			end
		else
			local keyOrder = {}
			local keyValueStrings = {}
			for k, val in pairs(v) do
				const kStr = isLuaIdentifier(k) and k or ("[" .. reprImpl(k, settings, indent, depth + 1, seen) .. "]")
				const vStr = reprImpl(val, settings, indent, depth + 1, seen)
				table.insert(keyOrder, kStr)
				keyValueStrings[kStr] = vStr
			end
			if settings.sortKeys then
				table.sort(keyOrder)
			end
			local first = true
			for _, kStr in ipairs(keyOrder) do
				if not first then
					table.insert(parts, sep .. newline)
				end
				table.insert(parts, ("%s = %s"):format(kStr, keyValueStrings[kStr]))
				first = false
			end
		end

		seen[v] = false
		if settings.pretty then
			table.insert(parts, "\n" .. tabs)
		end
		table.insert(parts, "}")
		return table.concat(parts)
	elseif typeof then
		-- Roblox types
		if typeof(v) == "Instance" then
			local name: string
			if settings.robloxProperFullName then
				name = properFullName(v)
			elseif settings.robloxFullName then
				name = v:GetFullName()
			else
				name = v.Name
			end
			return name .. (settings.robloxClassName and (" (%s)"):format(v.ClassName) or "")
		elseif typeof(v) == "Axes" then
			local s = {}
			if v.X then
				table.insert(s, reprImpl(Enum.Axis.X, settings, indent, depth + 1, seen))
			end
			if v.Y then
				table.insert(s, reprImpl(Enum.Axis.Y, settings, indent, depth + 1, seen))
			end
			if v.Z then
				table.insert(s, reprImpl(Enum.Axis.Z, settings, indent, depth + 1, seen))
			end
			return ("Axes.new(%s)"):format(table.concat(s, ", "))
		elseif typeof(v) == "BrickColor" then
			return ("BrickColor.new(%q)"):format(v.Name)
		elseif typeof(v) == "CFrame" then
			return ("CFrame.new(%s)"):format(table.concat({ v:GetComponents() }, ", "))
		elseif typeof(v) == "Color3" then
			return ("Color3.new(%g, %g, %g)"):format(v.r, v.g, v.b)
		elseif typeof(v) == "ColorSequence" then
			if #v.Keypoints > 2 then
				return ("ColorSequence.new(%s)"):format(reprImpl(v.Keypoints, settings, indent, depth + 1, seen))
			elseif v.Keypoints[1].Value == v.Keypoints[2].Value then
				return ("ColorSequence.new(%s)"):format(
					reprImpl(v.Keypoints[1].Value, settings, indent, depth + 1, seen)
				)
			else
				return ("ColorSequence.new(%s, %s)"):format(
					reprImpl(v.Keypoints[1].Value, settings, indent, depth + 1, seen),
					reprImpl(v.Keypoints[2].Value, settings, indent, depth + 1, seen)
				)
			end
		elseif typeof(v) == "ColorSequenceKeypoint" then
			return ("ColorSequenceKeypoint.new(%g, %s)"):format(
				v.Time,
				reprImpl(v.Value, settings, indent, depth + 1, seen)
			)
		elseif typeof(v) == "DockWidgetPluginGuiInfo" then
			return ("DockWidgetPluginGuiInfo.new(%s, %s, %s, %s, %s, %s, %s)"):format(
				reprImpl(v.InitialDockState, settings, indent, depth + 1, seen),
				reprImpl(v.InitialEnabled, settings, indent, depth + 1, seen),
				reprImpl(v.InitialEnabledShouldOverrideRestore, settings, indent, depth + 1, seen),
				reprImpl(v.FloatingXSize, settings, indent, depth + 1, seen),
				reprImpl(v.FloatingYSize, settings, indent, depth + 1, seen),
				reprImpl(v.MinWidth, settings, indent, depth + 1, seen),
				reprImpl(v.MinHeight, settings, indent, depth + 1, seen)
			)
		elseif typeof(v) == "Enums" then
			return "Enums"
		elseif typeof(v) == "Enum" then
			return ("Enum.%s"):format(tostring(v))
		elseif typeof(v) == "EnumItem" then
			return ("Enum.%s.%s"):format(tostring(v.EnumType), v.Name)
		elseif typeof(v) == "Faces" then
			local s = {}
			for _, enumItem in pairs(Enum.NormalId:GetEnumItems()) do
				if v[enumItem.Name] then
					table.insert(s, reprImpl(enumItem, settings, indent, depth + 1, seen))
				end
			end
			return ("Faces.new(%s)"):format(table.concat(s, ", "))
		elseif typeof(v) == "NumberRange" then
			if v.Min == v.Max then
				return ("NumberRange.new(%g)"):format(v.Min)
			else
				return ("NumberRange.new(%g, %g)"):format(v.Min, v.Max)
			end
		elseif typeof(v) == "NumberSequence" then
			if #v.Keypoints > 2 then
				return ("NumberSequence.new(%s)"):format(reprImpl(v.Keypoints, settings, indent, depth + 1, seen))
			elseif v.Keypoints[1].Value == v.Keypoints[2].Value then
				return ("NumberSequence.new(%g)"):format(v.Keypoints[1].Value)
			else
				return ("NumberSequence.new(%g, %g)"):format(v.Keypoints[1].Value, v.Keypoints[2].Value)
			end
		elseif typeof(v) == "NumberSequenceKeypoint" then
			if v.Envelope ~= 0 then
				return ("NumberSequenceKeypoint.new(%g, %g, %g)"):format(v.Time, v.Value, v.Envelope)
			else
				return ("NumberSequenceKeypoint.new(%g, %g)"):format(v.Time, v.Value)
			end
		elseif typeof(v) == "PathWaypoint" then
			return ("PathWaypoint.new(%s, %s)"):format(
				reprImpl(v.Position, settings, indent, depth + 1, seen),
				reprImpl(v.Action, settings, indent, depth + 1, seen)
			)
		elseif typeof(v) == "PhysicalProperties" then
			return ("PhysicalProperties.new(%g, %g, %g, %g, %g)"):format(
				v.Density,
				v.Friction,
				v.Elasticity,
				v.FrictionWeight,
				v.ElasticityWeight
			)
		elseif typeof(v) == "Random" then
			return "<Random>"
		elseif typeof(v) == "Ray" then
			return ("Ray.new(%s, %s)"):format(
				reprImpl(v.Origin, settings, indent, depth + 1, seen),
				reprImpl(v.Direction, settings, indent, depth + 1, seen)
			)
		elseif typeof(v) == "RBXScriptConnection" then
			return "<RBXScriptConnection>"
		elseif typeof(v) == "RBXScriptSignal" then
			return "<RBXScriptSignal>"
		elseif typeof(v) == "Rect" then
			return ("Rect.new(%g, %g, %g, %g)"):format(v.Min.X, v.Min.Y, v.Max.X, v.Max.Y)
		elseif typeof(v) == "Region3" then
			const min = v.CFrame.p + v.Size * -0.5
			const max = v.CFrame.p + v.Size * 0.5
			return ("Region3.new(%s, %s)"):format(
				reprImpl(min, settings, indent, depth + 1, seen),
				reprImpl(max, settings, indent, depth + 1, seen)
			)
		elseif typeof(v) == "Region3int16" then
			return ("Region3int16.new(%s, %s)"):format(
				reprImpl(v.Min, settings, indent, depth + 1, seen),
				reprImpl(v.Max, settings, indent, depth + 1, seen)
			)
		elseif typeof(v) == "TweenInfo" then
			return ("TweenInfo.new(%g, %s, %s, %d, %s, %g)"):format(
				v.Time,
				reprImpl(v.EasingStyle, settings, indent, depth + 1, seen),
				reprImpl(v.EasingDirection, settings, indent, depth + 1, seen),
				v.RepeatCount,
				reprImpl(v.Reverses, settings, indent, depth + 1, seen),
				v.DelayTime
			)
		elseif typeof(v) == "UDim" then
			return ("UDim.new(%g, %d)"):format(v.Scale, v.Offset)
		elseif typeof(v) == "UDim2" then
			return ("UDim2.new(%g, %d, %g, %d)"):format(v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset)
		elseif typeof(v) == "Vector2" then
			return ("Vector2.new(%g, %g)"):format(v.X, v.Y)
		elseif typeof(v) == "Vector2int16" then
			return ("Vector2int16.new(%d, %d)"):format(v.X, v.Y)
		elseif typeof(v) == "Vector3" then
			return ("Vector3.new(%g, %g, %g)"):format(v.X, v.Y, v.Z)
		elseif typeof(v) == "Vector3int16" then
			return ("Vector3int16.new(%d, %d, %d)"):format(v.X, v.Y, v.Z)
		else
			return "<Roblox:" .. typeof(v) .. ">"
		end
	else
		return "<" .. type(v) .. ">"
	end
end

local function repr(value, reprSettings)
	local settings = table.clone(defaultSettings)
	if reprSettings then
		for k, v in pairs(reprSettings) do
			settings[k] = v
		end
	end
	const indent = settings.tabs and "\t" or (" "):rep(settings.spaces)
	return reprImpl(value, settings, indent, 0, {})
end

return repr
