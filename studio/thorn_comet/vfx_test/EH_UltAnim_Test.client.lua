--!nonstrict
-- EH_UltAnim_Test — изолированный тест анимации персонажа для ульты Event Horizon (удар ногой по мячу).
-- Анимация собирается в коде как KeyframeSequence (R15, 15 суставов, маркеры фаз WindUp/Peak/Contact/Hitstop/Release/FollowThrough/Landing/Hero/End), регистрируется через
-- AnimationClipProvider:RegisterAnimationClip (временный клип, работает ТОЛЬКО в Studio) и играется штатно через
-- Animator:LoadAnimation (Priority = Action4). Для live-игры клип нужно опубликовать как Animation-ассет.
-- НЕ трогает AbilityTest / v23 / BXAnims / BXAnimsV24 / V24CineTest / EH_BallOrbitTest / EH_SpatialVFX_Test / ауры.
-- Запуск в Play: клавиша H или кнопка «Ульта EH: анимация» справа вверху.
-- Атрибуты игрока: EH_UANIM = "auto"|"side"|"front"|"34" (камера); EH_UANIM_FREEZE = t (стоп-кадр на секунде t
--   клипа); EH_UANIM_SPEED = 0.05..1; EH_UANIM_STOP = true. EH_UANIM_RING = false — без кольца Kaiser; EH_UANIM_VFX = false — без кольца и шлейфа.
--   Наружу: EH_UANIM_FPS, EH_UANIM_LEN, EH_UANIM_CONTACT / EH_UANIM_RELEASE (время маркеров), EH_UANIM_PHASES (тайминги фаз).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local RS = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local rad = math.rad

-- ================= ПОЗЫ =================
-- Значения: { rx, ry, rz (градусы), px, py, pz (studs) } — Transform сустава в его собственной системе.
-- Ноги/руки: +rx — мах вперёд; колено/локоть: −rx/+rx — сгиб; Waist: −rx — наклон вперёд, ry — скрутка.
local function J(rx, ry, rz, px, py, pz)
	return { rx or 0, ry or 0, rz or 0, px or 0, py or 0, pz or 0 }
end

