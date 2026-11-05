--!nonstrict
-- EH_BlenderVFX_Test — изолированный тест Blender-геометрии: Kaiser_EnergyRing_v1 (30 MeshPart из FBX)
-- вращается вокруг настоящего футбольного мяча, затем 0.4 с сжимается к нему и гаснет. Без частиц и взрывов.
-- Шаблон: ReplicatedStorage.EH_VFX.Kaiser_EnergyRing_v1 (импорт 3D Importer из blender/kaiser_vfx).
-- НЕ трогает AbilityTest / v23 / BXAnims / BXAnimsV24 / V24CineTest / EH_BallOrbitTest / EH_SpatialVFX_Test / ауры.
-- Запуск в Play: 7 — спереди, 8 — 45°, 9 — сбоку (или кнопки слева, над панелью EH_BallOrbit).
-- Атрибуты игрока: EH_BVFX = "front"|"45"|"side"; EH_BVFX_FREEZE = t (стоп-кадр на секунде t);
--   EH_BVFX_SPEED = 0.05..1. Наружу: EH_BVFX_COUNT, EH_BVFX_UPD_MS, EH_BVFX_FPS.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local RS = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- таймлайн, с
local T_ASSEMBLE = 0.7 -- сегменты слетаются из разлёта в кольцо
local T_COMPRESS = 2.6 -- начало сжатия
local D_COMPRESS = 0.4 -- длительность сжатия
local T_FADE = T_COMPRESS + D_COMPRESS + 0.25
local T_END = T_FADE + 0.3
local S_MIN = 0.26 -- масштаб кольца в конце сжатия (радиус A ≈ 0.85 stud — вплотную к мячу)

-- угловые скорости слоёв, рад/с (разные направления — слои «режут» друг друга)
local SPIN = { A = 0.9, B = -1.5, C = 2.4 }

local running = false
local function clamp01(x)
	return math.clamp(x, 0, 1)
end
local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end
local function easeOut(x, p)
	return 1 - (1 - clamp01(x)) ^ (p or 3)
end
local function easeIn(x, p)
	return clamp01(x) ^ (p or 2)
end

