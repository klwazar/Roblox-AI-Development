--!nonstrict
-- EH_SpatialVFX_Test — ЭТАП A (изолированный прототип): объёмные 3D-кольца вокруг мяча, пятиугольный прицел
-- Predator Eye, сжатие геометрии к мячу и объёмная ударная волна. Только клиент, только штатные Part (Neon).
-- НЕ трогает AbilityTest / v23 / BXAnims / BXAnimsV24 / V24CineTest / EH_BallOrbitTest / ауры.
-- Запуск в Play: Y — спереди, N — 45°, M — сбоку (или кнопки внизу справа).
-- Отладка (атрибуты игрока): EH_SVFX = "front"|"45"|"side"; EH_SVFX_FREEZE = t (стоп-кадр на секунде t);
--   EH_SVFX_SPEED = 0.25..1 (замедление); EH_SVFX_LAYERS = "rings,pent,shock" (включённые слои);
--   EH_SVFX_QUALITY = "High"|"Medium"|"Low". Наружу: EH_SVFX_COUNT (активных объектов), EH_SVFX_UPD_MS (среднее/макс
--   время обновления кадра, мс), EH_SVFX_FPS.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local RS = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- палитра Event Horizon / Kaiser Impact
local BLUE = Color3.fromRGB(30, 90, 255)
local CYAN = Color3.fromRGB(60, 230, 255)
local VIOLET = Color3.fromRGB(120, 40, 255)
local DEEP = Color3.fromRGB(60, 10, 140)
local WHITE = Color3.fromRGB(235, 245, 255)
local DARK = Color3.fromRGB(12, 6, 30)

-- таймлайн, с
local T_ASSEMBLE = 1.2 -- сборка колец и прицела из сегментов
local T_CHARGE = 2.2 -- разгон, прицел фиксируется
local T_COMPRESS = 2.55 -- резкое сжатие к мячу
local T_IMPACT = 2.55
local HITSTOP = 0.12
local T_END = 3.9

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