local POSES = {
	-- 0. Готовность: лёгкий присед, взгляд на мяч
	ready = {
		LowerTorso = J(0, 0, 0, 0, -0.15, 0),
		UpperTorso = J(-6), Head = J(-8),
		RightUpperLeg = J(10, 0, 2), RightLowerLeg = J(-18), RightFoot = J(8),
		LeftUpperLeg = J(12, 0, -2), LeftLowerLeg = J(-20), LeftFoot = J(8),
		RightUpperArm = J(-6, 0, 10), RightLowerArm = J(18),
		LeftUpperArm = J(-6, 0, -10), LeftLowerArm = J(18),
	},
	-- 1. Сбор энергии: глубокий присед, корпус вниз, руки отведены назад
	gather = {
		LowerTorso = J(-8, 0, 0, 0, -0.75, 0.15),
		UpperTorso = J(-28, 0, 0), Head = J(22),
		RightUpperLeg = J(48, 0, 6), RightLowerLeg = J(-78), RightFoot = J(30),
		LeftUpperLeg = J(42, 0, -6), LeftLowerLeg = J(-70), LeftFoot = J(28),
		RightUpperArm = J(-42, 0, 32), RightLowerArm = J(40), RightHand = J(0, 0, 10),
		LeftUpperArm = J(-42, 0, -32), LeftLowerArm = J(40), LeftHand = J(0, 0, -10),
	},
	gather2 = { -- дрожь удержания: чуть глубже
		LowerTorso = J(-10, 0, 0, 0, -0.82, 0.18),
		UpperTorso = J(-32, 3, 0), Head = J(26),
		RightUpperLeg = J(54, 0, 6), RightLowerLeg = J(-86), RightFoot = J(32),
		LeftUpperLeg = J(48, 0, -6), LeftLowerLeg = J(-80), LeftFoot = J(30),
		RightUpperArm = J(-50, 0, 38), RightLowerArm = J(46), RightHand = J(0, 0, 14),
		LeftUpperArm = J(-50, 0, -38), LeftLowerArm = J(46), LeftHand = J(0, 0, -14),
	},
	-- 2. Замах: вес переходит на опорную левую (таз смещён влево и наклонён над ней), таз и корпус
	--    скручены назад-вправо, правая нога отведена далеко назад. Взгляд остаётся на мяче.
	windup = {
		LowerTorso = J(4, -26, 6, -0.22, -0.34, 0.2),
		UpperTorso = J(6, -18, 3), Head = J(-10, 38, 0),
		RightUpperLeg = J(-75, 0, 8), RightLowerLeg = J(-85), RightFoot = J(-28),
		LeftUpperLeg = J(30, 24, -4), LeftLowerLeg = J(-40), LeftFoot = J(16),
		RightUpperArm = J(30, 0, -22), RightLowerArm = J(55),
		LeftUpperArm = J(60, 0, -68), LeftLowerArm = J(15),
	},
	windupPeak = { -- пик сжатия: максимальная скрутка назад к бьющей ноге (таз 40°, корпус 30°), весь вес на левой, колено опорной согнуто.
		-- Руки асимметричны: левая выброшена вперёд-в сторону как противовес, правая прижата перед грудью.
		LowerTorso = J(8, -40, 10, -0.3, -0.42, 0.28),
		UpperTorso = J(10, -30, 6), Head = J(-14, 60, 0),
		RightUpperLeg = J(-96, 0, 10), RightLowerLeg = J(-102), RightFoot = J(-34),
		LeftUpperLeg = J(36, 36, -4), LeftLowerLeg = J(-50), LeftFoot = J(20),
		RightUpperArm = J(42, 0, -24), RightLowerArm = J(72),
		LeftUpperArm = J(80, 0, -100), LeftLowerArm = J(10),
	},
	-- 3. Контакт: таз провернулся на ~48° за 0.08 с (почти прямо на цель, вращение продолжается в проводке), плечи ведут удар, корпус навис над мячом, голова вниз на мяч.
	--    Носок вытянут, голень почти прямая (snap). Правая рука уходит назад, левая — широко в сторону.
	contact = {
		LowerTorso = J(-4, 8, 4, -0.16, -0.32, -0.14),
		UpperTorso = J(-20, 6, -4), Head = J(-18, -12, 0),
		RightUpperLeg = J(50, 0, 4), RightLowerLeg = J(-8), RightFoot = J(-46),
		LeftUpperLeg = J(14, 8, -4), LeftLowerLeg = J(-34), LeftFoot = J(14),
		RightUpperArm = J(-58, 0, 26), RightLowerArm = J(36),
		LeftUpperArm = J(14, 0, -106), LeftLowerArm = J(22),
	},
	-- 3b. Hitstop: поза удержана на мяче, стопа чуть «вдавливает» мяч (подготовка к выпуску энергии)
	hitstop = {
		LowerTorso = J(-5, 7, 4, -0.16, -0.33, -0.15),
		UpperTorso = J(-21, 6, -4), Head = J(-18, -12, 0),
		RightUpperLeg = J(53, 0, 4), RightLowerLeg = J(-6), RightFoot = J(-47),
		LeftUpperLeg = J(14, 8, -4), LeftLowerLeg = J(-35), LeftFoot = J(14),
		RightUpperArm = J(-60, 0, 27), RightLowerArm = J(36),
		LeftUpperArm = J(12, 0, -108), LeftLowerArm = J(22),
	},
	-- 4. Хлёст: нога взрывом пробивает мяч и уходит вверх, таз продолжает вращение, опорная встаёт на носок,
	--    руки меняются местами (правая вперёд, левая вниз-назад) — читается передача энергии через всё тело
	whip = {
		LowerTorso = J(-12, 18, 2, -0.1, -0.18, -0.28),
		UpperTorso = J(6, 16, -2), Head = J(-4, -22, 0),
		RightUpperLeg = J(98, 0, 3), RightLowerLeg = J(-2), RightFoot = J(-50),
		LeftUpperLeg = J(-4, -16, -4), LeftLowerLeg = J(-20), LeftFoot = J(26),
		RightUpperArm = J(-18, 0, 56), RightLowerArm = J(20),
		LeftUpperArm = J(-16, 0, -110), LeftLowerArm = J(12),
	},
	-- 4a. Пик проводки: нога максимально высоко, корпус откинут назад, тело вытянуто в линию удара
	follow = {
		LowerTorso = J(-18, 28, -2, -0.04, -0.04, -0.42),
		UpperTorso = J(18, 30, -4), Head = J(6, -32, 0),
		RightUpperLeg = J(118, 0, 0), RightLowerLeg = J(-6), RightFoot = J(-48),
		LeftUpperLeg = J(-14, -18, -4), LeftLowerLeg = J(-10), LeftFoot = J(30),
		RightUpperArm = J(55, 0, 20), RightLowerArm = J(40),
		LeftUpperArm = J(-60, 0, -50), LeftLowerArm = J(25),
	},
	-- 4b. Приземление ноги после проводки
	landing = {
		LowerTorso = J(-10, 22, 0, 0, -0.45, -0.55),
		UpperTorso = J(-12, 14, 0), Head = J(8, -20, 0),
		RightUpperLeg = J(58, 0, 4), RightLowerLeg = J(-50), RightFoot = J(4),
		LeftUpperLeg = J(-24, -10, -4), LeftLowerLeg = J(-24), LeftFoot = J(26),
		RightUpperArm = J(-24, 0, 48), RightLowerArm = J(20),
		LeftUpperArm = J(28, 0, -66), LeftLowerArm = J(12),
	},
	-- 5. Поза героя: низкий выпад вперёд, левая рука вслед мячу, правая отведена назад, взгляд за мячом
	hero = {
		LowerTorso = J(-6, 18, 0, 0, -0.72, -0.62),
		UpperTorso = J(-14, 14, 0), Head = J(16, -20, 0),
		RightUpperLeg = J(72, 0, 4), RightLowerLeg = J(-78), RightFoot = J(6),
		LeftUpperLeg = J(-38, -8, -6), LeftLowerLeg = J(-24), LeftFoot = J(30),
		RightUpperArm = J(-55, 0, 35), RightLowerArm = J(25),
		LeftUpperArm = J(88, 0, -12), LeftLowerArm = J(5),
	},
	settle = {
		LowerTorso = J(0, -4, 0, 0, -0.18, -0.2),
		UpperTorso = J(-4), Head = J(-4),
		RightUpperLeg = J(12, 0, 2), RightLowerLeg = J(-16), RightFoot = J(4),
		LeftUpperLeg = J(6, 0, -2), LeftLowerLeg = J(-12), LeftFoot = J(6),
		RightUpperArm = J(-4, 0, 8), RightLowerArm = J(14),
		LeftUpperArm = J(-4, 0, -8), LeftLowerArm = J(14),
	},
}

