--[[
	Builds Dex's class database from ReflectionService.

	Reflection.FetchAPI and Reflection.FetchRMD return the API and RMD tables which are shared
	with every Dex module. Neither requires HTTP access nor bundled API dumps.
]]

local ReflectionService = game:GetService("ReflectionService")
local DataMaps = require(script.Parent:WaitForChild("Data"))

local Reflection = {}

-- Engine types whose name differs from the one Dex's property editors expect
local ENGINE_TYPE_NAMES = {
	ProtectedString = "string",
	ContentId = "string",
	-- The value may be nil, so it can't be treated as an expandable CFrame
	OptionalCoordinateFrame = "OptionalCoordinateFrame",
}

local PRIMITIVE_TYPES = {
	bool = true,
	double = true,
	float = true,
	int = true,
	int64 = true,
	string = true,
}

-- Pairs of { category, category it should be listed directly above }
local CATEGORY_OVERRIDES = {
	{ "Behavior", "Tuning" },
	{ "Appearance", "Data" },
	{ "Attachments", "Axes" },
	{ "Cylinder", "Slider" },
	{ "Localization", "Jump Settings" },
	{ "Surface", "Motion" },
	{ "Surface Inputs", "Surface" },
	{ "Part", "Surface Inputs" },
	{ "Assembly", "Surface Inputs" },
	{ "Character", "Controls" },
}

--- Returns whether the given capabilities satisfy a permit. A missing permit means the action is never possible.
local function isPermitted(capabilities: SecurityCapabilities, permit: SecurityCapabilities?): boolean
	return permit ~= nil and capabilities:Contains(permit)
end

--- Converts a ReflectionType into Dex's { Name, Category } format. Returns nil for types scripts can't represent.
local function convertType(reflectedType)
	local engineType, scriptType = reflectedType.EngineType, reflectedType.ScriptType

	if reflectedType.EnumType then
		return { Name = reflectedType.EnumType, Category = "Enum" }
	elseif reflectedType.InstanceType then
		return { Name = reflectedType.InstanceType, Category = "Class" }
	elseif not scriptType then
		return nil
	end

	local name = ENGINE_TYPE_NAMES[engineType]
	if not name then
		if scriptType == "number" then
			name = engineType -- Keeps the distinction between int, float and double
		elseif scriptType == "boolean" then
			name = "bool"
		else
			name = scriptType
		end
	end

	return { Name = name, Category = PRIMITIVE_TYPES[name] and "Primitive" or "DataType" }
end

--- Converts a ReflectedProperty. Returns nil if scripts with the given capabilities can't read it.
local function convertProperty(className: string, property, capabilities: SecurityCapabilities)
	local permits = property.Permits
	local valueType = convertType(property.Type)
	if not valueType or not isPermitted(capabilities, permits.Read) then
		return nil
	end

	local display = property.Display
	local tags = {}
	if not isPermitted(capabilities, permits.Write) then
		tags.ReadOnly = true
	end
	if display and display.DeprecationMessage then
		tags.Deprecated = true
	end
	if string.match(property.Name, "^%l") then
		tags.Hidden = true -- Legacy aliases which aren't always marked as deprecated
	end

	local category = display and display.Category or ""
	return {
		Name = property.Name,
		Class = className,
		ValueType = valueType,
		Category = if category ~= "" then category else "Other",
		Serialization = { CanSave = property.Serialized, CanLoad = property.Serialized },
		Security = { Read = permits.Read, Write = permits.Write },
		Tags = tags,
	}
end

--- Converts a ReflectedMethod or ReflectedEvent; ReturnType is only present on methods.
local function convertCallable(className: string, member)
	local parameters = {}
	for _, parameter in ipairs(member.Parameters or {}) do
		local valueType = convertType(parameter.Type)
		table.insert(parameters, {
			Name = parameter.Name,
			Type = valueType and valueType.Name or parameter.Type.EngineType,
		})
	end

	local returnType = member.ReturnType
	local valueType = returnType and convertType(returnType)
	return {
		Name = member.Name,
		Class = className,
		Parameters = parameters,
		ReturnType = returnType and (valueType and valueType.Name or returnType.EngineType),
		Tags = { Deprecated = if member.Display and member.Display.DeprecationMessage then true else nil },
		Security = member.Permits,
	}
end

