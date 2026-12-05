client = nil
service = nil
Pcall = nil
Routine = nil
GetEnv = nil
origEnv = nil
logError = nil

--// Processing
return function(Vargs, GetEnv)
	local env = GetEnv(nil, {script = script})
	setfenv(1, env)

	local _G, game, script, getfenv, setfenv, workspace,
	getmetatable, setmetatable, loadstring, coroutine,
	rawequal, typeof, print, math, warn, error,  pcall,
	xpcall, select, rawset, rawget, ipairs, pairs,
	next, Rect, Axes, os, time, Faces, unpack, string, Color3,
	newproxy, tostring, tonumber, Instance, TweenInfo, BrickColor,
	NumberRange, ColorSequence, NumberSequence, ColorSequenceKeypoint,
	NumberSequenceKeypoint, PhysicalProperties, Region3int16,
	Vector3int16, require, table, type, wait,
	Enum, UDim, UDim2, Vector2, Vector3, Region3, CFrame, Ray, delay =
		_G, game, script, getfenv, setfenv, workspace,
	getmetatable, setmetatable, loadstring, coroutine,
	rawequal, typeof, print, math, warn, error,  pcall,
	xpcall, select, rawset, rawget, ipairs, pairs,
	next, Rect, Axes, os, time, Faces, unpack, string, Color3,
	newproxy, tostring, tonumber, Instance, TweenInfo, BrickColor,
	NumberRange, ColorSequence, NumberSequence, ColorSequenceKeypoint,
	NumberSequenceKeypoint, PhysicalProperties, Region3int16,
	Vector3int16, require, table, type, wait,
	Enum, UDim, UDim2, Vector2, Vector3, Region3, CFrame, Ray, delay

	local UIFolder = client.UIFolder

	local script = script

	local service = Vargs.Service
	local client = Vargs.Client

	local GetEnv = env.GetEnv

	local Anti, Core, Functions, Process, Remote, UI, Variables, Deps
	local TrackTask
	local specialPrefix
	local function Init()
		UI = client.UI;
		Anti = client.Anti;
		Core = client.Core;
		Variables = client.Variables
		Functions = client.Functions;
		Process = client.Process;
		Remote = client.Remote;
		Deps = client.Deps;

		TrackTask = service.TrackTask;

		UI.Init = nil;
	end

	local function RunLast()
		local settings = Remote.Get("Setting", {"DefaultTheme", "SpecialPrefix"}) or {}
		specialPrefix = settings.SpecialPrefix or ""
		UI.DefaultTheme = settings.DefaultTheme;
		UI.RunLast = nil;
	end

	--// Autocomplete
	local MAX_SUGGESTIONS = 50
	local PLAYER_SELECTORS = {"me", "all", "others", "random", "admins", "nonadmins", "friends"}
	local STATE_WORDS = {on = true, off = true, ["true"] = true, ["false"] = true, yes = true, no = true}

	local brickColorNames
	local materialNames

	local function getBrickColorNames(): {string}
		if not brickColorNames then
			brickColorNames = {}
			--// invalid numbers fall back to the default color, so only keep ones that round trip
			for i = 1, 1032 do
				local color = BrickColor.new(i)
				if color.Number == i then
					table.insert(brickColorNames, color.Name)
				end
			end
			table.sort(brickColorNames)
		end
		return brickColorNames
	end

	local function getMaterialNames(): {string}
		if not materialNames then
			materialNames = {}
			for _, material in Enum.Material:GetEnumItems() do
				table.insert(materialNames, material.Name)
			end
			table.sort(materialNames)
		end
		return materialNames
	end

	local function getStatNames(): {string}
		local stats, seen = {}, {}
		for _, plr in service.Players:GetPlayers() do
			local leaderstats = plr:FindFirstChild("leaderstats")
			if leaderstats then
				for _, stat in leaderstats:GetChildren() do
					if not seen[stat.Name] then
						seen[stat.Name] = true
						table.insert(stats, stat.Name)
					end
				end
			end
		end
		table.sort(stats)
		return stats
	end

	--// {arg name pattern, what it completes to, patterns that rule it out}, checked in order
	local ARG_KINDS = {
		{"colou?r", getBrickColorNames, {"color3"}},
		{"player", "players", {"id", "count", "amount", "num"}},
		{"^user", "players", {"id", "input"}},
		{"^target$", "players"},
		{"team", "teams"},
		{"material", getMaterialNames},
		{"^stat$", getStatNames},
		{"^stat%s*name$", getStatNames},
	}

	--// Splits "a/b/c" into {"a", "b", "c"}, or nil if it isn't a plain list of words
	local function splitOptions(str: string): {string}?
		str = string.match(str, "^%s*(.-)%s*$")
		if not string.find(str, "^[%w_%-]+/[%w_%-/]*[%w_%-]$") or string.find(str, "//", 1, true) then
			return nil
		end
		return string.split(str, "/")
	end

	--// Works out what kind of value a command argument takes from its name, e.g. "player", "brickcolor?" or "type? (errors/warnings)"
	--// Returns the kind ("players", "teams" or "options") and the options if there are any
	local function getArgKind(arg: string): (string?, {string}?)
		local rawName = string.match(string.gsub(arg, "%b()", ""), "^%s*(.-)[%s%?]*$")
		local name = string.lower(rawName)

		for inner in string.gmatch(arg, "%((.-)%)") do
			local lowerInner = string.lower(inner)
			if string.find(lowerInner, "default:%s*true") or string.find(lowerInner, "default:%s*false") then
				return "options", {"true", "false"}
			end

			local options = splitOptions((string.gsub(inner, "%b[]", "")))
			if options then
				return "options", options
			end
		end

		local options = splitOptions(rawName)
		if options then
			local onlyStates = true
			for _, option in options do
				if not STATE_WORDS[string.lower(option)] then
					onlyStates = false
					break
				end
			end
			if onlyStates then
				return "options", options
			end
		end

		for _, entry in ARG_KINDS do
			local pattern, kind, except = entry[1], entry[2], entry[3]
			local excluded = false
			for _, exclude in except or {} do
				if string.find(name, exclude) then
					excluded = true
					break
				end
			end
			if string.find(name, pattern) and not excluded then
				if type(kind) == "function" then
					return "options", kind()
				end
				return kind
			end
		end

		return nil
	end

	--// Adds every candidate that is, starts with or (failing that) contains what was typed, in that order
	--// Candidates are {value, ...other text it can be found by}
	local function findMatches(candidates: {{string}}, typed: string, prefix: string, skip: {[string]: boolean}?): {string}
		typed = string.lower(typed)
		local exact, starts, contains, seen = {}, {}, {}, {}

		for _, candidate in candidates do
			local value = candidate[1]
			local lowerValue = string.lower(value)
			if seen[lowerValue] or (skip and skip[lowerValue]) then
				continue
			end

			local found
			for _, key in candidate do
				key = string.lower(key)
				if key == typed then
					found = exact
					break
				elseif string.sub(key, 1, #typed) == typed then
					found = starts
				elseif not found and #typed > 1 and string.find(key, typed, 1, true) then
					found = contains
				end
			end

			if found then
				seen[lowerValue] = true
				table.insert(found, prefix .. value)
			end
		end

		table.move(starts, 1, #starts, #exact + 1, exact)
		table.move(contains, 1, #contains, #exact + 1, exact)
		if #exact > MAX_SUGGESTIONS then
			return table.move(exact, 1, MAX_SUGGESTIONS, 1, table.create(MAX_SUGGESTIONS))
		end
		return exact
	end

	--// Suggestions for one entry in a comma separated player list
	local function getPlayerMatches(typed: string, before: string, skip: {[string]: boolean}): {string}
		local first = string.sub(typed, 1, 1)
		local marker = if first == "%" or first == "-" or first == "@" then first else ""

		--// only skip entries already listed with the same marker, e.g. %red skips red when typing %
		local markedSkip = {}
		for listed in skip do
			if string.sub(listed, 1, #marker) == marker and (marker ~= "" or not string.find(listed, "^[%%%-@]")) then
				markedSkip[string.sub(listed, #marker + 1)] = true
			end
		end
		before ..= marker
		typed = string.sub(typed, #marker + 1)

		local candidates = {}
		if marker == "%" then
			for _, team in service.Teams:GetTeams() do
				table.insert(candidates, {team.Name})
			end
			return findMatches(candidates, typed, before, markedSkip)
		end

		--// selectors go first so they still show in big servers
		if marker ~= "@" then
			local selectorPrefix = specialPrefix or ""
			for _, selector in PLAYER_SELECTORS do
				table.insert(candidates, {selectorPrefix .. selector})
			end
		end

		local players = service.Players:GetPlayers()
		table.sort(players, function(a, b)
			return string.lower(a.Name) < string.lower(b.Name)
		end)
		for _, plr in players do
			table.insert(candidates, {plr.Name, plr.DisplayName})
		end

		return findMatches(candidates, typed, before, markedSkip)
	end

	getfenv().client = nil
	getfenv().service = nil
	getfenv().script = nil

	client.UI = {
		Init = Init;
		RunLast = RunLast;
		GetHolder = function()
			if UI.Holder and UI.Holder.Parent == service.PlayerGui then
				return UI.Holder
			else
				pcall(function()if UI.Holder then UI.Holder:Destroy()end end)
				local new = service.New("ScreenGui", {
					Name = service.HttpService:GenerateGUID(false),
					Parent = service.PlayerGui,
				});
				UI.Holder = new
				return UI.Holder
			end
		end;

		Prepare = function(gui)
			if true then return gui end	--// Disabled

			local gTable = UI.Get(gui,false,true)
			if gui:IsA("ScreenGui") or gui:IsA("GuiMain") then
				local new = Instance.new("TextLabel")
				new.BackgroundTransparency = 1
				new.Size = UDim2.new(1,0,1,0)
				new.Name = gui.Name
				new.Active = true
				new.Text = ""

				for ind,child in gui:GetChildren() do
					child.Parent = new
				end

				if gTable then
					gTable:Register(new)
				end

				gui:Destroy()

				return new
			else
				return gui
			end
		end;

		LoadModule = function(module, data, env)
			data = data or {}
			local function safeTableClone(t) -- TODO: Make RFC on Luau repo to allow table.clone to work with closed metatables
				local success, result = pcall(table.clone, t)

				if success then
					return result
				else
					local newT = setmetatable({}, {__index = function(_, k) return t[k] end})

					for k, v in t do
						newT[k] = v
					end

					return newT
				end
			end
			local ran, func = pcall(require, module)
			local newEnv = GetEnv(env, {
				script = module,
				client = safeTableClone(client),
				service = safeTableClone(service)
			})

			if newEnv.service.Threads then
				newEnv.service.Threads = table.clone(service.Threads)
			end

			for i,v in newEnv.client do
				if type(v) == "table" and i ~= "Variables" and i ~= "Handlers" then
					newEnv.client[i] = safeTableClone(v)
				end
			end

			if ran then
				--// Temporarily disabled NoEnv; it seems to be causing some issues(?)
				--// ~ Expertcoderz

				--[[if (data.isModifier and not data.modNoEnv) or (not data.isModifier and data.isCode and not data.NoEnv) then
					setfenv(func, env)
				end]]

				local rets = {
					TrackTask(`UI: {module:GetFullName()}`,
						--func,
						setfenv(func, newEnv),
						false,
						data,
						newEnv
					)
				}

				if rets[1] then
					return unpack(rets, 2)
				else
					warn("Error while running module", module.Name, rets[2])
					client.LogError(`Error loading {module.Name} - {rets[2]}`)
				end
			else
				warn("Error while loading module", module.Name, tostring(func))
			end
		end;

		GetNew = function(theme, name)
			local foundConfigs = {}
			local endConfig = {}

			local confFolder = Instance.new("Folder")
			local debounce = false

			local function func(theme, name, depth)
				local depth = (depth or 11) - 1

				local folder = UIFolder:FindFirstChild(theme) or UIFolder.Default
				if folder then
					local baseValue = folder:FindFirstChild("Base_Theme")
					local baseTheme = baseValue and baseValue.Value
					local foundGUI = folder:FindFirstChild(name)

					if foundGUI then
						local config = foundGUI:FindFirstChild("Config")
						table.insert(foundConfigs, {
							Theme = theme;
							Folder = folder;
							Name = name;
							Found = foundGUI;
							Config = config;
							isModule = foundGUI:IsA("ModuleScript");
						})

						if config then
							baseValue = config:FindFirstChild("BaseTheme") or baseValue
							baseTheme = baseValue and baseValue.Value
						end
					end
					if baseTheme and depth > 0 then
						if UI.DefaultTheme and baseTheme == "Default" and theme ~= UI.DefaultTheme and not debounce then
							func(UI.DefaultTheme, name, depth)
						else
							debounce = true
							func(baseTheme, name, depth)
						end
					end
				end
			end

			--// Find GUI and all default versions under it
			func(theme, name)
			confFolder.Name = "Config"

			--// Create the final config for the found GUI.

			if #foundConfigs > 0 then
				--// Combine all configs found in order  to build full config (in order of closest from target gui to furthest)
				for i,v in foundConfigs do
					if v.Config then
						for k,m in v.Config:GetChildren() do
							if not endConfig[m.Name] then
								if string.sub(m.Name, 1, 5) == "NoEnv" then
									endConfig["Code"] = m
								end

								endConfig[m.Name] = m
							end
						end
					end
				end

				--// Load all config values into the new Config folder
				for i,v in endConfig do
					v:Clone().Parent = confFolder;
				end

				--// Find next module based theme GUI if code not found or first in sequence is module (in theme)
				if foundConfigs[1].isModule then
					return foundConfigs[1].Found, foundConfigs[1].Folder, confFolder
				elseif not endConfig.Code then
					warn("Window config missing code.lua. Are your Base_Themes correct? client.UI.GetNew line 236")
				end

				--// Get rid of an old Config folder and throw the new combination Config folder in
				local found = foundConfigs[1].Found
				local new = found:Clone()
				local oldFolder = new:FindFirstChild'Config'

				-- Keep a reference to the original element in case the script relies on a dependancy
				-- found in the UI theme's directory
				local originalReferenceValue = Instance.new("ObjectValue")
				originalReferenceValue.Value = found
				originalReferenceValue.Name = "OriginalReference"
				originalReferenceValue.Parent = new

				if oldFolder then oldFolder:Destroy() end

				confFolder.Parent = new
				return new, foundConfigs[1].Folder, confFolder
			end
		end;

		Make = function(name, data, themeData)
			data = data or {}
			themeData = themeData or Variables.LastServerTheme or {Desktop = "Default"; Mobile = "Mobilius"}

			local theme = Variables.CustomTheme or (service.IsMobile() and themeData.Mobile) or themeData.Desktop
			local folder = UIFolder:FindFirstChild(theme) or UIFolder.Default

			--// Check for any childs with 'NoEnv' and trigger NoEnv
			--// Enforce NoEnv to ensure theme is using it.
			if not data.NoEnv and folder:FindFirstChild("NoEnv") then
				data.NoEnv = true
				data.modNoEnv = true
			end

			--// folder2
			local newGui, _, foundConf = UI.GetNew(theme, name)

			if newGui then
				local isModule = newGui:IsA("ModuleScript")
				local conf = newGui:FindFirstChild("Config")
				local mod = conf and (conf:FindFirstChild("Modifier") or conf:FindFirstChild("NoEnv-Modifier"))

				if mod and not data.modNoEnv then
					data.modNoEnv = string.sub(mod.Name, 1, 5) == "NoEnv"
				end

				if isModule then
					return UI.LoadModule(newGui, data, {
						script = newGui;
					})
				elseif conf and foundConf and foundConf ~= true then
					local code = foundConf:FindFirstChild("Code") or foundConf:FindFirstChild("NoEnv-Code")

					if not data.NoEnv and code then
						data.NoEnv = string.sub(code.Name, 1, 5) == "NoEnv"
					end

					local mult = foundConf.AllowMultiple

					local allowMult = mult and mult.Value or true
					local found, num = UI.Get(name)

					if not found or ((num and num>0) and allowMult) then
						local gTable,gIndex = UI.Register(newGui)

						if folder:IsA("ModuleScript") then
							local folderNoEnv = string.sub(folder.Name, 1, 5) == "NoEnv" or folder:FindFirstChild("NoEnv")

							local newEnv = GetEnv({
								script = folder,
								gTable = gTable
							})

							local ran, func = pcall(require, folder)
							local rets = {
								if folderNoEnv then pcall(func, newGui, gTable, data, newEnv) else pcall(setfenv(func, newEnv), newGui, gTable, data, newEnv)
							}

							local ran, ret = rets[1], rets[2]
							if ret ~= nil then
								if type(ret) == "userdata" and ret:IsA("ScreenGui") then
									code = (ret:FindFirstChild("Config") and (ret.Config:FindFirstChild("Code") or ret.Config:FindFirstChild("NoEnv-Code"))) or code

									if not data.NoEnv and code then
										data.NoEnv = string.sub(code.Name, 1, 5) == "NoEnv"
									end
								else
									return ret
								end
							end
						end

						newGui.Parent = Variables.GUIHolder
						newGui.Name = service.HttpService:GenerateGUID(false)

						data.gIndex = gIndex
						data.gTable = gTable

						code.Parent = conf
						code.Name = name

						if mod then
							UI.LoadModule(mod, data, {
								script = mod;
								gTable = gTable;
								Data = data;
								GUI = newGui;
								isModifier = true;
							})
						end

						return UI.LoadModule(code, data, {
							script = code;
							gTable = gTable;
							Data = data;
							GUI = newGui;
							Theme = theme;
							ThemeFolder = folder;
							isCode = true;
						})
					end
				end
			else
				print("GUI", name, "not found")
			end
		end;

		Get = function(obj,ignore,returnOne)
			local found = {}
			local num = 0
			if obj then
				for ind,g in client.GUIs do
					if g.Name ~= ignore and g.Object ~= ignore and g ~= ignore then
						if type(obj) == "string" then
							if g.Name == obj then
								found[ind] = g
								num = num+1
								if returnOne then return g end
							end
						elseif type(obj) == "userdata" then
							if service.RawEqual(g.Object, obj) then
								found[ind] = g
								num = num+1
								if returnOne then return g end
							end
						elseif type(obj) == "boolean" and obj == true then
							found[ind] = g
							num = num+1
							if returnOne then return g end
						end
					end
				end
			end
			if num<1 then
				return false
			else
				return found,num
			end
		end;

		Remove = function(name, ignore)
			local gui = UI.Get(name, ignore)
			if gui then
				for i,v in gui do
					v.Destroy()
				end
			end
		end;

		Register = function(gui, data)
			local gIndex = service.HttpService:GenerateGUID(false)
			local gTable;gTable = {
				Object = gui,
				Config = gui:FindFirstChild'Config';
				Name = gui.Name,
				Events = {},
				Class = gui.ClassName,
				Index = gIndex,
				Active = true,
				Ready = function()
					if gTable.Config then gTable.Config.Parent = nil end
					local ran,err = pcall(function()
						local obj = gTable.Object;
						if gTable.Class == "ScreenGui" or gTable.Class == "GuiMain" then
							if obj.DisplayOrder == 0 then
								obj.DisplayOrder = 90000
							end

							obj.Enabled = true
							obj.Parent = service.PlayerGui
						else
							obj.Parent = UI.GetHolder()
						end
					end);

					if ran then
						gTable.Active = true
					else
						warn("Something happened while trying to set the parent of", gTable.Name)
						warn(err)

						gTable:Destroy()
					end
				end,

				BindEvent = function(event, func)
					local signal = event:Connect(func)
					local origDisc = signal.Disconnect
					local Events = gTable.Events
					local disc = function()
						origDisc(signal)
						for i,v in Events do
							if v.Signal == signal then
								table.remove(Events, i)
							end
						end
					end

					table.insert(Events, {
						Signal = signal;
						Remove = disc
					})

					return {
						Disconnect = disc;
						disconnect = disc;
						wait = service.CheckProperty(signal, "wait") and signal.wait
					}, signal
				end,

				ClearEvents = function()
					for i,v in gTable.Events do
						v:Remove()
					end
				end,

				Destroy = function()
					pcall(function()
						if gTable.CustomDestroy then
							gTable.CustomDestroy()
						else
							service.UnWrap(gTable.Object):Destroy()
						end
					end)
					gTable.Destroyed = true
					gTable.Active = false
					client.GUIs[gIndex] = nil
					gTable.ClearEvents()
				end,

				UnRegister = function()
					client.GUIs[gIndex] = nil
					if gTable.AncestryEvent then
						gTable.AncestryEvent:Disconnect()
					end
				end,

				Register = function(tab,new)
					if not new then new = tab end

					new:SetSpecial("Destroy", gTable.Destroy)
					gTable.Object = service.Wrap(new)
					gTable.Class = new.ClassName

					if gTable.AncestryEvent then
						gTable.AncestryEvent:Disconnect()
					end

					gTable.AncestryEvent = new.AncestryChanged:Connect(function(c, parent)
						if client.GUIs[gIndex] and rawequal(c, gTable.Object) then
							if gTable.Class == "TextLabel" and parent == service.PlayerGui then
								task.wait()
								gTable.Object.Parent = UI.GetHolder()
							elseif parent == nil and not gTable.KeepAlive then
								gTable:Destroy()
							elseif parent ~= nil then
								gTable.Active = true
								client.GUIs[gIndex] = gTable
							end
						end
					end)
					client.GUIs[gIndex] = gTable
				end
			}

			if data then
				for i,v in data do
					gTable[i] = v
				end
			end

			gui.Name = service.HttpService:GenerateGUID(false)
			gTable:Register(gui)

			return gTable,gIndex
		end;

		--// Suggestions for an argument, e.g. Autocomplete("me,bo", "player") -> {"me,bob"}
		Autocomplete = function(provided: string, arg: string): {string}
			if type(provided) ~= "string" or type(arg) ~= "string" then
				return {}
			end

			local kind, options = getArgKind(arg)
			if not kind then
				return {}
			end

			--// players and teams can be given as a comma separated list, only complete the last one
			local before, typed = "", provided
			local skip = {}
			if kind ~= "options" then
				before, typed = string.match(provided, "^(.*,)(.-)$")
				if before then
					for listed in string.gmatch(string.lower(before), "([^,]+)") do
						skip[listed] = true
					end
				else
					before, typed = "", provided
				end
			end

			if kind == "players" then
				return getPlayerMatches(typed, before, skip)
			elseif kind == "teams" then
				local candidates = {}
				for _, team in service.Teams:GetTeams() do
					table.insert(candidates, {team.Name})
				end
				return findMatches(candidates, typed, before, skip)
			end

			local candidates = table.create(#options)
			for _, option in options do
				table.insert(candidates, {option})
			end
			return findMatches(candidates, typed, "", nil)
		end;
	}

	client.UI.RegisterGui = client.UI.Register
	client.UI.GetGui = client.UI.Get
	client.UI.PrepareGui = client.UI.Prepare
	client.UI.MakeGui = client.UI.Make
end
