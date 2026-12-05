--[[
	k3wlgui — admin panel (client UI)
	By: k3wlkid

	Layout of this file:
	  1. Services, config & theme
	  2. Small helpers (instance builder, tweens, cleanup "Maid")
	  3. Command list (what shows up in the panel)
	  4. Command implementations (all client-side for now)
	  5. UI: window, title bar, sidebar, pages, rows, home, update log
	  6. Notifications, startup screen, open/close/minimize, input

	Toggle the panel with the floating "k" button or RightAlt.
]]

----------------------------------------------------------------
-- 1. SERVICES, CONFIG & THEME
----------------------------------------------------------------

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local TextChatService = game:GetService("TextChatService")
local StarterGui = game:GetService("StarterGui")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local GUI_NAME = "k3wlgui"
local EFFECTS_GUI_NAME = "k3wlgui_Effects"
local BLUR_NAME = "k3wlgui_Blur"
local VERSION = "v2.0.0"
local TOGGLE_KEY = Enum.KeyCode.RightAlt

-- Running the script a second time replaces the old panel cleanly
-- (old connections, effects and GUI) instead of stacking a duplicate.
if type(_G.k3wlguiCleanup) == "function" then
	pcall(_G.k3wlguiCleanup)
end
do
	local old = PlayerGui:FindFirstChild(GUI_NAME)
	if old then old:Destroy() end
end

local Theme = {
	Bg       = Color3.fromRGB(24, 12, 14),
	Panel    = Color3.fromRGB(34, 16, 19),
	Row      = Color3.fromRGB(62, 30, 34),
	Input    = Color3.fromRGB(14, 7, 9),
	Accent   = Color3.fromRGB(236, 112, 96),
	Accent2  = Color3.fromRGB(255, 178, 122),
	Text     = Color3.fromRGB(246, 238, 238),
	Subtext  = Color3.fromRGB(192, 164, 164),
	Muted    = Color3.fromRGB(128, 102, 104),
	Danger   = Color3.fromRGB(236, 84, 84),
	Danger2  = Color3.fromRGB(255, 138, 104),
	Success  = Color3.fromRGB(110, 220, 140),
	White    = Color3.new(1, 1, 1),
	Black    = Color3.new(0, 0, 0),

	GlassTransparency = 0.16, -- window background: 0 = solid, 1 = invisible
	WorldBlur = 0,            -- blurs the game behind the panel while open (0 = off)

	Font      = Enum.Font.GothamMedium,
	FontBold  = Enum.Font.GothamBold,
	FontBlack = Enum.Font.GothamBlack,
}

local IS_MOBILE = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local TITLE_H      = IS_MOBILE and 56 or 52
local SIDEBAR_W    = IS_MOBILE and 120 or 178
local ROW_H        = IS_MOBILE and 60 or 54
local CAT_H        = IS_MOBILE and 46 or 36
local CAT_PAD      = IS_MOBILE and 6 or 4
local CORNER       = 14
local MIN_W, MIN_H = (IS_MOBILE and 300 or 540), (IS_MOBILE and 340 or 360)

local function getCamera()
	return workspace.CurrentCamera
end

local function getViewport()
	local cam = getCamera()
	return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

local function getMaxSize()
	local vp = getViewport()
	local margin = IS_MOBILE and 16 or 60
	return math.min(IS_MOBILE and 900 or 1400, vp.X - margin), math.min(IS_MOBILE and 900 or 1000, vp.Y - margin)
end

local function getDefaultSize()
	local maxW, maxH = getMaxSize()
	local w, h
	if IS_MOBILE then
		w, h = maxW, maxH
	else
		w, h = 800, 540
	end
	-- math.clamp errors if min > max (tiny screens), so guard it.
	return math.clamp(w, math.min(MIN_W, maxW), math.max(MIN_W, maxW)),
		math.clamp(h, math.min(MIN_H, maxH), math.max(MIN_H, maxH))
end

----------------------------------------------------------------
-- 2. HELPERS
----------------------------------------------------------------

-- Maid: collects connections / instances / cleanup functions so they can
-- all be torn down at once. Nothing leaks across respawns or re-runs.
local Maid = {}
Maid.__index = Maid

function Maid.new()
	return setmetatable({ _tasks = {} }, Maid)
end

function Maid:Give(item)
	table.insert(self._tasks, item)
	return item
end

function Maid:Clean()
	local tasks = self._tasks
	self._tasks = {}
	for i = #tasks, 1, -1 do
		local item = tasks[i]
		local kind = typeof(item)
		if kind == "RBXScriptConnection" then
			item:Disconnect()
		elseif kind == "Instance" then
			pcall(item.Destroy, item)
		elseif kind == "function" then
			pcall(item)
		end
	end
end

local globalMaid = Maid.new() -- lives as long as the panel
local charMaid = Maid.new()   -- cleaned every time your character respawns

local function new(className, props, children)
	local inst = Instance.new(className)
	local parent
	if props then
		for key, value in pairs(props) do
			if key == "Parent" then
				parent = value
			else
				inst[key] = value
			end
		end
	end
	if children then
		for _, child in ipairs(children) do
			child.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius) })
end

local function round()
	return new("UICorner", { CornerRadius = UDim.new(1, 0) })
end

