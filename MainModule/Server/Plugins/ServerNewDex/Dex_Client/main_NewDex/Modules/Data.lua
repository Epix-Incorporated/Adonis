-- ServerNewDex Data Maps
-- Contains property priorities, and class sorting information

return {
	-- Property importance scoring for proper display order
	propertyPriority = {
		-- Core properties (most important)
		Name = 0,
		ClassName = 1,
		-- Appearance
		Color = 10,
		Transparency = 11,
		BackgroundColor3 = 12,
		BackgroundTransparency = 13,
		TextColor3 = 14,
		-- Physics
		Mass = 20,
		Friction = 21,
		Elasticity = 22,
		CFrame = 23,
		Position = 24,
		Rotation = 25,
		Size = 26,
		Scale = 27,
		CanCollide = 30,
		Density = 33,
		Velocity = 34,
		RotVelocity = 35,
		-- Behavior
		Anchored = 40,
		CanTouch = 41,
		TopSurface = 42,
		BottomSurface = 43,
		-- Text properties
		Text = 50,
		Font = 51,
		TextSize = 52,
		TextWrapped = 53,
		TextScaled = 54,
		-- Audio
		Volume = 60,
		Pitch = 61,
		TimePosition = 62,
	},

	-- Class sort/display order (critical for proper sorting in explorer)
	classExplorerOrder = {
		Workspace = 0,
		Players = 1,
		Lighting = 2,
		ReplicatedStorage = 3,
		ReplicatedFirst = 4,
		ServerScriptService = 5,
		ServerStorage = 6,
		StarterPlayer = 7,
		StarterGui = 8,
		StarterPack = 9,
		DataStoreService = 100,
		InsertService = 100,
		RunService = 100,
		HttpService = 100,
	},
}
