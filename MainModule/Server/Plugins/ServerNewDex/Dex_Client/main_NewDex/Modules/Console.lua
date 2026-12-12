--[[
	Console App Module

	Yes this does not exist on original Dex
	]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Dex_RemoteFunction = ReplicatedStorage:WaitForChild("NewDex_Event") :: RemoteFunction

-- Common Locals
local Main, Lib, Apps, Settings -- Main Containers
local Explorer, Properties, Console, Notebook -- Major Apps
local API, RMD, env, service, plr, create, createSimple -- Main Locals

local function initDeps(data)
	Main = data.Main
	Lib = data.Lib
	Apps = data.Apps
	Settings = data.Settings

	API = data.API
	RMD = data.RMD
	env = data.env
	service = data.service
	plr = data.plr
	create = data.create
	createSimple = data.createSimple
end

local function initAfterMain()
	Explorer = Apps.Explorer
	Properties = Apps.Properties
	Console = Apps.Console
	Notebook = Apps.Notebook
end

local function main()
	local Console = {}

	local window, ConsoleFrame

	local OutputLimit = 500 -- Same as Roblox Console.

	local G2L = {}

	-- StarterGui.ScreenGui
	window = Lib.Window.new()
	window:SetTitle("Console")
	window:Resize(500, 400)
	Console.Window = window

	-- StarterGui.ScreenGui.Console
	ConsoleFrame = Instance.new("ImageButton")
	ConsoleFrame.Parent = window.GuiElems.Content
	ConsoleFrame["BorderSizePixel"] = 0
	ConsoleFrame["AutoButtonColor"] = false
	ConsoleFrame["BackgroundTransparency"] = 1
	ConsoleFrame["BackgroundColor3"] = Color3.fromRGB(47, 47, 47)
	ConsoleFrame["Selectable"] = false
	ConsoleFrame["Size"] = UDim2.fromScale(1, 1)
	ConsoleFrame["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	ConsoleFrame["Name"] = [[Console]]
	ConsoleFrame["Position"] = UDim2.new(0, 0, 0, 0)

	G2L["backgroundOutput"] = Instance.new("Frame")
	G2L["backgroundOutput"].Parent = ConsoleFrame
	G2L["backgroundOutput"]["BorderSizePixel"] = 0
	G2L["backgroundOutput"]["BackgroundColor3"] = Color3.fromRGB(36, 36, 36)
	G2L["backgroundOutput"]["Name"] = [[BackgroundOutput]]
	G2L["backgroundOutput"]["AnchorPoint"] = Vector2.new(0, 0)
	G2L["backgroundOutput"]["Position"] = UDim2.new(0, 4, 0, 23)
	G2L["backgroundOutput"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["backgroundOutput"]["ZIndex"] = 1

	local scrollbar = Lib.ScrollBar.new()
	scrollbar.Gui.Parent = ConsoleFrame
	scrollbar.Gui.Position = UDim2.new(1, -20, 0, 23)
	scrollbar.Gui.Up.ZIndex = 3
	scrollbar.Gui.Down.ZIndex = 3

	-- StarterGui.ScreenGui.Console.Output
	G2L["a"] = Instance.new("ScrollingFrame")
	G2L["a"].Parent = ConsoleFrame
	G2L["a"]["Active"] = true
	G2L["a"]["BorderSizePixel"] = 0
	G2L["a"]["CanvasSize"] = UDim2.new(0, 0, 0, 0)
	G2L["a"]["TopImage"] = ""
	G2L["a"]["BackgroundColor3"] = Color3.fromRGB(36, 36, 36)
	G2L["a"].BackgroundTransparency = 1
	G2L["a"]["Name"] = [[Output]]
	G2L["a"]["ScrollBarImageTransparency"] = 0
	G2L["a"]["BottomImage"] = ""
	G2L["a"]["AnchorPoint"] = Vector2.new(0, 0)
	G2L["a"]["AutomaticCanvasSize"] = Enum.AutomaticSize.Y
	G2L["a"]["Position"] = UDim2.new(0, 4, 0, 23)
	G2L["a"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["a"].ScrollBarImageColor3 = Color3.fromRGB(70, 70, 70)
	G2L["a"]["ScrollBarThickness"] = 16
	G2L["a"]["ZIndex"] = 1

	-- Space left under the output
	local function setBottomPadding(padding)
		local offset = -23 - padding
		G2L["backgroundOutput"].Size = UDim2.new(1, -8, 1, offset)
		G2L["a"].Size = UDim2.new(1, -8, 1, offset)
		scrollbar.Gui.Size = UDim2.new(0, 16, 1, offset)
	end
	setBottomPadding(4)

	if Settings.Window.Transparency then
		G2L["a"].BackgroundTransparency = Settings.Window.Transparency
	end

	G2L["a"]:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(function()
		if G2L["a"].AbsoluteCanvasSize ~= G2L["a"].AbsoluteWindowSize then
			scrollbar.Gui.Visible = true
		else
			scrollbar.Gui.Visible = false
		end
	end)

	-- StarterGui.ScreenGui.Console.Output.UIListLayout
	G2L["b"] = Instance.new("UIListLayout")
	G2L["b"].Parent = G2L["a"]
	G2L["b"]["SortOrder"] = Enum.SortOrder.LayoutOrder

	-- StarterGui.ScreenGui.Console.Output.UIStroke
	G2L["c"] = Instance.new("UIStroke")
	G2L["c"].Parent = G2L["a"]
	G2L["c"]["Transparency"] = 0.7
	G2L["c"]["Thickness"] = 1.25
	G2L["c"]["Color"] = Color3.fromRGB(12, 12, 12)

	-- StarterGui.ScreenGui.Console.Output.OutputTextSize
	G2L["d"] = Instance.new("NumberValue")
	G2L["d"].Parent = G2L["a"]
	G2L["d"]["Name"] = [[OutputTextSize]]
	G2L["d"]["Value"] = 15

	-- StarterGui.ScreenGui.Console.Output.OutputLimit
	G2L["e"] = Instance.new("NumberValue")
	G2L["e"].Parent = G2L["a"]
	G2L["e"]["Name"] = [[OutputLimit]]
	G2L["e"]["Value"] = OutputLimit

	-- StarterGui.ScreenGui.Console.Output.UIPadding
	G2L["f"] = Instance.new("UIPadding")
	G2L["f"].Parent = G2L["a"]
	G2L["f"]["PaddingTop"] = UDim.new(0, 2)

	-- StarterGui.ScreenGui.Console.TextSizeBox
	G2L["10"] = Instance.new("Frame")
	G2L["10"].Parent = ConsoleFrame
	G2L["10"]["BorderSizePixel"] = 0
	G2L["10"]["BackgroundColor3"] = Color3.fromRGB(37, 37, 37)
	G2L["10"]["ClipsDescendants"] = true
	G2L["10"]["Size"] = UDim2.new(0, 37, 0, 15)
	G2L["10"]["Position"] = UDim2.new(0, 4, 0, 4)
	G2L["10"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["10"]["Name"] = [[TextSizeBox]]

	-- StarterGui.ScreenGui.Console.TextSizeBox.TextBox
	G2L["11"] = Instance.new("TextBox")
	G2L["11"].Parent = G2L["10"]
	G2L["11"]["PlaceholderColor3"] = Color3.fromRGB(108, 108, 108)
	G2L["11"]["BorderSizePixel"] = 0
	G2L["11"]["TextWrapped"] = true
	G2L["11"]["TextSize"] = 15
	G2L["11"]["TextColor3"] = Color3.fromRGB(211, 211, 211)
	G2L["11"]["TextScaled"] = true
	G2L["11"]["BackgroundColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["11"]["FontFace"] =
		Font.new([[rbxasset://fonts/families/Inconsolata.json]], Enum.FontWeight.Regular, Enum.FontStyle.Normal)
	G2L["11"]["PlaceholderText"] = [[Size]]
	G2L["11"]["Size"] = UDim2.new(1, 0, 1, 0)
	G2L["11"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["11"]["Text"] = [[]]
	G2L["11"]["BackgroundTransparency"] = 1

	-- StarterGui.ScreenGui.Console.TextSizeBox.TextBox.UIPadding
	G2L["12"] = Instance.new("UIPadding")
	G2L["12"].Parent = G2L["11"]
	G2L["12"]["PaddingTop"] = UDim.new(0, 2)
	G2L["12"]["PaddingRight"] = UDim.new(0, 5)
	G2L["12"]["PaddingLeft"] = UDim.new(0, 5)
	G2L["12"]["PaddingBottom"] = UDim.new(0, 2)

	-- StarterGui.ScreenGui.Console.TextSizeBox.UIStroke
	G2L["13"] = Instance.new("UIStroke")
	G2L["13"].Parent = G2L["10"]
	G2L["13"]["Transparency"] = 0.65
	G2L["13"]["Thickness"] = 1.25

	-- StarterGui.ScreenGui.Console.Clear
	G2L["14"] = Instance.new("ImageButton")
	G2L["14"].Parent = ConsoleFrame
	G2L["14"]["BorderSizePixel"] = 0
	G2L["14"]["BackgroundColor3"] = Color3.fromRGB(57, 57, 57)
	G2L["14"]["Size"] = UDim2.new(0, 37, 0, 15)
	G2L["14"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["14"]["Name"] = [[Clear]]
	G2L["14"]["Position"] = UDim2.new(1, -42, 0, 4)

	-- StarterGui.ScreenGui.Console.Clear.TextLabel
	G2L["15"] = Instance.new("TextLabel")
	G2L["15"].Parent = G2L["14"]
	G2L["15"]["TextWrapped"] = true
	G2L["15"]["Interactable"] = false
	G2L["15"]["BorderSizePixel"] = 0
	G2L["15"]["TextSize"] = 20
	G2L["15"]["TextScaled"] = true
	G2L["15"]["BackgroundColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["15"]["FontFace"] =
		Font.new([[rbxasset://fonts/families/SourceSansPro.json]], Enum.FontWeight.Regular, Enum.FontStyle.Normal)
	G2L["15"]["TextColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["15"]["BackgroundTransparency"] = 1
	G2L["15"]["Size"] = UDim2.new(1, 0, 1, 0)
	G2L["15"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["15"]["Text"] = [[Clear]]

	-- StarterGui.ScreenGui.Console.Clear.UIPadding
	G2L["16"] = Instance.new("UIPadding")
	G2L["16"].Parent = G2L["14"]
	G2L["16"]["PaddingTop"] = UDim.new(0, 1)
	G2L["16"]["PaddingBottom"] = UDim.new(0, 1)

	-- StarterGui.ScreenGui.Console.OutputTemplate
	G2L["17"] = Instance.new("TextBox")
	G2L["17"].Parent = ConsoleFrame
	G2L["17"]["Visible"] = false
	G2L["17"]["Active"] = false
	G2L["17"]["Name"] = [[OutputTemplate]]
	G2L["17"]["TextXAlignment"] = Enum.TextXAlignment.Left
	G2L["17"]["BorderSizePixel"] = 0
	G2L["17"]["TextEditable"] = false
	G2L["17"]["TextWrapped"] = true
	G2L["17"]["TextSize"] = 15
	G2L["17"]["TextColor3"] = Color3.fromRGB(171, 171, 171)
	G2L["17"]["BackgroundColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["17"]["RichText"] = true
	G2L["17"]["FontFace"] =
		Font.new([[rbxasset://fonts/families/SourceSansPro.json]], Enum.FontWeight.Regular, Enum.FontStyle.Normal)
	G2L["17"]["AutomaticSize"] = Enum.AutomaticSize.Y
	G2L["17"]["Selectable"] = false
	G2L["17"]["ClearTextOnFocus"] = false
	G2L["17"]["Size"] = UDim2.new(1, 0, 0, 1)
	G2L["17"]["Position"] = UDim2.new(0, 20, 0, 0)
	G2L["17"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["17"]["Text"] = [[(timestamp) <font color="rgb(255, 255, 255)">Output</font>]]
	G2L["17"]["BackgroundTransparency"] = 1

	-- StarterGui.ScreenGui.Console.OutputTemplate.UIPadding
	G2L["18"] = Instance.new("UIPadding")
	G2L["18"].Parent = G2L["17"]
	G2L["18"]["PaddingRight"] = UDim.new(0, 6)
	G2L["18"]["PaddingLeft"] = UDim.new(0, 6)

	-- StarterGui.ScreenGui.Console.CtrlScroll
	G2L["19"] = Instance.new("ImageButton")
	G2L["19"].Parent = ConsoleFrame
	G2L["19"]["BorderSizePixel"] = 0
	G2L["19"]["BackgroundColor3"] = Color3.fromRGB(57, 57, 57)
	G2L["19"]["Size"] = UDim2.new(0, 60, 0, 15)
	G2L["19"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["19"]["Name"] = [[CtrlScroll]]
	G2L["19"]["Position"] = UDim2.new(0, 46, 0, 4)

	-- StarterGui.ScreenGui.Console.CtrlScroll.TextLabel
	G2L["1a"] = Instance.new("TextLabel")
	G2L["1a"].Parent = G2L["19"]
	G2L["1a"]["TextWrapped"] = true
	G2L["1a"]["Interactable"] = false
	G2L["1a"]["BorderSizePixel"] = 0
	G2L["1a"]["TextSize"] = 20
	G2L["1a"]["TextScaled"] = true
	G2L["1a"]["BackgroundColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["1a"]["FontFace"] =
		Font.new([[rbxasset://fonts/families/SourceSansPro.json]], Enum.FontWeight.Regular, Enum.FontStyle.Normal)
	G2L["1a"]["TextColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["1a"]["BackgroundTransparency"] = 1
	G2L["1a"]["Size"] = UDim2.new(1, 0, 1, 0)
	G2L["1a"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["1a"]["Text"] = [[Ctrl Scroll]]

	-- StarterGui.ScreenGui.Console.CtrlScroll.UIPadding
	G2L["1b"] = Instance.new("UIPadding")
	G2L["1b"].Parent = G2L["19"]
	G2L["1b"]["PaddingTop"] = UDim.new(0, 1)
	G2L["1b"]["PaddingBottom"] = UDim.new(0, 1)

	-- StarterGui.ScreenGui.Console.AutoScroll
	G2L["20"] = Instance.new("ImageButton")
	G2L["20"].Parent = ConsoleFrame
	G2L["20"]["BorderSizePixel"] = 0
	G2L["20"]["BackgroundColor3"] = Color3.fromRGB(57, 57, 57)
	G2L["20"]["Size"] = UDim2.new(0, 60, 0, 15)
	G2L["20"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["20"]["Name"] = [[AutoScroll]]
	G2L["20"]["Position"] = UDim2.new(0, 110, 0, 4)

	-- StarterGui.ScreenGui.Console.AutoScroll.TextLabel
	G2L["1e"] = Instance.new("TextLabel")
	G2L["1e"].Parent = G2L["20"]
	G2L["1e"]["TextWrapped"] = true
	G2L["1e"]["Interactable"] = false
	G2L["1e"]["BorderSizePixel"] = 0
	G2L["1e"]["TextSize"] = 20
	G2L["1e"]["TextScaled"] = true
	G2L["1e"]["BackgroundColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["1e"]["FontFace"] =
		Font.new([[rbxasset://fonts/families/SourceSansPro.json]], Enum.FontWeight.Regular, Enum.FontStyle.Normal)
	G2L["1e"]["TextColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["1e"]["BackgroundTransparency"] = 1
	G2L["1e"]["Size"] = UDim2.new(1, 0, 1, 0)
	G2L["1e"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["1e"]["Text"] = [[Auto Scroll]]

	-- StarterGui.ScreenGui.Console.AutoScroll.UIPadding
	G2L["1f"] = Instance.new("UIPadding")
	G2L["1f"].Parent = G2L["20"]
	G2L["1f"]["PaddingTop"] = UDim.new(0, 1)
	G2L["1f"]["PaddingBottom"] = UDim.new(0, 1)

	-- StarterGui.ScreenGui.Console.ContextSwitcher (Client/Server)
	G2L["21"] = Instance.new("ImageButton")
	G2L["21"].Parent = ConsoleFrame
	G2L["21"]["BorderSizePixel"] = 0
	G2L["21"]["BackgroundColor3"] = Color3.fromRGB(57, 57, 57)
	G2L["21"]["Size"] = UDim2.new(0, 60, 0, 15)
	G2L["21"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["21"]["Name"] = [[ContextSwitcher]]
	G2L["21"]["Position"] = UDim2.new(0, 175, 0, 4)

	-- StarterGui.ScreenGui.Console.ContextSwitcher.TextLabel
	G2L["22"] = Instance.new("TextLabel")
	G2L["22"].Parent = G2L["21"]
	G2L["22"]["TextWrapped"] = true
	G2L["22"]["Interactable"] = false
	G2L["22"]["BorderSizePixel"] = 0
	G2L["22"]["TextSize"] = 20
	G2L["22"]["TextScaled"] = true
	G2L["22"]["BackgroundColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["22"]["FontFace"] =
		Font.new([[rbxasset://fonts/families/SourceSansPro.json]], Enum.FontWeight.Regular, Enum.FontStyle.Normal)
	G2L["22"]["TextColor3"] = Color3.fromRGB(255, 255, 255)
	G2L["22"]["BackgroundTransparency"] = 1
	G2L["22"]["Size"] = UDim2.new(1, 0, 1, 0)
	G2L["22"]["BorderColor3"] = Color3.fromRGB(0, 0, 0)
	G2L["22"]["Text"] = [[Client]]

	-- StarterGui.ScreenGui.Console.ContextSwitcher.UIPadding
	G2L["23"] = Instance.new("UIPadding")
	G2L["23"].Parent = G2L["21"]
	G2L["23"]["PaddingTop"] = UDim.new(0, 1)
	G2L["23"]["PaddingBottom"] = UDim.new(0, 1)

	Console.Init = function()
		local CtrlScroll = false
		local AutoScroll = false
		local IsServerMode = false -- false = Client mode, true = Server mode

		-- Separate log histories for client and server
		local ClientLogHistory = {} -- Stores client logs when switching to server mode
		local ServerLogHistory = {} -- Stores server logs when switching to client mode

		local LogService = game:GetService("LogService")
		local Players = game:GetService("Players")
		local LocalPlayer = Players.LocalPlayer
		local Mouse = LocalPlayer:GetMouse()
		local UserInputService = game:GetService("UserInputService")

		-- Get LogEvent for receiving server logs
		local Dex_LogEvent = ReplicatedStorage:WaitForChild("NewDex_LogEvent") :: RemoteEvent

		local Console = ConsoleFrame
		local OutputTextSize = Console.Output.OutputTextSize

		local function Tween(obj, info, prop)
			local tween = game:GetService("TweenService"):Create(obj, info, prop)
			tween:Play()
			return tween
		end

		-- MOUSE STUFFS

		if CtrlScroll == true then
			Console.CtrlScroll.BackgroundColor3 = Color3.fromRGB(11, 90, 175)
		elseif CtrlScroll == false then
			Console.CtrlScroll.BackgroundColor3 = Color3.fromRGB(56, 56, 56)
		end
		Console.CtrlScroll.MouseButton1Click:Connect(function()
			CtrlScroll = not CtrlScroll
			if CtrlScroll == true then
				Console.CtrlScroll.BackgroundColor3 = Color3.fromRGB(11, 90, 175)
			elseif CtrlScroll == false then
				Console.CtrlScroll.BackgroundColor3 = Color3.fromRGB(56, 56, 56)
			end
		end)

		local IsHoldingCTRL = false
		UserInputService.InputBegan:Connect(function(input, gameproc)
			if not gameproc then
				if input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl then
					IsHoldingCTRL = true
				end
			end
		end)
		UserInputService.InputEnded:Connect(function(input, gameproc)
			if not gameproc then
				if input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl then
					IsHoldingCTRL = false
				end
			end
		end)

		if AutoScroll == true then
			Console.AutoScroll.BackgroundColor3 = Color3.fromRGB(11, 90, 175)
		elseif AutoScroll == false then
			Console.AutoScroll.BackgroundColor3 = Color3.fromRGB(56, 56, 56)
		end
		Console.AutoScroll.MouseButton1Click:Connect(function()
			AutoScroll = not AutoScroll
			if AutoScroll == true then
				Console.AutoScroll.BackgroundColor3 = Color3.fromRGB(11, 90, 175)
				Console.Output.CanvasPosition = Vector2.new(0, 9e9)
			elseif AutoScroll == false then
				Console.AutoScroll.BackgroundColor3 = Color3.fromRGB(56, 56, 56)
			end
		end)

		-- Console part
		local displayedOutput = {}
		local OutputLimit = Console.Output.OutputLimit

		Console.TextSizeBox.TextBox.Text = tostring(OutputTextSize.Value)

		Console.TextSizeBox.TextBox:GetPropertyChangedSignal("Text"):Connect(function()
			local tonum = tonumber(Console.TextSizeBox.TextBox.Text)
			if tonum then
				OutputTextSize.Value = tonum
			end
		end)
		OutputTextSize:GetPropertyChangedSignal("Value"):Connect(function()
			Console.TextSizeBox.TextBox.Text = tostring(OutputTextSize.Value)
		end)

		local scrollConsoleInput
		Console.Output.MouseEnter:Connect(function()
			scrollConsoleInput = UserInputService.InputChanged:Connect(function(input)
				if CtrlScroll and input.UserInputType == Enum.UserInputType.MouseWheel and IsHoldingCTRL == true then
					Console.Output.ScrollingEnabled = false
					local newTextSize = OutputTextSize.Value + input.Position.Z
					if newTextSize >= 1 then
						OutputTextSize.Value = newTextSize
					end
				else
					Console.Output.ScrollingEnabled = true
				end
			end)
		end)
		Console.Output.MouseLeave:Connect(function()
			if scrollConsoleInput then
				scrollConsoleInput:Disconnect()
				scrollConsoleInput = nil
			end
		end)

		Console.Clear.MouseButton1Click:Connect(function()
			for _, log in pairs(Console.Output:GetChildren()) do
				if log:IsA("TextBox") then
					log:Destroy()
				end
			end
		end)

		local focussedOutput

		local function addOutputMessage(msg, msgtype)
			local formattedText = ""
			local unformattedText = ""
			local newOutputText = Console.OutputTemplate:Clone()
			table.insert(displayedOutput, newOutputText)

			if #displayedOutput > OutputLimit.Value then
				local oldest = table.remove(displayedOutput, 1)
				if oldest and typeof(oldest) == "Instance" then
					oldest:Destroy()
				end
			end

			unformattedText = os.date("%H:%M:%S") .. "   " .. msg
			if msgtype == Enum.MessageType.MessageOutput then
				formattedText = os.date("%H:%M:%S") .. '   <font color="rgb(204, 204, 204)">' .. msg .. "</font>"
				newOutputText.Text = formattedText
			elseif msgtype == Enum.MessageType.MessageWarning then
				formattedText = os.date("%H:%M:%S") .. '   <b><font color="rgb(255, 142, 60)">' .. msg .. "</font></b>"
				newOutputText.Text = formattedText
			elseif msgtype == Enum.MessageType.MessageError then
				formattedText = os.date("%H:%M:%S") .. '   <b><font color="rgb(255, 68, 68)">' .. msg .. "</font></b>"
				newOutputText.Text = formattedText
			elseif msgtype == Enum.MessageType.MessageInfo then
				formattedText = os.date("%H:%M:%S") .. '   <font color="rgb(128, 215, 255)">' .. msg .. "</font>"
				newOutputText.Text = formattedText
			end

			newOutputText.TextSize = OutputTextSize.Value
			OutputTextSize:GetPropertyChangedSignal("Value"):Connect(function()
				newOutputText.TextSize = OutputTextSize.Value
			end)

			newOutputText.Focused:Connect(function()
				focussedOutput = newOutputText
				newOutputText.Text = unformattedText
			end)
			newOutputText.FocusLost:Connect(function()
				focussedOutput = nil
				newOutputText.Text = formattedText
			end)

			newOutputText.Parent = Console.Output
			newOutputText.Visible = true

			if AutoScroll then
				Console.Output.CanvasPosition = Vector2.new(0, 9e9)
			end
		end

		-- Context Switcher (Client/Server Mode)
		local function updateContextSwitcher()
			if IsServerMode then
				Console.ContextSwitcher.TextLabel.Text = "Server"
				Console.ContextSwitcher.BackgroundColor3 = Color3.fromRGB(11, 90, 175)
			else
				Console.ContextSwitcher.TextLabel.Text = "Client"
				Console.ContextSwitcher.BackgroundColor3 = Color3.fromRGB(56, 56, 56)
			end
		end

		-- Request initial server log history
		task.spawn(function()
			local initialServerLogs = Dex_RemoteFunction:InvokeServer("GetServerLogHistory")
			if initialServerLogs and type(initialServerLogs) == "table" then
				for _, logData in ipairs(initialServerLogs) do
					local newOutputText = Console.OutputTemplate:Clone()
					local formattedText = ""

					if logData.messageType == Enum.MessageType.MessageOutput then
						formattedText = os.date("%H:%M:%S", logData.timestamp)
							.. '   <font color="rgb(204, 204, 204)">'
							.. logData.message
							.. "</font>"
						newOutputText.Text = formattedText
					elseif logData.messageType == Enum.MessageType.MessageWarning then
						formattedText = os.date("%H:%M:%S", logData.timestamp)
							.. '   <b><font color="rgb(255, 142, 60)">'
							.. logData.message
							.. "</font></b>"
						newOutputText.Text = formattedText
					elseif logData.messageType == Enum.MessageType.MessageError then
						formattedText = os.date("%H:%M:%S", logData.timestamp)
							.. '   <b><font color="rgb(255, 68, 68)">'
							.. logData.message
							.. "</font></b>"
						newOutputText.Text = formattedText
					elseif logData.messageType == Enum.MessageType.MessageInfo then
						formattedText = os.date("%H:%M:%S", logData.timestamp)
							.. '   <font color="rgb(128, 215, 255)">'
							.. logData.message
							.. "</font>"
						newOutputText.Text = formattedText
					end

					newOutputText.TextSize = OutputTextSize.Value
					table.insert(ServerLogHistory, newOutputText)
				end
			end
		end)

		-- Always listen for server logs (even when not in server mode)
		Dex_LogEvent.OnClientEvent:Connect(function(logEntry)
			if logEntry then
				if IsServerMode then
					-- In server mode: display the log immediately
					addOutputMessage(logEntry.message, logEntry.messageType)
				else
					-- In client mode: store in ServerLogHistory for later
					local newOutputText = Console.OutputTemplate:Clone()
					local formattedText = ""

					if logEntry.messageType == Enum.MessageType.MessageOutput then
						formattedText = os.date("%H:%M:%S", logEntry.timestamp)
							.. '   <font color="rgb(204, 204, 204)">'
							.. logEntry.message
							.. "</font>"
						newOutputText.Text = formattedText
					elseif logEntry.messageType == Enum.MessageType.MessageWarning then
						formattedText = os.date("%H:%M:%S", logEntry.timestamp)
							.. '   <b><font color="rgb(255, 142, 60)">'
							.. logEntry.message
							.. "</font></b>"
						newOutputText.Text = formattedText
					elseif logEntry.messageType == Enum.MessageType.MessageError then
						formattedText = os.date("%H:%M:%S", logEntry.timestamp)
							.. '   <b><font color="rgb(255, 68, 68)">'
							.. logEntry.message
							.. "</font></b>"
						newOutputText.Text = formattedText
					elseif logEntry.messageType == Enum.MessageType.MessageInfo then
						formattedText = os.date("%H:%M:%S", logEntry.timestamp)
							.. '   <font color="rgb(128, 215, 255)">'
							.. logEntry.message
							.. "</font>"
						newOutputText.Text = formattedText
					end

					newOutputText.TextSize = OutputTextSize.Value
					table.insert(ServerLogHistory, newOutputText)

					-- Keep server history under limit
					if #ServerLogHistory > OutputLimit.Value then
						local oldest = table.remove(ServerLogHistory, 1)
						if oldest and typeof(oldest) == "Instance" then
							oldest:Destroy()
						end
					end
				end
			end
		end)

		local function switchToServerMode()
			IsServerMode = true
			updateContextSwitcher()

			-- Save current client logs to history
			ClientLogHistory = {}
			for _, log in pairs(Console.Output:GetChildren()) do
				if log:IsA("TextBox") then
					table.insert(ClientLogHistory, log:Clone())
					log:Destroy()
				end
			end

			-- Clear displayedOutput array
			displayedOutput = {}

			-- Restore server logs from history
			for _, savedLog in ipairs(ServerLogHistory) do
				local restoredLog = savedLog:Clone()
				restoredLog.Parent = Console.Output
				restoredLog.Visible = true
				table.insert(displayedOutput, restoredLog)
			end

			-- Scroll to bottom
			if AutoScroll then
				Console.Output.CanvasPosition = Vector2.new(0, 9e9)
			end
		end

		local function switchToClientMode()
			IsServerMode = false
			updateContextSwitcher()

			-- Save current server logs to history
			ServerLogHistory = {}
			for _, log in pairs(Console.Output:GetChildren()) do
				if log:IsA("TextBox") then
					table.insert(ServerLogHistory, log:Clone())
					log:Destroy()
				end
			end

			-- Clear displayedOutput array
			displayedOutput = {}

			-- Restore client logs from history
			for _, savedLog in ipairs(ClientLogHistory) do
				local restoredLog = savedLog:Clone()
				restoredLog.Parent = Console.Output
				restoredLog.Visible = true
				table.insert(displayedOutput, restoredLog)
			end

			-- Scroll to bottom
			if AutoScroll then
				Console.Output.CanvasPosition = Vector2.new(0, 9e9)
			end
		end

		Console.ContextSwitcher.MouseButton1Click:Connect(function()
			if IsServerMode then
				switchToClientMode()
			else
				switchToServerMode()
			end
		end)

		updateContextSwitcher()

		LogService.MessageOut:Connect(function(msg, msgtype)
			if not IsServerMode then
				-- In client mode: add log to display
				addOutputMessage(msg, msgtype)
			else
				-- In server mode: save to client history for later
				local newOutputText = Console.OutputTemplate:Clone()
				local formattedText = ""
				local unformattedText = ""

				unformattedText = os.date("%H:%M:%S") .. "   " .. msg
				if msgtype == Enum.MessageType.MessageOutput then
					formattedText = os.date("%H:%M:%S") .. '   <font color="rgb(204, 204, 204)">' .. msg .. "</font>"
					newOutputText.Text = formattedText
				elseif msgtype == Enum.MessageType.MessageWarning then
					formattedText = os.date("%H:%M:%S")
						.. '   <b><font color="rgb(255, 142, 60)">'
						.. msg
						.. "</font></b>"
					newOutputText.Text = formattedText
				elseif msgtype == Enum.MessageType.MessageError then
					formattedText = os.date("%H:%M:%S")
						.. '   <b><font color="rgb(255, 68, 68)">'
						.. msg
						.. "</font></b>"
					newOutputText.Text = formattedText
				elseif msgtype == Enum.MessageType.MessageInfo then
					formattedText = os.date("%H:%M:%S") .. '   <font color="rgb(128, 215, 255)">' .. msg .. "</font>"
					newOutputText.Text = formattedText
				end

				newOutputText.TextSize = OutputTextSize.Value

				-- Store in client history (not displayed yet)
				table.insert(ClientLogHistory, newOutputText)

				-- Keep client history under limit
				if #ClientLogHistory > OutputLimit.Value then
					local oldest = table.remove(ClientLogHistory, 1)
					if oldest and typeof(oldest) == "Instance" then
						oldest:Destroy()
					end
				end
			end
		end)

		Console.Output.MouseLeave:Connect(function()
			if focussedOutput then
				focussedOutput:ReleaseFocus()
			end
		end)

		-- Plugins can put modules in here
		local consoleData = {
			Frame = ConsoleFrame,
			Lib = Lib,
			createSimple = createSimple,
			SetBottomPadding = setBottomPadding,
			IsServerMode = function()
				return IsServerMode
			end,
		}

		for _, module in ipairs(script:GetChildren()) do
			if module:IsA("ModuleScript") then
				task.spawn(function()
					require(module)(consoleData)
				end)
			end
		end
	end

	return Console
end

-- TODO: Remove when open source

return { InitDeps = initDeps, InitAfterMain = initAfterMain, Main = main }