local function stroke(color, transparency, thickness)
	return new("UIStroke", {
		Color = color,
		Transparency = transparency or 0,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function gradient(c0, c1, rotation)
	return new("UIGradient", {
		Color = ColorSequence.new(c0, c1),
		Rotation = rotation or 0,
	})
end

local function fadeGradient(t0, t1, rotation)
	return new("UIGradient", {
		Transparency = NumberSequence.new(t0, t1),
		Rotation = rotation or 0,
	})
end

local function padding(top, bottom, left, right)
	return new("UIPadding", {
		PaddingTop = UDim.new(0, top or 0),
		PaddingBottom = UDim.new(0, bottom or 0),
		PaddingLeft = UDim.new(0, left or 0),
		PaddingRight = UDim.new(0, right or 0),
	})
end

local function label(props)
	local base = {
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 13,
		TextColor3 = Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	}
	for k, v in pairs(props) do base[k] = v end
	return new("TextLabel", base)
end

local function tween(inst, duration, props, style, direction)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function loopTween(inst, duration, props, style)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(duration, style or Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
		props
	)
	t:Play()
	globalMaid:Give(function() t:Cancel() end)
	return t
end

-- Button feel: hover tint + press squash on any GuiButton.
local function addPressScale(button, target)
	local scale = new("UIScale", { Parent = target or button })
	button.MouseButton1Down:Connect(function()
		tween(scale, 0.08, { Scale = 0.95 })
	end)
	local function release()
		tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	button.MouseButton1Up:Connect(release)
	button.MouseLeave:Connect(release)
	return scale
end

-- Expanding circle from where you clicked, clipped to the rounded card.
local function ripple(host, screenPos, radius, color)
	local clip = new("CanvasGroup", {
		Name = "Ripple",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = host,
	}, { corner(radius) })
	local rel = screenPos - host.AbsolutePosition
	local diameter = math.max(host.AbsoluteSize.X, host.AbsoluteSize.Y) * 2.4
	local dot = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(rel.X, rel.Y),
		Size = UDim2.fromOffset(0, 0),
		BackgroundColor3 = color or Theme.White,
		BackgroundTransparency = 0.78,
		Parent = clip,
	}, { round() })
	tween(dot, 0.55, { Size = UDim2.fromOffset(diameter, diameter), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
	Debris:AddItem(clip, 0.6)
end

----------------------------------------------------------------
-- 3. COMMAND LIST
----------------------------------------------------------------
-- C(label, id, { hint = "...", value = true, danger = true, toggle = true })
--   value  = reads the number from the value box
--   toggle = shows an on/off switch instead of a Run button
--   danger = red styling

local function C(labelText, id, opts)
	opts = opts or {}
	return {
		label = labelText,
		id = id,
		hint = opts.hint or "",
		value = opts.value == true,
		danger = opts.danger == true,
		toggle = opts.toggle == true,
	}
end

local BASE_CATEGORIES = {
	{
		name = "Main", icon = "⭐",
		commands = {
			C("God", "god", { hint = "Infinite health until Ungod" }),
			C("Ungod", "ungod", { hint = "Back to normal health" }),
			C("Heal", "heal", { hint = "Refill your health" }),
			C("Max Health", "maxhealth", { hint = "Set max health (value)", value = true }),
			C("Anchor", "anchor", { hint = "Freeze in place" }),
			C("Unanchor", "unanchor", { hint = "Unfreeze" }),
			C("Respawn", "respawn", { hint = "Reset your character" }),
		},
	},
	{
		name = "Movement", icon = "🏃",
		commands = {
			C("Speed", "speed", { hint = "Walk speed (value, blank = reset)", value = true }),
			C("Speed Loop", "speedloop", { hint = "Keeps your speed set (value, blank = 50)", value = true, toggle = true }),
			C("Jump Power", "jumppower", { hint = "Jump power (value, blank = reset)", value = true }),
			C("Superjump", "superjump", { hint = "Jump power 120" }),
			C("Fly", "fly", { hint = "Fly where the camera looks" }),
			C("Unfly", "unfly", { hint = "Stop flying" }),
			C("Noclip", "noclip", { hint = "Walk through walls" }),
			C("Unnoclip", "unnoclip", { hint = "Collide again" }),
			C("Walk On Water", "walkonwater", { hint = "Stand on water; hold Jump to bounce" }),
		},
	},
	{
		name = "Fun", icon = "🎉",
		commands = {
			C("Bighead", "bighead", { hint = "2.5x head" }),
			C("Tiny", "tiny", { hint = "Half size" }),
			C("Giant", "giant", { hint = "Double size" }),
			C("Dance", "dance", { hint = "Dance for a few seconds" }),
			C("Spin", "spin", { hint = "One full spin" }),
			C("Wave", "wave", { hint = "Emote" }),
			C("Point", "point", { hint = "Emote" }),
			C("Laugh", "laugh", { hint = "Emote" }),
			C("Salute", "salute", { hint = "Emote" }),
			C("Sit", "sit", { hint = "Sit down" }),
			C("Ragdoll", "ragdoll", { hint = "Flop for 3 seconds" }),
			C("Nolimbs", "nolimbs", { hint = "Hide arms and legs" }),
			C("Rainbow", "rainbow", { hint = "Cycle colors (until respawn)" }),
			C("Glow", "glow", { hint = "Light around you" }),
			C("Sparkles", "sparkles", { hint = "Classic sparkles" }),
			C("Confetti", "confetti", { hint = "3 second burst" }),
			C("Zombie Walk", "zombie", { hint = "Slow zombie shuffle" }),
		},
	},
	{
		name = "Troll", icon = "😈",
		commands = {
			C("Fling", "fling", { hint = "Spin or walk mode (pick on Troll tab)", danger = true, toggle = true }),
			C("Blackout Screen", "blackout", { hint = "4 seconds of black" }),
			C("Screen Flash", "flash", { hint = "White flash" }),
			C("Screen Shake", "screenshake", { hint = "2 second shake" }),
			C("Upside Down Cam", "upsidedown", { hint = "Flips camera for 3s" }),
			C("Drunk Cam", "drunk", { hint = "Wobbly camera for 5s" }),
			C("Fake Error", "fakeerror", { hint = "Fake crash popup" }),
			C("Fake Kick", "fakekick", { hint = "Fake kick screen" }),
			C("Chat Spam (local)", "chatspam", { hint = "System messages only you see" }),
		},
	},
	{
		name = "Visuals", icon = "✨",
		commands = {
			C("Invisible", "invisible", { hint = "Hide your character" }),
			C("Visible", "visible", { hint = "Show your character" }),
			C("Neon", "neon", { hint = "Neon material" }),
			C("Trail", "trail", { hint = "Trail behind you" }),
			C("Cape", "cape", { hint = "Fancy cape" }),
			C("Remove Accessories", "clearaccessories", { hint = "Hats, hair, etc." }),
		},
	},
	{
		name = "Teleport", icon = "📍",
		commands = {
			C("Teleport To Player", "tpto", { hint = "Pick who in the dropdown above" }),
		},
	},
	{
		name = "ESP", icon = "👁",
		commands = {
			C("ESP", "esp_toggle", { hint = "Highlight, health & distance", toggle = true }),
		},
	},
}

local ALL_COMMANDS = {}
for _, cat in ipairs(BASE_CATEGORIES) do
	for _, cmd in ipairs(cat.commands) do
		cmd.category = cat
		table.insert(ALL_COMMANDS, cmd)
	end
end

local HOME_CATEGORY = { name = "Home", icon = "🏠", commands = {}, isHome = true }
local ALL_CATEGORY = { name = "All", icon = "📋", commands = ALL_COMMANDS }

local CATEGORIES = { HOME_CATEGORY, ALL_CATEGORY }
for _, cat in ipairs(BASE_CATEGORIES) do
	table.insert(CATEGORIES, cat)
end

----------------------------------------------------------------
-- 4. COMMAND IMPLEMENTATIONS (client-side)
----------------------------------------------------------------
-- A command may return a string: it's shown as the success message.
-- error("message", 0) shows that message to the user as an error.

local Commands = {}
local ToggleState = {} -- id -> function() return isOn end

local function getChar()
	local char = LocalPlayer.Character
	if not char then return nil, nil, nil end
	return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
end

local function requireChar()
	local char, hum, hrp = getChar()
	if not (char and hum and hrp) then
		error("Your character isn't loaded yet", 0)
	end
	return char, hum, hrp
end

local function readNumber(value, what, min, max)
	local n = tonumber(value)
	if n == nil or n ~= n then
		error(("Type a number in the value box for %s"):format(what), 0)
	end
	return math.clamp(n, min, max)
end

local function forEachPart(char, fn)
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then fn(part) end
	end
end

local function ensureEffectGui()
	local gui = PlayerGui:FindFirstChild(EFFECTS_GUI_NAME)
	if not gui then
		gui = new("ScreenGui", {
			Name = EFFECTS_GUI_NAME,
			ResetOnSpawn = false,
			IgnoreGuiInset = true,
			DisplayOrder = 200,
			Parent = PlayerGui,
		})
	end
	return gui
end

local function playAnim(id, stopAfter)
	local _, hum = requireChar()
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = new("Animator", { Parent = hum })
	end
	local anim = new("Animation", { AnimationId = "rbxassetid://" .. id })
	local track = animator:LoadAnimation(anim)
	track:Play()
	if stopAfter then
		task.delay(stopAfter, function()
			if track.IsPlaying then track:Stop() end
		end)
	end
	return track
end

-- Stat enforcing: some games re-apply WalkSpeed/Health every frame, which
-- would undo a one-time change. These re-assert the value each Heartbeat
-- (and keep working after respawning) until stopped.
local enforced = {}

local function stopEnforcing(key)
	if enforced[key] then
		enforced[key]:Disconnect()
		enforced[key] = nil
	end
end

local function enforce(key, apply)
	stopEnforcing(key)
	enforced[key] = RunService.Heartbeat:Connect(function()
		local _, hum = getChar()
		if hum then pcall(apply, hum) end
	end)
end

-- Main ---------------------------------------------------------

Commands.god = function()
	requireChar()
	stopEnforcing("maxhealth")
	enforce("god", function(hum)
		hum.MaxHealth = math.huge
		hum.Health = math.huge
	end)
	return "God mode on"
end

Commands.ungod = function()
	stopEnforcing("god")
	local _, hum = getChar()
	if hum then
		hum.MaxHealth = 100
		hum.Health = 100
	end
	return "God mode off"
end

Commands.heal = function()
	local _, hum = requireChar()
	hum.Health = hum.MaxHealth
	return "Healed"
end

Commands.maxhealth = function(value)
	local n = readNumber(value, "Max Health", 1, 1e9)
	stopEnforcing("god")
	enforce("maxhealth", function(hum)
		hum.MaxHealth = n
		if hum.Health > n then hum.Health = n end
	end)
	local _, hum = getChar()
	if hum then
		hum.MaxHealth = n
		hum.Health = n
	end
	return ("Max health set to %s"):format(n)
end

Commands.anchor = function()
	local _, _, hrp = requireChar()
	hrp.Anchored = true
	return "Anchored"
end

Commands.unanchor = function()
	local _, _, hrp = requireChar()
	hrp.Anchored = false
	return "Unanchored"
end

Commands.respawn = function()
	-- Player:LoadCharacter() only works from the server, so reset instead.
	local _, hum = requireChar()
	stopEnforcing("god")
	stopEnforcing("maxhealth")
	hum.Health = 0
	return "Respawning…"
end

-- Movement -----------------------------------------------------

-- Speed Loop: re-applies the speed every frame until switched off.
Commands.speedloop = function(value)
	if enforced.speedloop then
		stopEnforcing("speedloop")
		local _, hum = getChar()
		if hum then hum.WalkSpeed = 16 end
		return "Speed loop off"
	end
	local n = value == nil and 50 or readNumber(value, "Speed Loop", 0, 1000)
	stopEnforcing("speed") -- don't fight the one-time Speed command
	enforce("speedloop", function(hum) hum.WalkSpeed = n end)
	return ("Speed loop on (%s)"):format(n)
end
ToggleState.speedloop = function() return enforced.speedloop ~= nil end

Commands.speed = function(value)
	stopEnforcing("speedloop")
	if value == nil then
		stopEnforcing("speed")
		local _, hum = getChar()
		if hum then hum.WalkSpeed = 16 end
		return "Speed reset to 16"
	end
	local n = readNumber(value, "Speed", 0, 1000)
	enforce("speed", function(hum) hum.WalkSpeed = n end)
	return ("Speed set to %s"):format(n)
end

local function setJumpPower(n)
	enforce("jumppower", function(hum)
		hum.UseJumpPower = true
		hum.JumpPower = n
	end)
end

Commands.jumppower = function(value)
	if value == nil then
		stopEnforcing("jumppower")
		local _, hum = getChar()
		if hum then
			hum.UseJumpPower = true
			hum.JumpPower = 50
		end
		return "Jump power reset to 50"
	end
	local n = readNumber(value, "Jump Power", 0, 1000)
	setJumpPower(n)
	return ("Jump power set to %s"):format(n)
end

Commands.superjump = function()
	setJumpPower(120)
	return "Superjump on"
end

local FLY_SPEED = 60
local FLY_BIND = "k3wlFlyStep"
local flying = false
local flyBV, flyBG

local function stopFly()
	flying = false
	pcall(RunService.UnbindFromRenderStep, RunService, FLY_BIND)
	if flyBV then flyBV:Destroy(); flyBV = nil end
	if flyBG then flyBG:Destroy(); flyBG = nil end
end

Commands.fly = function()
	local _, hum, hrp = requireChar()
	stopFly()
	flying = true
	-- PlatformStand is left alone on purpose: on mobile it disables the touch
	-- joystick. A strong BodyVelocity overpowers gravity instead, so keyboard,
	-- touch and gamepad all keep working.
	flyBG = new("BodyGyro", {
		P = 9e4, D = 500,
		MaxTorque = Vector3.new(9e9, 9e9, 9e9),
		CFrame = hrp.CFrame,
		Parent = hrp,
	})
	flyBV = new("BodyVelocity", {
		MaxForce = Vector3.new(9e9, 9e9, 9e9),
		Velocity = Vector3.zero,
		Parent = hrp,
	})

	RunService:BindToRenderStep(FLY_BIND, Enum.RenderPriority.Camera.Value + 1, function()
		local cam = getCamera()
		if not flying or not hrp.Parent or not flyBV or not flyBG or not cam then
			stopFly()
			return
		end
		local camCF = cam.CFrame
		flyBG.CFrame = camCF

		-- MoveDirection covers WASD, touch joystick and gamepad.
		local moveDir = hum.MoveDirection
		local move = Vector3.zero
		if moveDir.Magnitude > 0.05 then
			local flatLook = Vector3.new(camCF.LookVector.X, 0, camCF.LookVector.Z)
			local flatRight = Vector3.new(camCF.RightVector.X, 0, camCF.RightVector.Z)
			if flatLook.Magnitude > 0 then flatLook = flatLook.Unit end
			if flatRight.Magnitude > 0 then flatRight = flatRight.Unit end
			-- Full camera vectors (with tilt): look up + forward = fly up.
			move = camCF.LookVector * moveDir:Dot(flatLook) + camCF.RightVector * moveDir:Dot(flatRight)
		end
		if not UserInputService:GetFocusedTextBox() then
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.yAxis end
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then move -= Vector3.yAxis end
		end
		flyBV.Velocity = move.Magnitude > 0 and move.Unit * FLY_SPEED or Vector3.zero
	end)
	return "Flying — Space up, Ctrl down"
end

Commands.unfly = function()
	stopFly()
	return "Stopped flying"
end

local noclipConn

local function stopNoclip()
	if noclipConn then
		noclipConn:Disconnect()
		noclipConn = nil
	end
end

Commands.noclip = function()
	requireChar()
	stopNoclip()
	noclipConn = RunService.Stepped:Connect(function()
		local char, _, hrp = getChar()
		if not char then return end
		forEachPart(char, function(part) part.CanCollide = false end)
		-- With collision off nothing holds you up, so cancel falling.
		if hrp then
			local v = hrp.AssemblyLinearVelocity
			if v.Y < 0 then
				hrp.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
			end
		end
	end)
	return "Noclip on"
end

Commands.unnoclip = function()
	stopNoclip()
	local char = getChar()
	if char then
		-- Only the main body parts collide by default; turning collision on for
		-- accessories/HRP would make you snag on everything.
		for _, name in ipairs({ "HumanoidRootPart", "Head", "Torso", "UpperTorso", "LowerTorso" }) do
			local part = char:FindFirstChild(name)
			if part and part:IsA("BasePart") then part.CanCollide = true end
		end
	end
	return "Noclip off"
end

local walkOnWater = false

Commands.walkonwater = function()
	requireChar()
	if walkOnWater then return "Already walking on water" end
	walkOnWater = true
	local _, hum = getChar()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude

	-- Holding Jump (Space on PC, the jump button on phone) bounces you
	-- off the water over and over.
	local BOUNCE_VELOCITY = 45  -- upward speed of each bounce
	local BOUNCE_EVERY = 0.2    -- seconds between bounces while held
	local WATER_RAY = 12        -- how far below you still counts as "over water"
	local lastBounce = 0
	local lastJumpRequest = -1

	-- Roblox's Swimming state takes over the character in water and blocks
	-- jumping, which is why bouncing didn't work. Turn it off while this is on.
	hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	charMaid:Give(function()
		walkOnWater = false
		if hum.Parent then hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, true) end
	end)

	-- JumpRequest fires for Space, the phone jump button and gamepads, and
	-- keeps firing while the button is held.
	charMaid:Give(UserInputService.JumpRequest:Connect(function()
		lastJumpRequest = os.clock()
	end))

	-- Heartbeat runs after physics, so the Humanoid can't overwrite our velocity.
	charMaid:Give(RunService.Heartbeat:Connect(function()
		local char, h, hrp = getChar()
		if not hrp or not h then return end
		params.FilterDescendantsInstances = { char }
		-- Cast from a bit above you: a ray that starts inside water can't hit it.
		local hit = workspace:Raycast(hrp.Position + Vector3.new(0, 3, 0), Vector3.new(0, -WATER_RAY, 0), params)
		if not (hit and hit.Material == Enum.Material.Water) then return end

		local v = hrp.AssemblyLinearVelocity
		local now = os.clock()
		local jumpHeld = now - lastJumpRequest < 0.25 or h.Jump

		if jumpHeld and now - lastBounce >= BOUNCE_EVERY then
			lastBounce = now
			h:ChangeState(Enum.HumanoidStateType.Jumping)
			hrp.AssemblyLinearVelocity = Vector3.new(v.X, BOUNCE_VELOCITY, v.Z)
		elseif v.Y < 0 and hrp.Position.Y - hit.Position.Y < 3.2 then
			-- Standing on the surface: stop sinking and lift back up if under it.
			local rise = math.max(0, (hit.Position.Y + 3) - hrp.Position.Y) * 10
			hrp.AssemblyLinearVelocity = Vector3.new(v.X, rise, v.Z)
		end
	end))
	return "Walk on water on"
end

-- Fun ----------------------------------------------------------

Commands.bighead = function()
	local char, hum = requireChar()
	local headScale = hum:FindFirstChild("HeadScale")
	if headScale then
		headScale.Value = 2.5
		return "Big head!"
	end
	local head = char:FindFirstChild("Head")
	if not head then error("No head found", 0) end
	local mesh = head:FindFirstChildOfClass("SpecialMesh")
	if not mesh then
		mesh = new("SpecialMesh", { MeshType = Enum.MeshType.Head, Parent = head })
	end
	mesh.Scale = Vector3.new(2.5, 2.5, 2.5)
	return "Big head!"
end

local function scaleCharacter(factor)
	local char = requireChar()
	-- Model:ScaleTo works on both R6 and R15.
	local ok = pcall(char.ScaleTo, char, factor)
	if not ok then error("This game doesn't allow character scaling", 0) end
end

Commands.tiny = function() scaleCharacter(0.5); return "Tiny mode" end
Commands.giant = function() scaleCharacter(2); return "Giant mode" end

Commands.dance = function() playAnim(507771019, 6) end
Commands.wave = function() playAnim(507770239) end
Commands.point = function() playAnim(507770453) end
Commands.laugh = function() playAnim(507770818) end
Commands.salute = function() playAnim(507770677) end

Commands.spin = function()
	local _, _, hrp = requireChar()
	task.spawn(function()
		for _ = 1, 36 do
			if not hrp.Parent then break end
			hrp.CFrame *= CFrame.Angles(0, math.rad(10), 0)
			task.wait(0.02)
		end
	end)
end

Commands.sit = function()
	local _, hum = requireChar()
	hum.Sit = true
end

Commands.ragdoll = function()
	local _, hum = requireChar()
	hum.PlatformStand = true
	task.delay(3, function()
		if hum.Parent then hum.PlatformStand = false end
	end)
end

Commands.nolimbs = function()
	local char = requireChar()
	for _, part in ipairs(char:GetChildren()) do
		if part:IsA("BasePart") and (part.Name:find("Arm") or part.Name:find("Leg") or part.Name:find("Hand") or part.Name:find("Foot")) then
			part.Transparency = 1
		end
	end
end

local rainbowConn

Commands.rainbow = function()
	local char = requireChar()
	if rainbowConn then rainbowConn:Disconnect() end
	local hue = 0
	local parts = {}
	forEachPart(char, function(part)
		if part.Name ~= "HumanoidRootPart" then table.insert(parts, part) end
	end)
	rainbowConn = RunService.Heartbeat:Connect(function(dt)
		hue = (hue + dt * 0.3) % 1
		local color = Color3.fromHSV(hue, 1, 1)
		for _, part in ipairs(parts) do
			part.Color = color
		end
	end)
	charMaid:Give(function()
		if rainbowConn then rainbowConn:Disconnect(); rainbowConn = nil end
	end)
	return "Rainbow on"
end

Commands.glow = function()
	local _, _, hrp = requireChar()
	local existing = hrp:FindFirstChild("k3wl_Glow")
	if existing then existing:Destroy() end
	new("PointLight", { Name = "k3wl_Glow", Brightness = 5, Range = 12, Color = Theme.Accent, Parent = hrp })
end

Commands.sparkles = function()
	local _, _, hrp = requireChar()
	local existing = hrp:FindFirstChild("k3wl_Sparkles")
	if existing then existing:Destroy() end
	new("Sparkles", { Name = "k3wl_Sparkles", Parent = hrp })
end

Commands.confetti = function()
	local _, _, hrp = requireChar()
	local emitter = new("Part", {
		Name = "k3wl_Confetti",
		Size = Vector3.one,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Massless = true,
		CFrame = hrp.CFrame,
		Parent = workspace,
	})
	new("WeldConstraint", { Part0 = emitter, Part1 = hrp, Parent = emitter })
	new("ParticleEmitter", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
			ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 60)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 220, 120)),
			ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 160, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 100, 255)),
		}),
		Rate = 80,
		Lifetime = NumberRange.new(1, 2),
		Speed = NumberRange.new(5, 10),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new(0.3),
		Parent = emitter,
	})
	Debris:AddItem(emitter, 3)
