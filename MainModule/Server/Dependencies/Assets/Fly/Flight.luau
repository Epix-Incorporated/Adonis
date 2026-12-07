--// flight logic shared by client and server (server authority)
--// state is kept in root attributes so it rolls back on misprediction

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Flight = {}
Flight.__index = Flight

Flight.CONTEXT_NAME = "ADONIS_FLIGHT_INPUT"

local FLYING = "AdonisFlying"
local SPEED = "AdonisFlySpeed"
local TARGET = "AdonisFlyTarget"
local TOGGLE_HELD = "AdonisFlyToggleHeld"
local NOCLIPPED = "AdonisFlyNoclipped"
local LANDING = "AdonisFlyLanding"
local STATE = {FLYING, SPEED, TARGET, TOGGLE_HELD, LANDING}

local FRAME = 1 / 60 --// speed is studs per frame
local GAP = 0.5 --// gap kept from walls and floors
local SKIN = 0.05
local PUSH = 2 --// how far the target can go into a loose part
local MAX_SKIPS = 8 --// loose parts skipped per sweep
local MAX_CAST = 1000 --// spherecasts cap at 1024 studs
local MAX_PIECES = 4 --// cast budget per castAlong
local MAX_RADIUS = 256 --// spherecast radius limit
local MAX_SPEED = 1000 --// studs per frame

local BINDINGS = {
	Move = {"Client"},
	Look = {"Client"},
	Vertical = {"Keyboard", "Gamepad", "DPad"},
	Toggle = {"Keyboard", "Gamepad", "Touch"},
}

local active = {}

local function isFinite(n)
	return n == n and n > -math.huge and n < math.huge
end

local function isValidContext(context)
	if not context:IsA("InputContext") then
		return false
	end
	for actionName, bindings in BINDINGS do
		local action = context:FindFirstChild(actionName)
		if not action or not action:IsA("InputAction") then
			return false
		end
		for _, name in bindings do
			local binding = action:FindFirstChild(name)
			if not binding or not binding:IsA("InputBinding") then
				return false
			end
		end
	end
	return true
end

function Flight.IsServerAuthority(): boolean
	return Workspace.AuthorityMode == Enum.AuthorityMode.Server
end

--// reused between flights to avoid server warnings
function Flight.SetupContext(player: Player, flyKey: Enum.KeyCode): InputContext
	local existing = player:FindFirstChild(Flight.CONTEXT_NAME)
	if existing and isValidContext(existing) then
		existing.Toggle.Keyboard.KeyCode = flyKey
		existing.Enabled = true
		return existing
	elseif existing then
		existing:Destroy()
	end

	local context = Instance.new("InputContext")
	context.Name = Flight.CONTEXT_NAME
	context.Priority = 1000
	context.Sink = false

	local function addAction(name, actionType, bindings)
		local action = Instance.new("InputAction")
		action.Name = name
		action.Type = actionType
		for bindingName, props in bindings do
			local binding = Instance.new("InputBinding")
			binding.Name = bindingName
			for prop, value in props do
				binding[prop] = value
			end
			binding.Parent = action
		end
		action.Parent = context
	end

	addAction("Move", Enum.InputActionType.Direction2D, {
		Client = {Type = Enum.InputBindingType.Scriptable},
	})
	addAction("Look", Enum.InputActionType.Direction3D, {
		Client = {Type = Enum.InputBindingType.Scriptable},
	})
	addAction("Vertical", Enum.InputActionType.Direction1D, {
		Keyboard = {Up = Enum.KeyCode.Space, Down = Enum.KeyCode.Q},
		Gamepad = {Up = Enum.KeyCode.ButtonA, Down = Enum.KeyCode.ButtonB},
		DPad = {Up = Enum.KeyCode.DPadUp, Down = Enum.KeyCode.DPadDown},
	})
	addAction("Toggle", Enum.InputActionType.Bool, {
		Keyboard = {KeyCode = flyKey},
		Gamepad = {KeyCode = Enum.KeyCode.ButtonL3},
		Touch = {Type = Enum.InputBindingType.Scriptable},
	})

	context.Parent = player
	return context
