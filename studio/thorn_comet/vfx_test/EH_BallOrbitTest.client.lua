--!nonstrict
-- EH_BallOrbit — изолированный игровой тест модуля A (Event Horizon / Thorn Comet), Play. ART ITERATION 2.
-- НЕ трогает AbilityTest / BXAnims / v23 / V24CineTest. Ассеты те же (повторно не загружались):
-- ReplicatedStorage.EH_VFX.EH_BallOrbit (меши 3D Importer + текстуры), ReplicatedStorage.VFX3D.VFX_Shock.Shock_Wind (свой меш).
-- Никакого EditableMesh / HTTP.
-- Запуск в Play: кнопки внизу слева, или клавиши J — ракурс 3/4, K — сбоку, L — затемнённый свет вкл/выкл.
-- Хореография (кадры @30 fps):
--   1–24   сегменты вырастают по очереди, спокойное вращение
--   24–56  напряжение: вращение медленно разгоняется, лепестки идут за лозой
--   56–73  стягивание к мячу асимметрично (ArcB → Main → ArcA), резкий разгон, 2 импульса по жиле, свет внутри мяча растёт
--   74–78  контакт: hitstop (всё замирает на пике), короткая вспышка контура
--   78–100 выброс: дуги выстреливают по вектору полёта и рвутся, узкая рваная волна, мяч улетает с тонким шлейфом, лепестки следом
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local RS = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local FPS = 30
local F_CONTACT = 74
local F_HIT_END = 78 -- конец hitstop
local F_END = 100
local HOLD = 0.6
local P = function(x, y, z) -- Blender (x,y,z) -> Roblox (x,z,-y)
	return Vector3.new(x, z, -y)
end
local KICK_LOCAL = Vector3.new(-0.8, 0.1, -0.6).Unit -- направление полёта мяча в осях «сцены»: влево-вдаль (зеркально Blender, чтобы мяч не летел в камеру 3/4)
-- 3D Importer кладёт геометрию повёрнутой на 180° вокруг Y относительно осей Blender-экспорта (проверено в Studio)
local MESHFIX = CFrame.Angles(0, math.pi, 0)

local VIOLET = Color3.fromRGB(150, 60, 255)
local MAGENTA = Color3.fromRGB(255, 70, 190)
local NAVY = Color3.fromRGB(40, 60, 220)

local dark = false
local running = false

local function clamp01(x)
	return math.clamp(x, 0, 1)
end
local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end
local function easeIn(x, p)
	return clamp01(x) ^ (p or 2)
end
local function easeOut(x, p)
	return 1 - (1 - clamp01(x)) ^ (p or 3)
end

-- угол вращения рига: ω = w0 + w1·u^2.2 (u — разгон от кадра 40 к 73) → в начале спокойно, перед контактом резко
local SPIN = { Main = { 1.0, 21 }, ArcA = { -0.8, -17 }, ArcB = { 1.25, 25 } }
local function spinDeg(rig, f)
	local w0, w1 = SPIN[rig][1], SPIN[rig][2]
	f = math.min(f, F_CONTACT)
	local u = clamp01((f - 40) / 33)
	return w0 * f + w1 * 33 / 3.2 * u ^ 3.2
end
-- асимметричное стягивание: у каждой дуги свой момент и сила
local PULL = { ArcB = { 50, 69, 0.76 }, Main = { 55, 73, 0.8 }, ArcA = { 61, 73, 0.66 } }
local function rigScale(rig, f)
	local a, b, s = PULL[rig][1], PULL[rig][2], PULL[rig][3]
	local breath = 1 + 0.03 * math.sin(math.pi * clamp01((f - 24) / 30))
	return breath * (1 + (s - 1) * easeIn((f - a) / (b - a), 2.4))
end
local APPEAR = { Main = function(s) return 2 + 3 * (s - 1) end, ArcA = function(s) return 10 + 4 * (s - 1) end, ArcB = function(s) return 16 + 4 * (s - 1) end }
-- напряжение 0..1 (свет, контур, свечение жил)
local function tension(f)
	if f < F_CONTACT then
		return 0.15 + 0.25 * smooth((f - 20) / 36) + 0.6 * easeIn((f - 56) / 18, 2)
	elseif f < F_HIT_END then
		return 1.15
	end
	return 1.15 * (1 - easeOut((f - F_HIT_END) / 14, 2))