end

Commands.zombie = function()
	requireChar()
	enforce("speed", function(h) h.WalkSpeed = 8 end)
	pcall(playAnim, 507766388)
	return "Zombie walk (run Speed with a blank value to undo)"
end

-- Troll --------------------------------------------------------

-- Fling sets your own HumanoidRootPart velocity every frame (real physics,
-- so you visibly move too).
local flingMode = "spin" -- "spin" or "walk"
local flingActive = false
local flingConn

local function stopFling()
	flingActive = false
	if flingConn then
		flingConn:Disconnect()
		flingConn = nil
	end
	local _, _, hrp = getChar()
	if hrp then hrp.AssemblyLinearVelocity = Vector3.zero end
end

Commands.fling = function()
	if flingActive then
		stopFling()
		return "Fling off"
	end
	requireChar()
	flingActive = true
	local angle = 0
	flingConn = RunService.Heartbeat:Connect(function(dt)
		local _, _, hrp = getChar()
		if not hrp then return end
		if flingMode == "walk" then
			hrp.AssemblyLinearVelocity = Vector3.new(math.random(-25, 25), 0, math.random(-25, 25))
		else
			angle += dt * 10
			hrp.AssemblyLinearVelocity = Vector3.new(math.sin(angle) * 25, 0, math.cos(angle) * 25)
		end
	end)
	return "Fling on (" .. flingMode .. ")"
end
ToggleState.fling = function() return flingActive end

local function fullscreenFrame(color, parent)
	return new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = parent,
	})
end

local blackoutFrame
Commands.blackout = function()
	if blackoutFrame then blackoutFrame:Destroy() end
	local frame = fullscreenFrame(Theme.Black, ensureEffectGui())
	blackoutFrame = frame
	task.delay(4, function()
		tween(frame, 0.4, { BackgroundTransparency = 1 })
		task.wait(0.4)
		frame:Destroy()
		if blackoutFrame == frame then blackoutFrame = nil end
	end)
end

Commands.flash = function()
	local frame = fullscreenFrame(Theme.White, ensureEffectGui())
	tween(frame, 0.6, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
	Debris:AddItem(frame, 0.7)
end

-- Camera effects. The default camera script rewrites the camera every
-- frame, so a one-time CFrame change gets wiped instantly (that's why the
-- old Upside Down Cam didn't work). Instead, the offset is applied right
-- after the camera updates and undone right before the next update, so
-- effects stack, last their full time, and never drift the camera.
local CAM_PRE, CAM_POST = "k3wlCamFxPre", "k3wlCamFxPost"
local camEffects = {}
local camBound = false
local camApplied = CFrame.identity

local function unbindCamFx()
	if not camBound then return end
	camBound = false
	pcall(RunService.UnbindFromRenderStep, RunService, CAM_PRE)
	pcall(RunService.UnbindFromRenderStep, RunService, CAM_POST)
	local cam = getCamera()
	if cam and camApplied ~= CFrame.identity then
		cam.CFrame *= camApplied:Inverse()
	end
	camApplied = CFrame.identity
end

local function addCamEffect(name, duration, fn)
	camEffects[name] = { start = os.clock(), duration = duration, fn = fn }
	if camBound then return end
	camBound = true

	RunService:BindToRenderStep(CAM_PRE, Enum.RenderPriority.Camera.Value - 1, function()
		local cam = getCamera()
		if cam and camApplied ~= CFrame.identity then
			cam.CFrame *= camApplied:Inverse()
		end
		camApplied = CFrame.identity
	end)

	RunService:BindToRenderStep(CAM_POST, Enum.RenderPriority.Camera.Value + 2, function()
		local cam = getCamera()
		local now = os.clock()
		local offset = CFrame.identity
		for key, fx in pairs(camEffects) do
			local t = now - fx.start
			if t >= fx.duration then
				camEffects[key] = nil
			else
				offset *= fx.fn(t, fx.duration)
			end
		end
		if next(camEffects) == nil then
			unbindCamFx()
			return
		end
		if cam then
			cam.CFrame *= offset
			camApplied = offset
		end
	end)
end

Commands.screenshake = function()
	addCamEffect("shake", 2, function(t, d)
		local power = 0.25 * (1 - t / d)
		return CFrame.new((math.random() - 0.5) * 2 * power, (math.random() - 0.5) * 2 * power, 0)
	end)
end

Commands.upsidedown = function()
	addCamEffect("upsidedown", 3, function(t, d)
		-- Ease into and out of the flip instead of snapping.
		local k = math.min(t / 0.35, 1, (d - t) / 0.35)
		k = k * k * (3 - 2 * k)
		return CFrame.Angles(0, 0, math.pi * k)
	end)
end

Commands.drunk = function()
	addCamEffect("drunk", 5, function(t)
		return CFrame.Angles(math.sin(t * 3) * 0.06, math.cos(t * 2) * 0.06, math.sin(t * 1.3) * 0.08)
	end)
end

Commands.fakeerror = function()
	local box = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(340, 130),
		BackgroundColor3 = Color3.fromRGB(240, 240, 240),
		Parent = ensureEffectGui(),
	}, { corner(6) })
	label({
		Size = UDim2.new(1, -20, 1, -54),
		Position = UDim2.fromOffset(10, 10),
		Text = "Roblox has encountered an error and needs to close.\n(ID: 0x00k3wl)",
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = Enum.Font.SourceSans,
		TextSize = 16,
		TextColor3 = Theme.Black,
		Parent = box,
	})
	local ok = new("TextButton", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(90, 30),
		Text = "OK",
		Font = Enum.Font.SourceSansBold,
		TextSize = 16,
		Parent = box,
	}, { corner(4) })
	ok.Activated:Connect(function() box:Destroy() end)
	Debris:AddItem(box, 30)
end

Commands.fakekick = function()
	local frame = fullscreenFrame(Theme.Black, ensureEffectGui())
	label({
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromScale(0, 0.45),
		Text = "You have been kicked: (fake) Exploiting",
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = Enum.Font.SourceSansBold,
		TextSize = 22,
		TextColor3 = Theme.White,
		Parent = frame,
	})
	Debris:AddItem(frame, 4)
end

local function systemMessage(text)
	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		local channels = TextChatService:FindFirstChild("TextChannels")
		local system = channels and channels:FindFirstChild("RBXSystem")
		if system then
			system:DisplaySystemMessage(text)
			return
		end
	end
	StarterGui:SetCore("ChatMakeSystemMessage", { Text = text, Color = Theme.Accent })
end

Commands.chatspam = function()
	for i = 1, 5 do
		task.delay((i - 1) * 0.3, function()
			pcall(systemMessage, "k3wlgui says hi #" .. i)
		end)
	end
end

-- Visuals ------------------------------------------------------

Commands.invisible = function()
	local char = requireChar()
	for _, obj in ipairs(char:GetDescendants()) do
		if obj:IsA("BasePart") or obj:IsA("Decal") then
			obj.Transparency = 1
		end
	end
	return "Invisible (to you)"
end

Commands.visible = function()
	local char = requireChar()
	for _, obj in ipairs(char:GetDescendants()) do
		if (obj:IsA("BasePart") and obj.Name ~= "HumanoidRootPart") or obj:IsA("Decal") then
			obj.Transparency = 0
		end
	end
	return "Visible"
end

Commands.neon = function()
	local char = requireChar()
	forEachPart(char, function(part)
		if part.Name ~= "HumanoidRootPart" then part.Material = Enum.Material.Neon end
	end)
end

Commands.trail = function()
	local _, _, hrp = requireChar()
	if hrp:FindFirstChild("k3wl_Trail") then return "You already have a trail" end
	local a0 = new("Attachment", { Name = "k3wl_TrailTop", Position = Vector3.new(0, 1, 0), Parent = hrp })
	local a1 = new("Attachment", { Name = "k3wl_TrailBottom", Position = Vector3.new(0, -1, 0), Parent = hrp })
	new("Trail", {
		Name = "k3wl_Trail",
		Attachment0 = a0,
		Attachment1 = a1,
		Color = ColorSequence.new(Theme.Accent, Theme.Accent2),
		Transparency = NumberSequence.new(0.2, 1),
		Lifetime = 1,
		Parent = hrp,
	})
end

Commands.cape = function()
	local char, _, hrp = requireChar()
	if char:FindFirstChild("k3wl_Cape") then return "You already have a cape" end
	local offset = CFrame.new(0, -0.3, 0.9)
	local cape = new("Part", {
		Name = "k3wl_Cape",
		Size = Vector3.new(1.8, 2.2, 0.2),
		Color = Color3.fromRGB(120, 20, 20),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Massless = true,
		CFrame = hrp.CFrame * offset,
		Parent = char,
	})
	new("Weld", { Part0 = hrp, Part1 = cape, C0 = offset, Parent = cape })
end

Commands.clearaccessories = function()
	local char = requireChar()
	local count = 0
	for _, item in ipairs(char:GetChildren()) do
		if item:IsA("Accessory") then
			item:Destroy()
			count += 1
		end
	end
	return ("Removed %d accessories"):format(count)
end

-- Teleport -----------------------------------------------------

local tpTarget -- Player picked in the Teleport tab's dropdown

Commands.tpto = function()
	local _, _, hrp = requireChar()
	if not tpTarget or tpTarget.Parent ~= Players then
		error("Pick a player from the dropdown first", 0)
	end
	local targetChar = tpTarget.Character
	local targetHRP = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
	if not targetHRP then
		error(tpTarget.DisplayName .. " doesn't have a character right now", 0)
	end
	hrp.AssemblyLinearVelocity = Vector3.zero
	-- Land just behind them instead of inside them.
	hrp.CFrame = targetHRP.CFrame * CFrame.new(0, 0, 3)
	return "Teleported to " .. tpTarget.DisplayName
end

-- ESP ----------------------------------------------------------
-- Shows data that already replicates to every client (position, health).

local espEnabled = false
local espData = {}
local espColor = Color3.fromRGB(255, 0, 0)
local espHeartbeat

local function clearESPVisuals(data)
	if data.billboard then data.billboard:Destroy(); data.billboard = nil end
	if data.highlight then data.highlight:Destroy(); data.highlight = nil end
end

local function destroyESPFor(player)
	local data = espData[player]
	if not data then return end
	clearESPVisuals(data)
	if data.charConn then data.charConn:Disconnect() end
	espData[player] = nil
end

local function attachESP(player, character)
	local data = espData[player]
	if not espEnabled or not data then return end
	clearESPVisuals(data)

	local hrp = character:WaitForChild("HumanoidRootPart", 5)
	local hum = character:WaitForChild("Humanoid", 5)
	-- The player may have left / ESP turned off / respawned while waiting.
	if not hrp or not hum or not espEnabled or espData[player] ~= data or player.Character ~= character then
		return
	end

	data.hrp, data.humanoid = hrp, hum
	data.highlight = new("Highlight", {
		Name = "k3wl_ESPHighlight",
		FillColor = espColor,
		OutlineColor = espColor,
		FillTransparency = 0.5,
		OutlineTransparency = 0,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
		Adornee = character,
		Parent = character,
	})
	local billboard = new("BillboardGui", {
		Name = "k3wl_ESP",
		Adornee = hrp,
		Size = UDim2.fromOffset(170, 54),
		StudsOffset = Vector3.new(0, 2.6, 0),
		AlwaysOnTop = true,
		Parent = hrp,
	})
	data.billboard = billboard
	local function espLabel(y, h, font, size, color, text)
		return label({
			Size = UDim2.new(1, 0, 0, h),
			Position = UDim2.fromOffset(0, y),
			Font = font,
			TextSize = size,
			TextColor3 = color,
			TextStrokeTransparency = 0,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = text,
			Parent = billboard,
		})
	end
	data.nameLabel = espLabel(0, 18, Theme.FontBold, 14, espColor, player.DisplayName)
	data.healthLabel = espLabel(18, 16, Theme.Font, 12, Theme.Success, "HP: --/--")
	data.distLabel = espLabel(34, 16, Theme.Font, 12, Theme.Subtext, "-- studs")
end

local function trackESP(player)
	if player == LocalPlayer or espData[player] then return end
	local data = {}
	espData[player] = data
	data.charConn = player.CharacterAdded:Connect(function(char)
		task.spawn(attachESP, player, char)
	end)
	if player.Character then
		task.spawn(attachESP, player, player.Character)
	end
end

local function setEspColor(color)
	espColor = color
	for _, data in pairs(espData) do
		if data.highlight then
			data.highlight.FillColor = color
			data.highlight.OutlineColor = color
		end
		if data.nameLabel then data.nameLabel.TextColor3 = color end
	end
end

