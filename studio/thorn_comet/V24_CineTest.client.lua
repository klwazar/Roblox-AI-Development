--!nonstrict
-- V24 CINE TEST — одна тестовая кинематографичная сцена «удар с разворота» (Thorn Comet).
-- Отдельный LocalScript: НЕ трогает AbilityTest / v23. Запуск: LocalPlayer:SetAttribute("V24_CINE", true)
-- Клипы: ReplicatedStorage.BXAnimsV24 (V_Run_TurnKick), ReplicatedStorage.BXAnims (MX_Sprint).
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
local TEX_RING = "rbxassetid://72120424144420"
local SND = {
	SubBoom = "rbxassetid://1837830050", Impact = "rbxassetid://9125484367", Whoosh = "rbxassetid://9125518335",
	ElecWhoosh = "rbxassetid://9125517981", Zap = "rbxassetid://9114277757", Riser = "rbxassetid://9043343295",
	Crash = "rbxassetid://9120369181", RockSmash = "rbxassetid://9125869505",
}
-- часы сцены: стоят на стоп-кадре V24_FREEZE (чтобы 3D-волны и орбиты попадали в снимок)
local frozenAt, frozenAcc = nil, 0
local function now()
	return (frozenAt or os.clock()) - frozenAcc
end
-- удаление по часам сцены (на стоп-кадре эффекты не исчезают)
local function sDebris(o, t)
	task.spawn(function()
		local t0 = now()
		while now() - t0 < t do
			game:GetService("RunService").Heartbeat:Wait()
		end
		pcall(function() o:Destroy() end)
	end)
end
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
local PETALS = cs(0, Color3.fromRGB(255, 190, 222), 0.45, Color3.fromRGB(246, 128, 192), 1, Color3.fromRGB(196, 104, 232))
local TEX_STAR = "rbxassetid://88913952889650"
local TEX_WHIP = "rbxassetid://107678283549747"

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
		sDebris(s, 6)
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
		sDebris(seg, life + 0.05)
		prev = p
	end
end
local function ring(cf, size, life, col, thick)
	local r = part({ Shape = Enum.PartType.Cylinder, Color = col or SKY, Size = Vector3.new(thick or 0.15, 0.5, 0.5), CFrame = cf, Transparency = 0.05 })
	tween(r, life, { Size = Vector3.new(thick or 0.15, size, size), Transparency = 1 }, Enum.EasingStyle.Quart)
	sDebris(r, life + 0.05)