local function run(view)
	if running then
		return
	end
	running = true
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local tpl = RS:FindFirstChild("EH_VFX") and RS.EH_VFX:FindFirstChild("Kaiser_EnergyRing_v1")
	if not (hrp and tpl) then
		warn("[EH_BlenderVFX_Test] нет персонажа или шаблона Kaiser_EnergyRing_v1")
		running = false
		return
	end

	local fx = Instance.new("Folder")
	fx.Name = "EH_BlenderVFX_FX"
	fx.Parent = workspace

	-- мяч в 7 studs перед персонажем, на земле
	local look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z).Unit
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char, fx }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local p0 = hrp.Position + look * 7
	local hit = workspace:Raycast(p0 + Vector3.new(0, 10, 0), Vector3.new(0, -40, 0), params)
	local gy = hit and hit.Position.Y or (hrp.Position.Y - 3)
	local C = Vector3.new(p0.X, gy + 0.625, p0.Z)
	local K = CFrame.lookAt(C, C + look) -- −Z = направление удара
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
	ball.CFrame = CFrame.new(C)

	-- кольцо: клон шаблона; позы сегментов относительно маркера-центра (= центр мяча)
	local ring = tpl:Clone()
	local center = ring:FindFirstChild("Kaiser_ER_Center")
	local c0 = CFrame.new(center and center.Position or ring:GetPivot().Position)
	if center then
		center:Destroy()
	end
	local rng = Random.new(11)
	local segs, byLayer = {}, { A = {}, B = {}, C = {} }
	for _, p in ipairs(ring:GetChildren()) do
		local L, idx = p.Name:match("^Kaiser_ER_(%u)_(%d+)$")
		if p:IsA("MeshPart") and L then
			local rel = c0:ToObjectSpace(p.CFrame)
			local s = {
				part = p, L = L, idx = tonumber(idx), rel = rel, size0 = p.Size,
				delay = rng:NextNumber(0, 0.28),
				scatterR = rng:NextNumber(1.5, 2.1),
				scatterA = rng:NextNumber(-0.9, 0.9),
				scatterY = rng:NextNumber(-1.2, 1.2),
			}
			p.Transparency = 1
			table.insert(segs, s)
			table.insert(byLayer[L], s)
		end
	end
	-- нормаль плоскости каждого слоя (наклоны слоёв запечены в Blender) — из соседних сегментов по кругу
	local normal = {}
	for L, list in pairs(byLayer) do
		table.sort(list, function(a, b)
			return a.idx < b.idx
		end)
		local n = Vector3.zero
		for i = 1, #list do
			local a, b = list[i].rel.Position, list[i % #list + 1].rel.Position
			n += a:Cross(b)
		end
		n = n.Magnitude > 1e-6 and n.Unit or Vector3.yAxis
		if n.Y < 0 then
			n = -n
		end
		normal[L] = n
	end
	ring.Parent = fx
	player:SetAttribute("EH_BVFX_COUNT", #segs)

	-- кольцо горизонтально вокруг мяча, центр чуть выше центра мяча — наклонённые слои B/C не уходят в газон
	local KR = CFrame.new(C + Vector3.new(0, 0.25, 0)) * (K - K.Position)

	-- ---------- HUD/камера (как в EH_SpatialVFX_Test) ----------
	local hidden = {}
	for _, g in ipairs(player.PlayerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g.Enabled and g.Name ~= "EH_BlenderVFXPanel" then
			g.Enabled = false
			table.insert(hidden, g)
		end
	end
	local panel = player.PlayerGui:FindFirstChild("EH_BlenderVFXPanel")
	if panel then
		panel.Enabled = false
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	end)
	local hiddenFx, hiddenParts = {}, {}
	local roots = { char }
	local af = workspace:FindFirstChild("AuraVFX")
	if af then
		for _, c in ipairs(af:GetChildren()) do
			if string.find(c.Name, player.Name, 1, true) then
				table.insert(roots, c)
			end
		end
	end
	for ri, root in ipairs(roots) do
		for _, d in ipairs(root:GetDescendants()) do
			if (d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Light") or d:IsA("Highlight")) and d.Enabled then
				d.Enabled = false
				table.insert(hiddenFx, d)
			elseif d:IsA("BasePart") and d.Parent ~= char and d.LocalTransparencyModifier < 1 and (ri > 1 or d:FindFirstAncestorOfClass("Accessory") == nil and d.Material == Enum.Material.Neon) then
				d.LocalTransparencyModifier = 1
				table.insert(hiddenParts, d)
			end
		end
	end
	local dummy = workspace:FindFirstChild("TrainingDummy")
	if dummy then
		for _, d in ipairs(dummy:GetDescendants()) do
			if d:IsA("BasePart") and d.LocalTransparencyModifier < 1 then
				d.LocalTransparencyModifier = 1
				table.insert(hiddenParts, d)
			elseif d:IsA("Decal") or d:IsA("BillboardGui") then
				pcall(function()
					if d:IsA("Decal") then d.LocalTransparencyModifier = 1 else d.Enabled = false end
				end)
				table.insert(hiddenFx, d)
			end
		end
	end
	local oldType, oldCF, oldFov = camera.CameraType, camera.CFrame, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	local VIEWS = { front = Vector3.new(0.4, 3.8, -9.8), side = Vector3.new(9.8, 3.6, -0.4), ["45"] = Vector3.new(7.0, 4.4, -6.8) }
	local camOff = VIEWS[view] or VIEWS["45"]

	-- ---------- главный цикл ----------
	local t, frames, updSum, updMax = 0, 0, 0, 0
	local ang = { A = 0, B = 0, C = 0 }
	local BIND = "EH_BlenderVFX_Test"
	local done = false
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function(dt)
		local clk = os.clock()
		dt = math.min(dt, 1 / 20)
		local fz = player:GetAttribute("EH_BVFX_FREEZE")
		local spd = math.clamp(tonumber(player:GetAttribute("EH_BVFX_SPEED")) or 1, 0.05, 1)
		local step = 0
		if not (fz and t >= fz) then
			step = dt * spd
			t += step
		end
		frames += 1

		-- сжатие: радиус и размер сегментов 1 → S_MIN за 0.4 с (резкий вход), вращение разгоняется ×4
		local cp = clamp01((t - T_COMPRESS) / D_COMPRESS)
		local sc = 1 - (1 - S_MIN) * easeIn(cp, 2.6)
		local boost = 1 + 3 * easeIn(cp, 1.5)
		for L, w in pairs(SPIN) do
			ang[L] += w * boost * step
		end
		local fade = clamp01((t - T_FADE) / (T_END - T_FADE))

		for _, s in ipairs(segs) do
			local a = easeOut((t - s.delay) / T_ASSEMBLE, 3) -- сборка
			local rr = (1 - a) * s.scatterR + a -- множитель радиуса при подлёте
			local extra = (1 - a) * s.scatterA -- доп. угол при подлёте
			local lift = (1 - a) * s.scatterY
			local rel = s.rel
			local pos = rel.Position * (rr * sc) + normal[s.L] * lift
			local cf = KR * CFrame.fromAxisAngle(normal[s.L], ang[s.L] + extra) * (CFrame.new(pos) * (rel - rel.Position))
			s.part.CFrame = cf
			local k = sc * (0.55 + 0.45 * a)
			s.part.Size = s.size0 * k
			s.part.Transparency = 1 - smooth(a * 1.4) * (1 - fade)
		end
		ball.CFrame = CFrame.new(C) * CFrame.Angles(0, t * 0.6, 0)

		-- камера: лёгкий наезд во время сжатия
		local push = 1 - 0.12 * smooth(cp)
		local eye = K:PointToWorldSpace(camOff * push)
		camera.FieldOfView = 50
		camera.CFrame = CFrame.lookAt(eye, C + Vector3.new(0, 0.3, 0))

		local u = (os.clock() - clk) * 1000
		updSum += u
		updMax = math.max(updMax, u)
		if t >= T_END and not fz then
			done = true
		end
	end)
	local tWall = os.clock()
	while not done do
		task.wait()
		if player:GetAttribute("EH_BVFX_STOP") then
			player:SetAttribute("EH_BVFX_STOP", nil)
			break
		end
	end
	player:SetAttribute("EH_BVFX_UPD_MS", string.format("avg=%.3f max=%.3f segs=%d", updSum / math.max(frames, 1), updMax, #segs))
	player:SetAttribute("EH_BVFX_FPS", math.floor(frames / (os.clock() - tWall) + 0.5))
	pcall(function() RunService:UnbindFromRenderStep(BIND) end)
	fx:Destroy()
	camera.CameraType, camera.CFrame, camera.FieldOfView = oldType, oldCF, oldFov
	camera.CameraType = Enum.CameraType.Custom
	for _, g in ipairs(hidden) do
		g.Enabled = true
	end
	if panel then
		panel.Enabled = true
	end
	for _, d in ipairs(hiddenFx) do
		pcall(function()
			if d:IsA("Decal") then d.LocalTransparencyModifier = 0 else d.Enabled = true end
		end)
	end
	for _, d in ipairs(hiddenParts) do
		pcall(function() d.LocalTransparencyModifier = 0 end)
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true)
	end)
	running = false
end

local function safeRun(view)
	local ok, err = pcall(run, view)
	if not ok then
		warn("[EH_BlenderVFX_Test] " .. tostring(err))
		pcall(function() RunService:UnbindFromRenderStep("EH_BlenderVFX_Test") end)
		local f = workspace:FindFirstChild("EH_BlenderVFX_FX")
		if f then
			f:Destroy()
		end
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		running = false
	end
end

do -- панель слева над панелью EH_BallOrbit (J/K/L заняты ею)
	local gui = Instance.new("ScreenGui")
	gui.Name = "EH_BlenderVFXPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Position = UDim2.new(0, 16, 1, -186)
	frame.Size = UDim2.fromOffset(210, 156)
	frame.BackgroundColor3 = Color3.fromRGB(10, 14, 34)
	frame.BackgroundTransparency = 0.15
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
	local list = Instance.new("UIListLayout", frame)
	list.Padding = UDim.new(0, 6)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromOffset(194, 16)
	title.BackgroundTransparency = 1
	title.TextColor3 = Color3.fromRGB(140, 210, 255)
	title.Font = Enum.Font.Gotham
	title.TextSize = 12
	title.Text = "EH_BlenderVFX — EnergyRing v1"
	title.Parent = frame
	local function btn(text, cb)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(194, 32)
		b.BackgroundColor3 = Color3.fromRGB(60, 30, 150)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 14
		b.Text = text
		b.Parent = frame
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		b.Activated:Connect(cb)
	end
	btn("Спереди (7)", function() task.spawn(safeRun, "front") end)
	btn("Под 45° (8)", function() task.spawn(safeRun, "45") end)
	btn("Сбоку (9)", function() task.spawn(safeRun, "side") end)
end
UIS.InputBegan:Connect(function(input, gp)
	if gp then
		return
	end
	if input.KeyCode == Enum.KeyCode.Seven then
		task.spawn(safeRun, "front")
	elseif input.KeyCode == Enum.KeyCode.Eight then
		task.spawn(safeRun, "45")
	elseif input.KeyCode == Enum.KeyCode.Nine then
		task.spawn(safeRun, "side")
	end
end)
player:GetAttributeChangedSignal("EH_BVFX"):Connect(function()
	local v = player:GetAttribute("EH_BVFX")
	if v then
		player:SetAttribute("EH_BVFX", nil)
		task.spawn(safeRun, v)
	end
end)