local function enableESP()
	if espEnabled then return end
	espEnabled = true
	for _, p in ipairs(Players:GetPlayers()) do
		trackESP(p)
	end
	espHeartbeat = RunService.Heartbeat:Connect(function()
		local _, _, myHRP = getChar()
		for _, data in pairs(espData) do
			local hum = data.humanoid
			if data.billboard and data.billboard.Parent and hum and data.healthLabel then
				local hp = math.max(0, math.floor(hum.Health))
				local maxHp = hum.MaxHealth
				data.healthLabel.Text = maxHp == math.huge and "HP: ∞" or ("HP: %d/%d"):format(hp, math.floor(maxHp))
				if myHRP and data.hrp and data.hrp.Parent then
					data.distLabel.Text = ("%d studs"):format(math.floor((myHRP.Position - data.hrp.Position).Magnitude))
				else
					data.distLabel.Text = "-- studs"
				end
			end
		end
	end)
end

local function disableESP()
	espEnabled = false
	if espHeartbeat then
		espHeartbeat:Disconnect()
		espHeartbeat = nil
	end
	for player in pairs(espData) do
		destroyESPFor(player)
	end
end

Commands.esp_toggle = function()
	if espEnabled then
		disableESP()
		return "ESP off"
	end
	enableESP()
	return "ESP on"
end
ToggleState.esp_toggle = function() return espEnabled end

globalMaid:Give(Players.PlayerAdded:Connect(function(p)
	if espEnabled then trackESP(p) end
end))
globalMaid:Give(Players.PlayerRemoving:Connect(destroyESPFor))

globalMaid:Give(LocalPlayer.CharacterAdded:Connect(function()
	stopFly()
	stopNoclip()
	stopFling()
	charMaid:Clean()
end))

----------------------------------------------------------------
-- 5. UI
----------------------------------------------------------------

local screenGui = new("ScreenGui", {
	Name = GUI_NAME,
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 100,
	Parent = PlayerGui,
})

local blur = new("BlurEffect", { Name = BLUR_NAME, Size = 0, Enabled = Theme.WorldBlur > 0, Parent = Lighting })

local notify -- defined in section 6

-- Window root: holds the shadow, the glass body and the resize grips.
local startW, startH = getDefaultSize()
local windowRoot = new("Frame", {
	Name = "Window",
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(startW, startH),
	Visible = false,
	Parent = screenGui,
})
do
	local vp = getViewport()
	windowRoot.Position = UDim2.fromOffset(math.floor((vp.X - startW) / 2), math.floor((vp.Y - startH) / 2))
end
local windowScale = new("UIScale", { Parent = windowRoot })

-- Soft drop shadow: stacked rounded layers that fade outward.
local shadowLayers = {}
for i = 1, 8 do
	local spread = i * 3
	local layer = new("Frame", {
		Name = "Shadow",
		BackgroundColor3 = Theme.Black,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, spread * 2, 1, spread * 2),
		Position = UDim2.fromOffset(-spread, -spread + 8),
		ZIndex = 0,
		Parent = windowRoot,
	}, { corner(CORNER + spread) })
	table.insert(shadowLayers, { frame = layer, shown = 0.93 + i * 0.008 })
end

-- Glass body. A CanvasGroup so the whole window can fade as one piece and
-- clips everything to the rounded corners.
local glass = new("CanvasGroup", {
	Name = "Glass",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	ZIndex = 1,
	Parent = windowRoot,
}, { corner(CORNER) })

-- Layer 1: tinted, slightly see-through base, darker toward the bottom.
new("Frame", {
	Name = "Base",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Theme.Bg,
	BackgroundTransparency = Theme.GlassTransparency,
	BorderSizePixel = 0,
	Parent = glass,
}, { gradient(Color3.fromRGB(255, 235, 235), Color3.fromRGB(165, 150, 150), 90) })

-- Layer 2: warm accent glow from the top-left corner.
new("Frame", {
	Name = "Tint",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Theme.Accent,
	BorderSizePixel = 0,
	Parent = glass,
}, {
	new("UIGradient", {
		Rotation = 35,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.82),
			NumberSequenceKeypoint.new(0.45, 0.97),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}),
})

-- Layer 3: glass glare — a soft diagonal light streak plus a frosty top sheen.
new("Frame", {
	Name = "Glare",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Theme.White,
	BorderSizePixel = 0,
	Parent = glass,
}, {
	new("UIGradient", {
		Rotation = 28,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.93),
			NumberSequenceKeypoint.new(0.18, 0.985),
			NumberSequenceKeypoint.new(0.32, 1),
			NumberSequenceKeypoint.new(0.36, 0.955),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}),
})

-- Layer 4: fine frosted texture (faint diagonal lines, no image asset needed).
do
	local frost = new("Frame", {
		Name = "Frost",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = glass,
	})
	for i = 0, 40 do
		new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, i * 42 - 200, 0.5, 0),
			Size = UDim2.new(0, 1, 3, 0),
			Rotation = 35,
			BackgroundColor3 = Theme.White,
			BackgroundTransparency = 0.975,
			BorderSizePixel = 0,
			Parent = frost,
		})
	end
end

-- Glass edge: thin bright rim that's strongest along the top.
local edgeStroke = stroke(Theme.White, 1, 1)
new("Frame", {
	Name = "Edge",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ZIndex = 2,
	Parent = windowRoot,
}, {
	corner(CORNER),
	edgeStroke,
})
new("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new(0, 0.7),
	Parent = edgeStroke,
})
local EDGE_SHOWN = 0.72

----------------------------------------------------------------
-- Title bar
----------------------------------------------------------------

local titleBar = new("Frame", {
	Name = "TitleBar",
	Size = UDim2.new(1, 0, 0, TITLE_H),
	BackgroundColor3 = Theme.Panel,
	BackgroundTransparency = 0.35,
	BorderSizePixel = 0,
	Parent = glass,
}, { gradient(Color3.fromRGB(255, 205, 195), Theme.White, 0) })

-- Animated shimmer line along the bottom of the title bar.
do
	local line = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Parent = titleBar,
	})
	local shimmer = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Accent),
			ColorSequenceKeypoint.new(0.5, Theme.Accent2),
			ColorSequenceKeypoint.new(1, Theme.Accent),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.85),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 0.85),
		}),
		Offset = Vector2.new(-1, 0),
		Parent = line,
	})
	loopTween(shimmer, 3.2, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine)
end

-- Logo badge with a slowly rotating gradient and soft glow ring.
local function makeLogo(size, parent)
	local logo = new("Frame", {
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.White,
		BorderSizePixel = 0,
		Parent = parent,
	}, { corner(math.floor(size * 0.3)) })
	local grad = new("UIGradient", {
		Color = ColorSequence.new(Theme.Accent, Theme.Accent2),
		Parent = logo,
	})
	loopTween(grad, 6, { Rotation = 360 })
	new("UIStroke", {
		Color = Theme.Accent2,
		Transparency = 0.55,
		Thickness = math.max(1, math.floor(size / 16)),
		Parent = logo,
	})
	label({
		Size = UDim2.fromScale(1, 1),
		Text = "k",
		Font = Theme.FontBlack,
		TextSize = math.floor(size * 0.6),
		TextColor3 = Theme.White,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = logo,
	})
	return logo
end

local titleLogo = makeLogo(34, titleBar)
titleLogo.AnchorPoint = Vector2.new(0, 0.5)
titleLogo.Position = UDim2.new(0, 14, 0.5, 0)

local function pill(text, bg, fg, parent, order)
	local p = new("Frame", {
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = bg,
		BorderSizePixel = 0,
		LayoutOrder = order or 0,
		Parent = parent,
	}, { corner(5), padding(0, 0, 6, 6) })
	label({
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = text,
		Font = Theme.FontBold,
		TextSize = 9,
		TextColor3 = fg,
		Parent = p,
	})
	return p
end

local titleRow = new("Frame", {
	Position = UDim2.new(0, 58, 0, IS_MOBILE and 10 or 8),
	Size = UDim2.new(1, -170, 0, 20),
	BackgroundTransparency = 1,
	Parent = titleBar,
}, {
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}),
})

local titleText = label({
	Size = UDim2.fromScale(0, 1),
	AutomaticSize = Enum.AutomaticSize.X,
	Text = "k3wlgui",
	Font = Theme.FontBlack,
	TextSize = 17,
	TextColor3 = Theme.White,
	LayoutOrder = 1,
	Parent = titleRow,
})
gradient(Theme.White, Theme.Accent2, 0).Parent = titleText

if not IS_MOBILE then
	pill(VERSION, Color3.fromRGB(90, 50, 52), Theme.Subtext, titleRow, 2)
end
local betaPill = pill("BETA", Theme.White, Color3.fromRGB(74, 27, 12), titleRow, 3)
gradient(Color3.fromRGB(255, 214, 80), Color3.fromRGB(255, 160, 60), 0).Parent = betaPill

label({
	Position = UDim2.new(0, 58, 0, IS_MOBILE and 31 or 29),
	Size = UDim2.new(1, -170, 0, 14),
	Text = "Admin Panel  •  by k3wlkid",
	TextSize = 11,
	TextColor3 = Theme.Subtext,
	Parent = titleBar,
})

-- Window buttons
local titleButtons = new("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(100, 30),
	BackgroundTransparency = 1,
	Parent = titleBar,
}, {
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}),
})

local function titleButton(icon, hoverColor, order)
	local size = IS_MOBILE and 34 or 30
	local btn = new("TextButton", {
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.White,
		BackgroundTransparency = 0.93,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
		Parent = titleButtons,
	}, { corner(9) })
	local btnStroke = stroke(Theme.White, 0.9, 1)
	btnStroke.Parent = btn
	local iconLabel = label({
		Size = UDim2.fromScale(1, 1),
		Text = icon,
		Font = Theme.FontBold,
		TextSize = IS_MOBILE and 16 or 14,
		TextColor3 = Theme.Subtext,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = btn,
	})
	btn.MouseEnter:Connect(function()
		tween(btn, 0.15, { BackgroundColor3 = hoverColor, BackgroundTransparency = 0.15 })
		tween(iconLabel, 0.15, { TextColor3 = Theme.White })
		tween(btnStroke, 0.15, { Transparency = 1 })
	end)
	btn.MouseLeave:Connect(function()
		tween(btn, 0.2, { BackgroundColor3 = Theme.White, BackgroundTransparency = 0.93 })
		tween(iconLabel, 0.2, { TextColor3 = Theme.Subtext })
		tween(btnStroke, 0.2, { Transparency = 0.9 })
	end)
	addPressScale(btn)
	return btn, iconLabel
end

local minimizeButton, minimizeIcon = titleButton("—", Theme.Accent, 1)
local closeButton = titleButton("✕", Theme.Danger, 2)

----------------------------------------------------------------
-- Body: sidebar + content
----------------------------------------------------------------

local body = new("Frame", {
	Name = "Body",
	Position = UDim2.fromOffset(0, TITLE_H),
	Size = UDim2.new(1, 0, 1, -TITLE_H),
	BackgroundTransparency = 1,
	Parent = glass,
})

local sidebar = new("Frame", {
	Name = "Sidebar",
	Size = UDim2.new(0, SIDEBAR_W, 1, 0),
	BackgroundColor3 = Theme.Black,
	BackgroundTransparency = 0.8,
	BorderSizePixel = 0,
	Parent = body,
})
new("Frame", { -- divider
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromScale(1, 0),
	Size = UDim2.new(0, 1, 1, 0),
	BackgroundColor3 = Theme.White,
	BackgroundTransparency = 0.92,
	BorderSizePixel = 0,
	Parent = sidebar,
})

-- Search
local searchFrame = new("Frame", {
	Position = UDim2.fromOffset(10, 12),
	Size = UDim2.new(1, -20, 0, IS_MOBILE and 38 or 34),
	BackgroundColor3 = Theme.Input,
	BackgroundTransparency = 0.35,
	Parent = sidebar,
}, { corner(10) })
local searchStroke = stroke(Theme.White, 0.9, 1)
searchStroke.Parent = searchFrame

label({
	Position = UDim2.fromOffset(10, 0),
	Size = UDim2.new(0, 16, 1, 0),
	Text = "🔍",
	TextSize = 12,
	TextColor3 = Theme.Subtext,
	Parent = searchFrame,
})

local searchBox = new("TextBox", {
	Position = UDim2.fromOffset(30, 0),
	Size = UDim2.new(1, -56, 1, 0),
	BackgroundTransparency = 1,
	PlaceholderText = "Search",
	PlaceholderColor3 = Theme.Muted,
	Font = Theme.Font,
	TextSize = 13,
	TextColor3 = Theme.Text,
	Text = "",
	ClearTextOnFocus = false,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = searchFrame,
})

local searchClear = new("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -6, 0.5, 0),
	Size = UDim2.fromOffset(20, 20),
	BackgroundColor3 = Theme.White,
	BackgroundTransparency = 0.9,
	Text = "✕",
	Font = Theme.FontBold,
	TextSize = 10,
	TextColor3 = Theme.Subtext,
	AutoButtonColor = false,
	Visible = false,
	Parent = searchFrame,
}, { round() })

searchBox.Focused:Connect(function()
	tween(searchStroke, 0.2, { Color = Theme.Accent, Transparency = 0.2 })
end)
searchBox.FocusLost:Connect(function()
	tween(searchStroke, 0.25, { Color = Theme.White, Transparency = 0.9 })
end)