end
-- импульс по жиле: волна бежит по сегментам S1→S6 главной орбиты
local PULSES = { 58, 67 }
local function pulse(seg, f)
	local v = 0
	for _, f0 in ipairs(PULSES) do
		local d = f - (f0 + (seg - 1) * 1.3)
		v = math.max(v, math.exp(-(d * d) / 2.2))
	end
	return v
end

local function run(view)
	if running then
		return
	end
	running = true
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local tpl = RS:WaitForChild("EH_VFX"):WaitForChild("EH_BallOrbit")
	if not hrp then
		running = false
		return
	end
	local fx = Instance.new("Folder")
	fx.Name = "EH_BallOrbitTest_FX"
	fx.Parent = workspace
	local orbitModel = Instance.new("Model")
	orbitModel.Name = "Orbit"
	orbitModel.Parent = fx
	-- сцена: мяч в 6 стадах перед персонажем
	local fwd = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z).Unit
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char, fx }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local p0 = hrp.Position + fwd * 6
	local hit = workspace:Raycast(p0 + Vector3.new(0, 10, 0), Vector3.new(0, -40, 0), params)
	local ground = hit and hit.Position.Y or (hrp.Position.Y - 3)
	local center = Vector3.new(p0.X, ground + 0.625 + 0.4, p0.Z)
	local scene = CFrame.lookAt(center, center + fwd)
	local kick = scene:VectorToWorldSpace(KICK_LOCAL)

	local ball
	pcall(function()
		local SB = require(RS.Shared.FX.SoccerBall)
		local _, core = SB.build(1.25, fx)
		ball = core
	end)
	if not ball then
		ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(1.25, 1.25, 1.25)
		ball.Color = Color3.new(0.95, 0.95, 0.97)
		ball.Parent = fx
	end
	ball.Anchored = true
	ball.CFrame = CFrame.new(center)
	-- свет энергии внутри мяча: подсвечивает лозы изнутри и растёт с напряжением
	local lightAnchor = Instance.new("Part")
	lightAnchor.Name = "EH_Light"
	lightAnchor.Anchored, lightAnchor.CanCollide, lightAnchor.CanQuery, lightAnchor.CanTouch = true, false, false, false
	lightAnchor.Transparency, lightAnchor.Size = 1, Vector3.new(0.1, 0.1, 0.1)
	lightAnchor.CFrame = CFrame.new(center)
	lightAnchor.Parent = fx
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness, glow.Shadows = VIOLET, 5, 0, false
	glow.Parent = lightAnchor
	-- тонкий шлейф мяча (включается в выбросе)
	local ta0 = Instance.new("Attachment")
	ta0.Position = Vector3.new(0, 0.28, 0)
	ta0.Parent = ball
	local ta1 = Instance.new("Attachment")
	ta1.Position = Vector3.new(0, -0.28, 0)
	ta1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = ta0, ta1
	trail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, MAGENTA), ColorSequenceKeypoint.new(0.5, VIOLET), ColorSequenceKeypoint.new(1, NAVY) })
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.1) })
	trail.LightEmission, trail.LightInfluence, trail.Brightness = 1, 0, 1.6
	trail.Lifetime = 0.22
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = ball

	local rigBase = {
		Main = tpl:GetAttribute("Rig_Main"),
		ArcA = tpl:GetAttribute("Rig_ArcA"),
		ArcB = tpl:GetAttribute("Rig_ArcB"),
	}
	local segs = {}
	local petalSrc
	for _, src in ipairs(tpl:GetChildren()) do
		if src.Name == "EH_Petal" then
			petalSrc = src
		elseif src:IsA("MeshPart") then
			local c = src:Clone()
			c.Parent = orbitModel
			local s = {
				part = c, rig = src:GetAttribute("Rig"), seg = src:GetAttribute("Seg"), kind = src:GetAttribute("Kind"),
				off = src:GetAttribute("Offset"), size = src.Size, sa = c:FindFirstChildOfClass("SurfaceAppearance"), col = src.Color,
			}
			s.f0 = APPEAR[s.rig](s.seg)
			table.insert(segs, s)
		end
	end
	-- контур силуэта лозы: локальная фиолетово-маджента кромка, читается и днём, и в темноте; растёт с напряжением
	local hl = Instance.new("Highlight")
	hl.Adornee = orbitModel
	hl.FillTransparency = 1
	hl.OutlineColor = VIOLET
	hl.OutlineTransparency = 0.8
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = fx

	-- разлёт при выбросе: в основном по вектору полёта, немного радиально
	local rng = Random.new(11)
	local fly = {}
	for _, s in ipairs(segs) do
		local key = s.rig .. s.seg
		if not fly[key] then
			fly[key] = { k = rng:NextNumber(3.2, 5.0), r = rng:NextNumber(0.2, 0.5), up = rng:NextNumber(-0.1, 0.35),
				rot = Vector3.new(rng:NextNumber(-1.2, 1.2), rng:NextNumber(-1.6, 1.6), rng:NextNumber(-1.2, 1.2)),
				dur = rng:NextInteger(10, 15), delay = rng:NextNumber(0, 2.5) }
		end
		s.fly = fly[key]
	end
	-- лепестки: крупнее и разного размера, идут вслед за головой главной лозы, кувыркаются вокруг своих осей
	local petals = {}
	if petalSrc then
		for i = 1, 14 do
			local p = petalSrc:Clone()
			p.Color = Color3.fromRGB(255, 205, 230)
			p.Parent = fx
			local big = (i % 3 == 0) and rng:NextNumber(1.9, 2.4) or rng:NextNumber(1.1, 1.6)
			table.insert(petals, {
				part = p, size = petalSrc.Size * big, a = 2 * math.pi * i / 14 + rng:NextNumber(-0.25, 0.25),
				rad = 1.3 + rng:NextNumber(-0.05, 0.35), z = rng:NextNumber(-0.3, 0.3), fin = 8 + 3 * (i - 1) * 0.8,
				axis = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)).Unit, spin = rng:NextNumber(4, 9),
				vel = rng:NextNumber(3.0, 5.0), side = Vector3.new(rng:NextNumber(-0.8, 0.8), rng:NextNumber(0.2, 0.9), rng:NextNumber(-0.8, 0.8)),
				sway = rng:NextNumber(0, 6.28),
			})
		end
	end
	-- узкая рваная волна по вектору полёта (свой меш Shock_Wind из VFX3D)
	local wave
	pcall(function()
		local w = RS.VFX3D.VFX_Shock.Shock_Wind:Clone()
		w.Anchored, w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = true, false, false, false, false
		local sa = w:FindFirstChildOfClass("SurfaceAppearance")
		if sa then
			sa.Color, sa.EmissiveTint, sa.EmissiveStrength = VIOLET, MAGENTA, 2
		end
		w.Transparency = 1
		w.Parent = fx
		wave = { part = w, size = w.Size }
	end)

	local cc
	if dark then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Brightness, cc.Contrast, cc.Saturation = -0.32, 0.28, -0.15
		cc.TintColor = Color3.fromRGB(185, 190, 255) -- ночной сине-фиолетовый: проверка читаемости терна в тёмной сцене
		cc.Parent = Lighting
	end
	local oldType, oldCF, oldFov = camera.CameraType, camera.CFrame, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	-- ракурсы: 3/4 (как Blender-превью) и сбоку — перпендикулярно линии полёта мяча
	local camPos = view == "side" and scene:PointToWorldSpace(Vector3.new(3.6, 0.55, -4.8)) or scene:PointToWorldSpace(Vector3.new(2.9, 1.25, 3.9)) -- справа-сзади (как Blender-превью); мяч уходит влево-вдаль, не в камеру
	local camBase = CFrame.lookAt(camPos, center + kick * 0.2)

	local t0 = os.clock()
	local frames, tEnd = 0, F_END / FPS + HOLD
	local BIND = "EH_BallOrbitTest"
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function()
		frames += 1
		local fz = player:GetAttribute("EH_ORBIT_FREEZE") -- отладка: стоп-кадр на кадре N (для снимков)
		if fz and (os.clock() - t0) * FPS + 1 >= fz then
			t0 = os.clock() - (fz - 1) / FPS
		end
		local t = os.clock() - t0
		local f = math.min(1 + t * FPS, F_END)
		local ten = tension(f)
		-- кадр анимации орбит: в hitstop всё стоит на кадре контакта
		local fa = (f >= F_CONTACT and f < F_HIT_END) and F_CONTACT or f
		local rel = math.max(0, f - F_HIT_END) -- кадров после hitstop

		-- камера: лёгкий наезд с напряжением, короткая тряска в контакте
		local shake = (f >= F_CONTACT and f < F_HIT_END + 3) and (1 - (f - F_CONTACT) / 7) or 0
		local push = 0.12 * smooth((f - 30) / 44)
		local cf = camBase * CFrame.new(0, 0, -push * (camPos - center).Magnitude)
		if shake > 0 then
			cf = cf * CFrame.new(math.sin(f * 37) * 0.05 * shake, math.cos(f * 29) * 0.05 * shake, 0)
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = cf
		camera.FieldOfView = 46 - 5 * smooth((f - 40) / 34)

		-- мяч: до контакта едва вращается; после hitstop вылетает с шлейфом
		local bfly = rel > 0 and (9 * easeOut(rel / 22, 2.2)) or 0
		ball.CFrame = CFrame.new(center + kick * bfly) * CFrame.Angles(f * 0.01, f * 0.02 + rel * 0.5, 0)
		trail.Enabled = rel > 0 and rel < 18
		lightAnchor.CFrame = ball.CFrame
		glow.Brightness = (f < F_HIT_END and 0.3 + 1.7 * ten or 2.0 * (1 - easeOut(rel / 10, 2)))
		glow.Range = 3.2 + 1.8 * ten -- локально: мяч и лозы, без заливки окружения
		glow.Color = VIOLET:Lerp(MAGENTA, clamp01((ten - 0.5) * 1.6))
		hl.OutlineTransparency = 0.82 - 0.5 * clamp01(ten)
		hl.OutlineColor = VIOLET:Lerp(MAGENTA, clamp01((ten - 0.6) * 2))
		if f >= F_CONTACT and f < F_HIT_END then
			hl.OutlineTransparency = 0.15 -- пик: контур на миг вспыхивает
		end

		for _, s in ipairs(segs) do
			local rigCF = scene * rigBase[s.rig] * CFrame.Angles(0, math.rad(spinDeg(s.rig, fa)), 0)
			local rs = rigScale(s.rig, fa)
			-- стягивание с наклоном: каждая дуга чуть «заваливается» к мячу
			rigCF = rigCF * CFrame.Angles(math.rad(10) * easeIn((fa - PULL[s.rig][1]) / 18, 2), 0, 0)
			local g = 0
			if f < s.f0 then
				g = 0.001
			else
				g = (f < s.f0 + 4) and (0.001 + 1.06 * smooth((f - s.f0) / 4)) or (1.06 - 0.06 * smooth((f - s.f0 - 4) / 3))
			end
			local vis = true
			if rel > 0 then
				-- выброс: дуги выстреливают по вектору полёта и рвутся (ускорение с места, вращение, сжатие в ноль)
				local fl = s.fly
				local u = clamp01((rel - fl.delay) / fl.dur)
				local radial = (rigCF:PointToWorldSpace(s.off * rs) - center).Unit
				local wOff = kick * fl.k + radial * fl.r + Vector3.new(0, fl.up, 0)
				local move = easeOut(u, 2.6)
				g = (u < 0.15) and (1 + 0.15 * (u / 0.15)) or (1.15 * (1 - easeIn((u - 0.15) / 0.85, 1.6)))
				rigCF = CFrame.new(wOff * move) * rigCF * CFrame.Angles(fl.rot.X * move, fl.rot.Y * move, fl.rot.Z * move)
				vis = u < 1
			end
			local sc = rs * math.max(g, 0.001)
			s.part.Size = s.size * sc
			s.part.CFrame = rigCF * CFrame.new(s.off * sc) * MESHFIX
			s.part.Transparency = (g < 0.01 or not vis) and 1 or 0
			local pu = (s.rig == "Main") and pulse(s.seg, fa) or 0.6 * pulse(s.seg, fa - 2)
			if s.sa then
				-- тёмное ядро сохраняется (эмиссия только по маске жил); жилы ярче с напряжением и в импульсе
				s.sa.EmissiveStrength = 1.0 + 3.0 * clamp01(ten) + 3.5 * pu
			end
			if s.kind == "rim" then
				-- кромка ForceField: приглушена в спокойной фазе, разгорается в импульсе и к контакту
				local k = clamp01(0.35 + 0.45 * ten + 0.5 * pu)
				s.part.Color = Color3.new(0, 0, 0):Lerp(s.col, k)
			end
		end

		-- волна выброса: узкая, по вектору полёта, 8 кадров
		if wave then
			if rel > 0 and rel < 9 then
				local u = rel / 9
				local w = wave.part
				w.Size = wave.size * (0.12 + 0.3 * easeOut(u, 2)) * Vector3.new(1, 1.4, 1)
				w.CFrame = CFrame.lookAt(center + kick * (0.6 + 1.6 * u), center + kick * 3) * CFrame.Angles(-math.pi / 2, 0, 0)
				w.Transparency = 0.35 + 0.65 * easeIn(u, 1.3)
			else
				wave.part.Transparency = 1
			end
		end

		-- лепестки: идут за главной лозой (тот же поворот рига), появляются по очереди; в выбросе — по вектору полёта, порхая
		local mainCF = scene * rigBase.Main * CFrame.Angles(0, math.rad(spinDeg("Main", fa) * 0.85), 0)
		local mrs = rigScale("Main", fa)
		for _, p in ipairs(petals) do
			local pos = mainCF:PointToWorldSpace(P(math.cos(p.a) * p.rad * mrs, math.sin(p.a) * p.rad * mrs, p.z))
			local s = f < p.fin and 0.001 or smooth((f - p.fin) / 5)
			if rel > 0 then
				local tt = rel / 30
				pos += (kick * p.vel + p.side) * (1 - math.exp(-tt * 4)) / 4 * 3 + Vector3.new(math.sin(p.sway + tt * 9) * 0.15, -0.8 * tt * tt, 0)
				s = math.max(0.001, 1 - easeIn((rel - 12) / 10, 1.5))
			end
			p.part.Size = p.size * math.max(s, 0.001)
			p.part.CFrame = CFrame.new(pos) * CFrame.fromAxisAngle(p.axis, f / 30 * p.spin + p.a)
			p.part.Transparency = s < 0.01 and 1 or 0
		end

		if t >= tEnd then
			RunService:UnbindFromRenderStep(BIND)
			player:SetAttribute("EH_OrbitLastFPS", math.floor(frames / t + 0.5))
			fx:Destroy()
			if cc then
				cc:Destroy()
			end
			camera.CameraType, camera.CFrame, camera.FieldOfView = oldType, oldCF, oldFov
			running = false
		end
	end)
