local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ContextService = game:GetService("ContextActionService")

local part = script.Parent

if not part then
	script:Destroy()
end

local player = Players.LocalPlayer
local char = player.Character

local human = char:FindFirstChildOfClass("Humanoid")
local bPos: AlignPosition = part:WaitForChild("ADONIS_FLIGHT_POSITION")
local bGyro: AlignOrientation = part:WaitForChild("ADONIS_FLIGHT_GYRO")

local speedVal: NumberValue = script:WaitForChild("Speed")
local noclip: BoolValue = script:WaitForChild("Noclip")
local flyKey: StringValue = script:WaitForChild("FlyKey")
local flying = true

local dir = {}

--// {direction, offset, along camera}
local MOVES = {
	{"Up", Vector3.yAxis},
	{"Down", -Vector3.yAxis},
	{"Forward", -Vector3.zAxis, true},
	{"Backward", Vector3.zAxis, true},
	{"Left", -Vector3.xAxis},
	{"Right", Vector3.xAxis},
}

local KEY_DIRECTIONS = {
	[Enum.KeyCode.W] = "Forward",
	[Enum.KeyCode.A] = "Left",
	[Enum.KeyCode.S] = "Backward",
	[Enum.KeyCode.D] = "Right",
	[Enum.KeyCode.Q] = "Down",
	[Enum.KeyCode.DPadDown] = "Down",
	[Enum.KeyCode.ButtonB] = "Down",
	[Enum.KeyCode.Space] = "Up",
	[Enum.KeyCode.DPadUp] = "Up",
}

local antiLoop, conn
local Check, Start, Stop, Toggle, HandleInput, DPadifyInput

local connections: {RBXScriptConnection} = {}

function Check()
	return script.Parent == part
end

function Start()
	local curSpeed = 0
	local topSpeed = speedVal.Value
	local speedInc = topSpeed/25
	local camera = workspace.CurrentCamera
	local antiReLoop = {}

	table.insert(connections, speedVal.Changed:Connect(function(speed)
		topSpeed = speed
		speedInc = topSpeed/25
	end))

	bPos.Position = part.Position
	bPos.MaxForce = math.huge

	bGyro.CFrame = part.CFrame
	bGyro.MaxTorque = 9e9

	antiLoop = antiReLoop

	if noclip.Value then
		conn = RunService.PreSimulation:Connect(function()
			for _, v in ipairs(char:GetDescendants()) do
				if v:IsA("BasePart") and v.CanCollide then
					v.CanCollide = false
				end
			end
		end)
	end

	while flying and antiLoop == antiReLoop do
		if not Check() then
			break
		end

		local new = bGyro.CFrame.Rotation + bPos.Position
		local moving = false
		for _, move in MOVES do
			local name, offset, alongCamera = move[1], move[2], move[3]
			if dir[name] then
				moving = true
				if alongCamera then
					new += camera.CFrame:VectorToWorldSpace(offset) * curSpeed
				else
					new *= CFrame.new(offset * curSpeed)
				end
				curSpeed += speedInc
			end
		end
		curSpeed = if moving then math.min(curSpeed, topSpeed) else 1

		human.PlatformStand = true
		bPos.Position = new.Position

		local lean = if dir.Forward then -1 elseif dir.Backward then 1 else 0
		bGyro.CFrame = camera.CFrame * CFrame.Angles(lean * math.rad(curSpeed * 7.5), 0, 0)

		RunService.PreRender:Wait()
	end

	Stop()
end

function Stop()
	flying = false
	human.PlatformStand = false

	local collisionPart: BasePart = human.Parent:FindFirstChild("CollisionPart")
	if collisionPart then
		collisionPart.CanCollide = true
	end

	if bPos then
		bPos.MaxForce = 0
	end

	if bGyro then
		bGyro.MaxTorque = 0
	end

	if conn and conn.Connected then
		conn:Disconnect()
	end
end

local debounce = false
function Toggle()
	if debounce then
		return
	end
	debounce = true
	flying = not flying
	if flying then
		task.defer(Start)
	else
		Stop()
	end
	task.wait(0.5)
	debounce = false
end