-- Profile footer
local FOOTER_H = 56
local footer = new("Frame", {
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 10, 1, -10),
	Size = UDim2.new(1, -20, 0, FOOTER_H - 10),
	BackgroundColor3 = Theme.White,
	BackgroundTransparency = 0.95,
	Parent = sidebar,
}, { corner(10) })
local avatar = new("ImageLabel", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 7, 0.5, 0),
	Size = UDim2.fromOffset(32, 32),
	BackgroundColor3 = Theme.Row,
	Image = "",
	Parent = footer,
}, { round(), stroke(Theme.Accent, 0.3, 1.5) })
label({
	Position = UDim2.fromOffset(46, 8),
	Size = UDim2.new(1, -52, 0, 15),
	Text = LocalPlayer.DisplayName,
	Font = Theme.FontBold,
	TextSize = 12,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = footer,
})
label({
	Position = UDim2.fromOffset(46, 23),
	Size = UDim2.new(1, -52, 0, 13),
	Text = "@" .. LocalPlayer.Name,
	TextSize = 10,
	TextColor3 = Theme.Muted,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = footer,
})
task.spawn(function()
	local ok, image = pcall(Players.GetUserThumbnailAsync, Players, LocalPlayer.UserId,
		Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
	if ok and avatar.Parent then avatar.Image = image end
end)

-- Category list
local catTop = 12 + (IS_MOBILE and 38 or 34) + 10
local catList = new("ScrollingFrame", {
	Position = UDim2.fromOffset(8, catTop),
	Size = UDim2.new(1, -16, 1, -(catTop + FOOTER_H + 6)),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 2,
	ScrollBarImageColor3 = Theme.Accent,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
	Parent = sidebar,
})

local catIndicator = new("Frame", {
	Name = "Indicator",
	Size = UDim2.new(1, 0, 0, CAT_H),
	BackgroundColor3 = Theme.Accent,
	BackgroundTransparency = 0.78,
	BorderSizePixel = 0,
	ZIndex = 1,
	Parent = catList,
}, {
	corner(10),
	gradient(Theme.White, Color3.fromRGB(200, 170, 170), 0),
	new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(0, 3, 0.55, 0),
		BackgroundColor3 = Theme.Accent2,
		BorderSizePixel = 0,
	}, { round() }),
})

local catHolder = new("Frame", {
	Size = UDim2.fromScale(1, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	ZIndex = 2,
	Parent = catList,
}, {
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, CAT_PAD) }),
})

-- Content area
local content = new("Frame", {
	Name = "Content",
	Position = UDim2.fromOffset(SIDEBAR_W, 0),
	Size = UDim2.new(1, -SIDEBAR_W, 1, 0),
	BackgroundTransparency = 1,
	ClipsDescendants = true,
	Parent = body,
})

-- Everything that changes between tabs lives in this group so it can fade
-- and slide as one piece.
local pageGroup = new("CanvasGroup", {
	Name = "Page",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Parent = content,
})

----------------------------------------------------------------
-- Commands page
----------------------------------------------------------------

local commandsPage = new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Parent = pageGroup,
}, { padding(16, 12, 18, 14) })

local headerIcon = label({
	Size = UDim2.fromOffset(28, 28),
	Text = "",
	TextSize = 20,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = commandsPage,
})

local headerTitle = label({
	Position = UDim2.fromOffset(36, 0),
	Size = UDim2.new(1, -36, 0, 22),
	Text = "",
	Font = Theme.FontBlack,
	TextSize = 20,
	Parent = commandsPage,
})

local headerSub = label({
	Position = UDim2.fromOffset(36, 22),
	Size = UDim2.new(1, -36, 0, 14),
	Text = "",
	TextSize = 11,
	TextColor3 = Theme.Subtext,
	Parent = commandsPage,
})

local TOOLBAR_Y = 48
local TOOLBAR_H = IS_MOBILE and 38 or 34

-- Value field
local valueField = new("Frame", {
	Position = UDim2.fromOffset(0, TOOLBAR_Y),
	Size = UDim2.new(1, 0, 0, TOOLBAR_H),
	BackgroundColor3 = Theme.Input,
	BackgroundTransparency = 0.35,
	Visible = false,
	Parent = commandsPage,
}, { corner(10) })
local valueStroke = stroke(Theme.White, 0.9, 1)
valueStroke.Parent = valueField
do
	local chip = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.new(0, 54, 1, -12),
		BackgroundColor3 = Theme.White,
		Parent = valueField,
	}, { corner(7), gradient(Theme.Accent, Theme.Accent2, 0) })
	label({
		Size = UDim2.fromScale(1, 1),
		Text = "VALUE",
		Font = Theme.FontBold,
		TextSize = 10,
		TextColor3 = Theme.White,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = chip,
	})
end
local valueBox = new("TextBox", {
	Position = UDim2.fromOffset(70, 0),
	Size = UDim2.new(1, -80, 1, 0),
	BackgroundTransparency = 1,
	PlaceholderText = "Number for Speed, Jump Power, Max Health…",
	PlaceholderColor3 = Theme.Muted,
	Font = Theme.Font,
	TextSize = 13,
	TextColor3 = Theme.Text,
	Text = "",
	ClearTextOnFocus = false,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = valueField,
})
valueBox.Focused:Connect(function()
	tween(valueStroke, 0.2, { Color = Theme.Accent, Transparency = 0.2 })
end)
valueBox.FocusLost:Connect(function()
	tween(valueStroke, 0.25, { Color = Theme.White, Transparency = 0.9 })
end)

local function getValue()
	local text = valueBox.Text:match("^%s*(.-)%s*$")
	return text ~= "" and text or nil
end

local function toolbarLabel(text, parent)
	return label({
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = text,
		TextSize = 12,
		TextColor3 = Theme.Subtext,
		LayoutOrder = 0,
		Parent = parent,
	})
end

-- ESP color picker
local espToolbar = new("Frame", {
	Position = UDim2.fromOffset(0, TOOLBAR_Y),
	Size = UDim2.new(1, 0, 0, TOOLBAR_H),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = commandsPage,
}, {
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}),
})
toolbarLabel("Highlight color", espToolbar)

local ESP_COLORS = {
	Color3.fromRGB(255, 0, 0),
	Color3.fromRGB(255, 140, 0),
	Color3.fromRGB(255, 230, 0),
	Color3.fromRGB(0, 220, 90),
	Color3.fromRGB(0, 220, 220),
	Color3.fromRGB(60, 130, 255),
	Color3.fromRGB(170, 90, 255),
	Color3.fromRGB(255, 90, 180),
	Color3.fromRGB(255, 255, 255),
}
local swatches = {}

local function refreshSwatches()
	for _, s in ipairs(swatches) do
		local selected = s.color == espColor
		tween(s.ring, 0.2, { Transparency = selected and 0 or 1 })
		tween(s.scale, 0.25, { Scale = selected and 1.15 or 1 }, Enum.EasingStyle.Back)
	end
end

for i, color in ipairs(ESP_COLORS) do
	local size = IS_MOBILE and 24 or 20
	local swatch = new("TextButton", {
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = color,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = i,
		Parent = espToolbar,
	}, { round() })
	local ring = new("UIStroke", { Color = Theme.White, Thickness = 2, Transparency = 1, Parent = swatch })
	local scale = new("UIScale", { Parent = swatch })
	swatch.Activated:Connect(function()
		setEspColor(color)
		refreshSwatches()
	end)
	table.insert(swatches, { color = color, ring = ring, scale = scale })
end
refreshSwatches()

-- Fling mode: segmented control with a sliding highlight
local flingToolbar = new("Frame", {
	Position = UDim2.fromOffset(0, TOOLBAR_Y),
	Size = UDim2.new(1, 0, 0, TOOLBAR_H),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = commandsPage,
})
toolbarLabel("Fling mode", flingToolbar)

local SEG_W = 104
local segment = new("Frame", {
	Position = UDim2.fromOffset(80, 0),
	Size = UDim2.new(0, SEG_W * 2 + 8, 1, 0),
	BackgroundColor3 = Theme.Input,
	BackgroundTransparency = 0.35,
	Parent = flingToolbar,
}, { corner(10), stroke(Theme.White, 0.9, 1) })
local segmentPill = new("Frame", {
	Position = UDim2.fromOffset(4, 4),
	Size = UDim2.new(0, SEG_W, 1, -8),
	BackgroundColor3 = Theme.White,
	Parent = segment,
}, { corner(7), gradient(Theme.Danger, Theme.Danger2, 0) })

local segmentButtons = {}
local function refreshSegment(animate)
	for i, seg in ipairs(segmentButtons) do
		local active = seg.mode == flingMode
		if active then
			local pos = UDim2.fromOffset(4 + (i - 1) * SEG_W, 4)
			if animate then
				tween(segmentPill, 0.3, { Position = pos })
			else
				segmentPill.Position = pos
			end
		end
		tween(seg.label, 0.2, { TextColor3 = active and Theme.White or Theme.Subtext })
	end
end

for i, entry in ipairs({ { "🌀  Spin", "spin" }, { "🚶  Walk", "walk" } }) do
	local btn = new("TextButton", {
		Position = UDim2.fromOffset(4 + (i - 1) * SEG_W, 4),
		Size = UDim2.new(0, SEG_W, 1, -8),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 2,
		Parent = segment,
	})
	local lbl = label({
		Size = UDim2.fromScale(1, 1),
		Text = entry[1],
		Font = Theme.FontBold,
		TextSize = 12,
		TextColor3 = Theme.Subtext,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 2,
		Parent = btn,
	})
	btn.Activated:Connect(function()
		flingMode = entry[2]
		refreshSegment(true)
	end)
	table.insert(segmentButtons, { mode = entry[2], label = lbl })
end
refreshSegment(false)

-- Teleport target dropdown
local tpToolbar = new("Frame", {
	Position = UDim2.fromOffset(0, TOOLBAR_Y),
	Size = UDim2.new(1, 0, 0, TOOLBAR_H),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = commandsPage,
})
toolbarLabel("Player", tpToolbar)

local DROP_X, DROP_W, ITEM_H = 60, 240, IS_MOBILE and 38 or 32

local tpDropButton = new("TextButton", {
	Position = UDim2.fromOffset(DROP_X, 0),
	Size = UDim2.new(0, DROP_W, 1, 0),
	BackgroundColor3 = Theme.Input,
	BackgroundTransparency = 0.35,
	AutoButtonColor = false,
	Text = "",
	Parent = tpToolbar,
}, { corner(10) })
local tpDropStroke = stroke(Theme.White, 0.9, 1)
tpDropStroke.Parent = tpDropButton
local tpDropText = label({
	Position = UDim2.fromOffset(12, 0),
	Size = UDim2.new(1, -40, 1, 0),
	Text = "Choose a player…",
	TextColor3 = Theme.Muted,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = tpDropButton,
})
local tpDropArrow = label({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -10, 0, 0),
	Size = UDim2.new(0, 16, 1, 0),
	Text = "▾",
	Font = Theme.FontBold,
	TextSize = 14,
	TextColor3 = Theme.Subtext,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = tpDropButton,
})

local tpList = new("ScrollingFrame", {
	Position = UDim2.fromOffset(DROP_X, TOOLBAR_Y + TOOLBAR_H + 6),
	Size = UDim2.fromOffset(DROP_W, 0),
	BackgroundColor3 = Theme.Bg,
	BackgroundTransparency = 0.05,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = Theme.Accent,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
	Visible = false,
	ZIndex = 30,
	Parent = commandsPage,
}, {
	corner(10),
	stroke(Theme.Accent, 0.5, 1),
	padding(4, 4, 4, 4),
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
})

local function setTpTarget(player)
	tpTarget = player
	if player then
		tpDropText.Text = player.DisplayName .. "  (@" .. player.Name .. ")"
		tpDropText.TextColor3 = Theme.Text
	else
		tpDropText.Text = "Choose a player…"
		tpDropText.TextColor3 = Theme.Muted
	end
end

local function closeTpList()
	tpList.Visible = false
	tpDropArrow.Rotation = 0
	tween(tpDropStroke, 0.2, { Color = Theme.White, Transparency = 0.9 })
end

local function openTpList()
	for _, child in ipairs(tpList:GetChildren()) do
		if child:IsA("GuiButton") or child:IsA("TextLabel") then child:Destroy() end
	end

	local others = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer then table.insert(others, p) end
	end
	table.sort(others, function(a, b) return a.DisplayName:lower() < b.DisplayName:lower() end)

	if #others == 0 then
		label({
			Size = UDim2.new(1, 0, 0, ITEM_H),
			Text = "No other players in the server",
			TextColor3 = Theme.Muted,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 31,
			Parent = tpList,
		})
	end

	for i, p in ipairs(others) do
		local item = new("TextButton", {
			Size = UDim2.new(1, 0, 0, ITEM_H),
			BackgroundColor3 = Theme.Accent,
			BackgroundTransparency = p == tpTarget and 0.7 or 1,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = i,
			ZIndex = 31,
			Parent = tpList,
		}, { corner(7) })
		label({
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -20, 1, 0),
			Text = p.DisplayName .. "  (@" .. p.Name .. ")",
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 32,
			Parent = item,
		})
		item.MouseEnter:Connect(function()
			tween(item, 0.12, { BackgroundTransparency = 0.8 })
		end)
		item.MouseLeave:Connect(function()
			tween(item, 0.15, { BackgroundTransparency = p == tpTarget and 0.7 or 1 })
		end)
		item.Activated:Connect(function()
			setTpTarget(p)
			closeTpList()
		end)
	end

	local rows = math.max(#others, 1)
	tpList.Size = UDim2.fromOffset(DROP_W, math.min(rows * (ITEM_H + 2) + 8, 220))
	tpList.CanvasPosition = Vector2.zero
	tpList.Visible = true
	tpDropArrow.Rotation = 180
	tween(tpDropStroke, 0.2, { Color = Theme.Accent, Transparency = 0.2 })
end

tpDropButton.Activated:Connect(function()
	if tpList.Visible then closeTpList() else openTpList() end
end)

globalMaid:Give(Players.PlayerRemoving:Connect(function(p)
	if p == tpTarget then setTpTarget(nil) end
	if tpList.Visible then openTpList() end -- refresh the open list
end))
globalMaid:Give(Players.PlayerAdded:Connect(function()
	if tpList.Visible then openTpList() end
end))

-- Command grid
local rowList = new("ScrollingFrame", {
	Position = UDim2.fromOffset(0, 50),
	Size = UDim2.new(1, 0, 1, -72),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = Theme.Accent,
	ScrollBarImageTransparency = 0.2,
	VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
	Parent = commandsPage,
}, { padding(4, 8, 2, 6) })

local rowGrid = new("UIGridLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	CellPadding = UDim2.fromOffset(10, 10),
	CellSize = UDim2.new(1, 0, 0, ROW_H),
	Parent = rowList,
})