end

function Flight.DisableContext(player: Player)
	local context = player:FindFirstChild(Flight.CONTEXT_NAME)
	if context and context:IsA("InputContext") then
		context.Enabled = false
	end
end

local function waitFor(parent, name, class)
	local child = parent:WaitForChild(name, 10)
	return if child and child:IsA(class) then child else nil
end

function Flight.new(player: Player, root: BasePart, flightScript: Instance)
	local character = root.Parent
	local context = character and waitFor(player, Flight.CONTEXT_NAME, "InputContext")
	local position = context and waitFor(root, "ADONIS_FLIGHT_POSITION", "AlignPosition")
	local gyro = position and waitFor(root, "ADONIS_FLIGHT_GYRO", "AlignOrientation")
	local speed = gyro and waitFor(flightScript, "Speed", "NumberValue")
	local noclip = speed and waitFor(flightScript, "Noclip", "BoolValue")
	for name, bindings in BINDINGS do
		local action = noclip and waitFor(context, name, "InputAction")
		for _, binding in bindings do
			if not action or not waitFor(action, binding, "InputBinding") then
				return nil
			end
		end
	end
	if not noclip or not isValidContext(context) or not flightScript:IsDescendantOf(game) then
		return nil
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterDescendantsInstances = {character}
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.RespectCanCollide = true

	return setmetatable({
		Player = player,
		Character = character,
		Humanoid = character:FindFirstChildOfClass("Humanoid"),
		Standing = 2,
		Root = root,
		Position = position,
		Gyro = gyro,
		Speed = speed,
		Noclip = noclip,
		Context = context,
		Move = context.Move,
		Look = context.Look,
		Vertical = context.Vertical,
		Toggle = context.Toggle,
		--// server handles shared cleanup
		Predicted = Flight.IsServerAuthority() and RunService:IsClient(),
		Parts = {},
		RayParams = rayParams,
		Skips = 0,
		Connections = {},
		Destroyed = false,
	}, Flight)
end

--// standing height, updated outside the simulation. R6 adds leg height
function Flight:UpdateStanding()
	if self.Destroyed then
		return
	end
	local humanoid = self.Humanoid
	local leg = self.Character:FindFirstChild("Left Leg")
	if leg ~= self.Leg then
		if self.LegConnection then
			self.LegConnection:Disconnect()
			self.LegConnection = nil
		end
		self.Leg = leg
		if leg and leg:IsA("BasePart") then
			self.LegConnection = leg:GetPropertyChangedSignal("Size"):Connect(function()
				self:UpdateStanding()
			end)
		end
	end
	local standing = if humanoid then humanoid.HipHeight else 2
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 and leg and leg:IsA("BasePart") then
		standing += leg.Size.Y
	end
	self.Standing = standing
end

local function getFacing(look, fallback)
	if typeof(look) ~= "Vector3" or not (isFinite(look.X) and isFinite(look.Y) and isFinite(look.Z)) or look.Magnitude < 1e-3 then
		return fallback.Rotation
	end
	look = look.Unit
	for _, up in {Vector3.yAxis, fallback.UpVector, fallback.LookVector} do
		if math.abs(look:Dot(up)) < 0.99 then
			return CFrame.lookAt(Vector3.zero, look, up)
		end
	end
	return fallback.Rotation
end

local function getMove(state)
	if typeof(state) ~= "Vector2" or not (isFinite(state.X) and isFinite(state.Y)) or state.Magnitude < 0.2 then
		return Vector2.zero
	end
	return if state.Magnitude > 1 then state.Unit else state
end

local function getAxis(state)
	return if type(state) == "number" and isFinite(state) then math.clamp(state, -1, 1) else 0
end

function Flight:RestoreCollisions()
	for part in self.Parts do
		if part:GetAttribute(NOCLIPPED) then
			part.CanCollide = true
			part:SetAttribute(NOCLIPPED, nil)
		end
	end
