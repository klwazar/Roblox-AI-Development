--!nonstrict
-- V24 CINE TEST — одна тестовая кинематографичная сцена «удар с разворота» (Thorn Comet).
-- Отдельный LocalScript: НЕ трогает AbilityTest / v23. Запуск: LocalPlayer:SetAttribute("V24_CINE", true) или F8 в Play.
-- Клипы: ReplicatedStorage.BXAnimsV24 (V_Run_TurnKick), ReplicatedStorage.BXAnims (MX_Sprint).
-- Копия того, что установлено в Studio (StarterPlayerScripts.V24CineTest), 19.10.2026.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local StarterGui = game:GetService("StarterGui")
local RS = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local NAVY = Color3.fromRGB(20, 50, 150)
local BLUE = Color3.fromRGB(60, 120, 255)
local SKY = Color3.fromRGB(150, 200, 255)
local VIOLET = Color3.fromRGB(160, 60, 255)
local PINK = Color3.fromRGB(255, 120, 200)
local WHITE = Color3.fromRGB(225, 240, 255)
local TEX_STREAK = "rbxassetid://109640089131569"
local TEX_PETAL = "rbxassetid://130956915984085"
local TEX_GLOW = "rbxassetid://125675673051822"
local TEX_ELEC = "rbxassetid://94647170840728"
local SND = {
	SubBoom = "rbxassetid://1837830050", Impact = "rbxassetid://9125484367", Whoosh = "rbxassetid://9125518335",
	ElecWhoosh = "rbxassetid://9125517981", Zap = "rbxassetid://9114277757", Riser = "rbxassetid://9043343295",
	Crash = "rbxassetid://9120369181", RockSmash = "rbxassetid://9125869505",
}
local function cs(...)
	local a, k = { ... }, {}
	for i = 1, #a, 2 do
		table.insert(k, ColorSequenceKeypoint.new(a[i], a[i + 1]))
	end
	return ColorSequence.new(k)
end
local function ns(...)
	local a, k = { ... }, {}
	for i = 1, #a, 2 do
		table.insert(k, NumberSequenceKeypoint.new(a[i], a[i + 1]))
	end
	return NumberSequence.new(k)
end
local ENERGY = cs(0, NAVY, 0.45, BLUE, 0.8, VIOLET, 1, WHITE)
local PETALS = cs(0, PINK, 0.5, Color3.fromRGB(255, 170, 225), 1, VIOLET)

local function loadClip(lib, name)
	local a = lib[name]
	local keys = {}
	for f = 1, a.n do
		local p = {}
		for j, v in pairs(a.J) do
			local i = (f - 1) * (j == "Root" and 7 or 4)
			if j == "Root" then
				p[j] = CFrame.new(v[i + 5], v[i + 6], v[i + 7], v[i + 1], v[i + 2], v[i + 3], v[i + 4])
			else
				p[j] = CFrame.new(0, 0, 0, v[i + 1], v[i + 2], v[i + 3], v[i + 4])
			end
		end
		keys[f] = { t = (f - 1) / a.fps, pose = p }
	end
	return keys, (a.n - 1) / a.fps
end
local function sampleClip(keys, t)
	local n = #keys
	if t <= 0 then
		return keys[1].pose
	end
	local fps = 1 / (keys[2].t - keys[1].t)
	local x = t * fps
	local i = math.clamp(math.floor(x) + 1, 1, n)
	local j = math.min(i + 1, n)
	local al = math.clamp(x - (i - 1), 0, 1)
	local out = {}
	for k, c in pairs(keys[i].pose) do
		out[k] = c:Lerp(keys[j].pose[k] or c, al)
	end
	return out
end
local JOINTS = {
	Root = { "LowerTorso", "Root" }, Waist = { "UpperTorso", "Waist" }, Neck = { "Head", "Neck" },
	RS = { "RightUpperArm", "RightShoulder" }, LS = { "LeftUpperArm", "LeftShoulder" },
	RE = { "RightLowerArm", "RightElbow" }, LE = { "LeftLowerArm", "LeftElbow" },
	RW = { "RightHand", "RightWrist" }, LW = { "LeftHand", "LeftWrist" },
	RH = { "RightUpperLeg", "RightHip" }, LH = { "LeftUpperLeg", "LeftHip" },
	RK = { "RightLowerLeg", "RightKnee" }, LK = { "LeftLowerLeg", "LeftKnee" },
	RA = { "RightFoot", "RightAnkle" }, LA = { "LeftFoot", "LeftAnkle" },
}