-- Ключи: время, поза, стиль/направление сглаживания ДО этого ключа, маркер
local E, D = Enum.PoseEasingStyle, Enum.PoseEasingDirection
local KEYS = {
	{ t = 0.00, pose = "ready", s = E.Linear, d = D.In },
	{ t = 0.40, pose = "gather", s = E.Cubic, d = D.Out },
	{ t = 1.05, pose = "gather2", s = E.Cubic, d = D.InOut },
	{ t = 1.32, pose = "windup", s = E.Cubic, d = D.InOut, marker = "WindUp" },
	{ t = 1.48, pose = "windupPeak", s = E.Cubic, d = D.Out, marker = "Peak" },
	{ t = 1.56, pose = "contact", s = E.Cubic, d = D.In, marker = { "Contact", "Hitstop" } }, -- разгон до максимума скорости
	{ t = 1.63, pose = "hitstop", s = E.Linear, d = D.In, marker = "Release" }, -- удержание 0.07 с, затем выпуск мяча
	{ t = 1.69, pose = "whip", s = E.Cubic, d = D.Out, marker = "FollowThrough" },
	{ t = 1.79, pose = "follow", s = E.Cubic, d = D.Out },
	{ t = 1.93, pose = "landing", s = E.Cubic, d = D.InOut, marker = "Landing" },
	{ t = 2.20, pose = "hero", s = E.Cubic, d = D.Out, marker = "Hero" },
	{ t = 2.70, pose = "settle", s = E.Cubic, d = D.InOut, marker = "End" },
}
local function markersOf(key): { string }
	local m = key.marker
	return type(m) == "table" and m or (m and { m } or {})
end
-- фазы для VFX / катсцены (время клипа, с): windup, peak, contact, hitstop (окно), release, follow-through, landing
local PHASES = {}
for _, key in ipairs(KEYS) do
	for _, name in ipairs(markersOf(key)) do
		PHASES[name] = key.t
	end
end
do
	local order = { "WindUp", "Peak", "Contact", "Hitstop", "Release", "FollowThrough", "Landing", "Hero", "End" }
	local parts = {}
	for _, n in ipairs(order) do
		table.insert(parts, string.format("%s=%.2f", n, PHASES[n]))
	end
	player:SetAttribute("EH_UANIM_PHASES", table.concat(parts, ","))
end
local T_CONTACT, T_RELEASE = PHASES.Contact, PHASES.Release