end

--// spherecast that skips loose parts until ClearSkips
function Flight:Cast(origin, direction, radius)
	local params = self.RayParams
	while true do
		local hit = Workspace:Spherecast(origin, radius, direction, params)
		if not hit or hit.Instance:IsGrounded() or self.Skips >= MAX_SKIPS then
			return hit
		end
		params:AddToFilter(hit.Instance)
		self.Skips += 1
	end
end

function Flight:ClearSkips()
	if self.Skips > 0 then
		self.Skips = 0
		self.RayParams.FilterDescendantsInstances = {self.Character}
	end
end

--// casts along step in pieces. returns distance, hit, and whether it ran out of pieces
local function castAlong(self, from, step, size, piece)
	local length = step.Magnitude
	if length <= 0 then
		return 0, nil, false
	end
	local unit = step.Unit
	local limit = MAX_CAST - size - SKIN
	local done = 0
	for _ = 1, MAX_PIECES do
		local segment = math.min(limit, length - done)
		local travelled, hit = piece(self, from + unit * done, unit * segment, size)
		if hit then
			return math.max(done + travelled, 0), hit, false
		end
		done += segment
		if done >= length then
			return length, nil, false
		end
	end
	return done, nil, true
end

--// starts a sphere back since spherecasts ignore initial overlaps
local function solidPiece(self, from, piece, size)
	local unit = piece.Unit
	local back = unit * size
	local hit = self:Cast(from - back, piece + back + unit * SKIN, size)
	if hit and hit.Distance < size and (hit.Position - from).Magnitude > size + SKIN then
		hit = self:Cast(from, piece + unit * SKIN, size)
		return if hit then hit.Distance else 0, hit
	end
	return if hit then hit.Distance - size else 0, hit
end

--// like solidPiece but includes loose parts
local function anyPiece(self, from, piece, size)
	local back = piece.Unit * size
	local hit = Workspace:Spherecast(from - back, size, piece + back, self.RayParams)
	return if hit then hit.Distance - size else 0, hit
end

--// distance clear along step
function Flight:Clearance(from, step, size)
	local travelled, hit, short = castAlong(self, from, step, size, solidPiece)
	if hit or short then
		return step.Unit * math.max(travelled - SKIN, 0), hit
	end
	return step, nil
end

--// move and slide along hits
function Flight:Slide(from, delta, size)
	if delta.Magnitude <= 1e-3 then
		return from + delta
	end
	local moved, hit = self:Clearance(from, delta, size)
	local to = from + moved
	if hit then
		local slide = delta - moved
		slide -= hit.Normal * slide:Dot(hit.Normal)
		if slide.Magnitude > 1e-3 then
			to += self:Clearance(to, slide, size)
		end
	end
	return to
end

function Flight:Sweep(target, step)
	local root = self.Root
	local radius = root.Size.X / 2 --// root and torso only
	self.RayParams.CollisionGroup = root.CollisionGroup
	local size = math.min(radius + GAP, MAX_RADIUS)

	target = self:Slide(target, step, size)
	--// prevent corner cutting
	target = self:Slide(root.Position, target - root.Position, size)
	self:ClearSkips()

	--// push loose parts, slide along them past PUSH
	local reach = target - root.Position
	if reach.Magnitude > 1e-3 then
		--// smaller than torso to avoid edge overlaps
		local distance, hit, short = castAlong(self, root.Position, reach, math.min(radius * 0.9, MAX_RADIUS), anyPiece)
		local limit = if hit then distance + PUSH else math.huge
		if short then
			target = root.Position + reach.Unit * distance
		elseif hit and not hit.Instance:IsGrounded() and reach.Magnitude > limit then
			local slide = reach - reach.Unit * limit
			slide -= hit.Normal * slide:Dot(hit.Normal)
			target = self:Slide(root.Position + reach.Unit * limit, slide, size)
			self:ClearSkips()
		end
	end

	--// keep standing height, clamp to ceiling
	local floorGap = self.Standing + root.Size.Y / 2 + GAP
	local floor = Workspace:Raycast(target, Vector3.new(0, -floorGap, 0), self.RayParams)
	if floor then
		local y = floor.Position.Y + floorGap
		local ceiling = Workspace:Raycast(target, Vector3.new(0, y - target.Y + size, 0), self.RayParams)
		if ceiling then
			y = math.max(target.Y, ceiling.Position.Y - size)
		end
		target = Vector3.new(target.X, y, target.Z)
	end
	return target