local function updateGridColumns()
	local twoCols = rowList.AbsoluteSize.X >= 460
	rowGrid.CellSize = twoCols and UDim2.new(0.5, -5, 0, ROW_H) or UDim2.new(1, 0, 0, ROW_H)
end
rowList:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateGridColumns)

local emptyState = label({
	Position = UDim2.fromOffset(0, 70),
	Size = UDim2.new(1, 0, 0, 40),
	Text = "No commands match your search 🤔",
	TextSize = 13,
	TextColor3 = Theme.Muted,
	TextXAlignment = Enum.TextXAlignment.Center,
	Visible = false,
	Parent = commandsPage,
})

-- Status line
local statusBar = new("Frame", {
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.fromScale(0, 1),
	Size = UDim2.new(1, 0, 0, 16),
	BackgroundTransparency = 1,
	Parent = commandsPage,
})
local statusDot = new("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 0, 0.5, 0),
	Size = UDim2.fromOffset(6, 6),
	BackgroundColor3 = Theme.Success,
	Parent = statusBar,
}, { round() })
local statusText = label({
	Position = UDim2.fromOffset(12, 0),
	Size = UDim2.new(1, -12, 1, 0),
	Text = "Ready",
	TextSize = 11,
	TextColor3 = Theme.Muted,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = statusBar,
})

local statusToken = 0
local function setStatus(text, kind)
	statusToken += 1
	local my = statusToken
	local color = kind == "error" and Theme.Danger or (kind == "ok" and Theme.Accent or Theme.Success)
	statusText.Text = text
	statusText.TextColor3 = color
	statusDot.BackgroundColor3 = color
	task.delay(3, function()
		if statusToken == my then
			statusText.Text = "Ready"
			tween(statusText, 0.3, { TextColor3 = Theme.Muted })
			tween(statusDot, 0.3, { BackgroundColor3 = Theme.Success })
		end
	end)
end

-- Builds one command card.
local rowMaid = Maid.new()
local toggleRefreshers = {}

local function refreshToggles()
	for _, refresh in ipairs(toggleRefreshers) do
		refresh(true)
	end
end

local function runCommand(cmd)
	local fn = Commands[cmd.id]
	if not fn then
		setStatus(cmd.label .. " isn't hooked up yet", "error")
		notify(cmd.label .. " isn't hooked up yet", "error")
		return
	end
	local ok, result = pcall(fn, getValue())
	if ok then
		local msg = type(result) == "string" and result or ("Ran " .. cmd.label)
		setStatus(msg, "ok")
		notify(msg, "ok", 2.2)
	else
		local msg = tostring(result):gsub("^.-:%d+: ", "")
		setStatus(msg, "error")
		notify(msg, "error", 3.5)
		warn("[k3wlgui] " .. cmd.label .. ": " .. tostring(result))
	end
	refreshToggles()
end

local function buildRow(cmd, order)
	local cat = cmd.category
	local accentA = cmd.danger and Theme.Danger or Theme.Accent
	local accentB = cmd.danger and Theme.Danger2 or Theme.Accent2

	local card = new("Frame", {
		Name = cmd.id,
		BackgroundColor3 = Theme.Row,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		LayoutOrder = order,
		Parent = rowList,
	}, { corner(12), gradient(Theme.White, Color3.fromRGB(175, 160, 160), 90) })
	rowMaid:Give(card)
	local cardStroke = stroke(Theme.White, 0.9, 1)
	cardStroke.Parent = card
	local cardScale = new("UIScale", { Scale = 0.9, Parent = card })

	-- Icon badge
	local badge = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = accentA,
		BackgroundTransparency = 0.78,
		Parent = card,
	}, { corner(9) })
	label({
		Size = UDim2.fromScale(1, 1),
		Text = cat and cat.icon or "•",
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = badge,
	})

	local actionW = cmd.toggle and 46 or 64
	label({
		Position = UDim2.new(0, 54, 0.5, cmd.hint ~= "" and -15 or -8),
		Size = UDim2.new(1, -(54 + actionW + 18), 0, 16),
		Text = cmd.label,
		Font = Theme.FontBold,
		TextSize = IS_MOBILE and 14 or 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = card,
	})
	if cmd.hint ~= "" then
		label({
			Position = UDim2.new(0, 54, 0.5, 2),
			Size = UDim2.new(1, -(54 + actionW + 18), 0, 13),
			Text = cmd.hint,
			TextSize = 10,
			TextColor3 = Theme.Subtext,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = card,
		})
	end

	local actionHover -- function(isHovering)

	if cmd.toggle then
		-- On/off switch
		local track = new("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(42, 24),
			BackgroundColor3 = Theme.Input,
			BackgroundTransparency = 0.2,
			Parent = card,
		}, { round() })
		local trackStroke = stroke(Theme.White, 0.85, 1)
		trackStroke.Parent = track
		local fill = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.White,
			BackgroundTransparency = 1,
			Parent = track,
		}, { round(), gradient(accentA, accentB, 0) })
		local knob = new("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 3, 0.5, 0),
			Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = Theme.White,
			ZIndex = 2,
			Parent = track,
		}, { round() })

		local getState = ToggleState[cmd.id]
		local function refresh(animate)
			local on = getState and getState() or false
			local t = animate and 0.25 or 0
			tween(knob, t, { Position = on and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0) }, Enum.EasingStyle.Back)
			tween(fill, t, { BackgroundTransparency = on and 0 or 1 })
			tween(trackStroke, t, { Transparency = on and 1 or 0.85 })
		end
		refresh(false)
		table.insert(toggleRefreshers, refresh)
		actionHover = function(h)
			tween(trackStroke, 0.15, { Color = h and accentA or Theme.White })
		end
	else
		-- Run pill
		local run = new("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(actionW, 28),
			BackgroundColor3 = Theme.White,
			BackgroundTransparency = 0.15,
			Parent = card,
		}, { round() })
		local runGrad = gradient(accentA, accentB, 0)
		runGrad.Parent = run
		local runGlow = new("UIStroke", { Color = accentB, Transparency = 1, Thickness = 2, Parent = run })
		label({
			Size = UDim2.fromScale(1, 1),
			Text = "RUN  ▶",
			Font = Theme.FontBold,
			TextSize = 10,
			TextColor3 = Theme.White,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = run,
		})
		actionHover = function(h)
			tween(run, 0.15, { BackgroundTransparency = h and 0 or 0.15 })
			tween(runGlow, 0.15, { Transparency = h and 0.55 or 1 })
			tween(runGrad, 0.3, { Rotation = h and 180 or 0 })
		end
	end

	-- Whole card is the hit area.
	local hit = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 10,
		Parent = card,
	})

	local function setHover(h)
		tween(card, 0.18, { BackgroundTransparency = h and 0.2 or 0.45 })
		tween(cardStroke, 0.18, { Color = h and accentA or Theme.White, Transparency = h and 0.45 or 0.9 })
		tween(badge, 0.18, { BackgroundTransparency = h and 0.55 or 0.78 })
		actionHover(h)
	end

	local lastPress = Vector2.zero
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			lastPress = Vector2.new(input.Position.X, input.Position.Y)
			tween(cardScale, 0.08, { Scale = 0.97 })
		end
	end)
	hit.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			tween(cardScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end)
	hit.MouseEnter:Connect(function() setHover(true) end)
	hit.MouseLeave:Connect(function()
		setHover(false)
		tween(cardScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	hit.Activated:Connect(function()
		ripple(card, lastPress, 12, accentB)
		runCommand(cmd)
	end)

	-- Staggered pop-in.
	task.delay(math.min(order, 14) * 0.022, function()
		if cardScale.Parent then
			tween(cardScale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end)
end

local function showCommands(cmds, title, icon, subtitle, toolbar)
	rowMaid:Clean()
	table.clear(toggleRefreshers)
	headerIcon.Text = icon
	headerTitle.Text = title
	headerSub.Text = subtitle

	local needsValue = false
	for _, cmd in ipairs(cmds) do
		if cmd.value then needsValue = true break end
	end
	if not toolbar and needsValue then toolbar = "value" end

	valueField.Visible = toolbar == "value"
	espToolbar.Visible = toolbar == "esp"
	flingToolbar.Visible = toolbar == "fling"
	tpToolbar.Visible = toolbar == "tp"
	closeTpList()

	local listTop = toolbar and (TOOLBAR_Y + TOOLBAR_H + 8) or 46
	rowList.Position = UDim2.fromOffset(0, listTop)
	rowList.Size = UDim2.new(1, 0, 1, -(listTop + 22))
	rowList.CanvasPosition = Vector2.zero
	emptyState.Visible = #cmds == 0
	updateGridColumns()

	for i, cmd in ipairs(cmds) do
		buildRow(cmd, i)
	end
end

----------------------------------------------------------------
-- Home page
----------------------------------------------------------------

local function scrollPage(name)
	return new("ScrollingFrame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.Accent,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
		Parent = pageGroup,
	}, {
		padding(16, 16, 18, 14),
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12) }),
	})
end

local function card(parent, order, autoY)
	local f = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = autoY and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
		BackgroundColor3 = Theme.Row,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		LayoutOrder = order,
		Parent = parent,
	}, { corner(12), stroke(Theme.White, 0.9, 1) })
	return f
end

local homePage = scrollPage("Home")

-- Hero banner
do
	local hero = card(homePage, 1, false)
	hero.Size = UDim2.new(1, 0, 0, 104)
	hero.BackgroundColor3 = Theme.White
	hero.BackgroundTransparency = 0.1
	local heroGrad = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 52, 48)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(96, 34, 38)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 24, 30)),
		}),
		Rotation = 20,
		Parent = hero,
	})
	loopTween(heroGrad, 8, { Rotation = 380 })

	local logo = makeLogo(56, hero)
	logo.AnchorPoint = Vector2.new(0, 0.5)
	logo.Position = UDim2.new(0, 18, 0.5, 0)

	label({
		Position = UDim2.fromOffset(88, 22),
		Size = UDim2.new(1, -100, 0, 24),
		Text = "Welcome back, " .. LocalPlayer.DisplayName,
		Font = Theme.FontBlack,
		TextSize = 19,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = hero,
	})
	label({
		Position = UDim2.fromOffset(88, 48),
		Size = UDim2.new(1, -100, 0, 34),
		Text = "Your all-in-one admin panel — movement, fun and visuals in one place.",
		TextSize = 12,
		TextColor3 = Color3.fromRGB(240, 210, 205),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = hero,
	})
end

