--!nonstrict
-- EH_FootballImpact_Test — изолированный прототип: ОДИН удар ногой по мячу с рисованной 2D-вспышкой контакта.
-- Отдельный LocalScript. НЕ трогает AbilityTest / v23 / BXAnims / BXAnimsV24 / V24CineTest / EH_BallOrbitTest.
-- Анимация: ReplicatedStorage.BXAnimsV24.V_Run_TurnKick (только чтение), разбег — BXAnims.MX_Sprint (только чтение).
-- 2D: атлас EH_KickContact_2D (14 кадров 256², сетка 4x4 в 1024²) на BillboardGui (кадр выбирается ImageRectOffset).
--     Ось рисунка +X = вектор вылета мяча: каждый кадр поворачиваем на экранный угол проекции вектора вылета.
-- Запуск в Play: кнопки внизу справа, или U — ракурс 3/4 (со стороны бьющей ноги), I — сбоку от бьющей ноги.
-- Отладка: атрибут игрока EH_KICK = "34" | "side"; EH_KICK_FREEZE = t (стоп-кадр сцены на секунде t).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local RS = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- атлас рисованной вспышки (загружается отдельно; можно переопределить атрибутом EH_KICK_ATLAS)
local ATLAS = "rbxassetid://131196180401025" -- EH_KickContact_2D_atlas_4x4.png (загружен 27.10.2026)
local N_FRAMES, CELL, GRID = 14, 256, 4
local DRAW_FPS = 24 -- рисованные кадры идут «на единицах» 24 к/с в реальном времени, независимо от замедления 3D
local F_CONTACT_DRAWN = 5 -- первый кадр контакта в рисунке (1–4 — подготовка)

local VIOLET = Color3.fromRGB(150, 60, 255)
local MAGENTA = Color3.fromRGB(255, 70, 190)
local INDIGO = Color3.fromRGB(58, 24, 150)

local running = false

local function clamp01(x)
	return math.clamp(x, 0, 1)
end
local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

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
local BODY = { HumanoidRootPart = true, Head = true, UpperTorso = true, LowerTorso = true, LeftUpperArm = true, LeftLowerArm = true,
	LeftHand = true, RightUpperArm = true, RightLowerArm = true, RightHand = true, LeftUpperLeg = true, LeftLowerLeg = true,
	LeftFoot = true, RightUpperLeg = true, RightLowerLeg = true, RightFoot = true }

