--// flight logic shared by the client and, under server authority, the server (in BindToSimulation)
--// state lives in attributes on the root since those roll back on misprediction and constraints dont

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

local FRAME = 1 / 60 --// speed is studs per frame like the old loop
local GAP = 0.5 --// distance kept from walls and floors
local SKIN = 0.05
local PUSH = 2 --// how far into a loose part the target can go
local MAX_SKIPS = 8 --// loose parts a sweep can see through before treating the rest as solid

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

--// reused between flights, destroying it while input is still coming in makes the server warn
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
		--// a predicting client leaves shared cleanup to the server
		Predicted = Flight.IsServerAuthority() and RunService:IsClient(),
		Parts = {},
		RayParams = rayParams,
		Skips = 0,
		Connections = {},
		Destroyed = false,
	}, Flight)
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

--// spherecast that passes through loose parts so they get shoved instead. skipped parts stay
--// filtered till ClearSkips so later casts in the same sweep dont find them again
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

--// how far along step a sphere can go before touching something solid. spherecasts ignore whatever
--// they start inside of, so the cast starts a sphere back unless that finds something behind us
function Flight:Clearance(from, step, size)
	local back = step.Unit * size
	local hit = self:Cast(from - back, step + back + step.Unit * SKIN, size)
	local travelled = if hit then hit.Distance - size else 0
	if hit and travelled < 0 and (hit.Position - from).Magnitude > size + SKIN then
		hit = self:Cast(from, step + step.Unit * SKIN, size)
		travelled = if hit then hit.Distance else 0
	end
	if hit then
		return step.Unit * math.max(travelled - SKIN, 0), hit
	end
	return step, nil
end

--// moves from by delta and slides along whatever it hits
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
	local radius = root.Size.X / 2 --// only the root and torso collide
	self.RayParams.CollisionGroup = root.CollisionGroup
	local size = radius + GAP

	target = self:Slide(target, step, size)
	--// stop the body cutting corners behind the target
	target = self:Slide(root.Position, target - root.Position, size)
	self:ClearSkips()

	--// let the target a little way into a loose part to push it, past that slide along it like a wall
	local reach = target - root.Position
	if reach.Magnitude > 1e-3 then
		local probe = radius * 0.9 --// under torso size so rubbing along a row of parts isnt an overlap
		local back = reach.Unit * probe
		local hit = Workspace:Spherecast(root.Position - back, probe, reach + back, self.RayParams)
		local limit = if hit then math.max(hit.Distance - probe, 0) + PUSH else math.huge
		if hit and not hit.Instance:IsGrounded() and reach.Magnitude > limit then
			local slide = reach - reach.Unit * limit
			slide -= hit.Normal * slide:Dot(hit.Normal)
			target = self:Slide(root.Position + reach.Unit * limit, slide, size)
			self:ClearSkips()
		end
	end

	--// hold standing height over the floor (loose parts included) without going into a ceiling
	local floorGap = (if self.Humanoid then self.Humanoid.HipHeight else 2) + root.Size.Y / 2 + GAP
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

--// runs inside the simulation under server authority, so everything from the client gets checked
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
		--// a correction can turn PlatformStand back on till the server sees the toggle, so keep the
		--// character upright for a bit or it tumbles
		local landing = if wasFlying ~= false then 0.5 else root:GetAttribute(LANDING) or 0
		root:SetAttribute(LANDING, if landing > dt then landing - dt else nil)
		position.MaxForce = 0
		gyro.RigidityEnabled = false --// rigid ignores MaxTorque
		if landing > 0 and self.Humanoid and self.Humanoid.PlatformStand then
			local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			gyro.CFrame = if look.Magnitude > 1e-3 then CFrame.lookAt(Vector3.zero, look) else CFrame.identity
			gyro.MaxTorque = 9e9
		else
			gyro.MaxTorque = 0
		end
		if wasFlying ~= false then
			root:SetAttribute(SPEED, nil)
			root:SetAttribute(TARGET, nil)
			self:RestoreCollisions()
		end
		return
	end

	local target = root:GetAttribute(TARGET)
	if wasFlying ~= true or typeof(target) ~= "Vector3" then
		target = root.Position
		gyro.CFrame = root.CFrame
	elseif not self.Predicted then
		--// follow :tp and anything else that moves the AlignPosition. a predicting client just gets corrected
		if self.Character:GetAttribute("ADONIS_isTeleporting") then
			target = root.Position
		elseif (position.Position - target).Magnitude > 1e-3 then
			target = position.Position
		end
	end
	--// limited so loose parts get pushed instead of dragging you through them. at least default
	--// gravity so it still works in zero gravity
	position.MaxForce = root.AssemblyMass * math.max(Workspace.Gravity, 196.2) * 30
	position.Responsiveness = 40
	gyro.MaxTorque = 9e9
	gyro.RigidityEnabled = true --// so bumping into loose parts doesnt spin you around

	local facing = getFacing(self.Look:GetState(), root.CFrame)
	local move = getMove(self.Move:GetState())
	local direction = facing.RightVector * move.X + facing.UpVector * getAxis(self.Vertical:GetState()) + facing.LookVector * move.Y
	if direction.Magnitude > 1 then
		direction = direction.Unit
	end

	local topSpeed = self.Speed.Value
	if not isFinite(topSpeed) or topSpeed < 0 then
		topSpeed = 0
	end
	local frames = math.min(dt / FRAME, 6)
	local speed = 1
	if direction.Magnitude > 0 then
		speed = math.min((root:GetAttribute(SPEED) or 1) + topSpeed / 25 * frames, topSpeed)
	end
	root:SetAttribute(SPEED, speed)

	--// keep the target within half a second of top speed of the root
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
	gyro.CFrame = facing * CFrame.Angles(-move.Y * math.rad(speed * 7.5), 0, 0)
end

--// PlatformStand cant be set in the simulation. only written on toggle so a :stun isnt undone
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
	if self.OnDestroy then
		task.spawn(self.OnDestroy)
	end

	--// the server restoring collisions doesnt reach a predicting client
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
	end))
	table.insert(connections, self.Character.DescendantRemoving:Connect(function(part)
		parts[part] = nil
		if part:IsA("BasePart") and part:GetAttribute(NOCLIPPED) then
			part.CanCollide = true
			part:SetAttribute(NOCLIPPED, nil)
		end
	end))

	--// the last flight might not have cleaned up if its script died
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
		--// PostSimulation also fires while the client resimulates after a correction, PreRender doesnt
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
	if self.Humanoid then
		table.insert(connections, self.Humanoid.Died:Connect(function()
			self:Destroy()
		end))
	end

	return self
end

return Flight
