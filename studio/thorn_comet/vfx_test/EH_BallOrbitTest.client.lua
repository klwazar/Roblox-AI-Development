--!nonstrict
-- EH_BallOrbit — изолированный игровой тест модуля A (Event Horizon / Thorn Comet), Play. ART ITERATION 3 (резерв итерации 2: EH_BallOrbitTest_iter2.client.lua).
-- НЕ трогает AbilityTest / BXAnims / v23 / V24CineTest. Ассеты те же (повторно не загружались):
-- ReplicatedStorage.EH_VFX.EH_BallOrbit (меши 3D Importer + текстуры). Импакт — штатные WedgePart/Part (Neon), без новых ассетов.
-- Никакого EditableMesh / HTTP.
-- Запуск в Play: кнопки внизу слева, или клавиши J — ракурс 3/4 (основной), K — сбоку (проверочный), L — тёмный свет вкл/выкл.
-- Хореография (кадры @30 fps, 3.2 с):
--   1–24   сегменты вырастают по очереди, спокойное вращение
--   24–54  вращение медленно разгоняется, лепестки идут за лозой
--   54–60  ЗАМАХ: вращение почти стоит, дуги раскрываются, свет приседает (пауза-контраст)
--   60–74  три рывка сжатия (≈61/65/69, у дуг и сегментов разнобой), взрывной разгон, дрожь, импульсы по жилам;
--          последний рывок f69 — «сейчас ударит» (вспышка кончиков, дёрг камеры)
--   74–78  контакт: hitstop, тёмный центр за мячом, бритвенные клинья от силуэта, раскол главной дуги, рваное кольцо-волна
--   78–96  выброс-хлёст: обломки выстреливают по вектору удара с короткими острыми следами, мяч улетает с узким следом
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

-- ART ITERATION 3 — ритм накопления: разгон → ЗАМАХ (пауза, f54–60: вращение почти стоит, дуги чуть раскрываются,
-- свет приседает) → три рывка сжатия (≈f61/65/69, у каждой дуги и сегмента свой сдвиг) с резким разгоном и дрожью.
-- Последний рывок f69–70 (= 0.13–0.17 с до контакта) — «сейчас ударит»: кончики вспыхивают, камера дёргается.
-- множитель угловой скорости (базовые °/кадр в SPIN)
local SPIN = { Main = 1.0, ArcA = -0.8, ArcB = 1.25 }
-- фазовый сдвиг: ArcA развёрнута так, чтобы на f71–79 её ближняя к 3/4-камере часть не перечёркивала мяч
local PHASE = { Main = 0, ArcA = 180, ArcB = 0 }
local function omegaMul(f)
	if f < 40 then
		return 1
	elseif f < 54 then
		return 1 + 1.5 * smooth((f - 40) / 14)
	elseif f < 60 then
		return 2.5 + (0.25 - 2.5) * smooth((f - 54) / 4) -- замах: почти остановка
	end
	return 0.25 + 27 * easeIn((f - 60) / 14, 2.4) -- взрывной разгон к контакту
end
-- интеграл скорости заранее (шаг 0.1 кадра) → угол без рывков интегрирования
local SPIN_TAB, SPIN_DT = { [0] = 0 }, 0.1
do
	local a = 0
	for i = 1, math.ceil(F_CONTACT / SPIN_DT) do
		a += omegaMul(i * SPIN_DT) * SPIN_DT
		SPIN_TAB[i] = a
	end