local function run(view)
	if running then
		return
	end
	running = true
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local rFoot = char and char:FindFirstChild("RightFoot")
	if not (hum and hrp and rFoot and hum.RigType == Enum.HumanoidRigType.R15) then
		running = false
		warn("[EH_FootballImpact_Test] нужен R15-персонаж")
		return
	end
	local kickKeys, kickLen = loadClip(require(RS:WaitForChild("BXAnimsV24")), "V_Run_TurnKick")
	local sprintKeys = loadClip(require(RS:WaitForChild("BXAnims")), "MX_Sprint")
	local motors = {}
	for k, pth in pairs(JOINTS) do
		local p = char:FindFirstChild(pth[1])
		motors[k] = p and p:FindFirstChild(pth[2])
	end
	local fx = Instance.new("Folder")
	fx.Name = "EH_FootballImpact_FX"
	fx.Parent = workspace

	-- геометрия сцены: мяч в 9 studs перед героем; K — кадр удара (как в v24: удар по направлению look)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char, fx }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local function groundY(p)
		local r = workspace:Raycast(p + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), params)
		return r and r.Position.Y or (p.Y - 3)
	end
	local look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z).Unit
	local right = look:Cross(Vector3.yAxis).Unit
	local up = Vector3.yAxis
	local ballG = hrp.Position + look * 9
	local gy = groundY(ballG)
	local ballPos = Vector3.new(ballG.X, gy + 0.625, ballG.Z)
	local Kpos = ballPos - right * 0.38 + Vector3.new(0, 3 - 0.625, 0)
	local K = CFrame.lookAt(Kpos, Kpos + look)
	local function KP(x, y, z)
		return K:PointToWorldSpace(Vector3.new(x, y, z))
	end
	local heroHome = hrp.CFrame
	local launchDir = (look + up * 0.14).Unit

	local oldAnch, oldWS, oldJP = hrp.Anchored, hum.WalkSpeed, hum.JumpPower
	hrp.Anchored = true
	hum.WalkSpeed, hum.JumpPower = 0, 0
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
			tr:Stop(0)
		end
	end

	-- мяч проекта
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
		ball.Color = Color3.fromRGB(240, 242, 255)
		ball.Parent = fx
	end
	ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch = true, false, false, false
	ball.CFrame = CFrame.new(ballPos)
	-- короткий узкий след мяча (без текстуры: только градиент, сужается в ноль)
	local bA0 = Instance.new("Attachment")
	bA0.Position = Vector3.new(0, 0.16, 0)
	bA0.Parent = ball
	local bA1 = Instance.new("Attachment")
	bA1.Position = Vector3.new(0, -0.16, 0)
	bA1.Parent = ball
	local bTrail = Instance.new("Trail")
	bTrail.Attachment0, bTrail.Attachment1 = bA0, bA1
	bTrail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, MAGENTA), ColorSequenceKeypoint.new(0.5, VIOLET), ColorSequenceKeypoint.new(1, INDIGO) })
	bTrail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	bTrail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	bTrail.LightEmission, bTrail.LightInfluence, bTrail.Brightness = 1, 0, 1.4
	bTrail.Lifetime = 0.16
	bTrail.FaceCamera = true
	bTrail.Enabled = false
	bTrail.Parent = ball

	-- узкая энергия стопы: смазанный след стопы на замахе и хлёсте (тонкий, сужается)
	local fA0 = Instance.new("Attachment")
	fA0.Position = Vector3.new(0, 0.12, 0.3)
	fA0.Parent = rFoot
	local fA1 = Instance.new("Attachment")
	fA1.Position = Vector3.new(0, 0.12, -0.35)
	fA1.Parent = rFoot
	local fTrail = Instance.new("Trail")
	fTrail.Attachment0, fTrail.Attachment1 = fA0, fA1
	fTrail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, MAGENTA), ColorSequenceKeypoint.new(0.6, VIOLET), ColorSequenceKeypoint.new(1, INDIGO) })
	fTrail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	fTrail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	fTrail.LightEmission, fTrail.LightInfluence, fTrail.Brightness = 1, 0, 1.2
	fTrail.Lifetime = 0.12
	fTrail.Enabled = false
	fTrail.Parent = rFoot

	-- лепестки (свой меш EH_Petal из EH_VFX)
	local petals = {}
	local petalSrc = RS:FindFirstChild("EH_VFX") and RS.EH_VFX:FindFirstChild("EH_BallOrbit") and RS.EH_VFX.EH_BallOrbit:FindFirstChild("EH_Petal")
	local prng = Random.new(27)
	if petalSrc then
		for i = 1, 8 do
			local p = petalSrc:Clone()
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			p.Color = Color3.fromRGB(255, 205, 230)
			p.Transparency = 1
			p.Parent = fx
			petals[i] = { part = p, size = petalSrc.Size * prng:NextNumber(1.2, 2.2),
				vel = (launchDir * prng:NextNumber(2, 6) + Vector3.new(prng:NextNumber(-1.5, 1.5), prng:NextNumber(0.5, 2.5), prng:NextNumber(-1.5, 1.5))),
				axis = Vector3.new(prng:NextNumber(-1, 1), prng:NextNumber(-1, 1), prng:NextNumber(-1, 1)).Unit, spin = prng:NextNumber(5, 11) }
		end
	end

	-- 2D-вспышка: BillboardGui в точке контакта, AlwaysOnTop (иначе плоскость рисунка уходит под землю и обрезается снизу —
	-- проверено в Play). Читаемость мяча держится за счёт отрицательного пространства в самом рисунке.
	local atlas = player:GetAttribute("EH_KICK_ATLAS") or ATLAS
	local bbA = Instance.new("Attachment")
	bbA.Parent = workspace.Terrain
	local bb = Instance.new("BillboardGui")
	bb.Name = "EH_KickContact_2D"
	bb.Adornee = bbA
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Brightness = 1.4
	bb.ClipsDescendants = false
	local BB_STUDS = 6.4
	bb.Size = UDim2.new(BB_STUDS, 0, BB_STUDS, 0)
	bb.Enabled = false
	bb.Parent = player.PlayerGui
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Image = atlas
	img.ImageRectSize = Vector2.new(CELL, CELL)
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Size = UDim2.fromScale(1, 1)
	img.Parent = bb
	local CONTACT_PX = Vector2.new(0.34, 0.52) -- точка контакта в рисунке (доля кадра)
	-- Мяч ПОВЕРХ рисунка: AlwaysOnTop-рисунок иначе закрывает мяч (проверено в Play), а без AlwaysOnTop
	-- плоскость рисунка уходит под землю. Решение: копия мяча во ViewportFrame в отдельном AlwaysOnTop-billboard,
	-- который ближе к камере, чем рисунок. Камера ViewportFrame стоит в позиции игровой камеры и смотрит в центр
	-- billboard с FOV, равным его угловому размеру, → копия совпадает с настоящим мячом по месту и размеру.
	local OV_STUDS = 2.2
	local ovA = Instance.new("Attachment")
	ovA.Parent = workspace.Terrain
	local ov = Instance.new("BillboardGui")
	ov.Name = "EH_KickBallOverlay"
	ov.Adornee = ovA
	ov.AlwaysOnTop = true
	ov.LightInfluence = 0
	ov.Size = UDim2.new(OV_STUDS, 0, OV_STUDS, 0)
	ov.Enabled = false
	ov.Parent = player.PlayerGui
	local vpf = Instance.new("ViewportFrame")
	vpf.BackgroundTransparency = 1
	vpf.Size = UDim2.fromScale(1, 1)
	vpf.Ambient = Color3.fromRGB(215, 215, 225) -- светлее: в ViewportFrame нет освещения мира, иначе мяч сереет
	vpf.LightColor = Color3.fromRGB(255, 255, 255)
	vpf.Parent = ov
	local vpCam = Instance.new("Camera")
	vpCam.Parent = vpf
	vpf.CurrentCamera = vpCam
	local ballCopies = {}
	for _, d in ipairs(fx:GetDescendants()) do
		if d:IsA("BasePart") and d ~= ball and (d.Name == "Patch" or d.Name == "Seam") or d == ball then
			local c = d:Clone()
			for _, ch in ipairs(c:GetChildren()) do
				if not ch:IsA("DataModelMesh") and not ch:IsA("SurfaceAppearance") then
					ch:Destroy()
				end
			end
			c.Parent = vpf
			table.insert(ballCopies, { src = d, dst = c })
		end
	end
	local function updOverlay(on)
		ov.Enabled = on
		if not on then
			return
		end
		local camPos = camera.CFrame.Position
		local P = ball.Position
		-- billboard копии мяча выдвинут к камере по лучу на мяч: на экране то же место, но по глубине он
		-- всегда ближе рисунка (AlwaysOnTop-billboard'ы сортируются по расстоянию) — проверено сбоку в Play
		local toCam = (camPos - P).Unit
		local Pb = P + toCam * 1.6
		ovA.WorldPosition = Pb
		local dist = (Pb - camPos).Magnitude
		vpCam.CFrame = CFrame.lookAt(camPos, P, camera.CFrame.UpVector)
		vpCam.FieldOfView = math.deg(2 * math.atan(OV_STUDS / 2 / dist))
		vpf.LightDirection = -camera.CFrame.LookVector + Vector3.new(0, -0.5, 0)
		for _, bc in ipairs(ballCopies) do
			bc.dst.CFrame = bc.src.CFrame
		end
	end
	local function setDrawn(i, angDeg)
		if i < 1 or i > N_FRAMES then
			bb.Enabled = false
			return
		end
		bb.Enabled = true
		local c = i - 1
		img.ImageRectOffset = Vector2.new((c % GRID) * CELL, math.floor(c / GRID) * CELL)
		-- вращаем вокруг ТОЧКИ КОНТАКТА: центр картинки смещён так, чтобы пиксель контакта лёг в центр billboard
		local th = math.rad(angDeg)
		local off = Vector2.new(0.5 - CONTACT_PX.X, 0.5 - CONTACT_PX.Y)
		local r = Vector2.new(off.X * math.cos(th) - off.Y * math.sin(th), off.X * math.sin(th) + off.Y * math.cos(th))
		img.Position = UDim2.fromScale(0.5 + r.X, 0.5 + r.Y)
		img.Rotation = angDeg
	end

	-- скрыть HUD и эффекты экипированной ауры (палитра только Event Horizon)
	local hidden, hiddenFx, hiddenParts = {}, {}, {}
	for _, g in ipairs(player.PlayerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g.Enabled then
			g.Enabled = false
			table.insert(hidden, g)
		end
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	end)
	local ours = { [fA0] = true, [fA1] = true, [fTrail] = true }
	local function hideAura()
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
				if not ours[d] then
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

	-- тайминг (сцена ~3.3 с): разбег 0.6 с → клип удара; замедление 0.45× на последних кадрах замаха;
	-- контакт определяется по РЕАЛЬНОМУ касанию поверхности стопы и мяча (окно клипа 0.30–0.50 с), запасной — 0.41 с;
	-- hitstop 3 кадра (рисунок в это время продолжает играть), затем 0.6× → 1×
	local SPRINT_T = 0.6
	local SPRINT_SPEED = 12.8
	local CONTACT_FALLBACK = 0.41
	local SLOW_FROM, SLOW_RATE = 0.29, 0.45
	local HITSTOP = 3 / 30
	local cs0 = 13.5 / 30
	local root1 = kickKeys[1].pose.Root
	local entry = K * CFrame.new(root1.Position.X, 0, root1.Position.Z)
	local BALL_R = 0.625

	local sceneT, clipT = 0, 0
	local phase = "sprint"
	local contactAt, contactClock, contactPt = nil, nil, nil
	local flightT0 = nil
	local hrpWant, lastPose = nil, nil
	local frozenAt, frozenAcc = nil, 0
	local function clock()
		return (frozenAt or os.clock()) - frozenAcc
	end
	local function setPose(p)
		lastPose = p
		for k, m in pairs(motors) do
			if m and p[k] then
				m.Transform = p[k]
			end
		end
	end
	local stepConn = RunService.PreSimulation:Connect(function() -- поза пишется ПОСЛЕ анимаций AbilityTest (как в v24)
		if hrpWant then
			hrp.CFrame = hrpWant
		end
		if lastPose then
			for k, m in pairs(motors) do
				if m and lastPose[k] then
					m.Transform = lastPose[k]
				end
			end
		end
	end)
	local function footSurfDist()
		local lp = rFoot.CFrame:PointToObjectSpace(ball.Position)
		local hs = rFoot.Size / 2
		local q = Vector3.new(math.clamp(lp.X, -hs.X, hs.X), math.clamp(lp.Y, -hs.Y, hs.Y), math.clamp(lp.Z, -hs.Z, hs.Z))
		return (rFoot.CFrame:PointToWorldSpace(q) - ball.Position).Magnitude, rFoot.CFrame:PointToWorldSpace(q)
	end
	local function scaleNow()
		if phase == "kick" then
			if contactAt then
				if sceneT < contactAt + HITSTOP then
					return 0
				end
				return 0.6 + 0.4 * smooth((sceneT - contactAt - HITSTOP) / 0.2)
			end
			if clipT >= SLOW_FROM then
				return SLOW_RATE
			end
		end
		return 1
	end
	-- ракурсы (в осях K: +X — сторона бьющей ноги, −Z — направление удара)
	-- ракурсы (в осях K: +X — сторона бьющей ноги, −Z — направление удара). Настройка без перезапуска:
	-- атрибут EH_KICK_CAM_<34|side> = "x,y,z,fov" (позиция камеры в осях K в кадр контакта)
	local CAMS = { ["34"] = { 8.0, -1.9, -3.6, 46 }, side = { 9.6, -1.6, -0.6, 48 } } -- подобрано в Play: стопа у мяча не закрыта корпусом и мячом
	local function camSpec()
		local o = player:GetAttribute("EH_KICK_CAM_" .. view)
		if type(o) == "string" then
			local t = {}
			for v in string.gmatch(o, "[^,]+") do
				table.insert(t, tonumber(v))
			end
			if #t == 4 then
				return t
			end
		end
		return CAMS[view] or CAMS["34"]
	end
	local function shot()
		local k = smooth((clipT - 0.1) / (CONTACT_FALLBACK - 0.1))
		local after = contactAt and smooth((sceneT - contactAt - HITSTOP) / 0.7) or 0
		local sp = camSpec()
		-- до контакта: в кадре герой и мяч (цель — между тазом и мячом), лёгкий наезд; после — поворот вслед мячу
		local mid = char.LowerTorso.Position:Lerp(ballPos, 0.6)
		local aim = mid:Lerp(ball.Position, after)
		local c = KP(sp[1] * (1.12 - 0.12 * k), sp[2], sp[3] * (1.12 - 0.12 * k))
		-- после удара камера едет за мячом (мяч остаётся в кадре до конца полёта)
		local bd = ball.Position - ballPos
		c = c + bd * 0.6 * after + Vector3.new(0, 0.6 * after, 0)
		return CFrame.lookAt(c, aim), sp[4] + 3 * (1 - k) + 6 * after
	end

	camera.CameraType = Enum.CameraType.Scriptable
	local camCF = nil
	local shakeA = 0
	local log = {}
	local done = false
	local BIND = "EH_FootballImpact_Test"
	local drawnPrev = 0
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Last.Value, function(dt)
		if done then
			return
		end
		local fz = player:GetAttribute("EH_KICK_FREEZE")
		if fz and sceneT >= fz then
			if not frozenAt then
				frozenAt = os.clock()
			end
			camera.CameraType = Enum.CameraType.Scriptable
			if camCF then
				camera.CFrame = camCF
			end
			return
		end
		if frozenAt then
			frozenAcc += os.clock() - frozenAt
			frozenAt = nil
		end
		dt = math.min(dt, 1 / 20)
		local scale = scaleNow()
		sceneT += dt -- часы сцены идут в реальном времени; замедление/hitstop действуют на клип (clipT), рисунок — по своим часам
		if phase == "sprint" then
			local tleft = SPRINT_T - sceneT
			local pos = entry.Position + right * 0.6 - right * (SPRINT_SPEED * tleft)
			hrpWant = CFrame.lookAt(pos, pos + right)
			setPose(sampleClip(sprintKeys, (cs0 - tleft) % (16 / 30)))
			if sceneT >= SPRINT_T then
				phase = "kick"
				hrpWant = K
				clipT = 0
				fTrail.Enabled = true
			end
		else
			clipT = math.min(clipT + dt * scale, kickLen)
			setPose(sampleClip(kickKeys, clipT))
		end

		-- КОНТАКТ: первый кадр, где поверхность стопы касается мяча (≤ радиуса + 0.05) в окне клипа
		if phase == "kick" and not contactAt and clipT >= 0.30 then
			local dsurf, pt = footSurfDist()
			if (dsurf <= BALL_R + 0.05 and clipT <= 0.5) or clipT >= CONTACT_FALLBACK + 0.06 then
				contactAt = sceneT
				contactClock = clock()
				contactPt = pt
				log.contactClip = clipT
				log.contactSurf = dsurf
				log.contactFootCenter = (rFoot.Position - ball.Position).Magnitude
				player:SetAttribute("EH_KICK_CONTACT", string.format("scene=%.3f clip=%.3f (кадр клипа %.1f) surf=%.3f", sceneT, clipT, clipT * 30 + 1, dsurf))
				shakeA = 1
			end
		end
		-- вылет мяча после hitstop
		if contactAt and not flightT0 and sceneT >= contactAt + HITSTOP then
			flightT0 = sceneT
			bTrail.Enabled = true
			phase = "kick" -- клип продолжает follow-through
		end
		if flightT0 then
			local u = sceneT - flightT0
			local dist = 20 * (1 - math.exp(-u * 2.4))
			local p = ballPos + launchDir * dist + Vector3.new(0, -1.2 * u * u, 0)
			ball.CFrame = CFrame.new(p) * CFrame.fromAxisAngle(right, -u * 28)
			if u > 0.5 then
				bTrail.Enabled = false
			end
			if clipT > 0.75 then
				fTrail.Enabled = false
			end
		end

		-- рисунок: подготовка (кадры 1–4) в последние ~0.17 с реального времени перед контактом, дальше 5–14 по часам контакта
		local drawn = 0
		local anchorPt
		if contactClock then
			drawn = F_CONTACT_DRAWN + math.floor((clock() - contactClock) * DRAW_FPS)
			-- ядро рисунка — у мяча со стороны стопы (не на самой стопе): стопа остаётся видна, мяч рисуется поверх
			anchorPt = contactPt:Lerp(ballPos, 0.7)
		elseif phase == "kick" and clipT >= SLOW_FROM then
			local realLeft = (CONTACT_FALLBACK - clipT) / SLOW_RATE
			drawn = math.clamp(F_CONTACT_DRAWN - 1 - math.floor(realLeft * DRAW_FPS), 0, F_CONTACT_DRAWN - 1)
			local _, pt = footSurfDist()
			anchorPt = pt:Lerp(ball.Position, 0.7)
		end
		if drawn >= 1 and drawn <= N_FRAMES and anchorPt then
			bbA.WorldPosition = anchorPt
			local a = camera:WorldToViewportPoint(anchorPt)
			local b = camera:WorldToViewportPoint(anchorPt + launchDir * 2)
			local ang = math.deg(math.atan2(b.Y - a.Y, b.X - a.X))
			setDrawn(drawn, ang)
			updOverlay(true)
		else
			setDrawn(0, 0)
			updOverlay(false)
		end
		if drawn ~= drawnPrev then
			drawnPrev = drawn
			if drawn >= 1 and drawn <= N_FRAMES then
				table.insert(log, string.format("%.3f:%d", sceneT, drawn))
			end
		end

		-- лепестки: срываются в контакте и летят по вектору удара
		if contactClock then
			local u = clock() - contactClock
			for _, pt in ipairs(petals) do
				local s = smooth(u / 0.12) * (1 - smooth((u - 0.7) / 0.4))
				pt.part.Size = pt.size * math.max(s, 0.01)
				pt.part.Transparency = s < 0.02 and 1 or 0
				local pos = contactPt + pt.vel * (1 - math.exp(-u * 3)) / 3 * 1.6 + Vector3.new(0, -0.6 * u * u, 0)
				pt.part.CFrame = CFrame.new(pos) * CFrame.fromAxisAngle(pt.axis, u * pt.spin)
			end
		end

		local target, fov = shot()
		camCF = camCF and camCF:Lerp(target, 1 - math.exp(-dt * 12)) or target
		shakeA *= math.exp(-dt * 12)
		local tt = os.clock() * 40
		local sh = CFrame.new(math.noise(tt, 0.3) * shakeA * 0.18, math.noise(0.7, tt) * shakeA * 0.18, 0)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = camCF * sh
		camera.FieldOfView = fov

		if clipT >= kickLen - 1e-3 and sceneT > (contactAt or 0) + 1.3 then
			done = true
		end
	end)
	while not done do
		task.wait()
	end
	player:SetAttribute("EH_KICK_LOG", table.concat(log, " "))
	-- очистка
	pcall(function() RunService:UnbindFromRenderStep(BIND) end)
	stepConn:Disconnect()
	for _, m in pairs(motors) do
		if m then
			m.Transform = CFrame.identity
		end
	end
	hrp.CFrame = heroHome
	hrp.Anchored = oldAnch
	hum.WalkSpeed, hum.JumpPower = oldWS, oldJP
	for _, o in ipairs({ fA0, fA1, fTrail, bb, bbA, ov, ovA, fx }) do
		pcall(function() o:Destroy() end)
	end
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
	running = false