end

-- панель кнопок теста (внизу слева), чтобы не зависеть от клавиш
local safeRun
local darkBtn
local function setDark(v)
	dark = v
	player:SetAttribute("EH_OrbitDark", dark)
	if darkBtn then
		darkBtn.Text = dark and "Свет: тёмный (L)" or "Свет: дневной (L)"
	end
end
local function makePanel()
	local gui = Instance.new("ScreenGui")
	gui.Name = "EH_BallOrbitTestPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Position = UDim2.new(0, 16, 1, -16)
	frame.Size = UDim2.fromOffset(200, 156)
	frame.BackgroundColor3 = Color3.fromRGB(14, 12, 30)
	frame.BackgroundTransparency = 0.15
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
	local list = Instance.new("UIListLayout", frame)
	list.Padding = UDim.new(0, 6)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromOffset(184, 16)
	title.BackgroundTransparency = 1
	title.TextColor3 = Color3.fromRGB(200, 170, 255)
	title.Font = Enum.Font.Gotham
	title.TextSize = 12
	title.Text = "EH_BallOrbit — Art Iteration 2"
	title.Parent = frame
	local function btn(text, cb)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(184, 34)
		b.BackgroundColor3 = Color3.fromRGB(70, 35, 140)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 14
		b.Text = text
		b.Parent = frame
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		b.Activated:Connect(cb)
		return b
	end
	btn("Орбита: 3/4 (J)", function()
		safeRun("34")
	end)
	btn("Орбита: сбоку (K)", function()
		safeRun("side")
	end)
	darkBtn = btn("Свет: дневной (L)", function()
		setDark(not dark)
	end)
end

safeRun = function(view)
	local ok, err = pcall(run, view)
	if not ok then
		warn("[EH_BallOrbitTest] " .. tostring(err))
		pcall(function() RunService:UnbindFromRenderStep("EH_BallOrbitTest") end)
		local fx = workspace:FindFirstChild("EH_BallOrbitTest_FX")
		if fx then
			fx:Destroy()
		end
		camera.CameraType = Enum.CameraType.Custom
		running = false
	end
end

UIS.InputBegan:Connect(function(input, gp)
	if gp then
		return
	end
	if input.KeyCode == Enum.KeyCode.J then
		safeRun("34")
	elseif input.KeyCode == Enum.KeyCode.K then
		safeRun("side")
	elseif input.KeyCode == Enum.KeyCode.L then
		setDark(not dark)
	end
end)
-- запуск из командной строки/скриптов: LocalPlayer:SetAttribute("EH_ORBIT", "34" | "side")
player:GetAttributeChangedSignal("EH_ORBIT"):Connect(function()
	local v = player:GetAttribute("EH_ORBIT")
	if v then
		player:SetAttribute("EH_ORBIT", nil)
		setDark(player:GetAttribute("EH_OrbitDark") == true)
		safeRun(v)
	end
end)

makePanel()
