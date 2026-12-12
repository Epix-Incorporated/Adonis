local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Flight = require(script:WaitForChild("Flight"))

local TOGGLE_ACTION = "Toggle Flight"

local FALLBACK_KEYS = {
	[Enum.KeyCode.W] = Vector2.yAxis,
	[Enum.KeyCode.Up] = Vector2.yAxis,
	[Enum.KeyCode.S] = -Vector2.yAxis,
	[Enum.KeyCode.Down] = -Vector2.yAxis,
	[Enum.KeyCode.A] = -Vector2.xAxis,
	[Enum.KeyCode.D] = Vector2.xAxis,
}

local part = script.Parent
if not part or not part:IsA("BasePart") then
	script:Destroy()
	return
end

local player = Players.LocalPlayer
local flight = Flight.Run(player, part, script)
if not flight then
	return
end
local context = flight.Context
local moveBinding: InputBinding = context.Move.Client
local lookBinding: InputBinding = context.Look.Client
local touchToggle: InputBinding = context.Toggle.Touch

--// MoveAction, then humanoid MoveDirection, then raw keys
local function getMoveVector(): Vector2
	local contexts = player:FindFirstChild("InputContexts")
	local characterContext = contexts and contexts:FindFirstChild("CharacterContext")
	local moveAction = characterContext and characterContext:FindFirstChild("MoveAction")
	--// skip if a game disabled it for custom controls
	if moveAction and moveAction:IsA("InputAction") and moveAction.Enabled and characterContext:IsA("InputContext") and characterContext.Enabled then
		local state = moveAction:GetState()
		if typeof(state) == "Vector2" and state.Magnitude > 0 then
			return state
		end
	end

	local humanoid = part.Parent and part.Parent:FindFirstChildOfClass("Humanoid")
	local camera = workspace.CurrentCamera
	local moveDirection = humanoid and humanoid.MoveDirection
	if camera and moveDirection and moveDirection.Magnitude > 0 then
		local right = camera.CFrame.RightVector * Vector3.new(1, 0, 1)
		if right.Magnitude > 1e-3 then
			right = right.Unit
			local forward = Vector3.new(right.Z, 0, -right.X)
			return Vector2.new(moveDirection:Dot(right), moveDirection:Dot(forward))
		end
	end

	local move = Vector2.zero
	if not UserInputService:GetFocusedTextBox() then
		for key, direction in FALLBACK_KEYS do
			if UserInputService:IsKeyDown(key) then
				move += direction
			end
		end
	end
	return move
end

local inputConnection = RunService.PreSimulation:Connect(function()
	if flight.Destroyed or context.Parent ~= player or not context.Enabled then
		return
	end
	moveBinding:Fire(getMoveVector())
	local camera = workspace.CurrentCamera
	if camera then
		lookBinding:Fire(camera.CFrame.LookVector)
	end
end)

if UserInputService.TouchEnabled then
	ContextActionService:BindAction(TOGGLE_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			touchToggle:Fire(true)
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			touchToggle:Fire(false)
		end
		return Enum.ContextActionResult.Sink
	end, true)
	ContextActionService:SetTitle(TOGGLE_ACTION, TOGGLE_ACTION)
	--// default slot overlaps jump
	ContextActionService:SetPosition(TOGGLE_ACTION, UDim2.fromScale(0.64, 0.1))
end

local function cleanup()
	inputConnection:Disconnect()
	ContextActionService:UnbindAction(TOGGLE_ACTION)
	flight:Destroy()
end

flight.OnDestroy = cleanup
script.Destroying:Once(cleanup)