end
local function spinDeg(rig, f)
	f = math.clamp(f, 0, F_CONTACT)
	local x = f / SPIN_DT
	local i = math.floor(x)
	local a, b = SPIN_TAB[i] or 0, SPIN_TAB[math.min(i + 1, #SPIN_TAB)] or 0
	return PHASE[rig] + SPIN[rig] * (a + (b - a) * (x - i))
end
-- сжатие рывками: у каждой дуги своя цель и сдвиг рывков, у сегментов — небольшой разнобой (неравномерно, агрессивно)
local JERKS = { { 61, 0.28 }, { 65, 0.30 }, { 69, 0.42 } }
local RIG_JERK = { ArcB = { -1.0, 0.70 }, Main = { 0, 0.80 }, ArcA = { 0.8, 0.66 } }
local function jerkSum(rig, seg, f)
	local q = 0
	local d = RIG_JERK[rig][1] + (seg - 1) * 0.35
	for _, j in ipairs(JERKS) do
		q += j[2] * easeOut((f - (j[1] + d)) / 1.6, 3)
	end
	return q, d
end
-- вспышка на каждом рывке (затухает за ~3 кадра): свет растёт ступенями, а не линейно
local function jerkFlash(rig, seg, f)
	local v = 0
	local d = RIG_JERK[rig][1] + (seg - 1) * 0.35
	for i, j in ipairs(JERKS) do
		local x = f - (j[1] + d)
		if x >= 0 then
			v = math.max(v, (0.5 + 0.25 * i) * math.exp(-x / 2.2))
		end
	end
	return v
end
local function segScale(rig, seg, f, front)
	local wind = 1 + 0.07 * smooth((f - 54) / 5) -- замах: раскрытие
	local q = jerkSum(rig, seg, f)
	local target = RIG_JERK[rig][2]
	target = target + (0.97 - target) * front -- ближние к камере части почти не сжимаются → не закрывают мяч
	return wind * (1 - (1 - target / 1.07) * q)
end
local APPEAR = { Main = function(s) return 2 + 3 * (s - 1) end, ArcA = function(s) return 10 + 4 * (s - 1) end, ArcB = function(s) return 16 + 4 * (s - 1) end }
-- напряжение 0..1+: ступенями по рывкам, «приседает» в замахе
local function tension(f)
	if f < F_CONTACT then
		local base = 0.15 + 0.25 * smooth((f - 20) / 34)
		base *= 1 - 0.45 * smooth((f - 54) / 4) * (1 - smooth((f - 60) / 2))
		local steps = 0
		for _, j in ipairs(JERKS) do
			steps += j[2] * 1.45 * easeOut((f - j[1]) / 1.2, 3)
		end
		return base + steps
	elseif f < F_HIT_END then
		return 1.2
	end
	return 1.2 * (1 - easeOut((f - F_HIT_END) / 12, 2))
end
-- импульс по жиле: волна бежит по сегментам S1→S6 (на выходе из замаха и между рывками)
local PULSES = { 60, 66.5 }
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
	ta0.Position = Vector3.new(0, 0.2, 0)
	ta0.Parent = ball
	local ta1 = Instance.new("Attachment")
	ta1.Position = Vector3.new(0, -0.2, 0)
	ta1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = ta0, ta1
	trail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, MAGENTA), ColorSequenceKeypoint.new(0.5, VIOLET), ColorSequenceKeypoint.new(1, NAVY) })
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.1) })
	trail.LightEmission, trail.LightInfluence, trail.Brightness = 1, 0, 1.6
	trail.Lifetime = 0.15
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
			-- хлёст: дальше и быстрее по вектору удара, почти без радиального разброса
			fly[key] = { k = rng:NextNumber(4.2, 7.0), r = rng:NextNumber(0.08, 0.3), up = rng:NextNumber(-0.1, 0.3),
				rot = Vector3.new(rng:NextNumber(-0.9, 0.9), rng:NextNumber(-1.2, 1.2), rng:NextNumber(-0.9, 0.9)),
				dur = rng:NextInteger(8, 12), delay = rng:NextNumber(0, 2.0) }
		end
		s.fly = fly[key]
		-- короткий остроконечный след обломка (Trail сужается в ноль), только у тёмного ядра
		if s.kind ~= "rim" then
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(0, 0.06, 0)
			a0.Parent = s.part
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(0, -0.06, 0)
			a1.Parent = s.part
			local tr = Instance.new("Trail")
			tr.Attachment0, tr.Attachment1 = a0, a1
			tr.Color = ColorSequence.new(MAGENTA, VIOLET)
			tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
			tr.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
			tr.LightEmission, tr.LightInfluence, tr.Brightness = 1, 0, 1.4
			tr.Lifetime = 0.12
			tr.FaceCamera = true
			tr.Enabled = false
			tr.Parent = s.part
			s.trail = tr
		end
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
	-- Shock_Wind из итерации 2 убран: в 3/4 он смотрел на камеру торцом и был невидим.
	-- Импакт собран из простых клиньев WedgePart (Neon) — без новых ассетов и загрузок.
	local function wedge(color)
		local w = Instance.new("WedgePart")
		w.Anchored, w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = true, false, false, false, false
		w.Material = Enum.Material.Neon
		w.Color = color
		w.Transparency = 1
		w.Size = Vector3.new(0.02, 0.07, 0.5)
		w.Parent = fx
		return w
	end
	-- тёмный центр контакта: чёрный диск ЗА мячом (от камеры) → на пике силуэт мяча вырезается на тёмном
	local disc = Instance.new("Part")
	disc.Name = "EH_DarkCore"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored, disc.CanCollide, disc.CanQuery, disc.CanTouch, disc.CastShadow = true, false, false, false, false
	disc.Material = Enum.Material.Neon
	disc.Color = Color3.fromRGB(8, 2, 18)
	disc.Transparency = 1
	disc.Size = Vector3.new(0.02, 1, 1)
	disc.Parent = fx
	-- бритвенные акценты удара: клинья от силуэта мяча, длиннее в сторону полёта (в плоскости экрана)
	local shards = {}
	for i = 1, 7 do
		table.insert(shards, { part = wedge(i % 2 == 0 and MAGENTA or VIOLET), a = 2 * math.pi * i / 7 + rng:NextNumber(-0.3, 0.3), len = rng:NextNumber(0.45, 1.05) })
	end
	-- короткая рваная ударная волна: кольцо из клиньев поперёк вектора удара, 3 из 12 кусков вырваны
	local ring = {}
	local skip = { [3] = true, [7] = true, [10] = true }
	for i = 1, 12 do
		if not skip[i] then
			table.insert(ring, { part = wedge(i % 3 == 0 and MAGENTA or VIOLET), a = 2 * math.pi * i / 12 + rng:NextNumber(-0.12, 0.12), span = rng:NextNumber(0.3, 0.48) })
		end
	end

	local cc
	if dark then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Brightness, cc.Contrast, cc.Saturation = -0.32, 0.28, -0.15
		cc.TintColor = Color3.fromRGB(185, 190, 255) -- ночной сине-фиолетовый: проверка читаемости терна в тёмной сцене
		cc.Parent = Lighting
	end
	local oldType, oldCF, oldFov = camera.CameraType, camera.CFrame, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	-- ракурсы: 3/4 (основной) и сбоку (проверочный) — перпендикулярно линии полёта мяча
	local cam34 = scene:PointToWorldSpace(Vector3.new(2.9, 1.25, 3.9)) -- справа-сзади; мяч уходит влево-вдаль, не в камеру
	local camPos = view == "side" and scene:PointToWorldSpace(Vector3.new(3.6, 0.55, -4.8)) or cam34
	local camBase = CFrame.lookAt(camPos, center + kick * 0.2)
	local camDist = (camPos - center).Magnitude
	local camDir = (camPos - center).Unit
	-- орбита наклонена на 18° к основной 3/4-камере: дуги не становятся плоской рамкой «с ребра»
	local toCam34 = (cam34 - center).Unit
	local tiltAxis = Vector3.yAxis:Cross(toCam34)
	tiltAxis = tiltAxis.Magnitude > 0.01 and tiltAxis.Unit or Vector3.xAxis
	local orbitScene = CFrame.new(center) * CFrame.fromAxisAngle(tiltAxis, math.rad(18)) * scene.Rotation
	-- экранный базис (для акцентов) и базис плоскости, поперечной удару (для волны)
	local sx = camDir:Cross(Vector3.yAxis).Unit
	local sy = sx:Cross(camDir).Unit
	local ks = kick - camDir * kick:Dot(camDir)
	ks = ks.Magnitude > 0.1 and ks.Unit or sx
	local ka = kick:Cross(Vector3.yAxis).Unit
	local kb = ka:Cross(kick).Unit
	local perp = kick:Cross(camDir)
	perp = perp.Magnitude > 0.05 and perp.Unit or Vector3.yAxis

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
		local hit = (f >= F_CONTACT and f < F_HIT_END) and (f - F_CONTACT) or nil -- 0..4 внутри hitstop

		-- камера: наезд; дёрг на последнем рывке (f69, «сейчас ударит»), тряска в контакте;
		-- FOV поджимается в ударе и отпускает на выбросе
		local shake = (f >= F_CONTACT and f < F_HIT_END + 3) and (1 - (f - F_CONTACT) / 7) or 0
		local snap = f >= 69 and 0.05 * math.exp(-(f - 69) / 2) or 0
		local push = 0.12 * smooth((f - 30) / 44) + snap
		local cf = camBase * CFrame.new(0, 0, -push * camDist)
		if shake > 0 then
			cf = cf * CFrame.new(math.sin(f * 37) * 0.06 * shake, math.cos(f * 29) * 0.06 * shake, 0)
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = cf
		local fov = 46 - 5 * smooth((f - 40) / 34)
		if hit then
			fov -= 2 * (1 - hit / 4)
		end
		if rel > 0 then
			fov += 3 * math.sin(math.pi * clamp01(rel / 14))
		end
		camera.FieldOfView = fov

		-- мяч: стоит до конца hitstop, потом выстреливает (самый быстрый участок — первый)
		local bfly = rel > 0 and (10 * easeOut(rel / 20, 3)) or 0
		ball.CFrame = CFrame.new(center + kick * bfly) * CFrame.Angles(f * 0.01, f * 0.02 + rel * 0.6, 0)
		trail.Enabled = rel > 0 and rel < 14
		lightAnchor.CFrame = ball.CFrame
		local tc = math.min(ten, 1.2)
		glow.Brightness = (f < F_HIT_END) and (0.25 + 1.5 * tc) or 1.8 * (1 - easeOut(rel / 8, 2))
		glow.Range = 3.0 + 1.6 * tc -- локально: мяч и лозы, без заливки окружения
		glow.Color = VIOLET:Lerp(MAGENTA, clamp01((ten - 0.5) * 1.6))
		-- контур: без пересвета (пик ≈0.35), в тёмной сцене немного заметнее в покое
		local hlBase = dark and 0.72 or 0.85
		hl.OutlineTransparency = hlBase - (hlBase - 0.38) * clamp01(ten)
		hl.OutlineColor = VIOLET:Lerp(MAGENTA, clamp01((ten - 0.6) * 2))
		if hit then
			hl.OutlineTransparency = 0.3
		end

		for _, s in ipairs(segs) do
			local rigCF = orbitScene * rigBase[s.rig] * CFrame.Angles(0, math.rad(spinDeg(s.rig, fa)), 0)
			-- сегменты между мячом и камерой почти не сжимаются (не закрывают мяч на f71–79)
			local p0w = rigCF:PointToWorldSpace(s.off)
			local front = smooth(((p0w - center).Unit:Dot(camDir) - 0.15) / 0.55)
			local rs = segScale(s.rig, s.seg, fa, front)
			-- дрожь перед контактом
			local trem = 0.045 * easeIn((fa - 63) / 11, 2)
			if trem > 0 then
				local k = s.seg * 1.7 + (s.rig == "ArcA" and 3 or s.rig == "ArcB" and 7 or 0)
				rigCF = CFrame.new(Vector3.new(math.sin(f * 23 + k), math.cos(f * 31 + k * 2), math.sin(f * 17 + k * 3)) * trem) * rigCF
			end
			-- раскол главной дуги в контакте: S1–S3 и S4–S6 расходятся поперёк вектора удара
			if s.rig == "Main" and f >= F_CONTACT then
				local open = 0.22 * easeOut((f - F_CONTACT) / 1.2, 3)
				rigCF = CFrame.new(perp * (s.seg <= 3 and open or -open)) * rigCF
			end
			local g = 0
			if f < s.f0 then
				g = 0.001
			else
				g = (f < s.f0 + 4) and (0.001 + 1.06 * smooth((f - s.f0) / 4)) or (1.06 - 0.06 * smooth((f - s.f0 - 4) / 3))
			end
			local vis = true
			if rel > 0 then
				-- выброс-хлёст: микрозамах против удара, затем обломки выстреливают по вектору полёта и истончаются, оставляя острый след
				local fl = s.fly
				local u = clamp01((rel - fl.delay) / fl.dur)
				local radial = (rigCF:PointToWorldSpace(s.off * rs) - center).Unit
				local wOff = kick * fl.k + radial * fl.r + Vector3.new(0, fl.up, 0)
				local move = easeOut(u, 3.5)
				local back = -kick * 0.12 * math.sin(math.pi * clamp01(rel / 1.5))
				g = (u < 0.1) and (1 + 0.12 * (u / 0.1)) or (1.12 * (1 - easeIn((u - 0.1) / 0.9, 1.8)))
				rigCF = CFrame.new(wOff * move + back) * rigCF * CFrame.Angles(fl.rot.X * move, fl.rot.Y * move, fl.rot.Z * move)
				vis = u < 1
				if s.trail then
					s.trail.Enabled = u > 0 and u < 0.8
				end
			end
			local sc = rs * math.max(g, 0.001)
			s.part.Size = s.size * sc
			s.part.CFrame = rigCF * CFrame.new(s.off * sc) * MESHFIX
			s.part.Transparency = (g < 0.01 or not vis) and 1 or 0
			local pu = (s.rig == "Main") and pulse(s.seg, fa) or 0.6 * pulse(s.seg, fa - 2)
			local fl2 = jerkFlash(s.rig, s.seg, fa)
			if s.sa then
				-- тёмное ядро сохраняется (эмиссия только по маске жил/кончиков); ступенчатые вспышки на рывках
				local e = (dark and 1.5 or 1.0) + 1.6 * clamp01(ten) + 3.0 * fl2 + 3.5 * pu
				if hit then
					e = 7
				end
				s.sa.EmissiveStrength = e
			end
			if s.kind == "rim" then
				-- кромка ForceField: в тёмной сцене постоянно чуть подсвечена (объём), вспыхивает на рывках/импульсах
				local k = clamp01((dark and 0.5 or 0.35) + 0.35 * ten + 0.45 * fl2 + 0.5 * pu)
				s.part.Color = Color3.new(0, 0, 0):Lerp(s.col, k)
			end
		end

		-- контакт: тёмный центр за мячом (f74–79)
		if f >= F_CONTACT and f < F_HIT_END + 2 then
			local u = clamp01((f - F_CONTACT) / 5.5)
			local d = 2.3 - 0.9 * easeOut(u, 2)
			disc.Size = Vector3.new(0.02, d, d)
			disc.CFrame = CFrame.lookAt(center - camDir * 0.85, center - camDir * 2) * CFrame.Angles(0, math.pi / 2, 0)
			disc.Transparency = 0.1 + 0.9 * easeIn(u, 2.2)
		else
			disc.Transparency = 1
		end
		-- бритвенные акценты (f74–80): вырастают за 1.5 кадра, держатся в hitstop, на выбросе уходят наружу и гаснут
		if f >= F_CONTACT and f < F_HIT_END + 3 then
			local u1 = easeOut((f - F_CONTACT) / 1.5, 3)
			local u2 = clamp01((f - (F_HIT_END - 1)) / 4)
			for _, sh in ipairs(shards) do
				local dir = sx * math.cos(sh.a) + sy * math.sin(sh.a)
				local L = sh.len * (0.5 + 0.9 * math.max(0, dir:Dot(ks))) * u1 * (1 - u2)
				local r0 = 0.72 + 0.9 * u2
				local mid = center + camDir * 0.35 + dir * (r0 + L / 2)
				sh.part.Size = Vector3.new(0.02, 0.05 * (1 - 0.5 * u2), math.max(L, 0.01))
				sh.part.CFrame = CFrame.lookAt(mid, mid + dir, camDir:Cross(dir))
				sh.part.Transparency = (L < 0.02) and 1 or (0.15 + 0.85 * u2)
			end
		else
			for _, sh in ipairs(shards) do
				sh.part.Transparency = 1
			end
		end
		-- рваная ударная волна (f75–81): кольцо поперёк удара — в 3/4 читается почти анфас, сбоку — как штрихи
		if f >= F_CONTACT + 1 and f < F_CONTACT + 7 then
			local u = clamp01((f - F_CONTACT - 1) / 6)
			local R = 0.75 + 1.7 * easeOut(u, 2.5)
			local rc = center + kick * 0.3
			for _, rp in ipairs(ring) do
				local radial = ka * math.cos(rp.a) + kb * math.sin(rp.a)
				local tang = -ka * math.sin(rp.a) + kb * math.cos(rp.a)
				local pos = rc + radial * R
				rp.part.Size = Vector3.new(0.02, 0.02 + 0.07 * (1 - u), R * rp.span)
				rp.part.CFrame = CFrame.lookAt(pos, pos + tang, radial)
				rp.part.Transparency = 0.1 + 0.9 * easeIn(u, 1.5)
			end
		else
			for _, rp in ipairs(ring) do
				rp.part.Transparency = 1
			end
		end

		-- лепестки: идут за главной лозой (тот же поворот рига), появляются по очереди; в выбросе — по вектору полёта, порхая
		local mainCF = orbitScene * rigBase.Main * CFrame.Angles(0, math.rad(spinDeg("Main", fa) * 0.85), 0)
		local mrs = segScale("Main", 3, fa, 0)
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
	title.Text = "EH_BallOrbit — Art Iteration 3"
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