local fxRoot
local function part(props)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = fxRoot
	return p
end
local function tween(o, t, props, style, dir)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local function sound(id, vol, pitch, delay)
	task.delay(delay or 0, function()
		local s = Instance.new("Sound")
		s.SoundId = SND[id]
		s.Volume = vol or 1
		s.PlaybackSpeed = pitch or 1
		s.Parent = workspace
		s:Play()
		Debris:AddItem(s, 6)
	end)
end
local emitters = {}
local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.LightEmission, e.LightInfluence = 1, 0
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	table.insert(emitters, e)
	return e
end
local function attachAt(pos)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	return a
end
local function bolt(from, to, width, life, col)
	local dir = to - from
	local len = dir.Magnitude
	if len < 0.05 then
		return
	end
	local segs = math.clamp(math.floor(len / 0.9), 3, 10)
	local up = math.abs(dir.Unit.Y) > 0.9 and Vector3.xAxis or Vector3.yAxis
	local s1 = dir.Unit:Cross(up).Unit
	local s2 = s1:Cross(dir.Unit).Unit
	local prev = from
	for i = 1, segs do
		local p = from + dir * (i / segs)
		if i < segs then
			local j = math.min(len * 0.12, 0.9)
			p += s1 * (math.random() - 0.5) * 2 * j + s2 * (math.random() - 0.5) * 2 * j
		end
		local seg = part({
			Color = (col or SKY):Lerp(WHITE, 0.35),
			Size = Vector3.new(width, width, (p - prev).Magnitude + width * 0.4),
			CFrame = CFrame.lookAt((prev + p) / 2, p),
		})
		tween(seg, life, { Transparency = 1, Size = seg.Size * Vector3.new(0.2, 0.2, 1) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Debris:AddItem(seg, life + 0.05)
		prev = p
	end
end
local function ring(cf, size, life, col, thick)
	local r = part({ Shape = Enum.PartType.Cylinder, Color = col or SKY, Size = Vector3.new(thick or 0.15, 0.5, 0.5), CFrame = cf, Transparency = 0.05 })
	tween(r, life, { Size = Vector3.new(thick or 0.15, size, size), Transparency = 1 }, Enum.EasingStyle.Quart)
	Debris:AddItem(r, life + 0.05)
end
local function flash(pos, size, life, col)
	local p = part({ Shape = Enum.PartType.Ball, Color = col or SKY, Size = Vector3.new(0.2, 0.2, 0.2), CFrame = CFrame.new(pos) })
	local L = Instance.new("PointLight")
	L.Color, L.Range, L.Brightness = BLUE, 18, 6
	L.Parent = p
	tween(p, life * 0.4, { Size = Vector3.new(size, size, size) })
	task.delay(life * 0.4, function()
		tween(p, life * 0.6, { Size = Vector3.new(0.1, 0.1, 0.1), Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(L, life * 0.6, { Brightness = 0 })
	end)
	Debris:AddItem(p, life + 0.05)
end
local function burst(pos, n, speed, life, tex, col, size)
	local a = attachAt(pos)
	local e = emitter(a, {
		Texture = tex, Color = col, Size = size or ns(0, 0.25, 0.4, 0.8, 1, 0.1), Transparency = ns(0, 0, 0.8, 0.2, 1, 1),
		Lifetime = NumberRange.new(life * 0.6, life), Speed = NumberRange.new(speed * 0.5, speed), SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(-360, 360), RotSpeed = NumberRange.new(-300, 300), Drag = 3, Rate = 0,
	})
	e:Emit(n)
	Debris:AddItem(a, life + 0.3)
	return e
end

local gui
local function makeGui()
	gui = Instance.new("ScreenGui")
	gui.Name = "V24CineGui"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 200
	gui.ResetOnSpawn = false
	gui.Parent = player.PlayerGui
	local top = Instance.new("Frame")
	top.BackgroundColor3 = Color3.new(0, 0, 0)
	top.BorderSizePixel = 0
	top.Size = UDim2.fromScale(1, 0)
	top.Parent = gui
	local bot = top:Clone()
	bot.AnchorPoint = Vector2.new(0, 1)
	bot.Position = UDim2.fromScale(0, 1)
	bot.Parent = gui
	local fade = top:Clone()
	fade.Size = UDim2.fromScale(1, 1)
	fade.BackgroundTransparency = 1
	fade.ZIndex = 10
	fade.Parent = gui
	return top, bot, fade
end
local function impactText()
	local tl = Instance.new("TextLabel")
	tl.BackgroundTransparency = 1
	tl.AnchorPoint = Vector2.new(0.5, 0.5)
	tl.Position = UDim2.fromScale(0.5, 0.36)
	tl.Size = UDim2.fromScale(0.6, 0.18)
	tl.Text = "IMPACT"
	tl.Font = Enum.Font.GothamBlack
	tl.TextScaled = true
	tl.TextColor3 = Color3.new(1, 1, 1)
	tl.Rotation = -4
	local gr = Instance.new("UIGradient")
	gr.Color = cs(0, Color3.fromRGB(90, 160, 255), 0.5, Color3.fromRGB(235, 240, 255), 1, Color3.fromRGB(175, 80, 255))
	gr.Parent = tl
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(15, 25, 90)
	st.Thickness = 5
	st.Parent = tl
	local sc = Instance.new("UIScale")
	sc.Scale = 2.2
	sc.Parent = tl
	tl.TextTransparency = 1
	tl.Parent = gui
	tween(sc, 0.12, { Scale = 0.95 }, Enum.EasingStyle.Back)
	tween(tl, 0.06, { TextTransparency = 0 })
	task.delay(0.12, function()
		tween(sc, 0.5, { Scale = 1.05 }, Enum.EasingStyle.Sine)
	end)
	task.delay(0.65, function()
		tween(tl, 0.2, { TextTransparency = 1 })
		tween(st, 0.2, { Transparency = 1 })
	end)
	Debris:AddItem(tl, 0.9)
end

local running = false
local cleanup = nil
local function run()
	if running then
		return
	end
	running = true
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local dummy = workspace:FindFirstChild("TrainingDummy")
	local dRoot = dummy and dummy:FindFirstChild("HumanoidRootPart")
	if not (hum and hrp and dRoot) then
		running = false
		return
	end
	local kickKeys, kickLen = loadClip(require(RS:WaitForChild("BXAnimsV24")), "V_Run_TurnKick")
	local sprintKeys = loadClip(require(RS:WaitForChild("BXAnims")), "MX_Sprint")
	local motors = {}
	for k, pth in pairs(JOINTS) do
		local p = char:FindFirstChild(pth[1])
		motors[k] = p and p:FindFirstChild(pth[2])
	end
	fxRoot = Instance.new("Folder")
	fxRoot.Name = "V24CineFX"
	fxRoot.Parent = workspace

	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char, dummy, fxRoot }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local function groundY(p)
		local r = workspace:Raycast(p + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), params)
		return r and r.Position.Y or (p.Y - 3)
	end
	local dHome = dRoot.CFrame
	local dPos = dHome.Position
	local toHero = Vector3.new(hrp.Position.X - dPos.X, 0, hrp.Position.Z - dPos.Z)
	toHero = toHero.Magnitude > 1 and toHero.Unit or Vector3.new(0, 0, 1)
	local ballG = dPos + toHero * 22
	local gy = groundY(ballG)
	local look = -toHero
	local right = look:Cross(Vector3.yAxis).Unit
	local up = Vector3.yAxis
	local ballPos = Vector3.new(ballG.X, gy + 0.625, ballG.Z)
	local Kpos = ballPos - right * 0.38 + Vector3.new(0, 3 - 0.625, 0)
	local K = CFrame.lookAt(Kpos, Kpos + look)
	local function KP(x, y, z)
		return K:PointToWorldSpace(Vector3.new(x, y, z))
	end
	local chest = dPos + Vector3.new(0, 0.6, 0)
	local heroHome = hrp.CFrame

	local oldAnch, oldWS, oldJP = hrp.Anchored, hum.WalkSpeed, hum.JumpPower
	hrp.Anchored = true
	hum.WalkSpeed, hum.JumpPower = 0, 0
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
			tr:Stop(0)
		end
	end
	local dOldAnch = dRoot.Anchored
	dRoot.Anchored = true

	local ball
	pcall(function()
		local SB = require(RS.Shared.FX.SoccerBall)
		local _, core = SB.build(1.25, fxRoot)
		ball = core
	end)
	if not ball then
		ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Material = Enum.Material.SmoothPlastic
		ball.Color = Color3.fromRGB(240, 242, 255)
	end
	ball.Name = "V24Ball"
	ball.Size = Vector3.new(1.25, 1.25, 1.25)
	ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch = true, false, false, false
	ball.CFrame = CFrame.new(ballPos)
	ball.Parent = fxRoot
	local bA0 = Instance.new("Attachment")
	bA0.Position = Vector3.new(0, 0.45, 0)
	bA0.Parent = ball
	local bA1 = Instance.new("Attachment")
	bA1.Position = Vector3.new(0, -0.45, 0)
	bA1.Parent = ball
	local bTrail = Instance.new("Trail")
	bTrail.Attachment0, bTrail.Attachment1 = bA0, bA1
	bTrail.Texture = TEX_STREAK
	bTrail.Color = ENERGY
	bTrail.LightEmission, bTrail.LightInfluence = 1, 0
	bTrail.Lifetime = 0.35
	bTrail.WidthScale = ns(0, 2.4, 1, 0.2)
	bTrail.Transparency = ns(0, 0, 0.7, 0.4, 1, 1)
	bTrail.FaceCamera = true
	bTrail.Enabled = false
	bTrail.Parent = ball
	local bCenter = Instance.new("Attachment")
	bCenter.Parent = ball
	local bSpark = emitter(bCenter, {
		Texture = TEX_STREAK, Color = ENERGY, Size = ns(0, 0.6, 1, 0.05), Transparency = ns(0, 0, 1, 1),
		Lifetime = NumberRange.new(0.15, 0.3), Speed = NumberRange.new(4, 9), SpreadAngle = Vector2.new(180, 180),
		Orientation = Enum.ParticleOrientation.VelocityParallel, Rate = 0,
	})
	local bPetals = emitter(bCenter, {
		Texture = TEX_PETAL, Color = PETALS, Size = ns(0, 0.25, 0.5, 0.45, 1, 0.1), Transparency = ns(0, 0, 0.8, 0.3, 1, 1),
		Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new(1, 3), SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(-360, 360), RotSpeed = NumberRange.new(-300, 300), Rate = 0,
	})

	local rLeg, rFoot = char:FindFirstChild("RightLowerLeg"), char:FindFirstChild("RightFoot")
	local legA = Instance.new("Attachment")
	legA.Parent = rLeg
	local legAura = emitter(legA, {
		Texture = TEX_GLOW, Color = ENERGY, Size = ns(0, 0.9, 0.5, 1.4, 1, 0.2), Transparency = ns(0, 0.4, 0.6, 0.6, 1, 1),
		Lifetime = NumberRange.new(0.25, 0.4), Speed = NumberRange.new(0.5, 1.5), SpreadAngle = Vector2.new(180, 180), Rate = 0,
		Shape = Enum.ParticleEmitterShape.Box,
	})
	local legStreak = emitter(legA, {
		Texture = TEX_STREAK, Color = ENERGY, Size = ns(0, 0.35, 0.5, 0.9, 1, 0.05), Transparency = ns(0, 0.1, 1, 1),
		Lifetime = NumberRange.new(0.2, 0.35), Speed = NumberRange.new(3, 6), SpreadAngle = Vector2.new(60, 60),
		Orientation = Enum.ParticleOrientation.VelocityParallel, Rate = 0, EmissionDirection = Enum.NormalId.Top,
	})
	local legElec = emitter(legA, {
		Texture = TEX_ELEC, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Color = cs(0, SKY, 1, VIOLET), Size = ns(0, 1.1, 1, 0.8), Transparency = ns(0, 0, 1, 0.6),
		Lifetime = NumberRange.new(0.12, 0.2), Speed = NumberRange.new(0), Rotation = NumberRange.new(0, 360), Rate = 0,
	})
	local fA0 = Instance.new("Attachment")
	fA0.Position = Vector3.new(0, 0.2, 0.35)
	fA0.Parent = rFoot
	local fA1 = Instance.new("Attachment")
	fA1.Position = Vector3.new(0, 0.2, -0.45)
	fA1.Parent = rFoot
	local footTrail = Instance.new("Trail")
	footTrail.Attachment0, footTrail.Attachment1 = fA0, fA1
	footTrail.Texture = TEX_STREAK
	footTrail.Color = cs(0, VIOLET, 0.5, BLUE, 1, SKY)
	footTrail.LightEmission, footTrail.LightInfluence = 1, 0
	footTrail.Lifetime = 0.22
	footTrail.WidthScale = ns(0, 1.6, 1, 0.1)
	footTrail.Transparency = ns(0, 0, 0.6, 0.3, 1, 1)
	footTrail.Enabled = false
	footTrail.Parent = rFoot
	local swirlA = Instance.new("Attachment")
	swirlA.Parent = char:FindFirstChild("LowerTorso")
	local swirl = emitter(swirlA, {
		Texture = TEX_PETAL, Color = PETALS, Size = ns(0, 0.18, 0.5, 0.4, 1, 0.1), Transparency = ns(0, 0, 0.8, 0.3, 1, 1),
		Lifetime = NumberRange.new(0.7, 1.1), Speed = NumberRange.new(2, 4), SpreadAngle = Vector2.new(180, 30),
		Rotation = NumberRange.new(-360, 360), RotSpeed = NumberRange.new(-200, 200), Rate = 0, Drag = 2,
		Shape = Enum.ParticleEmitterShape.Disc, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		Acceleration = Vector3.new(0, 1.5, 0),
	})

	local hidden = {}
	for _, g in ipairs(player.PlayerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g.Enabled then
			g.Enabled = false
			table.insert(hidden, g)
		end
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	end)
	local top, bot, fade = makeGui()
	tween(top, 0.25, { Size = UDim2.fromScale(1, 0.1) })
	tween(bot, 0.25, { Size = UDim2.fromScale(1, 0.1) })
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Parent = Lighting
	camera.CameraType = Enum.CameraType.Scriptable

	local motorsRef, dMotors = motors, {}
	local stepConn = nil
	local dLast = {}
	local function dSet(name, cf)
		dLast[name] = cf
		if dMotors[name] then
			dMotors[name].Transform = cf
		end
	end
	local function restoreAll()
		pcall(function() RunService:UnbindFromRenderStep("V24Cine") end)
		if stepConn then
			stepConn:Disconnect()
			stepConn = nil
		end
		for _, m in pairs(motorsRef) do
			if m then
				m.Transform = CFrame.identity
			end
		end
		for _, m in pairs(dMotors) do
			if m then
				m.Transform = CFrame.identity
			end
		end
		hrp.CFrame = heroHome
		hrp.Anchored = oldAnch
		hum.WalkSpeed, hum.JumpPower = oldWS, oldJP
		dRoot.CFrame = dHome
		dRoot.Anchored = dOldAnch
		for _, o in ipairs({ legA, fA0, fA1, footTrail, swirlA }) do
			pcall(function() o:Destroy() end)
		end
		pcall(function() fxRoot:Destroy() end)
		pcall(function() cc:Destroy() end)
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		for _, g in ipairs(hidden) do
			g.Enabled = true
		end
		pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true)
		end)
		table.clear(emitters)
	end
	cleanup = restoreAll

	local SPRINT_T = 0.9
	local CONTACT_CLIP = 0.41
	local SLOW_FROM, SLOW_RATE = 0.24, 0.3
	local HITSTOP = 4 / 30
	local cs0 = 13.5 / 30
	local SPRINT_SPEED = 12.8
	local root1 = kickKeys[1].pose.Root
	local entry = K * CFrame.new(root1.Position.X, 0, root1.Position.Z)

	local sceneT, clipT = 0, 0
	local phase = "sprint"
	local contactAt, hitAt = nil, nil
	local ballFrom, ballT0, FLIGHT = nil, nil, 0.42
	local log = {}
	_G.V24LOG = log
	local camCF = camera.CFrame
	local shakeA = 0
	local lastBolt = 0
	local done = false
	local torso = dummy:FindFirstChild("Torso")
	if torso then
		for _, nm in ipairs({ "Right Shoulder", "Left Shoulder", "Right Hip", "Left Hip", "Neck" }) do
			dMotors[nm] = torso:FindFirstChild(nm)
		end
	end

	local lastPoseTbl = nil
	local hrpWant = nil -- HRP двигаем в том же шаге симуляции, что и позу (иначе кадр-рывок на стыке)
	local function setPose(p)
		lastPoseTbl = p
		for k, m in pairs(motors) do
			if m and p[k] then
				m.Transform = p[k]
			end
		end
	end
	-- AbilityTest пишет Motor6D.Transform в Stepped; наша поза пишется ПОСЛЕ него
	stepConn = RunService.PreSimulation:Connect(function() -- PreSimulation срабатывает ПОСЛЕ Stepped-подписок AbilityTest
		if hrpWant then
			hrp.CFrame = hrpWant
		end
		for nm, cf in pairs(dLast) do
			if dMotors[nm] then
				dMotors[nm].Transform = cf
			end
		end
		local p = lastPoseTbl
		if p then
			for k, m in pairs(motors) do
				if m and p[k] then
					m.Transform = p[k]
				end
			end
		end
	end)
	local function scaleNow()
		if phase == "kick" then
			if contactAt and sceneT < contactAt + HITSTOP then
				return 0
			end
			if not contactAt and clipT >= SLOW_FROM then
				return SLOW_RATE
			end
			if contactAt then
				return math.clamp((sceneT - contactAt - HITSTOP) / 0.25, 0.3, 1)
			end
		end
		if hitAt and sceneT >= hitAt and sceneT < hitAt + 0.22 then
			return 0.35
		end
		return 1
	end

	local function shotCam()
		if phase == "sprint" then
			if sceneT < 0.5 then
				local a = sceneT / 0.5
				local c = KP(2.4 - 0.4 * a, -2.05, -2.9 + 0.3 * a)
				return CFrame.lookAt(c, KP(-1.4, -1.85, 0.6)), 48
			else
				local body = char.LowerTorso.Position
				local c = body + right * -1.2 + look * -6.2
				c = Vector3.new(c.X, gy + 1.6, c.Z)
				return CFrame.lookAt(c, body + right * 1.2 - up * 0.4), 55
			end
		elseif phase == "kick" or (phase == "flight" and sceneT < (ballT0 or 0) + 0.06) then
			local k = math.clamp((clipT - SLOW_FROM) / (CONTACT_CLIP - SLOW_FROM), 0, 1)
			k = k * k * (3 - 2 * k)
			-- сбоку от бьющей ноги, чуть спереди; медленный наезд к стопе и мячу на замедлении
			local c = KP(5.6 - 1.2 * k, -1.2 - 0.35 * k, -1.9 + 0.5 * k)
			return CFrame.lookAt(c, KP(0.0, -1.45 - 0.25 * k, 0.9 - 0.4 * k)), 52 - 8 * k
		elseif phase == "flight" then
			local bp = ball.Position
			local c = bp - look * 5.5 + right * 1.6 + up * 1.4
			return CFrame.lookAt(c, bp + look * 3), 62
		elseif phase == "hit" then
			local c = dPos + right * 6 - look * 3.2 + up * 0.8
			local tgt = dRoot.Position + Vector3.new(0, 0.3, 0)
			return CFrame.lookAt(c, tgt), 52
		else
			local body = char.LowerTorso.Position
			local c = KP(3.0, -1.0, -4.8)
			return CFrame.lookAt(c, body + up * 0.4), 50
		end
	end

	local lastPhaseCam = nil
	RunService:BindToRenderStep("V24Cine", Enum.RenderPriority.Last.Value, function(dt)
		if done then
			return
		end
		local fz = player:GetAttribute("V24_FREEZE") -- отладка: стоп-кадр сцены в момент t (для снимков)
		if fz and sceneT >= fz then
			for _, e in ipairs(emitters) do
				if e.Parent then
					e.TimeScale = 0
				end
			end
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = camCF
			if lastPoseTbl then
				setPose(lastPoseTbl)
			end
			return
		end
		dt = math.min(dt, 1 / 20)
		local scale = scaleNow()
		for _, e in ipairs(emitters) do
			if e.Parent then
				e.TimeScale = math.max(scale, 0.05)
			end
		end
		sceneT += dt * (phase == "kick" and 1 or scale)
		local slowLook = (phase == "kick" and scale < 0.9 and not contactAt)
		cc.Saturation = slowLook and -0.25 or 0
		cc.Contrast = slowLook and 0.15 or 0

		if phase == "sprint" then
			local tleft = SPRINT_T - sceneT
			local pos = entry.Position + right * 0.6 - right * (SPRINT_SPEED * tleft) -- +0.6: корпус спринта совпадает с 1-м кадром удара (замер в Play)
			hrpWant = CFrame.lookAt(pos, pos + right)
			local cyc = 16 / 30
			local st = (cs0 - tleft) % cyc
			setPose(sampleClip(sprintKeys, st))
			if sceneT >= SPRINT_T then
				phase = "kick"
				hrpWant = K
				clipT = 0
				legAura.Rate, legStreak.Rate = 40, 60
				footTrail.Enabled = true
				swirl.Rate = 30
				sound("ElecWhoosh", 0.7, 1.1)
			end
		end
		if phase ~= "sprint" then
			clipT = math.min(clipT + dt * scale, kickLen)
			setPose(sampleClip(kickKeys, clipT))
		end

		if phase == "kick" and not contactAt and clipT >= SLOW_FROM then
			if sceneT - lastBolt > 0.06 then
				lastBolt = sceneT
				legElec:Emit(1)
				local fp = rFoot.Position
				bolt(fp, fp + Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5) * 2.2, 0.08, 0.12, VIOLET)
			end
			if not log.riser then
				log.riser = true
				sound("Riser", 0.5, 1.4)
				sound("Zap", 0.5, 1.3)
			end
		end

		if phase == "kick" and not contactAt and clipT >= CONTACT_CLIP then
			contactAt = sceneT
			local fp = rFoot.Position
			local cp = (fp + ball.Position) / 2
			log.contactDist = (rFoot.Position - ball.Position).Magnitude
			do
				local lp = rFoot.CFrame:PointToObjectSpace(ball.Position)
				local hs = rFoot.Size / 2
				local q = Vector3.new(math.clamp(lp.X, -hs.X, hs.X), math.clamp(lp.Y, -hs.Y, hs.Y), math.clamp(lp.Z, -hs.Z, hs.Z))
				log.contactSurface = (rFoot.CFrame:PointToWorldSpace(q) - ball.Position).Magnitude
			end
			flash(cp, 4.5, 0.3, SKY)
			ring(CFrame.lookAt(cp, cp + look) * CFrame.Angles(0, math.rad(90), 0), 9, 0.35, SKY, 0.12)
			ring(CFrame.lookAt(cp, cp + look) * CFrame.Angles(0, math.rad(90), 0), 6, 0.25, VIOLET, 0.2)
			burst(cp, 45, 22, 0.35, TEX_STREAK, ENERGY, ns(0, 1.2, 1, 0.05)).Orientation = Enum.ParticleOrientation.VelocityParallel
			burst(cp, 50, 12, 1.1, TEX_PETAL, PETALS)
			for i = 1, 6 do
				local d = (look * 0.6 + Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5)).Unit
				bolt(cp, cp + d * (2.5 + math.random() * 2.5), 0.12, 0.28, i % 2 == 0 and VIOLET or SKY)
			end
			impactText()
			sound("SubBoom", 1.2, 0.85)
			sound("Impact", 1, 1.15)
			sound("Crash", 0.5, 1.3)
			shakeA = 1.0
			legAura:Emit(30)
		end
		if phase == "kick" and contactAt and sceneT >= contactAt + HITSTOP then
			phase = "flight"
			ballFrom = ball.Position
			ballT0 = sceneT
			bTrail.Enabled = true
			bSpark.Rate, bPetals.Rate = 60, 40
			legAura.Rate, legStreak.Rate = 0, 0
			swirl.Rate = 0
			sound("Whoosh", 1, 1.2)
		end
		if ballFrom then
			local a = math.clamp((sceneT - ballT0) / FLIGHT, 0, 1)
			local p = ballFrom:Lerp(chest, a) + Vector3.new(0, math.sin(a * math.pi) * 0.8, 0)
			if a < 1 then
				ball.CFrame = CFrame.lookAt(p, chest) * CFrame.Angles(sceneT * 30, 0, 0)
			end
			if a >= 1 and not hitAt then
				hitAt = sceneT
				phase = "hit"
				bSpark.Rate, bPetals.Rate = 0, 0
				bTrail.Enabled = false
				flash(chest, 5.5, 0.35, SKY)
				ring(CFrame.lookAt(chest, chest + look) * CFrame.Angles(0, math.rad(90), 0), 11, 0.4, SKY, 0.14)
				burst(chest, 80, 14, 1.3, TEX_PETAL, PETALS)
				burst(chest, 40, 26, 0.35, TEX_STREAK, ENERGY, ns(0, 1.4, 1, 0.05)).Orientation = Enum.ParticleOrientation.VelocityParallel
				for i = 1, 5 do
					local d = (look + Vector3.new(math.random() - 0.5, math.random() - 0.2, math.random() - 0.5)).Unit
					bolt(chest, chest + d * (3 + math.random() * 2), 0.12, 0.3, i % 2 == 0 and VIOLET or SKY)
				end
				sound("Impact", 1, 0.95)
				sound("RockSmash", 0.8, 1.1)
				sound("SubBoom", 1, 0.75)
				shakeA = 1.2
				local bounceFrom = chest
				task.spawn(function()
					local t0 = os.clock()
					while os.clock() - t0 < 0.7 and ball.Parent do
						local a2 = (os.clock() - t0) / 0.7
						ball.CFrame = CFrame.new(bounceFrom - look * (4 * a2) + Vector3.new(0, 2.2 * math.sin(a2 * math.pi) - 1.0 * a2, 0))
						RunService.Heartbeat:Wait()
					end
				end)
			end
		end
		if hitAt then
			local a = math.clamp((sceneT - hitAt) / 0.55, 0, 1)
			local e = 1 - (1 - a) ^ 2
			local back = look * (5.5 * e)
			local lift = math.sin(math.min(a / 0.8, 1) * math.pi) * 1.6
			local k2 = math.clamp(a * 1.3, 0, 1)
			local tilt = math.rad(-85) * k2
			local dg = groundY(dPos + back)
			local hgt = (dHome.Position.Y - groundY(dPos)) * (1 - k2) + 0.6 * k2
			local pos = Vector3.new(dPos.X, dg + hgt + lift, dPos.Z) + back
			dRoot.CFrame = CFrame.lookAt(pos, pos - look) * CFrame.Angles(tilt, 0, 0)
			local r = math.clamp(a * 2, 0, 1)
			if dMotors["Right Shoulder"] then
				dSet("Right Shoulder", CFrame.Angles(0, 0, math.rad(110) * r))
				dSet("Left Shoulder", CFrame.Angles(0, 0, math.rad(-110) * r))
				dSet("Right Hip", CFrame.Angles(0, 0, math.rad(35) * r))
				dSet("Left Hip", CFrame.Angles(0, 0, math.rad(-20) * r))
				dSet("Neck", CFrame.Angles(math.rad(25) * r, 0, 0))
			end
			if phase == "hit" and sceneT > hitAt + 1.0 then
				phase = "finish"
			end
		end

		local target, fov = shotCam()
		local key = phase .. ((phase == "sprint" and sceneT < 0.5) and "1" or "")
		if key == "flight" and sceneT < (ballT0 or 0) + 0.06 then
			key = "kick"
		end
		if key ~= lastPhaseCam then
			camCF = target
			lastPhaseCam = key
		else
			camCF = camCF:Lerp(target, 1 - math.exp(-dt * 14))
		end
		shakeA *= math.exp(-dt * 10)
		local tt = os.clock() * 40
		local sh = CFrame.new(math.noise(tt, 0.3) * shakeA * 0.35, math.noise(0.7, tt) * shakeA * 0.35, 0)
			* CFrame.Angles(0, 0, math.noise(tt, 2.2) * shakeA * 0.02)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = camCF * sh
		camera.FieldOfView = fov

		local lf, rf = char.LeftFoot, char.RightFoot
		table.insert(log, { t = sceneT, ct = clipT, ph = phase, lf = lf.Position, rf = rf.Position, b = ball.Position, cam = camera.CFrame, torso = char.LowerTorso.Position })

		if phase == "finish" and sceneT > hitAt + 1.9 then
			done = true
		end
	end)

	while not done do
		task.wait()
	end
	do -- телеметрия наружу (execute_luau не видит _G скрипта)
		local rows = {}
		for _, e in ipairs(log) do
			table.insert(rows, string.format("%.4f,%.4f,%s,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f", e.t, e.ct, e.ph,
				e.lf.X, e.lf.Y, e.lf.Z, e.rf.X, e.rf.Y, e.rf.Z, e.b.X, e.b.Y, e.b.Z, e.torso.X, e.torso.Y, e.torso.Z))
		end
		local sv = player:FindFirstChild("V24Log") or Instance.new("StringValue")
		sv.Name = "V24Log"
		sv.Value = string.format("contactDist=%s;surface=%s\n", tostring(log.contactDist), tostring(log.contactSurface)) .. table.concat(rows, "\n")
		sv.Parent = player
	end
	tween(fade, 0.2, { BackgroundTransparency = 0 })
	task.wait(0.22)
	restoreAll()
	tween(fade, 0.25, { BackgroundTransparency = 1 })
	tween(top, 0.25, { Size = UDim2.fromScale(1, 0) })
	tween(bot, 0.25, { Size = UDim2.fromScale(1, 0) })
	task.wait(0.3)
	gui:Destroy()
	cleanup = nil
	running = false
end

player:GetAttributeChangedSignal("V24_CINE"):Connect(function()
	if player:GetAttribute("V24_CINE") then
		player:SetAttribute("V24_CINE", false)
		local ok, err = pcall(run)
		if not ok then
			warn("[V24Cine] " .. tostring(err))
			if cleanup then
				pcall(cleanup)
			end
			pcall(function()
				gui:Destroy()
			end)
			cleanup = nil
			running = false
		end
	end
end)

-- запуск с клавиатуры для просмотра: F8
game:GetService("UserInputService").InputBegan:Connect(function(input, gp)
	if not gp and input.KeyCode == Enum.KeyCode.F8 and not running then
		player:SetAttribute("V24_CINE", true)
	end
end)