end

--// runs in the simulation under server authority, validates client input
function Flight:Step(dt)
	local root, position, gyro = self.Root, self.Position, self.Gyro

	local wasFlying = root:GetAttribute(FLYING)
	local flying = if wasFlying == nil then true else wasFlying
	local toggle = self.Toggle:GetState() == true
	if toggle and not root:GetAttribute(TOGGLE_HELD) then
		flying = not flying
	end
	root:SetAttribute(TOGGLE_HELD, toggle)
	root:SetAttribute(FLYING, flying)

	if not flying then
		--// keep upright briefly since corrections can restore PlatformStand
		local landing = if wasFlying ~= false then 0.5 else root:GetAttribute(LANDING) or 0
		root:SetAttribute(LANDING, if landing > dt then landing - dt else nil)
		if wasFlying ~= false then
			root:SetAttribute(SPEED, nil)
			root:SetAttribute(TARGET, nil)
			self:RestoreCollisions()
		end
		position.MaxForce = 0
		gyro.RigidityEnabled = false --// rigid ignores MaxTorque
		--// only correct when tipping
		if landing > 0 and root.CFrame.UpVector.Y < 0.95 then
			local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			gyro.CFrame = if look.Magnitude > 1e-3 then CFrame.lookAt(Vector3.zero, look) else CFrame.identity
			gyro.MaxTorque = 9e9
		else
			gyro.MaxTorque = 0
		end
		return
	end

	local target = root:GetAttribute(TARGET)
	if wasFlying ~= true or typeof(target) ~= "Vector3" then
		target = root.Position
		gyro.CFrame = root.CFrame
	elseif not self.Predicted then
		--// follow :tp and external AlignPosition moves
		if self.Character:GetAttribute("ADONIS_isTeleporting") then
			target = root.Position
		elseif (position.Position - target).Magnitude > 1e-3 then
			target = position.Position
		end
	end
	--// capped so loose parts get pushed, min gravity for zero-g
	position.MaxForce = root.AssemblyMass * math.max(Workspace.Gravity, 196.2) * 30
	position.Responsiveness = 40
	gyro.MaxTorque = 9e9
	gyro.RigidityEnabled = true --// prevents spinning on impact

	local facing = getFacing(self.Look:GetState(), root.CFrame)
	local move = getMove(self.Move:GetState())
	local direction = facing.RightVector * move.X + facing.UpVector * getAxis(self.Vertical:GetState()) + facing.LookVector * move.Y
	if direction.Magnitude > 1 then
		direction = direction.Unit
	end

	local topSpeed = self.Speed.Value
	if not isFinite(topSpeed) or topSpeed < 0 then
		topSpeed = 0
	elseif topSpeed > MAX_SPEED then
		topSpeed = MAX_SPEED
	end
	local frames = math.min(dt / FRAME, 6)
	local speed = 1
	if direction.Magnitude > 0 then
		speed = math.min((root:GetAttribute(SPEED) or 1) + topSpeed / 25 * frames, topSpeed)
	end
	root:SetAttribute(SPEED, speed)

	--// limit target lead
	local offset = target - root.Position
	local maxLead = topSpeed * 30 + 4
	if offset.Magnitude > maxLead then
		target = root.Position + offset.Unit * maxLead
	end

	local step = direction * speed * frames
	if self.Noclip.Value then
		target += step
		for part in self.Parts do
			if part.CanCollide then
				part.CanCollide = false
				part:SetAttribute(NOCLIPPED, true)
			end
		end
	else
		target = self:Sweep(target, step)
		self:RestoreCollisions()
	end

	root:SetAttribute(TARGET, target)
	position.Position = target
	gyro.CFrame = facing * CFrame.Angles(-move.Y * math.rad(math.min(speed * 7.5, 45)), 0, 0) --// lean capped at 45 degrees