-- Stats
do
	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, 70),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = homePage,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 10),
		}),
	})
	local stats = {
		{ tostring(#ALL_COMMANDS), "commands" },
		{ tostring(#BASE_CATEGORIES), "categories" },
		{ VERSION, "version" },
	}
	for i, s in ipairs(stats) do
		local c = card(row, i, false)
		c.Size = UDim2.new(1 / #stats, -7, 1, 0)
		local num = label({
			Position = UDim2.fromOffset(0, 12),
			Size = UDim2.new(1, 0, 0, 26),
			Text = s[1],
			Font = Theme.FontBlack,
			TextSize = 22,
			TextColor3 = Theme.White,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = c,
		})
		gradient(Theme.Accent2, Theme.Accent, 90).Parent = num
		label({
			Position = UDim2.fromOffset(0, 40),
			Size = UDim2.new(1, 0, 0, 14),
			Text = s[2]:upper(),
			Font = Theme.FontBold,
			TextSize = 9,
			TextColor3 = Theme.Subtext,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = c,
		})
	end
end

-- Tips
do
	local tips = card(homePage, 3, true)
	padding(14, 14, 16, 16).Parent = tips
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 7), Parent = tips })
	label({
		Size = UDim2.new(1, 0, 0, 16),
		Text = "💡  Quick tips",
		Font = Theme.FontBold,
		TextSize = 13,
		TextColor3 = Theme.Accent2,
		LayoutOrder = 0,
		Parent = tips,
	})
	local TIPS = {
		"Drag the title bar to move the window; drag the k button to move it too",
		"Resize from the bottom corners",
		(IS_MOBILE and "Tap" or "Press RightAlt or click") .. " the k button to open/close",
		"Type a number in the VALUE box before Speed, Jump Power or Max Health",
		"Leave the value blank on Speed / Jump Power to reset them",
		"ESP shows a color picker; Troll shows the fling mode",
	}
	for i, tip in ipairs(TIPS) do
		label({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = "•  " .. tip,
			TextSize = 12,
			TextColor3 = Theme.Subtext,
			TextWrapped = true,
			LayoutOrder = i,
			Parent = tips,
		})
	end
end

-- Update log button (wired after the changelog page exists)
local updateLogButton = new("TextButton", {
	Size = UDim2.new(1, 0, 0, IS_MOBILE and 46 or 42),
	BackgroundColor3 = Theme.White,
	AutoButtonColor = false,
	Text = "",
	LayoutOrder = 4,
	Parent = homePage,
}, { corner(12) })
local updateLogGrad = gradient(Theme.Accent, Theme.Accent2, 0)
updateLogGrad.Parent = updateLogButton
label({
	Size = UDim2.fromScale(1, 1),
	Text = "📜   View Update Log",
	Font = Theme.FontBold,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = updateLogButton,
})
addPressScale(updateLogButton)
updateLogButton.MouseEnter:Connect(function() tween(updateLogGrad, 0.35, { Rotation = 180 }) end)
updateLogButton.MouseLeave:Connect(function() tween(updateLogGrad, 0.35, { Rotation = 0 }) end)

----------------------------------------------------------------
-- Update log page
----------------------------------------------------------------

local CHANGELOG = {
	{
		version = "v2.0.0",
		tag = "NEW",
		title = "Glass Redesign",
		sections = {
			{
				header = "🎨 Visual",
				items = {
					"Frosted glass window with a soft drop shadow and bright edge",
					"New title bar: animated logo, gradient title, shimmer line, new window buttons",
					"Startup screen with loading bar (tap to skip)",
					"Smooth fade/slide when switching tabs, sliding tab highlight",
					"Redesigned command cards: icons, descriptions, hover glow, ripple, RUN pills",
					"Real on/off switches for Fling and ESP",
					"Stacking toast notifications with a timer bar",
				},
			},
			{
				header = "🛠️ Fixes",
				items = {
					"Clearing the search box now goes back to your tab",
					"Upside Down / Drunk / Shake cams no longer get overwritten or drift the camera",
					"Respawn works (LoadCharacter is server-only)",
					"Value commands tell you when the number is missing",
					"Rainbow and Walk On Water stop properly on respawn",
					"Animations use the Animator (old method is deprecated)",
					"Running the script again replaces the panel instead of duplicating it",
					"Chat Spam works with the new TextChatService",
				},
			},
		},
	},
	{
		version = "v1.0.0",
		tag = "BETA",
		title = "Self-Only Release",
		sections = {
			{
				header = "🎉 Features",
				items = {
					"Command panel with categories and 40+ self commands",
					"ESP toggle, value box, All tab and search",
					"Drag, resize, minimize and close",
				},
			},
		},
	},
}

local changelogPage = scrollPage("UpdateLog")

local changelogBack = new("TextButton", {
	Size = UDim2.fromOffset(86, 30),
	BackgroundColor3 = Theme.White,
	BackgroundTransparency = 0.92,
	AutoButtonColor = false,
	Text = "←  Back",
	Font = Theme.FontBold,
	TextSize = 12,
	TextColor3 = Theme.Text,
	LayoutOrder = 0,
	Parent = changelogPage,
}, { corner(9), stroke(Theme.White, 0.88, 1) })
addPressScale(changelogBack)

label({
	Size = UDim2.new(1, 0, 0, 24),
	Text = "Update Log",
	Font = Theme.FontBlack,
	TextSize = 20,
	LayoutOrder = 1,
	Parent = changelogPage,
})

for i, release in ipairs(CHANGELOG) do
	local entry = card(changelogPage, 1 + i, true)
	padding(14, 14, 16, 16).Parent = entry
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = entry })

	local head = new("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		LayoutOrder = 0,
		Parent = entry,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})
	label({
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = release.version .. "  —  " .. release.title,
		Font = Theme.FontBold,
		TextSize = 14,
		LayoutOrder = 1,
		Parent = head,
	})
	if release.tag then
		local tagPill = pill(release.tag, Theme.White, Color3.fromRGB(74, 27, 12), head, 2)
		gradient(Theme.Accent2, Theme.Accent, 0).Parent = tagPill
	end

	local order = 1
	for _, section in ipairs(release.sections) do
		label({
			Size = UDim2.new(1, 0, 0, 22),
			Text = section.header,
			Font = Theme.FontBold,
			TextSize = 12,
			TextColor3 = Theme.Accent2,
			TextYAlignment = Enum.TextYAlignment.Bottom,
			LayoutOrder = order,
			Parent = entry,
		})
		order += 1
		for _, item in ipairs(section.items) do
			label({
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Text = "•  " .. item,
				TextSize = 12,
				TextColor3 = Theme.Subtext,
				TextWrapped = true,
				LayoutOrder = order,
				Parent = entry,
			})
			order += 1
		end
	end
end

----------------------------------------------------------------
-- Page switching (fade + slide)
----------------------------------------------------------------

local currentView -- { kind = "category"|"search"|"changelog", cat = ... }
local transitionToken = 0