-- иерархия поз R15: дочерние позы вкладываются в позу родителя
local HIER = {
	HumanoidRootPart = { "LowerTorso" },
	LowerTorso = { "UpperTorso", "RightUpperLeg", "LeftUpperLeg" },
	UpperTorso = { "Head", "RightUpperArm", "LeftUpperArm" },
	RightUpperArm = { "RightLowerArm" }, RightLowerArm = { "RightHand" },
	LeftUpperArm = { "LeftLowerArm" }, LeftLowerArm = { "LeftHand" },
	RightUpperLeg = { "RightLowerLeg" }, RightLowerLeg = { "RightFoot" },
	LeftUpperLeg = { "LeftLowerLeg" }, LeftLowerLeg = { "LeftFoot" },
}

local function buildSequence(): KeyframeSequence
	local kfs = Instance.new("KeyframeSequence")
	kfs.Name = "EH_Ult_KickAnim_v2"
	kfs.Loop = false
	kfs.Priority = Enum.AnimationPriority.Action4
	for keyIndex, key in ipairs(KEYS) do
		local kf = Instance.new("Keyframe")
		kf.Time = key.t
		local pose = POSES[key.pose]
		local function add(name: string, parent: Instance)
			local p = Instance.new("Pose")
			p.Name = name
			local v = pose[name]
			if name ~= "HumanoidRootPart" then
				v = v or J()
				p.CFrame = CFrame.new(v[4], v[5], v[6]) * CFrame.fromOrientation(rad(v[1]), rad(v[2]), rad(v[3]))
				-- в Roblox сглаживание позы описывает отрезок ОТ этого ключа к следующему
				local nxt = KEYS[keyIndex + 1] or key
				p.EasingStyle = nxt.s
				p.EasingDirection = nxt.d
			else
				p.Weight = 0
			end
			p.Parent = parent
			for _, child in ipairs(HIER[name] or {}) do
				add(child, p)
			end
		end
		add("HumanoidRootPart", kf)
		for _, name in ipairs(markersOf(key)) do
			local m = Instance.new("KeyframeMarker")
			m.Name = name
			m.Value = key.pose
			m.Parent = kf
		end
		kf.Parent = kfs
	end
	return kfs
end