end
local function flash(pos, size, life, col)
	local p = part({ Shape = Enum.PartType.Ball, Color = col or SKY, Size = Vector3.new(0.2, 0.2, 0.2), CFrame = CFrame.new(pos) })
	local L = Instance.new("PointLight")
	L.Color, L.Range, L.Brightness = VIOLET, 16, 5
	L.Parent = p
	tween(p, life * 0.4, { Size = Vector3.new(size, size, size) })
	task.delay(life * 0.4, function()
		tween(p, life * 0.6, { Size = Vector3.new(0.1, 0.1, 0.1), Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(L, life * 0.6, { Brightness = 0 })
	end)
	sDebris(p, life + 0.05)
end
local function shockRing(pos, dir, size, life, col, z)
	local a = Instance.new("Attachment")
	a.Parent = workspace.Terrain
	a.WorldCFrame = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(-math.pi / 2, 0, 0)
	local e = emitter(a, {
		Texture = TEX_RING, Color = ColorSequence.new(col), Size = ns(0, size * 0.08, 1, size), Transparency = ns(0, 0, 0.55, 0.25, 1, 1),
		Lifetime = NumberRange.new(life), Speed = NumberRange.new(0.01), SpreadAngle = Vector2.new(0, 0),
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular, EmissionDirection = Enum.NormalId.Top, Rate = 0, ZOffset = z or 0.5,
	})
	e:Emit(1)
	sDebris(a, life + 0.3)
end
local function titleCard(parentGui)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.AnchorPoint = Vector2.new(0, 1)
	f.Position = UDim2.fromScale(0.06, 0.86)
	f.Size = UDim2.fromScale(0.5, 0.16)
	f.Parent = parentGui
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 0.7)
	t.Text = "EVENT HORIZON"
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextTransparency = 1
	t.Parent = f
	local g = Instance.new("UIGradient")
	g.Color = cs(0, Color3.fromRGB(240, 245, 255), 0.55, Color3.fromRGB(190, 150, 255), 1, Color3.fromRGB(160, 60, 255))
	g.Parent = t
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(12, 20, 70)
	st.Thickness = 3
	st.Transparency = 1
	st.Parent = t
	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromScale(0.005, 0.72)
	sub.Size = UDim2.fromScale(0.6, 0.26)
	sub.Text = "THORN COMET"
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextColor3 = Color3.fromRGB(255, 140, 210)
	sub.TextTransparency = 1
	sub.Parent = f
	local p0 = f.Position
	f.Position = p0 + UDim2.fromScale(-0.03, 0)
	TweenService:Create(f, TweenInfo.new(0.45, Enum.EasingStyle.Quart), { Position = p0 }):Play()
	TweenService:Create(t, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
	TweenService:Create(st, TweenInfo.new(0.3), { Transparency = 0 }):Play()
	task.delay(0.15, function()
		TweenService:Create(sub, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
	end)
end
local function burst(pos, n, speed, life, tex, col, size)
	local a = attachAt(pos)
	local e = emitter(a, {
		Texture = tex, Color = col, Size = size or ns(0, 0.25, 0.4, 0.8, 1, 0.1), Transparency = ns(0, 0, 0.8, 0.2, 1, 1),
		Lifetime = NumberRange.new(life * 0.6, life), Speed = NumberRange.new(speed * 0.5, speed), SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(-360, 360), RotSpeed = NumberRange.new(-300, 300), Drag = 3, Rate = 0,
	})
	e:Emit(n)
	sDebris(a, life + 0.3)
	return e
end

-- лепестки: розовые, почти не светятся (не белые пятна), «кувыркаются» за счёт Squash
local PETAL_SQUASH = ns(0, 0, 0.2, 0.75, 0.45, -0.1, 0.7, -0.75, 1, 0.2)
local function petalProps(p)
	p.Texture = TEX_PETAL
	p.Color = PETALS
	p.LightEmission, p.LightInfluence, p.Brightness = 0.15, 0.6, 1.5
	p.Squash = PETAL_SQUASH
	p.Rotation = p.Rotation or NumberRange.new(-180, 180)
	p.RotSpeed = p.RotSpeed or NumberRange.new(-160, 160)
	p.Size = p.Size or ns(0, 0.12, 0.15, 0.22, 0.8, 0.2, 1, 0.05)
	p.Transparency = p.Transparency or ns(0, 0.05, 0.8, 0.2, 1, 1)
	return p
end
local function petalBurst(pos, n, speed, life, dir, spread)
	local a = attachAt(pos)
	if dir then
		a.WorldCFrame = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	local e = emitter(a, petalProps({
		Lifetime = NumberRange.new(life * 0.6, life), Speed = NumberRange.new(speed * 0.4, speed),
		SpreadAngle = Vector2.new(spread or 180, spread or 180), Drag = 2.5, Acceleration = Vector3.new(0, -2.5, 0), Rate = 0,
		EmissionDirection = Enum.NormalId.Top,
	}))
	e:Emit(n)
	sDebris(a, life + 0.3)
	return e
end
-- короткая искра-звезда вместо светящегося шара
local function glint(pos, size, life)
	local a = attachAt(pos)
	local e = emitter(a, {
		Texture = TEX_STAR, Color = cs(0, Color3.fromRGB(235, 215, 255), 1, VIOLET), Size = ns(0, size, 1, size * 0.2), Transparency = ns(0, 0.2, 1, 1),
		Lifetime = NumberRange.new(life or 0.12), Speed = NumberRange.new(0), Rotation = NumberRange.new(0, 45), Brightness = 1, LightEmission = 0.8,
		Rate = 0, ZOffset = 1,
	})
	e:Emit(1)
	sDebris(a, (life or 0.12) + 0.3)
end
-- 3D-меши из ReplicatedStorage.VFX3D (свои, из Blender): тонированная SurfaceAppearance, умеренная эмиссия
local function meshFx(model, partName, cf, s0, s1, life, col, emis)
	local lib = RS:FindFirstChild("VFX3D")
	local src = lib and lib:FindFirstChild(model)
	src = src and src:FindFirstChild(partName)
	if not src then
		return
	end
	local p = src:Clone()
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	local sa = p:FindFirstChildOfClass("SurfaceAppearance")
	if sa then
		sa.Color, sa.EmissiveTint, sa.EmissiveStrength = col, col, emis or 1.5
	end
	p.Color = col
	local base, bt = p.Size, p.Transparency
	p.Parent = fxRoot
	task.spawn(function()
		local t0 = now()
		while p.Parent do
			local a = math.clamp((now() - t0) / life, 0, 1)
			local e = 1 - (1 - a) ^ 3
			p.Size = base * (s0 + (s1 - s0) * e)
			p.CFrame = (typeof(cf) == "function" and cf() or cf) * CFrame.Angles(0, e * 0.8, 0)
			p.Transparency = bt + (1 - bt) * (a ^ 1.6)
			if a >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		p:Destroy()
	end)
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
	sDebris(tl, 0.9)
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
	bTrail.Texture = TEX_WHIP
	bTrail.Color = cs(0, WHITE, 0.2, BLUE, 0.7, VIOLET, 1, NAVY)
	bTrail.LightEmission, bTrail.LightInfluence, bTrail.Brightness = 1, 0, 2
	bTrail.Lifetime = 0.35
	bTrail.WidthScale = ns(0, 1.3, 1, 0.1)
	bTrail.Transparency = ns(0, 0.1, 0.6, 0.5, 1, 1)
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
	local bPetals = emitter(bCenter, petalProps({
		Lifetime = NumberRange.new(0.6, 1.0), Speed = NumberRange.new(0.5, 1.5), SpreadAngle = Vector2.new(180, 180), Rate = 0, Drag = 1.5,
	}))

	local rLeg, rFoot = char:FindFirstChild("RightLowerLeg"), char:FindFirstChild("RightFoot")
	local legA = Instance.new("Attachment")
	legA.Parent = rLeg
	local legAura = emitter(legA, {
		Texture = TEX_GLOW, Color = ENERGY, Size = ns(0, 0.6, 0.5, 0.9, 1, 0.2), Transparency = ns(0, 0.55, 0.6, 0.75, 1, 1),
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
	footTrail.Texture = TEX_WHIP -- аккуратный сине-фиолетовый шлейф: тонкое ядро, мягкий хвост
	footTrail.Color = cs(0, SKY, 0.25, BLUE, 0.7, VIOLET, 1, NAVY)
	footTrail.LightEmission, footTrail.LightInfluence, footTrail.Brightness = 1, 0, 1.4
	footTrail.Lifetime = 0.26
	footTrail.WidthScale = ns(0, 1, 1, 0.05)
	footTrail.Transparency = ns(0, 0.15, 0.5, 0.45, 1, 1)
	footTrail.Enabled = false
	footTrail.Parent = rFoot
	local swirlA = Instance.new("Attachment")
	swirlA.Parent = char:FindFirstChild("LowerTorso")
	local swirl = emitter(swirlA, petalProps({
		Lifetime = NumberRange.new(0.8, 1.2), Speed = NumberRange.new(1.5, 3), SpreadAngle = Vector2.new(180, 30), Rate = 0, Drag = 2,
		Shape = Enum.ParticleEmitterShape.Disc, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		Acceleration = Vector3.new(0, 1.0, 0),
	}))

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
	local ours = {}
	for _, o in ipairs({ legA, fA0, fA1, footTrail, swirlA }) do
		ours[o] = true
	end
	local hiddenFx, hiddenParts = {}, {}
	local BODY = { HumanoidRootPart = true, Head = true, UpperTorso = true, LowerTorso = true, LeftUpperArm = true, LeftLowerArm = true,
		LeftHand = true, RightUpperArm = true, RightLowerArm = true, RightHand = true, LeftUpperLeg = true, LeftLowerLeg = true,
		LeftFoot = true, RightUpperLeg = true, RightLowerLeg = true, RightFoot = true }
	local function auraRoots()
		local roots = { char }
		local af = workspace:FindFirstChild("AuraVFX")
		if af then -- экипированная аура живёт в workspace.AuraVFX.AuraVFX_<имя> (напр. Ember Fist: оранжевые браслеты на руках)
			for _, c in ipairs(af:GetChildren()) do
				if string.find(c.Name, player.Name, 1, true) then
					table.insert(roots, c)
				end
			end
		end
		return roots
	end
	local function hideAura() -- только палитра Thorn Comet: эффекты экипированной ауры и светящиеся аксессуары скрыты на время сцены
		for ri, root in ipairs(auraRoots()) do
		for _, d in ipairs(root:GetDescendants()) do
			if not ours[d] and not ours[d.Parent] then
				if (d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Fire") or d:IsA("Sparkles") or d:IsA("Smoke")
					or d:IsA("Light") or d:IsA("Highlight")) and d.Enabled then
					d.Enabled = false
					table.insert(hiddenFx, d)
				elseif d:IsA("BasePart") and not BODY[d.Name] and d.LocalTransparencyModifier < 1
					and (ri > 1 or d.Material == Enum.Material.Neon or d.Material == Enum.Material.ForceField or d.Transparency > 0.3) then
					d.LocalTransparencyModifier = 1
					table.insert(hiddenParts, d)
				end
			end
		end
		end
	end
	hideAura()
	local lastHideTick = -1
	-- ФИРМЕННАЯ ФОРМА THORN COMET: две тонкие терновые орбиты вокруг мяча (кольцо из изогнутых Beam + шипы розы),
	-- при накачке сжимаются и ускоряются, шипы вырастают; в контакте орбиты разлетаются наружу и гаснут
	local orbits = {}
	local function makeOrbits()
		local specs = {
			{ tilt = CFrame.Angles(math.rad(68), 0, math.rad(18)), sgn = 1, col = cs(0, VIOLET, 0.5, PINK, 1, VIOLET) },
			{ tilt = CFrame.Angles(math.rad(-48), math.rad(55), 0), sgn = -1, col = cs(0, BLUE, 0.5, VIOLET, 1, BLUE) },
		}
		for i, spec in ipairs(specs) do
			local hub = Instance.new("Part")
			hub.Anchored, hub.CanCollide, hub.CanQuery, hub.CanTouch, hub.CastShadow = true, false, false, false, false
			hub.Transparency = 1
			hub.Size = Vector3.new(0.1, 0.1, 0.1)
			hub.Parent = fxRoot
			local atts, beams, thorns = {}, {}, {}
			for q = 1, 4 do
				local a = Instance.new("Attachment")
				a.Parent = hub
				atts[q] = a
			end
			for q = 1, 4 do
				local b = Instance.new("Beam")
				b.Attachment0, b.Attachment1 = atts[q], atts[q % 4 + 1]
				b.Texture = TEX_WHIP
				b.TextureMode = Enum.TextureMode.Stretch
				b.Color = spec.col
				b.LightEmission, b.LightInfluence, b.Brightness = 1, 0, 3
				b.Width0, b.Width1 = 0.13, 0.13
				b.FaceCamera = true
				b.Segments = 12
				b.Parent = hub
				beams[q] = b
			end
			for q = 1, 7 do
				local w = Instance.new("WedgePart")
				w.Anchored, w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = true, false, false, false, false
				w.Material = Enum.Material.Neon
				w.Color = (q % 2 == 0) and Color3.fromRGB(120, 55, 220) or Color3.fromRGB(205, 95, 200)
				w.Parent = fxRoot
				thorns[q] = w
			end
			orbits[i] = { hub = hub, atts = atts, beams = beams, thorns = thorns, tilt = spec.tilt, sgn = spec.sgn, ph = i * 1.7 }
		end
	end
	local function placeOrbit(o, center, rad, spin, ts, alpha)
		local cf = CFrame.new(center) * o.tilt * CFrame.Angles(0, spin, 0)
		o.hub.CFrame = cf
		for q, a in ipairs(o.atts) do
			local th = (q - 1) * math.pi / 2
			a.CFrame = CFrame.fromMatrix(Vector3.new(math.cos(th) * rad, 0, math.sin(th) * rad), Vector3.new(-math.sin(th), 0, math.cos(th)), Vector3.yAxis)
		end
		for _, b in ipairs(o.beams) do
			b.CurveSize0, b.CurveSize1 = rad * 0.5523, rad * 0.5523 -- Безье: P2 = A1 − Axis·CurveSize1 → четверть окружности
			b.Transparency = NumberSequence.new(alpha)
		end
		for q, w in ipairs(o.thorns) do
			local th = (q - 1) / #o.thorns * math.pi * 2 + 0.35
			local rr = Vector3.new(math.cos(th), 0, math.sin(th))
			local sz = Vector3.new(0.05, 0.3 * ts, 0.2 * ts)
			w.Size = sz
			w.Transparency = alpha
			w.CFrame = cf * CFrame.fromMatrix(rr * (rad + sz.Y * 0.45), Vector3.yAxis, rr)
		end
	end
	local function killOrbits()
		for _, o in ipairs(orbits) do
			pcall(function() o.hub:Destroy() end)
			for _, w in ipairs(o.thorns) do
				pcall(function() w:Destroy() end)
			end
		end
		table.clear(orbits)
	end
	local function releaseOrbits()
		for _, o in ipairs(orbits) do
			o.rel = now()
		end
		task.delay(0.25, killOrbits)
	end
	-- спираль энергии на бьющей ноге: два тонких Trail на аттачментах, бегущих по винтовой вокруг голени
	local spiral, spT = {}, 0
	for i = 1, 2 do
		local a0 = Instance.new("Attachment")
		a0.Parent = rLeg
		local a1 = Instance.new("Attachment")
		a1.Parent = rLeg
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Texture = TEX_WHIP
		tr.Color = (i == 1) and cs(0, SKY, 0.4, BLUE, 1, VIOLET) or cs(0, PINK, 0.4, VIOLET, 1, NAVY)
		tr.LightEmission, tr.LightInfluence, tr.Brightness = 1, 0, 1.5
		tr.Lifetime = 0.18
		tr.MinLength = 0.02
		tr.WidthScale = ns(0, 1, 1, 0.2)
		tr.Transparency = ns(0, 0.1, 1, 1)
		tr.Enabled = false
		tr.Parent = rLeg
		spiral[i] = { a0 = a0, a1 = a1, tr = tr, ph = (i - 1) * math.pi }
		ours[a0], ours[a1], ours[tr] = true, true, true
	end
	local function updateSpiral(dt)
		spT += dt
		for _, s in ipairs(spiral) do
			local ang = spT * 15 + s.ph
			local y = math.sin(spT * 3.4 + s.ph * 0.5) * 0.8
			local p = Vector3.new(math.cos(ang) * 0.5, y, math.sin(ang) * 0.5)
			s.a0.Position = p
			s.a1.Position = p + Vector3.new(0, 0.11, 0)
		end
	end
	local ballIn = Instance.new("Attachment")
	ballIn.Parent = workspace.Terrain
	local inward = emitter(ballIn, {
		Texture = TEX_STREAK, Color = cs(0, VIOLET, 0.6, BLUE, 1, WHITE), Size = ns(0, 0.5, 1, 0.05), Transparency = ns(0, 0.6, 0.4, 0.1, 1, 1),
		Lifetime = NumberRange.new(0.25, 0.35), Speed = NumberRange.new(6, 9), Rate = 0,
		Shape = Enum.ParticleEmitterShape.Sphere, ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
	})
	local legInA = Instance.new("Attachment")
	legInA.Parent = char:FindFirstChild("RightUpperLeg")
	local legIn = emitter(legInA, {
		Texture = TEX_GLOW, Color = cs(0, NAVY, 0.5, VIOLET, 1, WHITE), Size = ns(0, 1.2, 1, 0.2), Transparency = ns(0, 0.5, 0.5, 0.35, 1, 1),
		Lifetime = NumberRange.new(0.2, 0.3), Speed = NumberRange.new(3, 5), Rate = 0,
		Shape = Enum.ParticleEmitterShape.Sphere, ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
	})
	local fallA = Instance.new("Attachment")
	fallA.Parent = char:FindFirstChild("Head")
	fallA.Position = Vector3.new(0, 3, 0)
	local fall = emitter(fallA, petalProps({
		Lifetime = NumberRange.new(2.2, 3), Speed = NumberRange.new(0.4, 1), Rate = 0, Drag = 1,
		RotSpeed = NumberRange.new(-90, 90), Acceleration = Vector3.new(0.4, -1.1, 0),
		Shape = Enum.ParticleEmitterShape.Disc, EmissionDirection = Enum.NormalId.Bottom,
		Size = ns(0, 0.14, 0.5, 0.22, 1, 0.12), Transparency = ns(0, 0.6, 0.15, 0.1, 0.85, 0.25, 1, 1),
	}))
	fall.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	ours[legInA], ours[fallA] = true, true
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
		for _, d in ipairs(hiddenFx) do
			pcall(function() d.Enabled = true end)
		end
		for _, d in ipairs(hiddenParts) do
			pcall(function() d.LocalTransparencyModifier = 0 end)
		end
		killOrbits()
		for _, o in ipairs({ ballIn, legInA, fallA }) do
			pcall(function() o:Destroy() end)
		end
		for _, s in ipairs(spiral) do
			for _, o in ipairs({ s.tr, s.a0, s.a1 }) do
				pcall(function() o:Destroy() end)
			end
		end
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
	local contactAt, hitAt, finishAt = nil, nil, nil
	local hitClock, landed, kickCam = nil, false, nil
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
	local R = math.rad
	local FIN = { -- Motor6D.Transform: +rx бедра = нога вперёд, -rx колена = сгиб, -rx талии = наклон вперёд
		Root = CFrame.Angles(0, R(-12), 0),
		Waist = CFrame.Angles(R(-12), R(10), 0),
		Neck = CFrame.Angles(R(-6), R(4), 0),
		RH = CFrame.Angles(R(40), 0, R(4)), RK = CFrame.Angles(R(-55), 0, 0), RA = CFrame.Angles(R(15), 0, 0),
		LH = CFrame.Angles(R(-20), 0, R(-6)), LK = CFrame.Angles(R(-15), 0, 0), LA = CFrame.Angles(R(30), 0, 0),
		RS = CFrame.Angles(R(-10), 0, R(14)), RE = CFrame.Angles(R(12), 0, 0), RW = CFrame.identity,
		LS = CFrame.Angles(R(-14), 0, R(-16)), LE = CFrame.Angles(R(16), 0, 0), LW = CFrame.identity,
	}
	local hrpWant = nil -- HRP двигаем в том же шаге симуляции, что и позу (иначе кадр-рывок на стыке)
	local function setPose(p)
		lastPoseTbl = p
		for k, m in pairs(motors) do
			if m and p[k] then
				m.Transform = p[k]
			end
		end
	end
	-- AbilityTest пишет Motor6D.Transform в Stepped; наша поза пишется ПОСЛЕ него (подключение позже)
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
		if hitClock and now() - hitClock < 0.07 then -- короткий hitstop на попадании
			return 0.03
		end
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
		local hp = hrp.Position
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
		elseif phase == "kick" then
			local k = math.clamp((clipT - SLOW_FROM) / (CONTACT_CLIP - SLOW_FROM), 0, 1)
			k = k * k * (3 - 2 * k)
			-- сбоку от бьющей ноги, чуть спереди; медленный наезд к стопе и мячу на замедлении
			local c = KP(7.0 - 1.3 * k, -1.55 - 0.25 * k, -1.6 + 0.6 * k)
			return CFrame.lookAt(c, KP(-0.1, -1.6 - 0.2 * k, 1.1 - 0.5 * k)), 50 - 8 * k
		elseif phase == "flight" or (phase == "hit" and hitClock and now() - hitClock < 0.09) then
			-- без склейки: камера удара плавно разворачивается и садится на хвост мячу
			local bp = ball.Position
			local a = math.clamp((sceneT - (ballT0 or sceneT)) / FLIGHT, 0, 1)
			local e = a * a * (3 - 2 * a)
			local from = kickCam or camCF
			local to = bp - look * 4.4 + right * 1.5 + up * 0.85
			local arc = math.sin(math.pi * e)
			local c = from.Position:Lerp(to, e) + right * (2.2 * arc) + up * (1.1 * arc) -- дуга вокруг ноги, а не сквозь неё
			local aim = (from.Position + from.LookVector * 6):Lerp(bp + look * 2.5, math.min(1, e * 1.6))
			return CFrame.lookAt(c, aim), 42 + 12 * e
		elseif phase == "hit" then
			-- средний план сбоку соперника, камера едет за ним и чуть отъезжает (не резкий общий план)
			local mid = dPos:Lerp(dRoot.Position, 0.55)
			local h = math.clamp(now() - (hitClock or now()), 0, 1)
			local c = mid + right * (5.8 + 1.4 * h) - look * (2.4 - 0.6 * h) + up * (0.9 + 0.3 * h)
			return CFrame.lookAt(c, mid + up * 0.2), 48 + 4 * h
		else
			local body = char.LowerTorso.Position
			local f = math.clamp((sceneT - (finishAt or sceneT)) / 2.6, 0, 1)
			f = 1 - (1 - f) ^ 2
			-- финальный кадр: низко со стороны бьющей ноги, 3/4 со спины; герой в завершающей позе на переднем плане,
			-- поверженный соперник вдали; медленный наезд (руки не в фокусе — в кадре силуэт ног и путь мяча)
			local c = body - look * (10.5 - 1.6 * f) + right * (6.8 - 0.9 * f) + up * (-0.4 + 0.1 * f)
			c = Vector3.new(c.X, math.max(c.Y, gy + 0.9), c.Z)
			return CFrame.lookAt(c, body + look * 7 + up * (0.1 - 0.1 * f)), 42 - 4 * f
		end
	end

	local lastPhaseCam = nil
	RunService:BindToRenderStep("V24Cine", Enum.RenderPriority.Last.Value, function(dt)
		if done then
			return
		end
		player:SetAttribute("V24_PH", string.format("%s %.3f", phase, sceneT)) -- отладка: текущая фаза
		local fz = player:GetAttribute("V24_FREEZE") -- отладка: стоп-кадр сцены в момент t (для снимков)
		if fz and sceneT >= fz then
			if not frozenAt then
				frozenAt = os.clock()
			end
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
		if frozenAt then
			frozenAcc += os.clock() - frozenAt
			frozenAt = nil
		end
		dt = math.min(dt, 1 / 20)
		local scale = scaleNow()
		for _, e in ipairs(emitters) do
			if e.Parent then
				e.TimeScale = math.max(scale, 0.05)
			end
		end
		sceneT += dt * (phase == "kick" and 1 or scale)
		if math.floor(sceneT * 4) ~= lastHideTick then
			lastHideTick = math.floor(sceneT * 4)
			hideAura()
		end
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
				makeOrbits()
				for _, s in ipairs(spiral) do
					s.tr.Enabled = true
				end
				sound("ElecWhoosh", 0.7, 1.1)
				sound("Riser", 0.4, 1.15)
			end
		end
		if phase ~= "sprint" then
			clipT = math.min(clipT + dt * scale, kickLen)
			local pose = sampleClip(kickKeys, clipT)
			if hitAt and sceneT > hitAt + 0.3 then -- завершающая стойка ульты: широкий выпад, бьющая нога впереди, корпус низко
				local s = math.clamp((sceneT - hitAt - 0.3) / 0.45, 0, 1)
				s = s * s * (3 - 2 * s)
				local br = math.sin(sceneT * 2.2) * 0.03
				for j, fcf in pairs(FIN) do
					local base = pose[j] or CFrame.identity
					local want = (j == "Root") and (base * CFrame.new(0, -0.27 + br, 0) * fcf) or fcf
					pose[j] = base:Lerp(want, s)
				end
			end
			setPose(pose)
		end
		if phase == "kick" and not contactAt then -- накачка: орбиты сжимаются к мячу, энергия втягивается в мяч и в ногу
			local k = math.clamp(clipT / CONTACT_CLIP, 0, 1)
			local bp = ball.Position
			ballIn.WorldPosition = bp
			inward.Rate = 20 + 60 * k
			legIn.Rate = 10 + 40 * k
			legAura.Rate = 15 + 35 * k
		end
		if #orbits > 0 then
			local k = math.clamp(clipT / CONTACT_CLIP, 0, 1)
			for _, o in ipairs(orbits) do
				local rad, alpha, ts
				if o.rel then
					local r = math.clamp((now() - o.rel) / 0.22, 0, 1)
					rad, alpha, ts = 0.95 + 3.0 * (1 - (1 - r) ^ 2), 0.1 + 0.9 * r, 1.2 - 0.5 * r
				else
					rad, alpha, ts = 2.1 - 1.15 * k, 0.45 - 0.35 * k, 0.45 + 0.75 * k
				end
				placeOrbit(o, ball.Position, rad, o.ph + o.sgn * sceneT * (2.5 + 6 * k), ts, alpha)
			end
		end
		updateSpiral(dt * math.max(scale, 0.35))
		if finishAt and sceneT > finishAt + 1.0 then
			legAura.Rate, legStreak.Rate = 0, 0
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
			-- контакт без белого шара: искра чуть впереди мяча (стопа и мяч видны), тонкая волна вдоль удара,
			-- кольцо по земле, терновые орбиты разлетаются, немного лепестков и тонких молний
			glint(ball.Position + look * 0.7, 1.3, 0.1)
			meshFx("VFX_Shock", "Shock_Wind", CFrame.lookAt(cp + look * 0.5, cp + look * 2) * CFrame.Angles(-math.pi / 2, 0, 0), 0.15, 0.6, 0.3, BLUE, 1.2)
			shockRing(cp + look * 0.4, look, 5.5, 0.3, VIOLET)
			meshFx("VFX_Shock", "Shock_Flat", CFrame.new(cp.X, gy + 0.06, cp.Z), 0.12, 0.95, 0.42, PINK, 1.1)
			releaseOrbits()
			inward.Rate, legIn.Rate = 0, 0
			burst(cp, 18, 18, 0.22, TEX_STREAK, ENERGY, ns(0, 0.6, 1, 0.05)).Orientation = Enum.ParticleOrientation.VelocityParallel
			petalBurst(cp, 16, 7, 1.1, look, 80)
			for i = 1, 3 do
				local d = (look * 0.8 + Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5)).Unit
				bolt(cp, cp + d * (1.6 + math.random() * 1.4), 0.045, 0.18, i % 2 == 0 and VIOLET or SKY)
			end
			impactText()
			sound("SubBoom", 1.2, 0.85)
			sound("Impact", 1, 1.15)
			sound("Crash", 0.5, 1.3)
			shakeA = 1.0
		end
		if phase == "kick" and contactAt and sceneT >= contactAt + HITSTOP then
			phase = "flight"
			kickCam = camCF
			ballFrom = ball.Position
			ballT0 = sceneT
			task.delay(0.35, function()
				for _, s in ipairs(spiral) do
					s.tr.Enabled = false
				end
			end)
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
				hitClock = now()
				phase = "hit"
				bSpark.Rate, bPetals.Rate = 0, 0
				bTrail.Enabled = false
				-- локальный burst вместо светящегося силуэта: маленькая искра у груди, тонкая ударная волна СКВОЗЬ корпус,
				-- тонкие кольца, лепестки конусом назад, 4 тонкие молнии
				glint(chest - look * 0.7, 2.0, 0.1)
				meshFx("VFX_Shock", "Shock_Wind", function()
					return CFrame.lookAt(chest + look * 0.6, chest + look * 2) * CFrame.Angles(-math.pi / 2, 0, 0)
				end, 0.2, 0.85, 0.34, VIOLET, 1.3)
				shockRing(chest, look, 7, 0.32, VIOLET)
				shockRing(chest + look * 0.9, look, 4.5, 0.26, PINK, 0.6)
				petalBurst(chest + look * 0.3, 26, 9, 1.4, look, 70)
				burst(chest, 16, 20, 0.22, TEX_STREAK, ENERGY, ns(0, 0.7, 1, 0.05)).Orientation = Enum.ParticleOrientation.VelocityParallel
				for i = 1, 4 do
					local d = (look + Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5) * 1.2).Unit
					bolt(chest, chest + d * (1.8 + math.random() * 1.6), 0.04, 0.16, i % 2 == 0 and VIOLET or SKY)
				end
				sound("Impact", 1, 0.95)
				sound("RockSmash", 0.8, 1.1)
				sound("SubBoom", 1, 0.75)
				shakeA = 0.9
				local bounceFrom = chest
				local dropTo = (groundY(dPos - look * 4) + 0.625) - chest.Y
				task.spawn(function()
					local t0 = now()
					while now() - t0 < 0.7 and ball.Parent do
						local a2 = (now() - t0) / 0.7
						ball.CFrame = CFrame.new(bounceFrom - look * (4 * a2) + Vector3.new(0, 2.2 * math.sin(a2 * math.pi) + dropTo * a2, 0)) -- отскок и падение на землю
						RunService.Heartbeat:Wait()
					end
				end)
			end
		end
		if hitAt then
			-- реакция тела: 0.06 с соперника складывает вокруг мяча (корпус вперёд, руки вперёд, голова вниз),
			-- потом отлёт назад с разворотом, падение на спину и пыль/лепестки при приземлении
			local c = sceneT - hitAt
			local back, lift, tilt, yaw, fold
			if c < 0.06 then
				local q = c / 0.06
				back, lift, tilt, yaw, fold = 0.35 * q, 0, math.rad(-22) * q, 0, q
			else
				local a = math.clamp((c - 0.06) / 0.56, 0, 1)
				local e = 1 - (1 - a) ^ 2
				back = 0.35 + 6.0 * e
				lift = math.sin(a * math.pi) * 1.5
				tilt = math.rad(-22) + math.rad(102) * math.clamp(a * 1.25, 0, 1)
				yaw = math.rad(28) * e
				fold = math.max(0, 1 - (c - 0.06) / 0.2)
				if a >= 1 and not landed then
					landed = true
					local lp = dPos + look * 6.35
					lp = Vector3.new(lp.X, groundY(lp) + 0.08, lp.Z)
					meshFx("VFX_Shock", "Shock_Flat", CFrame.new(lp), 0.15, 0.9, 0.45, PINK, 1.0)
					petalBurst(lp + up * 0.3, 10, 4, 1.2, up, 60)
					sound("RockSmash", 0.5, 0.85)
					shakeA = math.max(shakeA, 0.45)
				end
			end
			local k2 = math.clamp(tilt / math.rad(80), 0, 1)
			local dg = groundY(dPos + look * back)
			local hgt = (dHome.Position.Y - groundY(dPos)) * (1 - k2) + 0.6 * k2
			local pos = Vector3.new(dPos.X, dg + hgt + lift, dPos.Z) + look * back
			dRoot.CFrame = CFrame.lookAt(pos, pos - look) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(tilt, 0, 0)
			local r = math.clamp((c - 0.06) / 0.3, 0, 1)
			if dMotors["Right Shoulder"] then
				dSet("Right Shoulder", CFrame.Angles(0, 0, math.rad(40) * fold + math.rad(110) * r))
				dSet("Left Shoulder", CFrame.Angles(0, 0, math.rad(-40) * fold + math.rad(-110) * r))
				dSet("Right Hip", CFrame.Angles(0, 0, math.rad(25) * fold + math.rad(35) * r))
				dSet("Left Hip", CFrame.Angles(0, 0, math.rad(-25) * fold + math.rad(-20) * r))
				dSet("Neck", CFrame.Angles(math.rad(-30) * fold + math.rad(30) * r, 0, 0))
			end
			if phase == "hit" and sceneT > hitAt + 1.0 then
				phase = "finish"
				finishAt = sceneT
				fall.Rate = 22
				legAura.Rate, legStreak.Rate = 25, 15
				sound("SubBoom", 0.5, 0.6)
				task.delay(0.6, function()
					if gui and gui.Parent then
						titleCard(gui)
					end
				end)
			end
		end

		local target, fov = shotCam()
		local key = phase .. ((phase == "sprint" and sceneT < 0.5) and "1" or "")
		if key == "hit" and hitClock and now() - hitClock < 0.09 then
			key = "flight"
		end
		if key == "flight" then
			lastPhaseCam = "flight" -- переход из кадра удара без склейки (цель сама стартует с kickCam)
		end
		if key ~= lastPhaseCam then
			camCF = target
			lastPhaseCam = key
		else
			camCF = camCF:Lerp(target, 1 - math.exp(-dt * 14))
		end
		shakeA *= math.exp(-dt * 10)
		local tt = now() * 40
		local sh = CFrame.new(math.noise(tt, 0.3) * shakeA * 0.35, math.noise(0.7, tt) * shakeA * 0.35, 0)
			* CFrame.Angles(0, 0, math.noise(tt, 2.2) * shakeA * 0.02)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = camCF * sh
		camera.FieldOfView = fov

		local lf, rf = char.LeftFoot, char.RightFoot
		table.insert(log, { t = sceneT, ct = clipT, ph = phase, lf = lf.Position, rf = rf.Position, b = ball.Position, cam = camera.CFrame, torso = char.LowerTorso.Position })

		if phase == "finish" and sceneT > finishAt + 2.6 then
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