local function applyView(view)
	commandsPage.Visible = false
	homePage.Visible = false
	changelogPage.Visible = false

	if view.kind == "changelog" then
		changelogPage.Visible = true
		changelogPage.CanvasPosition = Vector2.zero
	elseif view.kind == "category" and view.cat.isHome then
		homePage.Visible = true
		homePage.CanvasPosition = Vector2.zero
	elseif view.kind == "search" then
		commandsPage.Visible = true
		showCommands(view.results, "Search", "🔍",
			("%d result%s for \"%s\""):format(#view.results, #view.results == 1 and "" or "s", view.query))
	else
		local cat = view.cat
		commandsPage.Visible = true
		local toolbar = (cat.name == "ESP" and "esp") or (cat.name == "Troll" and "fling")
			or (cat.name == "Teleport" and "tp") or nil
		showCommands(cat.commands, cat.name, cat.icon,
			("%d command%s"):format(#cat.commands, #cat.commands == 1 and "" or "s"), toolbar)
	end
end

local function switchView(view, instant)
	currentView = view
	transitionToken += 1
	local my = transitionToken

	if instant then
		applyView(view)
		pageGroup.GroupTransparency = 0
		pageGroup.Position = UDim2.new()
		return
	end

	task.spawn(function()
		-- Out: quick fade + nudge up.
		tween(pageGroup, 0.12, { GroupTransparency = 1, Position = UDim2.fromOffset(0, -8) },
			Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.wait(0.12)
		if transitionToken ~= my then return end
		applyView(view)
		-- In: start below, glide into place.
		pageGroup.Position = UDim2.fromOffset(0, 14)
		tween(pageGroup, 0.32, { GroupTransparency = 0, Position = UDim2.new() })
	end)
end

-- Sidebar buttons
local catButtons = {}

local function highlightCategory(cat, animate)
	local index
	for i, entry in ipairs(catButtons) do
		local active = entry.cat == cat
		if active then index = i end
		tween(entry.label, 0.2, { TextColor3 = active and Theme.Text or Theme.Subtext })
		tween(entry.icon, 0.2, { TextTransparency = active and 0 or 0.35 })
		entry.label.Font = active and Theme.FontBold or Theme.Font
	end
	if index then
		local pos = UDim2.fromOffset(0, (index - 1) * (CAT_H + CAT_PAD))
		if animate then
			tween(catIndicator, 0.35, { Position = pos, BackgroundTransparency = 0.78 })
		else
			catIndicator.Position = pos
			catIndicator.BackgroundTransparency = 0.78
		end
		catIndicator.Visible = true
	else
		catIndicator.Visible = false
	end
end

local selectedCategory = CATEGORIES[1]

local function selectCategory(cat, instant)
	selectedCategory = cat
	if searchBox.Text ~= "" then
		searchBox.Text = "" -- the search handler sees this and does nothing extra
	end
	highlightCategory(cat, not instant)
	switchView({ kind = "category", cat = cat }, instant)
end

for i, cat in ipairs(CATEGORIES) do
	local btn = new("TextButton", {
		Size = UDim2.new(1, 0, 0, CAT_H),
		BackgroundColor3 = Theme.White,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = i,
		Parent = catHolder,
	}, { corner(10) })
	local icon = label({
		Position = UDim2.fromOffset(IS_MOBILE and 8 or 12, 0),
		Size = UDim2.new(0, 20, 1, 0),
		Text = cat.icon,
		TextSize = IS_MOBILE and 14 or 15,
		TextTransparency = 0.35,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = btn,
	})
	local lbl = label({
		Position = UDim2.fromOffset(IS_MOBILE and 34 or 42, 0),
		Size = UDim2.new(1, IS_MOBILE and -38 or -46, 1, 0),
		Text = cat.name,
		TextSize = 13,
		TextColor3 = Theme.Subtext,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = btn,
	})
	btn.MouseEnter:Connect(function() tween(btn, 0.15, { BackgroundTransparency = 0.95 }) end)
	btn.MouseLeave:Connect(function() tween(btn, 0.2, { BackgroundTransparency = 1 }) end)
	btn.Activated:Connect(function()
		if selectedCategory == cat and currentView and currentView.kind == "category" then return end
		selectCategory(cat)
	end)
	table.insert(catButtons, { cat = cat, button = btn, label = lbl, icon = icon })
end

updateLogButton.Activated:Connect(function()
	switchView({ kind = "changelog" })
end)
changelogBack.Activated:Connect(function()
	switchView({ kind = "category", cat = selectedCategory })
end)

-- Search (debounced so typing fast doesn't rebuild on every key)
local searchToken = 0
searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	searchToken += 1
	local my = searchToken
	local query = searchBox.Text:lower():match("^%s*(.-)%s*$")
	searchClear.Visible = searchBox.Text ~= ""

	if query == "" then
		-- Search cleared → go back to the tab you were on.
		highlightCategory(selectedCategory, true)
		if currentView and currentView.kind == "search" then
			switchView({ kind = "category", cat = selectedCategory })
		end
		return
	end

	task.delay(0.15, function()
		if searchToken ~= my then return end
		local results = {}
		for _, cmd in ipairs(ALL_COMMANDS) do
			if cmd.label:lower():find(query, 1, true) or cmd.hint:lower():find(query, 1, true) then
				table.insert(results, cmd)
			end
		end
		highlightCategory(nil)
		local wasSearching = currentView and currentView.kind == "search"
		-- While typing, refresh in place instead of re-running the full transition.
		switchView({ kind = "search", results = results, query = searchBox.Text }, wasSearching)
	end)
end)
searchClear.Activated:Connect(function()
	searchBox.Text = ""
end)

----------------------------------------------------------------
-- Resize grips (bottom corners)
----------------------------------------------------------------

local GRIP = IS_MOBILE and 40 or 22
local grips = {}

local function makeGrip(side)
	local grip = new("TextButton", {
		Name = "Resize_" .. side,
		AnchorPoint = Vector2.new(side == "right" and 1 or 0, 1),
		Position = UDim2.fromScale(side == "right" and 1 or 0, 1),
		Size = UDim2.fromOffset(GRIP, GRIP),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 20,
		Parent = windowRoot,
	})
	local icon = label({
		Size = UDim2.fromScale(1, 1),
		Text = "◢",
		TextSize = IS_MOBILE and 16 or 12,
		TextColor3 = Theme.Accent,
		TextTransparency = 0.6,
		TextXAlignment = Enum.TextXAlignment.Center,
		Rotation = side == "right" and 0 or 90,
		ZIndex = 20,
		Parent = grip,
	})
	grip.MouseEnter:Connect(function() tween(icon, 0.15, { TextTransparency = 0 }) end)
	grip.MouseLeave:Connect(function() tween(icon, 0.2, { TextTransparency = 0.6 }) end)
	table.insert(grips, grip)
	return grip
end

local gripRight = makeGrip("right")
local gripLeft = makeGrip("left")

----------------------------------------------------------------
-- 6. NOTIFICATIONS, STARTUP, WINDOW STATE, INPUT
----------------------------------------------------------------

local toastHolder = new("Frame", {
	Name = "Toasts",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 18, 1, -18),
	Size = UDim2.fromOffset(IS_MOBILE and 300 or 380, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	ZIndex = 40,
	Parent = screenGui,
}, {
	new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 10),
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
	}),
})

local MAX_TOASTS = 4
local toastOrder = 0
local liveToasts = {}

function notify(text, kind, duration)
	duration = duration or 4
	local color = kind == "error" and Theme.Danger or Theme.Accent
	local icon = kind == "error" and "⚠️" or (kind == "ok" and "✅" or "👋")

	toastOrder += 1
	local holder = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = toastOrder,
		ZIndex = 40,
		Parent = toastHolder,
	})
	local toast = new("CanvasGroup", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromScale(-1.1, 0),
		BackgroundColor3 = Theme.Bg,
		BackgroundTransparency = 0.1,
		GroupTransparency = 1,
		ZIndex = 40,
		Parent = holder,
	}, { corner(12), stroke(color, 0.5, 1) })
	new("Frame", { -- accent bar
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = 41,
		Parent = toast,
	})
	local inner = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 41,
		Parent = toast,
	}, {
		padding(14, 16, 16, 16),
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 12),
		}),
	})
	label({
		Size = UDim2.fromOffset(26, 24),
		Text = icon,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 1,
		ZIndex = 42,
		Parent = inner,
	})
	label({
		Size = UDim2.new(1, -38, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = text,
		TextSize = 16,
		TextWrapped = true,
		LayoutOrder = 2,
		ZIndex = 42,
		Parent = inner,
	})
	local timer = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		ZIndex = 42,
		Parent = toast,
	})

	local entry = { holder = holder, closed = false }
	table.insert(liveToasts, entry)

	local function close()
		if entry.closed then return end
		entry.closed = true
		local idx = table.find(liveToasts, entry)
		if idx then table.remove(liveToasts, idx) end
		tween(toast, 0.3, { Position = UDim2.fromScale(-1.1, 0), GroupTransparency = 1 },
			Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		task.delay(0.3, function() holder:Destroy() end)
	end

	-- Too many on screen: retire the oldest.
	while #liveToasts > MAX_TOASTS do
		local oldest = liveToasts[1]
		table.remove(liveToasts, 1)
		if oldest.holder.Parent then oldest.holder:Destroy() end
		oldest.closed = true
	end

	tween(toast, 0.45, { Position = UDim2.fromScale(0, 0), GroupTransparency = 0 })
	tween(timer, duration, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)
	task.delay(duration, close)
end

-- Window open / close / minimize -------------------------------

local isOpen = false
local isMinimized = false
local normalSize = windowRoot.Size
local openToken = 0

local function setOpen(open)
	if open == isOpen then return end
	isOpen = open
	openToken += 1
	local my = openToken

	if open then
		windowRoot.Visible = true
		windowScale.Scale = 0.92
		tween(windowScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
		tween(glass, 0.3, { GroupTransparency = 0 })
		tween(edgeStroke, 0.3, { Transparency = EDGE_SHOWN })
		for _, s in ipairs(shadowLayers) do
			tween(s.frame, 0.4, { BackgroundTransparency = s.shown })
		end
		if Theme.WorldBlur > 0 then tween(blur, 0.4, { Size = Theme.WorldBlur }) end
	else
		if searchBox:IsFocused() then searchBox:ReleaseFocus() end
		if valueBox:IsFocused() then valueBox:ReleaseFocus() end
		tween(windowScale, 0.22, { Scale = 0.94 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(glass, 0.2, { GroupTransparency = 1 })
		tween(edgeStroke, 0.2, { Transparency = 1 })
		for _, s in ipairs(shadowLayers) do
			tween(s.frame, 0.2, { BackgroundTransparency = 1 })
		end
		tween(blur, 0.25, { Size = 0 })
		task.delay(0.22, function()
			if openToken == my then windowRoot.Visible = false end
		end)
	end
end

local function setMinimized(minimize)
	if minimize == isMinimized then return end
	isMinimized = minimize
	if minimize then
		normalSize = windowRoot.Size
		tween(windowRoot, 0.35, { Size = UDim2.fromOffset(normalSize.X.Offset, TITLE_H) })
		minimizeIcon.Text = "▢"
	else
		tween(windowRoot, 0.4, { Size = normalSize })
		minimizeIcon.Text = "—"
	end
	for _, grip in ipairs(grips) do grip.Visible = not minimize end
end

minimizeButton.Activated:Connect(function() setMinimized(not isMinimized) end)
closeButton.Activated:Connect(function() setOpen(false) end)

-- Floating toggle button ---------------------------------------

local TOGGLE_SIZE = IS_MOBILE and 58 or 48
local toggleButton = new("TextButton", {
	Name = "Toggle",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromOffset(12 + TOGGLE_SIZE / 2, math.floor(getViewport().Y / 2)),
	Size = UDim2.fromOffset(TOGGLE_SIZE, TOGGLE_SIZE),
	BackgroundColor3 = Theme.White,
	AutoButtonColor = false,
	Text = "",
	Visible = false,
	ZIndex = 30,
	Parent = screenGui,
}, { round() })
do
	local g = gradient(Theme.Accent, Theme.Accent2, 0)
	g.Parent = toggleButton
	loopTween(g, 5, { Rotation = 360 })
	label({
		Size = UDim2.fromScale(1, 1),
		Text = "k",
		Font = Theme.FontBlack,
		TextSize = IS_MOBILE and 26 or 22,
		TextColor3 = Theme.White,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 31,
		Parent = toggleButton,
	})
	-- Pulsing glow ring
	local ring = new("UIStroke", { Color = Theme.Accent2, Thickness = 2, Transparency = 0.3, Parent = toggleButton })
	local pulse = TweenService:Create(ring, TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Thickness = 5, Transparency = 0.85 })
	pulse:Play()
	globalMaid:Give(function() pulse:Cancel() end)
end
local toggleScale = new("UIScale", { Parent = toggleButton })
toggleButton.MouseEnter:Connect(function() tween(toggleScale, 0.2, { Scale = 1.08 }, Enum.EasingStyle.Back) end)
toggleButton.MouseLeave:Connect(function() tween(toggleScale, 0.2, { Scale = 1 }) end)

-- Drag / resize: one shared tracker ----------------------------

local activeDrag

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function beginDrag(input, onMove, onEnd)
	activeDrag = {
		input = input,
		isMouse = input.UserInputType == Enum.UserInputType.MouseButton1,
		start = Vector2.new(input.Position.X, input.Position.Y),
		onMove = onMove,
		onEnd = onEnd,
		moved = false,
	}
end

globalMaid:Give(UserInputService.InputChanged:Connect(function(input)
	local drag = activeDrag
	if not drag then return end
	local matches = (drag.isMouse and input.UserInputType == Enum.UserInputType.MouseMovement) or input == drag.input
	if not matches then return end
	local delta = Vector2.new(input.Position.X, input.Position.Y) - drag.start
	if delta.Magnitude > (IS_MOBILE and 14 or 5) then drag.moved = true end
	drag.onMove(delta)
end))

globalMaid:Give(UserInputService.InputEnded:Connect(function(input)
	local drag = activeDrag
	if not drag then return end
	if input == drag.input or (drag.isMouse and input.UserInputType == Enum.UserInputType.MouseButton1) then
		activeDrag = nil
		if drag.onEnd then drag.onEnd(drag.moved) end
	end
end))

local function clampWindow()
	local vp = getViewport()
	local w = windowRoot.Size.X.Offset
	local keep = 80
	local x = math.clamp(windowRoot.Position.X.Offset, -w + keep, math.max(-w + keep, vp.X - keep))
	local y = math.clamp(windowRoot.Position.Y.Offset, 0, math.max(0, vp.Y - TITLE_H))
	windowRoot.Position = UDim2.fromOffset(x, y)
end

titleBar.InputBegan:Connect(function(input)
	if not isPress(input) then return end
	local startPos = windowRoot.Position
	beginDrag(input, function(delta)
		windowRoot.Position = UDim2.fromOffset(startPos.X.Offset + delta.X, startPos.Y.Offset + delta.Y)
		clampWindow()
	end)
end)

local function hookGrip(grip, side)
	grip.InputBegan:Connect(function(input)
		if not isPress(input) or isMinimized then return end
		local startSize, startPos = windowRoot.Size, windowRoot.Position
		beginDrag(input, function(delta)
			local maxW, maxH = getMaxSize()
			maxW, maxH = math.max(maxW, MIN_W), math.max(maxH, MIN_H)
			local h = math.clamp(startSize.Y.Offset + delta.Y, MIN_H, maxH)
			if side == "right" then
				local w = math.clamp(startSize.X.Offset + delta.X, MIN_W, maxW)
				windowRoot.Size = UDim2.fromOffset(w, h)
			else
				local w = math.clamp(startSize.X.Offset - delta.X, MIN_W, maxW)
				windowRoot.Size = UDim2.fromOffset(w, h)
				windowRoot.Position = UDim2.fromOffset(startPos.X.Offset + (startSize.X.Offset - w), startPos.Y.Offset)
			end
			normalSize = windowRoot.Size
		end)
	end)
end
hookGrip(gripRight, "right")
hookGrip(gripLeft, "left")

local function clampToggle()
	local vp = getViewport()
	local half = TOGGLE_SIZE / 2 + 8
	local p = toggleButton.Position
	toggleButton.Position = UDim2.fromOffset(
		math.clamp(p.X.Offset, half, math.max(half, vp.X - half)),
		math.clamp(p.Y.Offset, half, math.max(half, vp.Y - half))
	)
end

toggleButton.InputBegan:Connect(function(input)
	if not isPress(input) then return end
	local startPos = toggleButton.Position
	tween(toggleScale, 0.08, { Scale = 0.92 })
	beginDrag(input, function(delta)
		toggleButton.Position = UDim2.fromOffset(startPos.X.Offset + delta.X, startPos.Y.Offset + delta.Y)
		clampToggle()
	end, function(moved)
		tween(toggleScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		if not moved then setOpen(not isOpen) end
	end)
end)

-- Keep things on screen when the window/phone is resized or rotated.
do
	local vpConn
	local function watchCamera()
		if vpConn then vpConn:Disconnect() end
		local cam = getCamera()
		if not cam then return end
		vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			clampWindow()
			clampToggle()
		end)
	end
	watchCamera()
	globalMaid:Give(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera))
	globalMaid:Give(function() if vpConn then vpConn:Disconnect() end end)
end

globalMaid:Give(UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == TOGGLE_KEY and toggleButton.Visible then
		setOpen(not isOpen)
	end
end))

-- Startup screen -----------------------------------------------

local function playStartup(onDone)
	local finished = false
	local skipped = false

	local splash = new("CanvasGroup", {
		Name = "Startup",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Black,
		BackgroundTransparency = 0.3,
		GroupTransparency = 1,
		ZIndex = 60,
		Parent = screenGui,
	})
	new("Frame", { -- warm vignette
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		ZIndex = 60,
		Parent = splash,
	}, {
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0.85),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})

	local skipButton = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 61,
		Parent = splash,
	})

	local center = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(320, 220),
		BackgroundTransparency = 1,
		ZIndex = 62,
		Parent = splash,
	})

	local logo = makeLogo(78, center)
	logo.AnchorPoint = Vector2.new(0.5, 0)
	logo.Position = UDim2.fromScale(0.5, 0)
	logo.ZIndex = 62
	for _, d in ipairs(logo:GetDescendants()) do
		if d:IsA("GuiObject") then d.ZIndex = 63 end
	end
	local logoScale = new("UIScale", { Scale = 0, Parent = logo })

	local title = label({
		Position = UDim2.fromOffset(0, 92),
		Size = UDim2.new(1, 0, 0, 38),
		Text = "k3wlgui",
		Font = Theme.FontBlack,
		TextSize = 34,
		TextColor3 = Theme.White,
		TextXAlignment = Enum.TextXAlignment.Center,
		MaxVisibleGraphemes = 0,
		ZIndex = 62,
		Parent = center,
	})
	gradient(Theme.White, Theme.Accent2, 0).Parent = title

	local subtitle = label({
		Position = UDim2.fromOffset(0, 130),
		Size = UDim2.new(1, 0, 0, 14),
		Text = "A D M I N   P A N E L   ·   " .. VERSION,
		Font = Theme.FontBold,
		TextSize = 10,
		TextColor3 = Theme.Subtext,
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 62,
		Parent = center,
	})

	local track = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 164),
		Size = UDim2.fromOffset(220, 4),
		BackgroundColor3 = Theme.White,
		BackgroundTransparency = 0.88,
		ZIndex = 62,
		Parent = center,
	}, { round() })
	local fill = new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.White,
		ZIndex = 63,
		Parent = track,
	}, { round(), gradient(Theme.Accent, Theme.Accent2, 0) })

	local step = label({
		Position = UDim2.fromOffset(0, 176),
		Size = UDim2.new(1, 0, 0, 14),
		Text = "",
		TextSize = 11,
		TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 62,
		Parent = center,
	})
	label({
		Position = UDim2.fromOffset(0, 202),
		Size = UDim2.new(1, 0, 0, 14),
		Text = IS_MOBILE and "tap to skip" or "click to skip",
		TextSize = 10,
		TextColor3 = Theme.Muted,
		TextTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 62,
		Parent = center,
	})

	local function finish()
		if finished then return end
		finished = true
		tween(splash, 0.45, { GroupTransparency = 1 }, Enum.EasingStyle.Quad)
		tween(center, 0.45, { Position = UDim2.new(0.5, 0, 0.5, -20) }, Enum.EasingStyle.Quad)
		task.delay(0.45, function() splash:Destroy() end)
		onDone()
	end

	skipButton.Activated:Connect(function()
		skipped = true
		finish()
	end)

	local function wait(seconds)
		local t = 0
		while t < seconds and not skipped do
			t += task.wait()
		end
		return not skipped
	end

	task.spawn(function()
		tween(splash, 0.35, { GroupTransparency = 0 })
		if not wait(0.15) then return end
		tween(logoScale, 0.6, { Scale = 1 }, Enum.EasingStyle.Back)
		if not wait(0.35) then return end
		for i = 1, #"k3wlgui" do
			title.MaxVisibleGraphemes = i
			if not wait(0.05) then return end
		end
		title.MaxVisibleGraphemes = -1
		tween(subtitle, 0.4, { TextTransparency = 0 })

		local steps = {
			{ "Loading commands…", 0.35 },
			{ "Polishing the glass…", 0.7 },
			{ "Building interface…", 0.9 },
			{ "Ready!", 1 },
		}
		for _, s in ipairs(steps) do
			step.Text = s[1]
			tween(fill, 0.35, { Size = UDim2.fromScale(s[2], 1) }, Enum.EasingStyle.Quad)
			if not wait(0.38) then return end
		end
		if not wait(0.25) then return end
		finish()
	end)
end

-- Cleanup (used when the script is run again) ------------------

local function cleanup()
	stopFly()
	stopNoclip()
	stopFling()
	disableESP()
	for key in pairs(enforced) do stopEnforcing(key) end
	table.clear(camEffects)
	unbindCamFx()
	charMaid:Clean()
	rowMaid:Clean()
	globalMaid:Clean()
	if blur.Parent then blur:Destroy() end
	local fx = PlayerGui:FindFirstChild(EFFECTS_GUI_NAME)
	if fx then fx:Destroy() end
	if screenGui.Parent then screenGui:Destroy() end
	if _G.k3wlguiCleanup == cleanup then _G.k3wlguiCleanup = nil end
end
_G.k3wlguiCleanup = cleanup

-- Boot ---------------------------------------------------------

selectCategory(HOME_CATEGORY, true)

-- The k button is shown right away so the panel can always be opened, even
-- if something in the startup animation fails.
toggleButton.Visible = true
toggleScale.Scale = 0
tween(toggleScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)

playStartup(function()
	setOpen(true)
	task.delay(0.4, function()
		notify("Welcome to k3wlgui, " .. LocalPlayer.DisplayName .. "! Still in beta — more coming soon.", "info", 6)
	end)
end)