--- Returns every class with a reference to its superclass entry, including classes scripts can't create.
local function buildClasses(capabilities: SecurityCapabilities)
	-- The default filter omits classes such as Player, despite their members being accessible
	-- selene: allow(undefined_variable)
	local allCapabilities = SecurityCapabilities.new(table.unpack(Enum.SecurityCapability:GetEnumItems()))
	local memberFilter = { Security = capabilities, ExcludeInherited = true }
	local classes = {}

	for _, class in ipairs(ReflectionService:GetClasses({ Security = allCapabilities })) do
		local name, permits = class.Name, class.Permits
		local tags = {}
		if not isPermitted(capabilities, permits.New) then
			tags.NotCreatable = true
		end
		if permits.GetService then
			tags.Service = true
		end
		if class.Display and class.Display.DeprecationMessage then
			tags.Deprecated = true
		end

		local properties = {}
		-- The list is nil if none of the class is accessible
		for _, property in ipairs(ReflectionService:GetPropertiesOfClass(name, memberFilter) or {}) do
			local entry = convertProperty(name, property, capabilities)
			if entry then
				table.insert(properties, entry)
			end
		end

		local entry = { Name = name, Superclass = class.Superclass, Properties = properties, Callbacks = {}, Tags = tags }
		-- Nothing needs these while Dex is loading, so they're only queried once accessed
		setmetatable(entry, {
			__index = function(self, key)
				local members
				if key == "Functions" then
					members = ReflectionService:GetMethodsOfClass(name, memberFilter)
				elseif key == "Events" then
					members = ReflectionService:GetEventsOfClass(name, memberFilter)
				else
					return nil
				end

				local result = {}
				for _, member in ipairs(members or {}) do
					table.insert(result, convertCallable(name, member))
				end
				rawset(self, key, result)
				return result
			end,
		})
		classes[name] = entry
	end

	for _, class in pairs(classes) do
		class.Superclass = classes[class.Superclass or ""]
	end

	return classes
end

--- Returns every enum and its items, keyed by enum name.
local function buildEnums()
	local enums = {}
	for _, enum in ipairs(Enum:GetEnums()) do
		local items = {}
		for _, item in ipairs(enum:GetEnumItems()) do
			table.insert(items, { Name = item.Name, Value = item.Value })
		end
		enums[tostring(enum)] = { Name = tostring(enum), Items = items, Tags = {} }
	end
	return enums
end

--- Returns the display position of each property category. Categories of base classes come first.
local function buildCategoryOrder(classes)
	local depths, sorted = {}, {}
	for name, class in pairs(classes) do
		local depth, ancestor = 0, class.Superclass
		while ancestor do
			depth += 1
			ancestor = ancestor.Superclass
		end
		depths[name] = depth
		table.insert(sorted, class)
	end
	table.sort(sorted, function(a, b)
		if depths[a.Name] ~= depths[b.Name] then
			return depths[a.Name] < depths[b.Name]
		end
		return a.Name < b.Name
	end)

	local order = {}
	for _, class in ipairs(sorted) do
		for _, property in ipairs(class.Properties) do
			if not table.find(order, property.Category) then
				table.insert(order, property.Category)
			end
		end
	end

	for _, override in ipairs(CATEGORY_OVERRIDES) do
		local position = table.find(order, override[1])
		if position and table.find(order, override[2]) then
			table.remove(order, position)
			table.insert(order, table.find(order, override[2]), override[1])
		end
	end
	table.insert(order, "Unscriptable")
	table.insert(order, "Attributes")

	local orderMap = {}
	for position, category in ipairs(order) do
		orderMap[category] = position
	end
	return orderMap
end

--- Returns the classes, enums and category order available to the calling script.
function Reflection.FetchAPI()
	-- selene: allow(undefined_variable)
	local classes = buildClasses(SecurityCapabilities.fromCurrent())

	--- Returns a class's own and inherited members of a kind, such as "Properties", sorted by name.
	local function getMember(className: string, kind: string)
		local class = classes[className]
		if not class or not class[kind] then
			return nil
		end

		local result = {}
		while class do
			table.move(class[kind], 1, #class[kind], #result + 1, result)
			class = class.Superclass
		end
		table.sort(result, function(a, b)
			return a.Name < b.Name
		end)
		return result
	end

	return {
		Classes = classes,
		Enums = buildEnums(),
		CategoryOrder = buildCategoryOrder(classes),
		GetMember = getMember,
	}
end

--- Returns Explorer and Properties display metadata for the classes in the given API.
function Reflection.FetchRMD(api)
	local classes, propertyOrders = {}, {}

	for name, class in pairs(api.Classes) do
		local tags = class.Tags
		classes[name] = {
			Name = name,
			ClassCategory = (tags.Service and "Service")
				or (tags.NotCreatable and "Other")
				or (tags.Deprecated and "Deprecated")
				or "Instance",
			ExplorerOrder = DataMaps.classExplorerOrder[name] or 9999,
			DisplayOrder = if tags.Deprecated then 101 else 100, -- Lists deprecated classes last
		}

		local orders = {}
		for _, property in ipairs(class.Properties) do
			orders[property.Name] = DataMaps.propertyPriority[property.Name]
		end
		propertyOrders[name] = orders
	end

	return { Classes = classes, Enums = {}, PropertyOrders = propertyOrders }
end

return Reflection
