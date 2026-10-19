--!nonstrict
-- EH_BallOrbit — изолированный игровой тест модуля A (Event Horizon / Thorn Comet), Play.
-- НЕ трогает AbilityTest / BXAnims / v23 / V24CineTest. Ассеты: ReplicatedStorage.EH_VFX.EH_BallOrbit
-- (меши загружены через 3D Importer, текстуры — Asset Manager). Никакого EditableMesh / HTTP.
-- Запуск в Play: кнопки внизу слева на экране, или клавиши J — ракурс 3/4, K — сбоку, L — затемнённый свет вкл/выкл.
-- (F9/F10 заняты Roblox: консоль разработчика и т.п. — поэтому не они.)
-- Тайминг = Blender-превью (96 кадров @30 fps, 3.2 с): рост сегментов → вращение/напряжение → сжатие → контакт (2.43 с) → распад по вектору удара.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local RS = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local FPS = 30
local F_CONTACT = 74
local F_END = 96
local HOLD = 0.6 -- пауза в конце, чтобы рассмотреть
local P = function(x, y, z) -- Blender (x,y,z) -> Roblox (x,z,-y)
	return Vector3.new(x, z, -y)
end
local KICK_LOCAL = P(0.8, 0.6, 0.1).Unit
-- 3D Importer кладёт геометрию повёрнутой на 180° вокруг Y относительно осей Blender-экспорта (проверено в Studio)
local MESHFIX = CFrame.Angles(0, math.pi, 0) -- направление удара в осях «сцены» мяча (как в Blender)

local dark = false
local running = false