local function run(view)
	if running then
		return
	end
	running = true
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		running = false
		return
	end
	local quality = player:GetAttribute("EH_SVFX_QUALITY") or "High"
	local Q = quality == "Low" and 0.5 or quality == "Medium" and 0.75 or 1
	local layers = tostring(player:GetAttribute("EH_SVFX_LAYERS") or "rings,pent,shock")
	local L_RINGS, L_PENT, L_SHOCK = layers:find("rings") ~= nil, layers:find("pent") ~= nil, layers:find("shock") ~= nil

	local fx = Instance.new("Folder")
	fx.Name = "EH_SpatialVFX_FX"
	fx.Parent = workspace
	local parts, cfs = {}, {}
	local function mk(shape, color, size)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Size = size
		if shape then
			p.Shape = shape
		end
		p.Transparency = 1
		p.Parent = fx
		return p
	end

	-- сцена: мяч в 7 studs перед персонажем; ось удара = взгляд персонажа
	local look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z).Unit
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char, fx }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local p0 = hrp.Position + look * 7
	local hit = workspace:Raycast(p0 + Vector3.new(0, 10, 0), Vector3.new(0, -40, 0), params)
	local gy = hit and hit.Position.Y or (hrp.Position.Y - 3)
	local C = Vector3.new(p0.X, gy + 0.625, p0.Z)
	local K = CFrame.lookAt(C, C + look) -- оси удара: −Z = вперёд по удару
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

	local rng = Random.new(7)
	-- ========== 3D-КОЛЬЦА: 5 разных по форме, оси, толщине, сегментации, скорости ==========
	-- seg: функция (ring, i, n) → {part, локальная поза на единичном радиусе}
	local rings = {}
	local function addRing(spec)
		local n = math.max(4, math.floor(spec.n * Q))
		local r = { spec = spec, segs = {}, n = n }
		for i = 1, n do
			local a0 = (i - 1) / n * 2 * math.pi
			local len = spec.len(i, n)
			local p = mk(spec.shape, spec.color, Vector3.new(spec.w, spec.h, 1))
			local s = { part = p, a = a0, len = len, delay = spec.delay + rng:NextNumber(0, spec.spread),
				scatter = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)).Unit * rng:NextNumber(2, 4),
				fly = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.4, 1), rng:NextNumber(-1, 1)).Unit }
			table.insert(r.segs, s)
			table.insert(parts, p)
			if spec.spike then -- шип-терновник: клин наружу на каждом втором сегменте
				if i % 2 == 0 then
					local w = Instance.new("WedgePart")
					w.Anchored, w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = true, false, false, false, false
					w.Material = Enum.Material.Neon
					w.Color = spec.spikeColor
					w.Size = Vector3.new(0.06, 0.5, 0.22)
					w.Transparency = 1
					w.Parent = fx
					s.spike = w
					table.insert(parts, w)
				end
			end
		end
		table.insert(rings, r)
		return r
	end
	if L_RINGS then
		-- 1) тонкое быстрое кольцо из коротких штрихов (cyan), почти горизонтальное, с наклоном
		addRing({ name = "dash", n = 28, color = CYAN, w = 0.06, h = 0.06, shape = nil, len = function() return 0.32 end,
			radius = 2.6, tilt = CFrame.Angles(math.rad(78), 0, math.rad(12)), w0 = 1.6, w1 = 9, dir = 1, delay = 0.0, spread = 0.35 })
		-- 2) толстые неравные дуги (violet) — «ломаное» кольцо с большими разрывами
		addRing({ name = "arcs", n = 7, color = VIOLET, w = 0.22, h = 0.12, len = function(i) return ({ 1.1, 0.5, 1.6, 0.7, 0.9, 1.3, 0.4 })[(i - 1) % 7 + 1] end,
			radius = 3.3, tilt = CFrame.Angles(math.rad(-35), math.rad(40), 0), w0 = -0.9, w1 = -5.5, dir = -1, delay = 0.15, spread = 0.3 })
		-- 3) двойные рельсы (blue): две параллельные тонкие колеи + поперечные связи (n чётное)
		addRing({ name = "rails", n = 36, color = BLUE, w = 0.05, h = 0.05, len = function(i) return (i % 3 == 0) and 0.5 or 0.45 end,
			radius = 1.95, tilt = CFrame.Angles(math.rad(20), math.rad(-60), math.rad(70)), w0 = 1.1, w1 = 7, dir = 1, delay = 0.3, spread = 0.4, rails = true })
		-- 4) терновое кольцо (deep violet + шипы наружу), медленное, наклонено к камере удара
		addRing({ name = "thorn", n = 18, color = DEEP, w = 0.1, h = 0.1, len = function() return 0.62 end, spike = true, spikeColor = VIOLET,
			radius = 4.1, tilt = CFrame.Angles(math.rad(90), 0, 0), w0 = 0.5, w1 = 3.5, dir = -1, delay = 0.45, spread = 0.35 })
		-- 5) пунктир из бусин (white-cyan) — малый внутренний орбитал
		addRing({ name = "beads", n = 14, color = WHITE, w = 0.13, h = 0.13, shape = Enum.PartType.Ball, len = function() return 0.13 end,
			radius = 1.2, tilt = CFrame.Angles(0, 0, math.rad(55)), w0 = -2.2, w1 = -12, dir = -1, delay = 0.55, spread = 0.25 })
	end

	-- ========== PREDATOR EYE: 3 пятиугольных слоя в глубину + узлы + сходящиеся лучи ==========
	local pent = { layers = {}, rays = {} }
	if L_PENT then
		for li, spec in ipairs({ { r = 1.25, depth = 0.0, col = CYAN, w = 0.06, rot = 1 }, { r = 1.75, depth = -0.45, col = BLUE, w = 0.08, rot = -1 },
			{ r = 2.35, depth = -0.9, col = VIOLET, w = 0.1, rot = 0.6 } }) do
			local L = { spec = spec, edges = {}, nodes = {} }
			for e = 1, 5 do
				local ep = mk(nil, spec.col, Vector3.new(spec.w, spec.w, 1))
				local np = mk(Enum.PartType.Ball, li == 1 and WHITE or spec.col, Vector3.new(0.18, 0.18, 0.18) * (1 + li * 0.15))
				table.insert(L.edges, { part = ep, fly = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-0.5, 1)).Unit })
				table.insert(L.nodes, { part = np, fly = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-0.5, 1)).Unit })
				table.insert(parts, ep)
				table.insert(parts, np)
			end
			table.insert(pent.layers, L)
		end
		for i = 1, 5 do
			local rp = mk(nil, CYAN, Vector3.new(0.035, 0.035, 1))
			table.insert(pent.rays, rp)
			table.insert(parts, rp)
		end
	end

	-- ========== ОБЪЁМНАЯ УДАРНАЯ ВОЛНА ==========
	-- (1) кольцо из толстых клиньев поперёк удара, расширяется; (2) конус тонких лучей вперёд; (3) тёмное ядро + белое
	-- ядро (коротко); волна смещена вперёд по удару, а не одинаково во все стороны
	local shock = { wedges = {}, rays = {} }
	if L_SHOCK then
		local nw = math.floor(20 * Q)
		for i = 1, nw do
			local w = Instance.new("WedgePart")
			w.Anchored, w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = true, false, false, false, false
			w.Material = Enum.Material.Neon
			w.Color = (i % 3 == 0) and CYAN or (i % 3 == 1) and BLUE or VIOLET
			w.Size = Vector3.new(0.08, 0.3, 0.9)
			w.Transparency = 1
			w.Parent = fx
			table.insert(shock.wedges, { part = w, a = (i - 1) / nw * 2 * math.pi + rng:NextNumber(-0.08, 0.08), k = rng:NextNumber(0.8, 1.2) })
			table.insert(parts, w)
		end
		for i = 1, math.floor(14 * Q) do
			local p = mk(nil, (i % 2 == 0) and CYAN or WHITE, Vector3.new(0.05, 0.05, 1))
			local az, el = rng:NextNumber(-0.55, 0.55), rng:NextNumber(-0.4, 0.5)
			table.insert(shock.rays, { part = p, d = (K:VectorToWorldSpace(Vector3.new(math.sin(az), math.sin(el), -math.cos(az) * math.cos(el)))).Unit,
				L = rng:NextNumber(1.5, 3.5), delay = rng:NextNumber(0, 0.04) })
			table.insert(parts, p)
		end
		shock.dark = mk(Enum.PartType.Ball, DARK, Vector3.new(1, 1, 1))
		shock.dark.Material = Enum.Material.SmoothPlastic
		shock.core = mk(Enum.PartType.Ball, WHITE, Vector3.new(1, 1, 1))
		table.insert(parts, shock.dark)
		table.insert(parts, shock.core)
	end
	player:SetAttribute("EH_SVFX_COUNT", #fx:GetDescendants())

	-- ---------- HUD/камера ----------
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
	-- эффекты экипированной ауры (не Event Horizon) скрываются на время теста и возвращаются после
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
	-- тренировочный манекен плейса локально скрыт на время теста (закрывал ракурс «спереди»), потом возвращается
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
	-- ракурсы в осях удара K (−Z = вперёд по удару): спереди (навстречу удару), сбоку, 45°
	local VIEWS = { front = Vector3.new(0.6, 1.2, -9.5), side = Vector3.new(9.5, 1.0, -0.4), ["45"] = Vector3.new(6.8, 1.6, -6.6) }
	local camOff = (VIEWS[view] or VIEWS["45"]) * 1.25

	-- ---------- главный цикл ----------
	local tScene, frames, updSum, updMax = 0, 0, 0, 0
	local hitT = nil
	local BIND = "EH_SpatialVFX_Test"
	local done = false
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function(dt)
		local clk = os.clock()
		dt = math.min(dt, 1 / 20)
		local fz = player:GetAttribute("EH_SVFX_FREEZE")
		local spd = math.clamp(tonumber(player:GetAttribute("EH_SVFX_SPEED")) or 1, 0.05, 1)
		if not (fz and tScene >= fz) then
			-- hitstop: сцена стоит 0.12 с, но таймер (для волны) идёт по своим часам ниже
			if hitT and hitT < HITSTOP then
				hitT += dt * spd
			else
				tScene += dt * spd
			end
		end
		local t = tScene
		if t >= T_IMPACT and not hitT then
			hitT = 0
		end
		local after = hitT and math.max(0, t - T_IMPACT) or 0 -- секунды после hitstop
		local inHit = hitT and hitT < HITSTOP
		frames += 1
		local np = 0

		-- кривые: заряд, сжатие
		local charge = smooth((t - T_ASSEMBLE) / (T_CHARGE - T_ASSEMBLE))
		local comp = easeIn((t - T_CHARGE) / (T_COMPRESS - T_CHARGE), 2.6) -- 0→1 перед контактом
		if hitT then
			comp = 1
		end

		-- ===== кольца =====
		for _, r in ipairs(rings) do
			local sp = r.spec
			-- угол: интеграл скорости (медленно → разгон к заряду → максимум в сжатии)
			local ang = sp.w0 * t + sp.w1 * (charge * 0.6 + comp * 0.4) * math.min(t, T_IMPACT) * 0.35
			local radius = sp.radius * (1 + 0.06 * math.sin(t * 3 + sp.radius)) * (1 - 0.78 * comp)
			local axis = K * sp.tilt * CFrame.Angles(0, ang, 0)
			for i, s in ipairs(r.segs) do
				local a = s.a
				local local_ = Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
				local tang = Vector3.new(-math.sin(a), 0, math.cos(a))
				local base = axis * CFrame.fromMatrix(local_, tang, Vector3.yAxis)
				-- сборка: сегмент прилетает из разброса и «защёлкивается»
				local g = easeOut((t - s.delay) / 0.45, 3)
				local alpha = (t < s.delay) and 1 or (1 - g) * 0.85
				local cf = base
				if g < 1 then
					cf = CFrame.new(s.scatter * (1 - g)) * base
				end
				local len = s.len * (radius / sp.radius) * math.max(0.3, g)
				local w, h = sp.w, sp.h
				if after > 0 then
					-- разрушение: сегменты разлетаются по удару и радиально, тают
					local u = clamp01(after / 0.7)
					local push = K:VectorToWorldSpace(Vector3.new(0, 0, -1)) * 6 * easeOut(u, 2) + s.fly * 3.5 * easeOut(u, 2)
					cf = CFrame.new(push) * base * CFrame.Angles(u * 4 * s.fly.X, u * 5 * s.fly.Y, u * 3 * s.fly.Z)
					alpha = 0.15 + 0.85 * easeIn(u, 1.3)
					len *= (1 - 0.6 * u)
				end
				-- в момент сжатия кольца светлеют к белому
				s.part.Color = sp.color:Lerp(WHITE, 0.55 * comp * (hitT and 1 - clamp01(after / 0.2) or 1))
				s.part.Size = Vector3.new(w, h, math.max(len, 0.05))
				if sp.shape == Enum.PartType.Ball then
					s.part.Size = Vector3.new(w, w, w) * (1 + 0.6 * comp)
				end
				s.part.Transparency = alpha
				np += 1
				parts[np] = s.part
				cfs[np] = cf
				if sp.rails then -- вторая колея: смещение по оси кольца
					cfs[np] = cf * CFrame.new(0, (i % 2 == 0) and 0.12 or -0.12, 0)
				end
				if s.spike then
					local sz = 0.5 * (0.5 + 0.9 * charge) * (1 + 0.6 * comp)
					s.spike.Size = Vector3.new(0.06, sz, 0.24)
					s.spike.Transparency = alpha
					np += 1
					parts[np] = s.spike
					cfs[np] = cf * CFrame.new(sz * 0.5 + 0.05, 0, 0) * CFrame.Angles(0, 0, -math.pi / 2)
				end
			end
		end

		-- ===== Predator Eye =====
		if #pent.layers > 0 then
			local appear = smooth((t - 0.5) / 0.6)
			local lock = smooth((t - 1.3) / 0.5) -- фиксация на мяче
			local pulse = 1 + 0.06 * math.sin(t * 14) * charge
			for li, L in ipairs(pent.layers) do
				local sp = L.spec
				local rr = sp.r * pulse * (1 + 0.8 * (1 - appear)) * (1 - 0.7 * comp)
				-- плоскость прицела перпендикулярна удару, со стороны бьющего (за мячом), слои уходят в глубину
				local spin = sp.rot * (t * 0.6 + charge * 1.2 + comp * 2.5) + (1 - lock) * sp.rot * 1.5 + li * 0.4
				local plane = K * CFrame.new(0, 0, 0.9 + (-sp.depth) * (1 - 0.6 * comp)) * CFrame.Angles(0, 0, spin)
				local corners = {}
				for c = 1, 5 do
					local a = (c - 1) / 5 * 2 * math.pi + math.pi / 2
					corners[c] = plane:PointToWorldSpace(Vector3.new(math.cos(a) * rr, math.sin(a) * rr, 0))
				end
				for e = 1, 5 do
					local a, b = corners[e], corners[e % 5 + 1]
					local edge, node = L.edges[e], L.nodes[e]
					local mid, len = (a + b) / 2, (b - a).Magnitude
					local cfE = CFrame.lookAt(mid, b)
					local cfN = CFrame.new(a)
					local alpha = 1 - appear * (0.9 - 0.1 * li * 0)
					if after > 0 then
						local u = clamp01(after / 0.55)
						cfE = CFrame.new(edge.fly * 4 * easeOut(u, 2)) * cfE * CFrame.Angles(u * 3, u * 4, 0)
						cfN = CFrame.new(node.fly * 3 * easeOut(u, 2)) * cfN
						alpha = 0.1 + 0.9 * easeIn(u, 1.2)
					end
					edge.part.Size = Vector3.new(sp.w, sp.w, math.max(len * (after > 0 and 0.6 or 1), 0.05))
					edge.part.Color = sp.col:Lerp(WHITE, 0.4 * comp)
					edge.part.Transparency = alpha
					node.part.Transparency = alpha
					np += 1; parts[np] = edge.part; cfs[np] = cfE
					np += 1; parts[np] = node.part; cfs[np] = cfN
				end
				if li == #pent.layers then -- сходящиеся к мячу лучи от внешних углов
					for i, rp in ipairs(pent.rays) do
						local a = corners[i]
						local tip = a:Lerp(C, 0.25 + 0.75 * charge)
						local mid, len = (a + tip) / 2, (tip - a).Magnitude
						rp.Size = Vector3.new(0.035, 0.035, math.max(len, 0.05))
						rp.Transparency = (hitT and 1) or (1 - 0.75 * charge * appear)
						np += 1; parts[np] = rp; cfs[np] = CFrame.lookAt(mid, tip)
					end
				end
			end
		end

		-- ===== ударная волна =====
		if shock.dark then
			local fwd = K:VectorToWorldSpace(Vector3.new(0, 0, -1))
			if hitT then
				local hs = clamp01(hitT / HITSTOP) -- во время hitstop волна «набухает»
				local u = clamp01(after / 0.5)
				-- тёмное ядро сжатия (сначала), затем короткое бело-голубое ядро
				local dk = (hs < 1) and (0.4 + 1.4 * hs) or (1.8 * (1 - easeOut(u * 3, 2)))
				shock.dark.Size = Vector3.new(1, 1, 1) * math.max(dk, 0.01)
				shock.dark.Transparency = (hs < 1) and 0.15 or (0.15 + 0.85 * clamp01(u * 3))
				local ck = (hs < 1) and 0 or (0.9 * (1 - easeOut(u * 4, 2)))
				shock.core.Size = Vector3.new(1, 1, 1) * math.max(ck * 1.3, 0.01)
				shock.core.Color = WHITE:Lerp(CYAN, clamp01(u * 4))
				shock.core.Transparency = (ck < 0.02) and 1 or 0.05
				np += 1; parts[np] = shock.dark; cfs[np] = CFrame.new(C)
				np += 1; parts[np] = shock.core; cfs[np] = CFrame.new(C + fwd * 0.2)
				-- кольцо клиньев: расширяется в плоскости поперёк удара и уезжает вперёд (направленно)
				local R = 0.6 + 3.2 * easeOut(u, 2.4)
				for _, w in ipairs(shock.wedges) do
					local radial = K:VectorToWorldSpace(Vector3.new(math.cos(w.a), math.sin(w.a), 0))
					local pos = C + radial * R * w.k + fwd * (0.3 + 2.2 * easeOut(u, 2))
					w.part.Size = Vector3.new(0.06, 0.25 * (1 - u) + 0.04, 0.5 + 0.9 * (1 - u))
					w.part.Transparency = (hs < 1) and 1 or (0.05 + 0.95 * easeIn(u, 1.4))
					np += 1; parts[np] = w.part
					cfs[np] = CFrame.lookAt(pos, pos + radial + fwd * 0.6)
				end
				for _, ry in ipairs(shock.rays) do
					local uu = clamp01((after - ry.delay) / 0.35)
					local len = ry.L * easeOut(uu, 3) * (1 - 0.7 * easeIn(uu, 2))
					local a = C + ry.d * (0.7 + ry.L * 0.6 * easeOut(uu, 2))
					ry.part.Size = Vector3.new(0.05, 0.05, math.max(len, 0.05))
					ry.part.Transparency = (hs < 1 or uu <= 0) and 1 or (0.05 + 0.95 * easeIn(uu, 1.5))
					np += 1; parts[np] = ry.part; cfs[np] = CFrame.lookAt(a, a + ry.d)
				end
			else
				shock.dark.Transparency, shock.core.Transparency = 1, 1
				for _, w in ipairs(shock.wedges) do
					w.part.Transparency = 1
				end
				for _, ry in ipairs(shock.rays) do
					ry.part.Transparency = 1
				end
			end
		end
		if np > 0 then
			for i = #parts, np + 1, -1 do
				parts[i] = nil
				cfs[i] = nil
			end
			workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end

		-- ===== камера: медленный параллакс-облёт, FOV-punch и короткая направленная тряска в контакте =====
		local orbit = CFrame.Angles(0, math.rad(8) * math.sin(t * 0.6), 0)
		local push = 1 - 0.12 * smooth((t - T_ASSEMBLE) / (T_COMPRESS - T_ASSEMBLE))
		local camPos = (K * orbit):PointToWorldSpace(camOff * push)
		local cf = CFrame.lookAt(camPos, C + Vector3.new(0, 0.3, 0))
		local fov = 50 - 6 * comp
		if hitT then
			local k = inHit and 1 or math.max(0, 1 - after / 0.25)
			local fwdv = cf:VectorToObjectSpace(K:VectorToWorldSpace(Vector3.new(0, 0, -1)))
			cf = cf * CFrame.new(fwdv.X * 0.12 * k * math.sin(os.clock() * 70), 0.06 * k * math.sin(os.clock() * 53), 0)
			fov = 44 + 10 * easeOut(clamp01(after / 0.2), 2) - 4 * clamp01(after / 0.8)
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = cf
		camera.FieldOfView = fov

		local ms = (os.clock() - clk) * 1000
		updSum += ms
		updMax = math.max(updMax, ms)
		if t >= T_END then
			done = true
		end
	end)
	local tWall = os.clock()
	while not done do
		task.wait()
	end
	player:SetAttribute("EH_SVFX_UPD_MS", string.format("avg=%.3f max=%.3f parts=%d", updSum / math.max(frames, 1), updMax, #parts))
	player:SetAttribute("EH_SVFX_FPS", math.floor(frames / (os.clock() - tWall) + 0.5))
	pcall(function() RunService:UnbindFromRenderStep(BIND) end)
	fx:Destroy()
	camera.CameraType, camera.CFrame, camera.FieldOfView = oldType, oldCF, oldFov
	camera.CameraType = Enum.CameraType.Custom
	for _, g in ipairs(hidden) do
		g.Enabled = true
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
		warn("[EH_SpatialVFX_Test] " .. tostring(err))
		pcall(function() RunService:UnbindFromRenderStep("EH_SpatialVFX_Test") end)
		local f = workspace:FindFirstChild("EH_SpatialVFX_FX")
		if f then
			f:Destroy()
		end
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		running = false
	end
end

do -- панель внизу справа
	local gui = Instance.new("ScreenGui")
	gui.Name = "EH_SpatialVFXPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(1, 1)
	frame.Position = UDim2.new(1, -16, 1, -16)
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
	title.Text = "EH_SpatialVFX — этап A"
	title.Parent = frame
	local function btn(text, cb)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(194, 32)
		b.BackgroundColor3 = Color3.fromRGB(30, 50, 140)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 14
		b.Text = text
		b.Parent = frame
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		b.Activated:Connect(cb)
	end
	btn("Спереди (Y)", function() task.spawn(safeRun, "front") end)
	btn("Под 45° (N)", function() task.spawn(safeRun, "45") end)
	btn("Сбоку (M)", function() task.spawn(safeRun, "side") end)
end
UIS.InputBegan:Connect(function(input, gp)
	if gp then
		return
	end
	if input.KeyCode == Enum.KeyCode.Y then
		task.spawn(safeRun, "front")
	elseif input.KeyCode == Enum.KeyCode.N then
		task.spawn(safeRun, "45")
	elseif input.KeyCode == Enum.KeyCode.M then
		task.spawn(safeRun, "side")
	end
end)
player:GetAttributeChangedSignal("EH_SVFX"):Connect(function()
	local v = player:GetAttribute("EH_SVFX")
	if v then
		player:SetAttribute("EH_SVFX", nil)
		task.spawn(safeRun, v)
	end
end)