-- ================= КЛИП =================
-- Два источника с одинаковым интерфейсом трека (TimePosition / Speed / Length / Play / Stop / AdjustSpeed /
-- Stopped / GetMarkerReachedSignal):
--  1) EH_UANIM_ASSET = "rbxassetid://…" — опубликованная анимация через штатный Animator:LoadAnimation
--     (Priority Action4) + мост, который переписывает результат Animator в суставы после AbilityTest.
--  2) по умолчанию — тот же KeyframeSequence, вычисляемый этим скриптом (временный клип из
--     AnimationClipProvider:RegisterAnimationClip на этом плейсе загружается, но Animator его не применяет).
local TweenService = game:GetService("TweenService")
local STYLE = { [E.Linear] = Enum.EasingStyle.Linear, [E.Cubic] = Enum.EasingStyle.Cubic, [E.Constant] = Enum.EasingStyle.Linear }
local DIR = { [D.In] = Enum.EasingDirection.In, [D.Out] = Enum.EasingDirection.Out, [D.InOut] = Enum.EasingDirection.InOut }
local CLIP_LEN = KEYS[#KEYS].t

local function jointsOf(char: Model)
	local map = {}
	for part in pairs(HIER) do
		if part ~= "HumanoidRootPart" then
			local p = char:FindFirstChild(part)
			local j = p and (p:FindFirstChildWhichIsA("AnimationConstraint") or p:FindFirstChildWhichIsA("Motor6D"))
			if j then
				map[part] = j
			end
		end
		for _, child in ipairs(HIER[part]) do
			local p = char:FindFirstChild(child)
			local j = p and (p:FindFirstChildWhichIsA("AnimationConstraint") or p:FindFirstChildWhichIsA("Motor6D"))
			if j then
				map[child] = j
			end
		end
	end
	return map
end

-- поза в момент t (сглаживание отрезка k→k+1 задаётся ключом k+1, как в KEYS)
local POSE_CF = {}
for i, key in ipairs(KEYS) do
	local cfs = {}
	for part, v in pairs(POSES[key.pose]) do
		cfs[part] = CFrame.new(v[4], v[5], v[6]) * CFrame.fromOrientation(rad(v[1]), rad(v[2]), rad(v[3]))
	end
	POSE_CF[i] = cfs
end
local function sample(t: number, part: string): CFrame
	local i = 1
	while i < #KEYS and KEYS[i + 1].t <= t do
		i += 1
	end
	local a = POSE_CF[i][part] or CFrame.identity
	if i >= #KEYS then
		return a
	end
	local k2 = KEYS[i + 1]
	local u = math.clamp((t - KEYS[i].t) / (k2.t - KEYS[i].t), 0, 1)
	u = TweenService:GetValue(u, STYLE[k2.s] or Enum.EasingStyle.Linear, DIR[k2.d] or Enum.EasingDirection.InOut)
	return a:Lerp(POSE_CF[i + 1][part] or CFrame.identity, u)
end

local function newKfsTrack(char: Model)
	local joints = jointsOf(char)
	local markerEvents = {}
	local stoppedEv = Instance.new("BindableEvent")
	local tr = { TimePosition = 0, Speed = 1, Length = CLIP_LEN, IsPlaying = false, Stopped = stoppedEv.Event }
	local conn, fadeIn, fadeT, fromCF = nil, 0.12, 0, {}
	function tr:GetMarkerReachedSignal(name)
		markerEvents[name] = markerEvents[name] or Instance.new("BindableEvent")
		return markerEvents[name].Event
	end
	function tr:AdjustSpeed(s)
		self.Speed = s
	end
	function tr:Play(fade, _w, speed)
		self.TimePosition, self.Speed, self.IsPlaying = 0, speed or 1, true
		fadeIn, fadeT = fade or 0.12, 0
		for part, j in pairs(joints) do
			fromCF[part] = j.Transform
		end
		if conn then
			conn:Disconnect()
		end
		conn = RunService.PreSimulation:Connect(function(dt)
			local t0 = self.TimePosition
			local t1 = math.min(t0 + dt * self.Speed, CLIP_LEN)
			local fz = tonumber(player:GetAttribute("EH_UANIM_FREEZE"))
			if fz and t1 > fz then -- стоп-кадр ровно на заданном времени (маркер не срабатывает раньше)
				t1 = math.max(t0, fz)
			end
			self.TimePosition = t1
			for _, key in ipairs(KEYS) do
				if key.t > t0 and key.t <= t1 then
					for _, name in ipairs(markersOf(key)) do
						if markerEvents[name] then
							markerEvents[name]:Fire(key.pose)
						end
					end
				end
			end
			fadeT += dt
			local w = fadeIn > 0 and math.clamp(fadeT / fadeIn, 0, 1) or 1
			for part, j in pairs(joints) do
				local cf = sample(t1, part)
				j.Transform = w < 1 and fromCF[part]:Lerp(cf, w) or cf
			end
			if t1 >= CLIP_LEN and self.IsPlaying then
				self.IsPlaying = false
				stoppedEv:Fire()
			end
		end)
	end
	function tr:Stop(fade)
		if conn then
			conn:Disconnect()
			conn = nil
		end
		local from = {}
		for part, j in pairs(joints) do
			from[part] = j.Transform
		end
		task.spawn(function() -- плавный выход обратно к собственной анимации персонажа
			local t, f = 0, fade or 0.2
			local c2
			c2 = RunService.PreSimulation:Connect(function(dt)
				t += dt
				local w = math.clamp(t / f, 0, 1)
				for part, j in pairs(joints) do
					j.Transform = from[part]:Lerp(j.Transform, w)
				end
				if w >= 1 then
					c2:Disconnect()
				end
			end)
		end)
		if self.IsPlaying then
			self.IsPlaying = false
			stoppedEv:Fire()
		end
	end
	return tr
end

local cachedAnimator, cachedTrack, cachedAsset = nil, nil, nil
local function getTrack(char: Model, animator: Animator)
	local asset = player:GetAttribute("EH_UANIM_ASSET")
	if cachedAnimator == animator and cachedTrack and cachedAsset == asset then
		return cachedTrack, asset ~= nil
	end
	local track
	if typeof(asset) == "string" and asset ~= "" then
		local anim = Instance.new("Animation")
		anim.Name = "EH_Ult_KickAnim_v2"
		anim.AnimationId = asset
		track = animator:LoadAnimation(anim) -- загрузка один раз на Animator, трек переиспользуется
		track.Priority = Enum.AnimationPriority.Action4
		track.Looped = false
	else
		track = newKfsTrack(char)
	end
	cachedAnimator, cachedTrack, cachedAsset = animator, track, asset
	player:SetAttribute("EH_UANIM_LEN", track.Length)
	return track, asset ~= nil
end

local function clamp01(x)
	return math.clamp(x, 0, 1)
end
local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

-- ================= СЦЕНА =================
local running = false
local BALL_OFFSET = Vector3.new(1.02, 0, -2.67) -- от HRP в осях персонажа (Y от земли); подобрано замером: в 1.56 с (Contact) носок
-- бьющей ноги касается мяча (зазор между стопой и поверхностью мяча ≈ 0)

local function run(camMode)
	if running then
		return
	end
	running = true
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not (hrp and animator) then
		running = false
		return
	end
	local track, usesAnimator = getTrack(char, animator)
	if not track then
		running = false
		return
	end

	local fx = Instance.new("Folder")
	fx.Name = "EH_UltAnim_FX"
	fx.Parent = workspace

	-- оси сцены по взгляду персонажа
	local look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z).Unit
	local K = CFrame.lookAt(hrp.Position, hrp.Position + look)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char, fx }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -20, 0), params)
	local gy = hit and hit.Position.Y or (hrp.Position.Y - 3.1)
	local bp = K:PointToWorldSpace(Vector3.new(BALL_OFFSET.X, 0, BALL_OFFSET.Z))
	local C = Vector3.new(bp.X, gy + 0.625, bp.Z)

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
	ball.CanCollide = false
	ball.CFrame = CFrame.new(C)
	-- направленный шлейф мяча (появляется только после удара)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.35, 0)
	a0.Parent = ball
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.35, 0)
	a1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.28
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(Color3.fromRGB(120, 60, 255), Color3.fromRGB(255, 70, 200))
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Enabled = false
	trail.Parent = ball

	-- кольцо Kaiser вокруг мяча (из Blender, шаблон EH_VFX), если есть
	local ringSegs = {}
	local vfxOn = player:GetAttribute("EH_UANIM_VFX") ~= false
	local tpl = vfxOn and player:GetAttribute("EH_UANIM_RING") ~= false and RS:FindFirstChild("EH_VFX") and RS.EH_VFX:FindFirstChild("Kaiser_EnergyRing_v1")
	local ringNormal = {}
	if tpl then
		local ring = tpl:Clone()
		local center = ring:FindFirstChild("Kaiser_ER_Center")
		local c0 = CFrame.new(center and center.Position or ring:GetPivot().Position)
		if center then
			center:Destroy()
		end
		local byLayer = { A = {}, B = {}, C = {} }
		for _, p in ipairs(ring:GetChildren()) do
			local L, idx = p.Name:match("^Kaiser_ER_(%u)_(%d+)$")
			if p:IsA("MeshPart") and L then
				local s = { part = p, L = L, idx = tonumber(idx), rel = c0:ToObjectSpace(p.CFrame), size0 = p.Size }
				p.Transparency = 1
				table.insert(ringSegs, s)
				table.insert(byLayer[L], s)
			end
		end
		for L, list in pairs(byLayer) do
			table.sort(list, function(a, b)
				return a.idx < b.idx
			end)
			local n = Vector3.zero
			for i = 1, #list do
				n += list[i].rel.Position:Cross(list[i % #list + 1].rel.Position)
			end
			n = n.Magnitude > 1e-6 and n.Unit or Vector3.yAxis
			ringNormal[L] = n.Y < 0 and -n or n
		end
		ring.Parent = fx
	end
	local SPIN = { A = 0.9, B = -1.5, C = 2.4 }

	-- ---------- HUD / ауры / манекен скрываются локально (как в остальных EH-тестах) ----------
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
			elseif d:IsA("BillboardGui") and d.Enabled then
				d.Enabled = false
				table.insert(hiddenFx, d)
			end
		end
	end

	-- ---------- персонаж стоит на месте: движение только из клипа ----------
	local oldAnchored, oldAutoRotate = hrp.Anchored, hum.AutoRotate
	hrp.Anchored = true
	hum.AutoRotate = false
	hrp.CFrame = K + Vector3.new(0, hrp.Position.Y - K.Position.Y, 0)
	for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
		if t ~= track and t.Priority ~= Enum.AnimationPriority.Core then
			t:Stop(0.15) -- idle/бег из Animate не смешиваются с ультой
		end
	end

	local oldType, oldCF, oldFov = camera.CameraType, camera.CFrame, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable

	-- ---------- маркеры: Contact (стопа на мяче, hitstop запечён в клип) → Release (выстрел мяча) ----------
	-- Мяч не двигается до Release: в окне Contact…Release (0.07 с) стопа удерживает мяч.
	local launched, launchT = false, 0
	local vel = Vector3.zero
	local conn = track:GetMarkerReachedSignal("Contact"):Connect(function()
		player:SetAttribute("EH_UANIM_CONTACT", track.TimePosition)
	end)
	local connRelease = track:GetMarkerReachedSignal("Release"):Connect(function()
		player:SetAttribute("EH_UANIM_RELEASE", track.TimePosition)
		launched = true
		vel = (look * 78 + Vector3.new(0, 9, 0))
		trail.Enabled = vfxOn
	end)

	-- Мост Animator → суставы. На этом плейсе (AnimationConstraint-риг + собственная поза-система AbilityTest в
	-- Stepped) результат Animator перетирается до шага физики. Позднее подключение к PreSimulation заново
	-- записывает в суставы ровно то, что посчитал Animator (тот же приём, что в V24CineTest). Источник позы —
	-- по-прежнему штатный AnimationTrack.
	local joints = {}
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("AnimationConstraint") or d:IsA("Motor6D") then
			table.insert(joints, d)
		end
	end
	local bridge = usesAnimator and RunService.PreSimulation:Connect(function()
		for _, j in ipairs(joints) do
			j.Transform = j.Transform
		end
	end) or nil

	local speed = math.clamp(tonumber(player:GetAttribute("EH_UANIM_SPEED")) or 1, 0.05, 1)
	track:Play(0.12, 1, speed)

	local frames, tWall = 0, os.clock()
	local BIND = "EH_UltAnim_Test"
	local done = false
	local ballPos = C
	local spinAng = 0
	local ringAng = { A = 0, B = 0, C = 0 }
	local stopped = false
	track.Stopped:Once(function()
		stopped = true
	end)

	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function(dt)
		dt = math.min(dt, 1 / 20)
		frames += 1
		local fz = player:GetAttribute("EH_UANIM_FREEZE")
		local tp = track.TimePosition
		local sp = speed
		if fz and tp >= fz then
			sp = 0
		end
		if track.Speed ~= sp then
			track:AdjustSpeed(sp)
		end
		local step = dt * (sp / 1) -- время сцены идёт вместе с клипом

		-- мяч
		if launched and sp > 0.06 then
			launchT += step
			vel += Vector3.new(0, -workspace.Gravity * 0.12, 0) * step
			ballPos += vel * step
			spinAng += step * 28
		end
		ball.CFrame = CFrame.new(ballPos) * CFrame.fromAxisAngle(K.RightVector, -spinAng)

		-- кольцо: вращается вокруг мяча, сжимается на замахе (1.05–1.55), после удара уходит за мячом и гаснет
		if #ringSegs > 0 then
			local appear = smooth(tp / 0.5)
			local cp = clamp01((tp - 1.05) / 0.43)
			local sc = 1 - 0.7 * cp ^ 2.2
			local boost = 1 + 3 * cp ^ 1.5
			local fade = launched and clamp01(launchT / 0.25) or 0
			for L, w in pairs(SPIN) do
				ringAng[L] += w * boost * step
			end
			local KR = CFrame.new(ballPos + Vector3.new(0, 0.25, 0)) * (K - K.Position)
			for _, s in ipairs(ringSegs) do
				local rel = s.rel
				s.part.CFrame = KR * CFrame.fromAxisAngle(ringNormal[s.L], ringAng[s.L]) * (CFrame.new(rel.Position * sc) * (rel - rel.Position))
				s.part.Size = s.size0 * sc
				s.part.Transparency = 1 - appear * (1 - fade)
			end
		end

		-- камера
		local mode = camMode
		local eye, at, fov
		local chest = hrp.Position + Vector3.new(0, 0.6, 0)
		if mode == "side" then
			eye, at, fov = K:PointToWorldSpace(Vector3.new(9.5, 1.2, -1.4)), K:PointToWorldSpace(Vector3.new(0.3, -0.6, -1.4)), 50
		elseif mode == "front" then
			eye, at, fov = K:PointToWorldSpace(Vector3.new(0.6, 1.0, -10)), chest - Vector3.new(0, 0.8, 0), 50
		elseif mode == "34" then
			eye, at, fov = K:PointToWorldSpace(Vector3.new(6.5, 1.8, -7.5)), K:PointToWorldSpace(Vector3.new(0, -0.6, -1.2)), 50
		else -- auto: монтаж из четырёх планов по времени клипа
			local mid = hrp.Position + look * 0.8 - Vector3.new(0, 0.9, 0) -- между персонажем и мячом
			if tp < 1.25 then -- 1) сбор: низкий фронтальный 3/4, медленный наезд
				local u = smooth(tp / 1.25)
				eye = K:PointToWorldSpace(Vector3.new(-4.5 + 0.8 * u, 0.9 + 0.2 * u, -11 + 2 * u))
				at, fov = mid, 50
			elseif not launched then -- 2) замах и контакт: чистый профиль со стороны бьющей ноги
				eye, at, fov = K:PointToWorldSpace(Vector3.new(9.5, 1.4, -0.8)), K:PointToWorldSpace(Vector3.new(0.2, -0.8, -0.8)), 50
			elseif tp < 2.05 then -- 3) выстрел: из-за плеча, камера поднимается вслед мячу
				local u = smooth((tp - T_RELEASE) / 0.45)
				eye = K:PointToWorldSpace(Vector3.new(13 + 2 * u, 2.2 + 1.0 * u, -9 - 4 * u))
				at, fov = hrp.Position:Lerp(ballPos, 0.35) - Vector3.new(0, 0.6, 0), 55
			else -- 4) поза героя
				local u = smooth((tp - 2.05) / 0.65)
				eye = K:PointToWorldSpace(Vector3.new(-5.5 + 0.5 * u, 1.6, -10 + 0.8 * u))
				at, fov = hrp.Position - Vector3.new(0, 0.5, 0), 50
			end
		end
		camera.FieldOfView = fov
		camera.CFrame = CFrame.lookAt(eye, at)

		if (stopped or (track.Length > 0 and tp >= track.Length - 0.02)) and not fz then
			done = true
		end
	end)

	while not done do
		task.wait()
		if player:GetAttribute("EH_UANIM_STOP") then
			player:SetAttribute("EH_UANIM_STOP", nil)
			break
		end
	end
	player:SetAttribute("EH_UANIM_FPS", math.floor(frames / (os.clock() - tWall) + 0.5))
	pcall(function() RunService:UnbindFromRenderStep(BIND) end)
	conn:Disconnect()
	connRelease:Disconnect()
	track:Stop(0.25)
	if bridge then
		task.delay(0.3, function()
			bridge:Disconnect()
		end)
	end
	fx:Destroy()
	hrp.Anchored = oldAnchored
	hum.AutoRotate = oldAutoRotate
	camera.CameraType, camera.CFrame, camera.FieldOfView = oldType, oldCF, oldFov
	camera.CameraType = Enum.CameraType.Custom
	for _, g in ipairs(hidden) do
		g.Enabled = true
	end
	for _, d in ipairs(hiddenFx) do
		pcall(function() d.Enabled = true end)
	end
	for _, d in ipairs(hiddenParts) do
		pcall(function() d.LocalTransparencyModifier = 0 end)
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true)
	end)
	running = false