end

local function safeRun(view)
	local ok, err = pcall(run, view)
	if not ok then
		warn("[EH_FootballImpact_Test] " .. tostring(err))
		pcall(function() RunService:UnbindFromRenderStep("EH_FootballImpact_Test") end)
		local f = workspace:FindFirstChild("EH_FootballImpact_FX")
		if f then
			f:Destroy()
		end
		camera.CameraType = Enum.CameraType.Custom
		running = false
	end
end

-- панель (внизу справа, чтобы не пересекаться с панелью EH_BallOrbitTest)
do
	local gui = Instance.new("ScreenGui")
	gui.Name = "EH_FootballImpactTestPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(1, 1)
	frame.Position = UDim2.new(1, -16, 1, -16)
	frame.Size = UDim2.fromOffset(210, 118)
	frame.BackgroundColor3 = Color3.fromRGB(14, 12, 30)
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
	title.TextColor3 = Color3.fromRGB(200, 170, 255)
	title.Font = Enum.Font.Gotham
	title.TextSize = 12
	title.Text = "EH_FootballImpact_Test"
	title.Parent = frame
	local function btn(text, cb)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(194, 34)
		b.BackgroundColor3 = Color3.fromRGB(70, 35, 140)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 14
		b.Text = text
		b.Parent = frame
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		b.Activated:Connect(cb)
	end
	btn("Удар: 3/4 (U)", function()
		task.spawn(safeRun, "34")
	end)
	btn("Удар: сбоку (I)", function()
		task.spawn(safeRun, "side")
	end)
end

UIS.InputBegan:Connect(function(input, gp)
	if gp then
		return
	end
	if input.KeyCode == Enum.KeyCode.U then
		task.spawn(safeRun, "34")
	elseif input.KeyCode == Enum.KeyCode.I then
		task.spawn(safeRun, "side")
	end
end)
player:GetAttributeChangedSignal("EH_KICK"):Connect(function()
	local v = player:GetAttribute("EH_KICK")
	if v then
		player:SetAttribute("EH_KICK", nil)
		task.spawn(safeRun, v)
	end
end)