function HandleInput(input: InputObject, isGame: boolean, bool: boolean)
	if input.UserInputType ~= Enum.UserInputType.Keyboard and input.UserInputType ~= Enum.UserInputType.Gamepad1 then
		return
	end

	local key = input.KeyCode
	if key == Enum.KeyCode.ButtonA then
		dir.Up = bool
	end
	if isGame then
		return
	end

	local direction = KEY_DIRECTIONS[key]
	if direction then
		dir[direction] = bool
	elseif bool and (key == Enum.KeyCode.ButtonL3 or key.Name == flyKey.Value) then
		Toggle()
	end
end

function DPadifyInput(direction: Vector3)
	local x, y = math.round(direction.X), math.round(direction.Y)
	dir.Right = x == 1
	dir.Left = x == -1
	dir.Forward = y == 1
	dir.Backward = y == -1
end

task.spawn(function()
	while true do
		local Inst = part.DescendantRemoving:Wait()

		if Inst == bPos or Inst == bGyro or Inst == speedVal or Inst == noclip then
			for _, Signal in ipairs(connections) do
				if Signal.Connected then
					Signal:Disconnect()
				end
			end
			table.clear(connections)

			ContextService:UnbindAction("Toggle Flight")
			Stop()
		end
	end
end)

task.spawn(function()
	script.Destroying:Wait()

	for _, Signal in ipairs(connections) do
		if Signal.Connected then
			Signal:Disconnect()
		end
	end
	table.clear(connections)

	ContextService:UnbindAction("Toggle Flight")
	Stop()
end)

table.insert(connections, UserInputService.InputBegan:Connect(function(input, isGame)
	HandleInput(input, isGame, true)
end))

table.insert(connections, UserInputService.InputEnded:Connect(function(input, isGame)
	HandleInput(input, isGame, false)
end))

table.insert(connections, UserInputService.InputChanged:Connect(function(input, isGame)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		DPadifyInput(if input.Position.Magnitude < .2 then Vector3.zero else input.Position)
	end
end))

task.defer(Start)

if UserInputService.TouchEnabled then
	--// bind the toggle first so mobile players can always stop flying, even if the rest below fails
	if not UserInputService.KeyboardEnabled then
		ContextService:BindAction("Toggle Flight", Toggle, true)
		ContextService:SetTitle("Toggle Flight", "Toggle Flight")

		table.insert(connections, human.Died:Once(function()
			ContextService:UnbindAction("Toggle Flight")
		end))
	end

	--// set once the default ControlModule is found; until then (or if it never is) MoveDirection is used
	local ControlModule

	local function getMoveVector()
		if ControlModule then
			local ok, moveVector = pcall(ControlModule.GetMoveVector, ControlModule)
			if ok and typeof(moveVector) == "Vector3" then
				return moveVector
			end
			ControlModule = nil --// broken, stop using it
		end

		--// MoveDirection relative to where the camera is facing
		local camera = workspace.CurrentCamera
		if not camera then
			return Vector3.zero
		end
		local look = camera.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude < 1e-3 then
			return Vector3.zero
		end
		return CFrame.lookAt(Vector3.zero, flatLook):VectorToObjectSpace(human.MoveDirection)
	end

	local function updateMove()
		local moveDir = getMoveVector()
		DPadifyInput(if moveDir.Magnitude < .2 then Vector3.zero else Vector3.new(moveDir.X, -moveDir.Z, 0))
	end

	table.insert(connections, UserInputService.TouchMoved:Connect(updateMove))

	table.insert(connections, human:GetPropertyChangedSignal("MoveDirection"):Connect(function()
		if not ControlModule then
			updateMove()
		end
	end))

	table.insert(connections, UserInputService.TouchEnded:Connect(function()
		DPadifyInput(Vector3.zero)
	end))

	--// games with custom controls might not have the default PlayerModule, so look for it in the background
	--// with one 5 second limit for the whole path; a require that hangs only stalls this thread
	task.spawn(function()
		local deadline = os.clock() + 5
		local current: Instance? = player
		for _, name in {"PlayerScripts", "PlayerModule", "ControlModule"} do
			local timeLeft = deadline - os.clock()
			current = if timeLeft > 0 then current:WaitForChild(name, timeLeft) else current:FindFirstChild(name)
			if not current then
				return
			end
		end

		if not current:IsA("ModuleScript") then
			return
		end

		local ok, module = pcall(require, current)
		--// flight may have been removed while we were waiting
		if ok and type(module) == "table" and type(module.GetMoveVector) == "function" and Check() then
			ControlModule = module
		end
	end)
end