-- ключи Blender → функция времени (гладкая интерполяция между ключами, как bezier по умолчанию)
local function keyed(keys, f)
	if f <= keys[1][1] then
		return keys[1][2]
	end
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if f <= b[1] then
			local t = (f - a[1]) / (b[1] - a[1])
			t = t * t * (3 - 2 * t)
			return a[2] + (b[2] - a[2]) * t
		end
	end
	return keys[#keys][2]
end

local SPIN = { -- градусы вокруг локальной оси рига (Blender Z = Roblox Y)
	Main = { { 1, 0 }, { 24, 35 }, { 58, 150 }, { 73, 330 } },
	ArcA = { { 1, 0 }, { 24, -30 }, { 58, -120 }, { 73, -270 } },
	ArcB = { { 1, 0 }, { 24, 50 }, { 58, 170 }, { 73, 380 } },
}
local RSCALE = {
	Main = { { 1, 1 }, { 40, 1.03 }, { 56, 1 }, { 73, 0.82 } },
	ArcA = { { 1, 1 }, { 40, 1.03 }, { 56, 1 }, { 73, 0.72 } },
	ArcB = { { 1, 1 }, { 40, 1.03 }, { 56, 1 }, { 73, 0.82 } },
}
local APPEAR = { Main = function(s) return 2 + 3 * (s - 1) end, ArcA = function(s) return 10 + 4 * (s - 1) end, ArcB = function(s) return 16 + 4 * (s - 1) end }
local EMIT = { { 1, 3 }, { 24, 5 }, { 56, 7 }, { 72, 14 }, { 74, 22 }, { 80, 9 }, { 96, 4 } } -- мощность свечения Blender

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
	-- сцена: мяч в 6 стадах перед персонажем на высоте 0.625 над землёй
	local fwd = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z).Unit
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char, fx }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local p0 = hrp.Position + fwd * 6
	local hit = workspace:Raycast(p0 + Vector3.new(0, 10, 0), Vector3.new(0, -40, 0), params)
	local ground = hit and hit.Position.Y or (hrp.Position.Y - 3)
	local center = Vector3.new(p0.X, ground + 0.625 + 0.4, p0.Z)
	-- «сцена» мяча: -Z смотрит от персонажа (удар уходит вперёд-вправо и чуть вверх)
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
			c.Parent = fx
			local s = {
				part = c, rig = src:GetAttribute("Rig"), seg = src:GetAttribute("Seg"), kind = src:GetAttribute("Kind"),
				off = src:GetAttribute("Offset"), size = src.Size, sa = c:FindFirstChildOfClass("SurfaceAppearance"),
			}
			s.f0 = APPEAR[s.rig](s.seg)
			if s.kind == "rim" then
				-- кромка ForceField в тёмной сцене иначе забивает тёмное ядро лозы — приглушаем
				c.Color = src.Color:Lerp(Color3.new(0, 0, 0), dark and 0.55 or 0.2)
			end
			table.insert(segs, s)
		end
	end
	-- общий для пары core/rim случайный разлёт
	local rng = Random.new(11)
	local fly = {}
	for _, s in ipairs(segs) do
		local key = s.rig .. s.seg
		if not fly[key] then
			fly[key] = { k = rng:NextNumber(1.6, 2.6), r = rng:NextNumber(0.5, 1.0), up = rng:NextNumber(-0.2, 0.4),
				rot = Vector3.new(rng:NextNumber(-1.5, 1.5), rng:NextNumber(-2, 2), rng:NextNumber(-1.5, 1.5)), dur = rng:NextInteger(14, 20) }
		end
		s.fly = fly[key]
	end
	-- лепестки: 3D-меш, едут по главной орбите, в распаде — по вектору удара
	local petals = {}
	if petalSrc then
		for i = 1, 10 do
			local p = petalSrc:Clone()
			p.Parent = fx
			table.insert(petals, { part = p, a = 2 * math.pi * i / 10 + rng:NextNumber(-0.2, 0.2), rad = 1.25 + rng:NextNumber(-0.1, 0.25),
				z = rng:NextNumber(-0.25, 0.25), fin = 6 + 3 * (i - 1), vel = rng:NextNumber(2.0, 3.2),
				side = Vector3.new(rng:NextNumber(-0.6, 0.6), rng:NextNumber(0.1, 0.8), rng:NextNumber(-0.6, 0.6)) })
		end
	end

	local cc
	if dark then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Brightness, cc.Contrast, cc.Saturation = -0.18, 0.2, 0.1
		cc.Parent = Lighting
	end
	local oldType, oldCF, oldFov = camera.CameraType, camera.CFrame, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	-- ракурсы: 3/4 (как Blender-превью) и сбоку — перпендикулярно линии полёта мяча
	local camPos = view == "side" and scene:PointToWorldSpace(Vector3.new(3.72, 0.6, 4.96)) or scene:PointToWorldSpace(P(4.8, -6.5, 2.1) * 0.62)
	local camCF = CFrame.lookAt(camPos, center + kick * 0.25)
	camera.CFrame = camCF
	camera.FieldOfView = 46

	local released = {}
	local t0 = os.clock()
	local frames, tEnd = 0, F_END / FPS + HOLD
	local BIND = "EH_BallOrbitTest"
	local conn = {}
	function conn:Disconnect()
		RunService:UnbindFromRenderStep(BIND)
	end
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function()
		-- камеру держим каждый кадр (иначе стандартный контроллер камеры её перезаписывает)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = camCF
		camera.FieldOfView = 46
		frames += 1
		local fz = player:GetAttribute("EH_ORBIT_FREEZE") -- отладка: стоп-кадр на кадре N (для снимков)
		if fz and (os.clock() - t0) * FPS + 1 >= fz then
			t0 = os.clock() - (fz - 1) / FPS
		end
		local t = os.clock() - t0
		local f = math.min(1 + t * FPS, F_END)
		-- мяч: лёгкое вращение до контакта, после — вылет по направлению удара
		local spinB = keyed({ { 1, 0 }, { F_CONTACT, 0.6 }, { F_END, 6 } }, f)
		local fly = f > F_CONTACT and keyed({ { F_CONTACT, 0 }, { F_CONTACT + 2, 0.05 }, { F_END, 6.0 } }, f) or 0
		local bpos = center + kick * fly
		ball.CFrame = CFrame.new(bpos) * CFrame.Angles(spinB * 0.4, spinB, 0)
		local emit = keyed(EMIT, f)
		for _, s in ipairs(segs) do
			local rf = math.min(f, F_CONTACT)
			local rigCF = scene * rigBase[s.rig] * CFrame.Angles(0, math.rad(keyed(SPIN[s.rig], rf)), 0)
			local rs = keyed(RSCALE[s.rig], rf)
			-- рост сегмента: 0 → 1.06 → 1
			local g = keyed({ { s.f0, 0.001 }, { s.f0 + 4, 1.06 }, { s.f0 + 7, 1 } }, f)
			local extra = CFrame.identity
			if f > F_CONTACT then
				local fl = s.fly
				local u = (f - F_CONTACT) / fl.dur
				local radial = (rigCF:PointToWorldSpace(s.off * rs) - center).Unit
				local wOff = kick * fl.k + radial * fl.r + Vector3.new(0, fl.up, 0)
				local move = keyed({ { 0, 0 }, { 4 / fl.dur, 0.45 }, { 1, 1 } }, math.min(u, 1))
				g = keyed({ { 0, 1 }, { 2 / fl.dur, 1.12 }, { 1 - 4 / fl.dur, 0.55 }, { 1, 0.001 } }, math.min(u, 1))
				extra = CFrame.new(wOff * move) -- в мировых осях
				rigCF = extra * rigCF * CFrame.Angles(fl.rot.X * move, fl.rot.Y * move, fl.rot.Z * move)
			end
			local sc = rs * g
			s.part.Size = s.size * sc
			s.part.CFrame = rigCF * CFrame.new(s.off * sc) * MESHFIX
			s.part.Transparency = (g < 0.01) and 1 or 0
			if s.sa then
				s.sa.EmissiveStrength = 0.4 + emit * 0.16 -- без «неонового» пересвета: тёмное ядро лозы должно читаться
			end
		end
		for _, p in ipairs(petals) do
			local pf = math.min(f, F_CONTACT)
			local ang = p.a + (pf / 30) * 1.8 + (math.max(0, pf - 56) / 30) * 3
			local rr = p.rad * (pf < 58 and 1 or (1 - 0.3 * (pf - 58) / 16))
			local mainCF = scene * rigBase.Main
			local pos = mainCF:PointToWorldSpace(P(math.cos(ang) * rr, math.sin(ang) * rr, p.z))
			local s = f < p.fin and 0.001 or math.min(1, (f - p.fin) / 4)
			if f > F_CONTACT then
				local tt = (f - F_CONTACT) / 30
				pos += (kick * p.vel + p.side) * (1 - math.exp(-tt * 3)) / 3 * 2.2 + Vector3.new(0, -0.9 * tt * tt, 0)
				s = math.max(0.001, 1 - math.max(0, f - 88) / 8)
			end
			p.part.Size = petalSrc.Size * s
			p.part.CFrame = CFrame.new(pos) * CFrame.Angles(f * 0.11 + p.a, f * 0.07, f * 0.13)
			p.part.Transparency = s < 0.01 and 1 or 0
		end
		if t >= tEnd then
			conn:Disconnect()
			local fps = frames / t
			player:SetAttribute("EH_OrbitLastFPS", math.floor(fps + 0.5))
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
	frame.Size = UDim2.fromOffset(200, 132)
	frame.BackgroundColor3 = Color3.fromRGB(14, 12, 30)
	frame.BackgroundTransparency = 0.15
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
	local list = Instance.new("UIListLayout", frame)
	list.Padding = UDim.new(0, 6)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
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
		dark = player:GetAttribute("EH_OrbitDark") == true
		safeRun(v)
	end
end)

makePanel()