end

--// PlatformStand cant be set in the simulation, only set on toggle
function Flight:Apply()
	local humanoid = self.Humanoid
	if not humanoid then
		return
	end
	local flying = self.Root:GetAttribute(FLYING) ~= false
	if flying ~= self.AppliedFlying then
		self.AppliedFlying = flying
		humanoid.PlatformStand = flying
	end
end

function Flight:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	if active[self.Root] == self then
		active[self.Root] = nil
	end

	for _, connection in self.Connections do
		connection:Disconnect()
	end
	table.clear(self.Connections)
	if self.LegConnection then
		self.LegConnection:Disconnect()
		self.LegConnection = nil
	end
	if self.OnDestroy then
		task.spawn(self.OnDestroy)
	end

	--// predicted clients restore their own collisions
	self:RestoreCollisions()
	if self.Predicted then
		return
	end

	if self.Humanoid and self.AppliedFlying then
		self.Humanoid.PlatformStand = false
	end
	self.Position.MaxForce = 0
	self.Gyro.MaxTorque = 0
	self.Gyro.RigidityEnabled = false
	for _, attribute in STATE do
		self.Root:SetAttribute(attribute, nil)
	end
end

function Flight.Run(player: Player, root: BasePart, flightScript: Instance)
	local self = Flight.new(player, root, flightScript)
	if not self then
		return nil
	end
	if active[root] then
		active[root]:Destroy()
	end
	active[root] = self

	local connections = self.Connections
	local parts = self.Parts
	for _, part in self.Character:GetDescendants() do
		if part:IsA("BasePart") then
			parts[part] = true
		end
	end
	table.insert(connections, self.Character.DescendantAdded:Connect(function(part)
		if part:IsA("BasePart") then
			parts[part] = true
		end
		if part.Name == "Left Leg" then
			self:UpdateStanding()
		end
	end))
	table.insert(connections, self.Character.DescendantRemoving:Connect(function(part)
		parts[part] = nil
		if part == self.Leg then
			task.defer(self.UpdateStanding, self)
		end
		if part:IsA("BasePart") and part:GetAttribute(NOCLIPPED) then
			part.CanCollide = true
			part:SetAttribute(NOCLIPPED, nil)
		end
	end))

	--// clean up after a previous flight
	self:RestoreCollisions()
	if not self.Predicted then
		for _, attribute in STATE do
			root:SetAttribute(attribute, nil)
		end
	end

	if Flight.IsServerAuthority() then
		table.insert(connections, RunService:BindToSimulation(function(dt)
			self:Step(dt)
		end, Enum.StepFrequency.Hz60))
		--// PreRender doesnt fire during resimulation
		local applyEvent = if self.Predicted then RunService.PreRender else RunService.PostSimulation
		table.insert(connections, applyEvent:Connect(function()
			self:Apply()
		end))
	else
		table.insert(connections, RunService.PreRender:Connect(function(dt)
			self:Step(dt)
			self:Apply()
		end))
	end

	for _, instance in {flightScript, root, self.Position, self.Gyro, self.Speed, self.Noclip, self.Context, self.Move, self.Look, self.Vertical, self.Toggle} do
		local parent = instance.Parent
		table.insert(connections, instance.AncestryChanged:Connect(function()
			if instance.Parent ~= parent or not instance:IsDescendantOf(game) then
				self:Destroy()
			end
		end))
	end
	self:UpdateStanding()
	if self.Humanoid then
		table.insert(connections, self.Humanoid.Died:Connect(function()
			self:Destroy()
		end))
		table.insert(connections, self.Humanoid:GetPropertyChangedSignal("HipHeight"):Connect(function()
			self:UpdateStanding()
		end))
	end

	return self
end

return Flight