end

local function safeRun(mode)
	local ok, err = pcall(run, mode)
	if not ok then
		warn("[EH_UltAnim_Test] " .. tostring(err))
		pcall(function() RunService:UnbindFromRenderStep("EH_UltAnim_Test") end)
		local f = workspace:FindFirstChild("EH_UltAnim_FX")
		if f then
			f:Destroy()
		end
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp then
			hrp.Anchored = false
		end
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		running = false
	end
end

player.CharacterAdded:Connect(function()
	cachedAnimator, cachedTrack = nil, nil
end)

do -- кнопка справа вверху (не перекрывает панели других тестов)
	local gui = Instance.new("ScreenGui")
	gui.Name = "EH_UltAnimPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = player:WaitForChild("PlayerGui")
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 0)
	b.Position = UDim2.new(1, -16, 0, 110)
	b.Size = UDim2.fromOffset(210, 36)
	b.BackgroundColor3 = Color3.fromRGB(60, 30, 150)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.Text = "Ульта EH: анимация (H)"
	b.Parent = gui
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	b.Activated:Connect(function()
		task.spawn(safeRun, "auto")
	end)
end
UIS.InputBegan:Connect(function(input, gp)
	if not gp and input.KeyCode == Enum.KeyCode.H then
		task.spawn(safeRun, "auto")
	end
end)
player:GetAttributeChangedSignal("EH_UANIM"):Connect(function()
	local v = player:GetAttribute("EH_UANIM")
	if v then
		player:SetAttribute("EH_UANIM", nil)
		task.spawn(safeRun, v)
	end
end)
