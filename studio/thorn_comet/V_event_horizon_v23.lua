---------------------------------------------------------------------------
-- THORN v23 — V «Event Horizon» КАТСЦЕНА (цикл ударов с разворота): гарант-удар с места -> мяч отскакивает на 16+ ст. вбок ->
-- спринт к мячу -> удар с разворота «IMPACT» -> мяч резко в соперника -> соперник падает -> мяч отскакивает на другую
-- сторону -> бег обратно с разворотом (кнопки) -> удар снова. До 3 ударов; 1-й удар гарантирует 50% урона ульты. Клипы V_Magnus_Kick, V_Magnus_Turn, MX_Sprint.
---------------------------------------------------------------------------
do (function()
	local NOVA = "Thorn Comet"
	local SN = BX.THORN
	local R = 0.625
	local LAG = 0.04
	local KICK_CONTACT = 0.47 -- V_Magnus_Kick (35 к.)
	local TURN_CONTACT = 0.307 -- V_Magnus_Turn (29 к.)
	local SPRINT_CYCLE = 16 / 30
	local SIDE_D, BACK_D = 20, 4 -- точки мяча: ±20 вбок и 4 назад от позиции боя (отскок ~20 ст., удар с ~26)
	local RUN1_T, RUN_BACK_T = 1.35, 1.3 -- бег к мячу и бег обратно
	local MAX_STRIKES = 3
	-- палитра (без красного)
	local NAVY = Color3.fromRGB(20, 50, 150)
	local BLUE = Color3.fromRGB(60, 120, 255)
	local SKY = Color3.fromRGB(120, 180, 255)
	local WHITE = Color3.fromRGB(220, 240, 255)
	local VIOLET = Color3.fromRGB(160, 60, 255)
	local TEX_STREAK = "rbxassetid://109640089131569"
	local TEX_WHIP = "rbxassetid://107678283549747"
	local TEX_PETAL = "rbxassetid://130956915984085"
	local ENERGY_COL = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 80, 200)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 150, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 230, 255)),
	})
	local PETAL_COL = ColorSequence.new({
		ColorSequenceKeypoint.new(0, BLUE),
		ColorSequenceKeypoint.new(0.5, VIOLET),
		ColorSequenceKeypoint.new(1, SKY),
	})

	local function atY(p, y)
		return Vector3.new(p.X, y, p.Z)
	end
	local function unitFlat(v, fb)
		local f = Vector3.new(v.X, 0, v.Z)
		return f.Magnitude > 0.05 and f.Unit or fb
	end
	local function ground(p)
		return H.g(p) + Vector3.new(0, R, 0)
	end
	local function yawCF(pos, look)
		return CFrame.lookAt(pos, pos + look)
	end
	local function sine(a)
		return 0.5 - 0.5 * math.cos(math.pi * math.clamp(a, 0, 1))
	end
	local function ns(...)
		local k = {}
		local v = { ... }
		for i = 1, #v, 2 do
			table.insert(k, NumberSequenceKeypoint.new(v[i], v[i + 1]))
		end
		return NumberSequence.new(k)
	end

	-- 1. синий поток энергии на ноге
	local function footEnergy(foot)
		local a = Instance.new("Attachment")
		a.Name = "KZ_FootFX"
		a.Parent = foot
		local e = Instance.new("ParticleEmitter")
		e.Texture = TEX_STREAK
		e.Color = ENERGY_COL
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Size = ns(0, 0.5, 0.5, 2.0, 1, 0.3)
		e.Transparency = ns(0, 0.1, 0.7, 0.3, 1, 1)
		e.Lifetime = NumberRange.new(0.4)
		e.Speed = NumberRange.new(15)
		e.SpreadAngle = Vector2.new(35, 35)
		e.Drag = 6
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Rate = 70
		e.Enabled = false
		e.Parent = a
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.35, 0)
		a0.Parent = foot
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.35, 0)
		a1.Parent = foot
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Texture = TEX_STREAK
		tr.Color = ENERGY_COL
		tr.LightEmission = 1
		tr.LightInfluence = 0
		tr.Lifetime = 0.3
		tr.WidthScale = ns(0, 2.2, 1, 0.3)
		tr.Transparency = ns(0, 0, 0.8, 0.4, 1, 1)
		tr.FaceCamera = true
		tr.Enabled = false
		tr.Parent = foot
		return {
			on = function(v)
				e.Enabled = v
				tr.Enabled = v
			end,
			burst = function(n)
				e:Emit(n)
			end,
			destroy = function(after)
				e.Enabled = false
				tr.Enabled = false
				Debris:AddItem(a, after or 0.6)
				Debris:AddItem(a0, after or 0.6)
				Debris:AddItem(a1, after or 0.6)
				Debris:AddItem(tr, after or 0.6)
			end,
		}
	end

	-- 4. лепестки: burst-эмиттер (Rate 0)
	local function petalBurst(parent)
		local e = Instance.new("ParticleEmitter")
		e.Name = "KZ_Petals"
		e.Texture = TEX_PETAL
		e.Color = PETAL_COL
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Size = ns(0, 0.2, 0.4, 0.8, 1, 0.1)
		e.Transparency = ns(0, 0, 0.8, 0.2, 1, 1)
		e.Lifetime = NumberRange.new(1.0)
		e.Speed = NumberRange.new(10, 15)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rotation = NumberRange.new(-360, 360)
		e.RotSpeed = NumberRange.new(-300, 300)
		e.Drag = 3
		e.Rate = 0
		e.Parent = parent
		return e
	end
	-- мягкие лепестки (вокруг ног при дриблинге / кружатся у ноги / оседают)
	local function petalSoft(parent, rate, speed, life, accY)
		local e = Instance.new("ParticleEmitter")
		e.Texture = TEX_PETAL
		e.Color = PETAL_COL
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Size = ns(0, 0.15, 0.4, 0.45, 1, 0.1)
		e.Transparency = ns(0, 0, 0.8, 0.2, 1, 1)
		e.Lifetime = NumberRange.new(life * 0.7, life)
		e.Speed = NumberRange.new(speed * 0.5, speed)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rotation = NumberRange.new(-360, 360)
		e.RotSpeed = NumberRange.new(-200, 200)
		e.Acceleration = Vector3.new(0, accY or 0, 0)
		e.Drag = 2
		e.Rate = rate
		e.Parent = parent
		return e
	end

	-- 3. вспышка на мяче
	local function ballFlash(pos)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Shape = Enum.PartType.Ball
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(150, 200, 255)
		p.Size = Vector3.new(0.1, 0.1, 0.1)
		p.CFrame = CFrame.new(pos)
		p.Transparency = 0
		local L = Instance.new("PointLight")
		L.Color = Color3.fromRGB(110, 170, 255)
		L.Range, L.Brightness = 20, 5
		L.Parent = p
		p.Parent = fxRoot
		tween(p, 0.1, { Size = Vector3.new(5, 5, 5) }, Enum.EasingStyle.Quad)
		tween(p, 0.2, { Transparency = 1 }, Enum.EasingStyle.Quad)
		tween(L, 0.2, { Brightness = 0 })
		Debris:AddItem(p, 0.2)
		-- брызги-штрихи во все стороны (как на референсе)
		local a = Instance.new("Attachment")
		a.WorldPosition = pos
		a.Parent = workspace.Terrain
		local e = Instance.new("ParticleEmitter")
		e.Texture = TEX_STREAK
		e.Color = ENERGY_COL
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Size = ns(0, 1.2, 1, 0.1)
		e.Transparency = ns(0, 0, 1, 1)
		e.Lifetime = NumberRange.new(0.18, 0.32)
		e.Speed = NumberRange.new(30, 55)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Drag = 8
		e.Rate = 0
		e.Parent = a
		e:Emit(36)
		Debris:AddItem(a, 0.5)
	end

	-- 2. поток нога -> мяч: две балки через середину (ширина 1.0 -> 2.5 -> 0.5)
	local function footBeam(foot, ballCore)
		local aF = Instance.new("Attachment")
		aF.Parent = foot
		local aB = Instance.new("Attachment")
		aB.Parent = ballCore
		local aM = Instance.new("Attachment")
		aM.Parent = workspace.Terrain
		aM.WorldPosition = (foot.Position + ballCore.Position) / 2
		local function beam(a0, a1, w0, w1, c)
			local b = Instance.new("Beam")
			b.Attachment0, b.Attachment1 = a0, a1
			b.Texture = TEX_WHIP
			b.TextureMode = Enum.TextureMode.Stretch
			b.Color = c
			b.LightEmission = 1
			b.LightInfluence = 0
			b.FaceCamera = true
			b.Segments = 12
			b.Width0, b.Width1 = w0, w1
			b.Parent = workspace.Terrain
			return b
		end
		local b1 = beam(aF, aM, 1.0, 2.5, ColorSequence.new(Color3.fromRGB(30, 80, 200), Color3.fromRGB(80, 150, 255)))
		local b2 = beam(aM, aB, 2.5, 0.5, ColorSequence.new(Color3.fromRGB(80, 150, 255), Color3.fromRGB(200, 230, 255)))
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < 0.28 do
				aM.WorldPosition = (aF.WorldPosition + aB.WorldPosition) / 2
				local k = (os.clock() - t0) / 0.28
				b1.Transparency = NumberSequence.new(k)
				b2.Transparency = NumberSequence.new(k)
				RunService.Heartbeat:Wait()
			end
			b1:Destroy()
			b2:Destroy()
			aF:Destroy()
			aB:Destroy()
			aM:Destroy()
		end)
	end

	-- 5. кольца вокруг мяча: 3 кольца из неоновых сегментов, вращаются
	local function ballRings(getPos)
		local model = Instance.new("Model")
		model.Name = "KZ_BallRings"
		local rings = {}
		local spec = {
			{ r = 1.5, col = BLUE, tilt = CFrame.Angles(math.rad(80), 0, 0), spd = 6 },
			{ r = 1.95, col = VIOLET, tilt = CFrame.Angles(0, 0, math.rad(70)), spd = -5 },
			{ r = 2.4, col = Color3.fromRGB(100, 80, 255), tilt = CFrame.Angles(math.rad(35), math.rad(45), 0), spd = 4 },
		}
		for _, sp in ipairs(spec) do
			local segs = {}
			local N = 22
			for i = 1, N do
				local s = Instance.new("Part")
				s.Anchored, s.CanCollide, s.CanQuery, s.CanTouch = true, false, false, false
				s.Material = Enum.Material.Neon
				s.Color = sp.col
				s.Size = Vector3.new(0.16, 0.16, 2 * math.pi * sp.r / N * 1.05)
				s.Transparency = 1
				s.Parent = model
				segs[i] = s
			end
			table.insert(rings, { sp = sp, segs = segs, N = N })
		end
		model.Parent = fxRoot
		local alive, scale, fade, t0 = true, 0, 1, os.clock()
		task.spawn(function()
			while alive and model.Parent do
				local t = os.clock() - t0
				scale = math.min(1, scale + 0.12)
				local c = getPos()
				for _, rg in ipairs(rings) do
					local base = CFrame.new(c) * rg.sp.tilt * CFrame.Angles(0, t * rg.sp.spd, 0)
					local r = rg.sp.r * (0.4 + 0.6 * scale)
					for i, s in ipairs(rg.segs) do
						local ang = (i / rg.N) * math.pi * 2
						local p = base * CFrame.new(math.cos(ang) * r, 0, math.sin(ang) * r)
						s.CFrame = p * CFrame.Angles(0, -ang, 0)
						s.Transparency = 1 - fade * 0.9 * scale
					end
				end
				RunService.Heartbeat:Wait()
			end
			model:Destroy()
		end)
		return {
			blast = function()
				-- в момент удара кольца разлетаются и гаснут
				local b0 = os.clock()
				task.spawn(function()
					while os.clock() - b0 < 0.22 and alive do
						local k = (os.clock() - b0) / 0.22
						for _, rg in ipairs(rings) do
							rg.sp.r = rg.sp.r + 0.35
						end
						fade = 1 - k
						RunService.Heartbeat:Wait()
					end
					alive = false
				end)
			end,
			kill = function()
				alive = false
			end,
		}
	end

	-- 6. молния: зигзаг из неоновых сегментов, живёт 2–3 кадра
	local function bolt(center)
		local folder = Instance.new("Folder")
		folder.Name = "KZBolt"
		local col = math.random() < 0.5 and Color3.fromRGB(100, 180, 255) or Color3.fromRGB(200, 100, 255)
		local p = center + Vector3.new(math.random(-15, 15) / 10, math.random(-10, 15) / 10, math.random(-15, 15) / 10)
		local d = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
		d = d.Magnitude > 0.05 and d.Unit or Vector3.yAxis
		for _ = 1, 3 do
			local q = p + d * 1.0 + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.8
			local seg = Instance.new("Part")
			seg.Anchored, seg.CanCollide, seg.CanQuery, seg.CanTouch = true, false, false, false
			seg.Material = Enum.Material.Neon
			seg.Color = col
			seg.Size = Vector3.new(0.13, 0.13, (q - p).Magnitude)
			seg.CFrame = CFrame.lookAt((p + q) / 2, q)
			seg.Parent = folder
			p = q
		end
		folder.Parent = fxRoot
		Debris:AddItem(folder, 2.5 / 30)
	end

	-- 8. аура героя: медленно поднимающиеся лепестки и энергия
	local function heroAura(hrp)
		local a = Instance.new("Attachment")
		a.Name = "KZ_Aura"
		a.Position = Vector3.new(0, -1.2, 0)
		a.Parent = hrp
		local e1 = petalSoft(a, 10, 1.5, 2.5, 2.2)
		local e2 = Instance.new("ParticleEmitter")
		e2.Texture = TEX_STREAK
		e2.Color = ColorSequence.new(BLUE, VIOLET)
		e2.LightEmission = 1
		e2.LightInfluence = 0
		e2.Orientation = Enum.ParticleOrientation.VelocityParallel
		e2.Size = ns(0, 0.3, 0.5, 0.8, 1, 0.1)
		e2.Transparency = ns(0, 0.3, 1, 1)
		e2.Lifetime = NumberRange.new(2, 3)
		e2.Speed = NumberRange.new(1, 2)
		e2.SpreadAngle = Vector2.new(25, 25)
		e2.EmissionDirection = Enum.NormalId.Top
		e2.Acceleration = Vector3.new(0, 1.5, 0)
		e2.Rate = 10
		e2.Parent = a
		return {
			stop = function()
				e1.Enabled = false
				e2.Enabled = false
				Debris:AddItem(a, 3.2)
			end,
		}
	end


	-- эмиттер-аура (мягкое свечение, стандартная текстура частиц)
	local function glowEmitter(parent, c0, c1, s0, s1, s2, life, rate, speed, dirTop)
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(c0, c1)
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Size = ns(0, s0, 0.4, s1, 1, s2)
		e.Transparency = ns(0, 0.2, 0.7, 0.4, 1, 1)
		e.Lifetime = NumberRange.new(life * 0.7, life)
		e.Speed = NumberRange.new(speed * 0.5, speed)
		e.SpreadAngle = Vector2.new(dirTop and 30 or 180, dirTop and 30 or 180)
		if dirTop then
			e.EmissionDirection = Enum.NormalId.Top
		end
		e.Drag = 3
		e.Rate = rate
		e.Parent = parent
		return e
	end
	-- след мяч -> правая стопа (Trail между attachment на мяче и на стопе)
	local function ballFootTrail(ballCore, foot)
		local a0 = Instance.new("Attachment")
		a0.Parent = ballCore
		local a1 = Instance.new("Attachment")
		a1.Parent = foot
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Texture = TEX_STREAK
		tr.Color = ColorSequence.new(BLUE, VIOLET)
		tr.Lifetime = 0.3
		tr.LightEmission = 1
		tr.LightInfluence = 0
		tr.FaceCamera = true
		tr.Transparency = ns(0, 0.1, 0.7, 0.5, 1, 1)
		tr.Parent = ballCore
		return function()
			tr.Enabled = false
			Debris:AddItem(tr, 0.35)
			Debris:AddItem(a0, 0.35)
			Debris:AddItem(a1, 0.35)
		end
	end


	-- горизонтальные полосы
	local function hbars()
		local gui = Instance.new("ScreenGui")
		gui.Name = "KZBars"
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 35
		gui.ResetOnSpawn = false
		local function bar(y0, y1)
			local f = Instance.new("Frame")
			f.BorderSizePixel = 0
			f.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
			f.Size = UDim2.new(1, 0, 0.08, 0)
			f.Position = UDim2.new(0, 0, y0, 0)
			f.Parent = gui
			tween(f, 0.25, { Position = UDim2.new(0, 0, y1, 0) }, Enum.EasingStyle.Sine)
			return f
		end
		local top = bar(-0.08, 0)
		local bottom = bar(1, 0.92)
		gui.Parent = player.PlayerGui
		return {
			close = function()
				tween(top, 0.35, { Position = UDim2.new(0, 0, -0.08, 0) }, Enum.EasingStyle.Sine)
				tween(bottom, 0.35, { Position = UDim2.new(0, 0, 1, 0) }, Enum.EasingStyle.Sine)
				Debris:AddItem(gui, 0.4)
			end,
		}
	end

	local function makeTrack(markers)
		local ev, fired = {}, {}
		local track = {}
		function track:GetMarkerReachedSignal(name)
			ev[name] = ev[name] or Instance.new("BindableEvent")
			return ev[name].Event
		end
		function track:fire(name)
			if fired[name] then
				return
			end
			fired[name] = true
			if player:GetAttribute("BX_dbg") then
				print("[KZC] marker", name, os.clock())
			end
			if ev[name] then
				ev[name]:Fire()
			end
		end
		function track:step(t)
			for name, mt in pairs(markers) do
				if t >= mt then
					track:fire(name)
				end
			end
		end
		function track:destroy()
			for _, e in pairs(ev) do
				e:Destroy()
			end
		end
		return track
	end


	-- большая вспышка на мяче: 0 -> 8 -> 0
	local function bigFlash(pos)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Shape = Enum.PartType.Ball
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(150, 200, 255)
		p.Size = Vector3.new(0.1, 0.1, 0.1)
		p.CFrame = CFrame.new(pos)
		local L = Instance.new("PointLight")
		L.Color = Color3.fromRGB(110, 170, 255)
		L.Range, L.Brightness = 22, 6
		L.Parent = p
		p.Parent = fxRoot
		tween(p, 0.09, { Size = Vector3.new(8, 8, 8) }, Enum.EasingStyle.Quad)
		task.delay(0.09, function()
			tween(p, 0.14, { Size = Vector3.new(0.1, 0.1, 0.1), Transparency = 0.6 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween(L, 0.14, { Brightness = 0 })
		end)
		Debris:AddItem(p, 0.25)
		ballFlash(pos) -- брызги-штрихи + малая вспышка
	end

	-- надпись IMPACT: по центру, сине-фиолетовый градиент, pop 0 -> 1.2 -> 1, держится 0.5 с
	local function impactText()
		local gui = Instance.new("ScreenGui")
		gui.Name = "KZImpact"
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 50
		gui.ResetOnSpawn = false
		local tl = Instance.new("TextLabel")
		tl.BackgroundTransparency = 1
		tl.AnchorPoint = Vector2.new(0.5, 0.5)
		tl.Position = UDim2.fromScale(0.5, 0.42)
		tl.Size = UDim2.fromScale(0.62, 0.2)
		tl.Text = "IMPACT"
		tl.Font = Enum.Font.GothamBlack
		tl.TextScaled = true
		tl.TextColor3 = Color3.new(1, 1, 1)
		local gr = Instance.new("UIGradient")
		gr.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(90, 160, 255)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(200, 225, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(170, 70, 255)),
		})
		gr.Parent = tl
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(20, 40, 140)
		st.Thickness = 4
		st.Parent = tl
		local sc = Instance.new("UIScale")
		sc.Scale = 0
		sc.Parent = tl
		tl.Parent = gui
		gui.Parent = player.PlayerGui
		tween(sc, 0.12, { Scale = 1.2 }, Enum.EasingStyle.Back)
		task.delay(0.12, function()
			tween(sc, 0.1, { Scale = 1 }, Enum.EasingStyle.Quad)
		end)
		task.delay(0.62, function()
			tween(tl, 0.2, { TextTransparency = 1 })
			tween(st, 0.2, { Transparency = 1 })
		end)
		Debris:AddItem(gui, 0.9)
	end

	AK[NOVA].V = function(aura, target)
		local XH = SN.X2H
		local oldK, oldB = BXSMOOTH_K, BXCLIPBLEND
		BXSMOOTH_K, BXCLIPBLEND = 26, 0.08
		local track, rings, bar, camTween
		local extra = {}
		local RS_NAME = "KZCineV"
		local hum, oldWS, oldJP, oldJH
		local dummyHome, wasLocked
		local ok, err = pcall(function()
			letterbox(false)
			local hrp = hrpHum()
			local h = hrp
			local tp0 = liveTarget(target)
			local spot = hrp.CFrame
			local Y = spot.Position.Y
			local tgt = H.g(tp0)
			local dir = unitFlat(tgt - spot.Position, spot.LookVector)
			local right = dir:Cross(Vector3.yAxis)
			local up = Vector3.yAxis
			local E = atY(tgt, Y)
			local ball = SN.ball(aura, XH.takeBall(hrp))
			local char = BXCHAR()
			local rFoot = char and char:FindFirstChild("RightFoot")
			local hasDummy = aimDummy and bindDummy() and dummy.root ~= nil
			if hasDummy then
				dummyHome = dummy.root.CFrame
				wasLocked = dummyLocked
				dummyLocked = true
			end
			local headFn = function()
				local dp = (aimDummy and dummyPos()) or tgt
				return H.g(dp) + Vector3.new(0, 4.6, 0)
			end
			local chest = function()
				return liveTarget(tp0) + Vector3.new(0, 1, 0)
			end
			local HOME = yawCF(spot.Position, dir)
			-- точки мяча слева/справа от линии боя
			local SPOTS = { ground(spot.Position + right * SIDE_D - dir * BACK_D), ground(spot.Position - right * SIDE_D - dir * BACK_D) }
			local function kickDir(B)
				return unitFlat(E - B, dir)
			end
			local function standFor(B, kd)
				local kr = kd:Cross(up)
				return atY(B - kd * 1.3 - kr * 0.6, Y)
			end

			-----------------------------------------------------------------
			-- режим катсцены: Scriptable, блок управления, горизонтальные полосы
			-----------------------------------------------------------------
			hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum then
				oldWS, oldJP, oldJH = hum.WalkSpeed, hum.JumpPower, hum.JumpHeight
				hum.WalkSpeed, hum.JumpPower, hum.JumpHeight = 0, 0, 0
			end
			bar = hbars()
			local Cam = { mode = "hold", fn = nil, from = camera.CFrame, t0 = 0, dur = 0, fov0 = 70, fov = 70, shake = 0 }
			local function stopTween()
				if camTween then
					camTween:Cancel()
					camTween = nil
				end
			end
			local function tweenCam(cf, duration, fov)
				stopTween()
				Cam.mode = "tween"
				camTween = TweenService:Create(camera, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
					CFrame = cf,
					FieldOfView = fov or camera.FieldOfView,
				})
				camTween:Play()
			end
			local function followCam(fn, blend, fov)
				stopTween()
				Cam.mode = "follow"
				Cam.fn = fn
				Cam.from = camera.CFrame
				Cam.t0 = os.clock()
				Cam.dur = blend or 0
				Cam.fov0 = camera.FieldOfView
				Cam.fov = fov or Cam.fov0
			end
			setShot(nil)
			camera.CameraType = Enum.CameraType.Scriptable
			RunService:BindToRenderStep(RS_NAME, Enum.RenderPriority.Camera.Value + 5, function(dt)
				camShot = nil
				camera.CameraType = Enum.CameraType.Scriptable
				local cf
				if Cam.mode == "follow" and Cam.fn then
					local a = Cam.dur > 0 and math.clamp((os.clock() - Cam.t0) / Cam.dur, 0, 1) or 1
					local e = TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
					cf = Cam.from:Lerp(Cam.fn(), e)
					camera.FieldOfView = Cam.fov0 + (Cam.fov - Cam.fov0) * e
				end
				if Cam.shake > 0.01 then
					local s = Cam.shake * 0.06
					cf = (cf or camera.CFrame) * CFrame.new((math.random() - 0.5) * s, (math.random() - 0.5) * s, 0) * CFrame.Angles(0, 0, (math.random() - 0.5) * s * 0.05)
					Cam.shake *= math.exp(-dt * 16)
				end
				if cf then
					camera.CFrame = cf
				end
			end)
			-- кадры
			local function shotKickLow(bp, kd)
				local kr = kd:Cross(up)
				return CFrame.lookAt(bp + kr * 4.2 - kd * 1.2 + up * 0.3, bp + up * 1.0 + kd * 0.6)
			end
			local function shotRun(rdir)
				local rr = rdir:Cross(up)
				return function()
					local hp = h.Position
					return CFrame.lookAt(hp + rr * 9 + up * 2.2 - rdir * 1.5, hp + rdir * 3 + up * 0.2)
				end
			end
			local function shotPrep(bp, kd)
				local kr = kd:Cross(up)
				return CFrame.lookAt(bp + kr * 3.2 - kd * 1.6 + up * 0.35, bp + up * 0.4)
			end
			local function shotEnemy(fdir)
				local fr = fdir:Cross(up)
				return CFrame.lookAt(E - fdir * 6 + fr * 2.2 + up * 1.8, E + up * 1)
			end

			track = makeTrack({})
			local function att(parent)
				local a = Instance.new("Attachment")
				a.Parent = parent
				table.insert(extra, a)
				return a
			end
			-- аура на ноге (тёмно-синяя) и лепестки от стопы на бегу
			local footPetals
			if rFoot then
				local fa = att(rFoot)
				footPetals = petalSoft(fa, 0, 4, 0.7, 0)
				footPetals.Size = ns(0, 0.15, 0.4, 0.4, 1, 0.08)
				footPetals.EmissionDirection = Enum.NormalId.Top
				footPetals.SpreadAngle = Vector2.new(35, 35)
				local glow = Instance.new("ParticleEmitter")
				glow.Color = ColorSequence.new(NAVY, BLUE)
				glow.LightEmission = 1
				glow.LightInfluence = 0
				glow.Size = ns(0, 0.3, 0.4, 0.7, 1, 0.1)
				glow.Transparency = ns(0, 0.25, 1, 1)
				glow.Lifetime = NumberRange.new(0.25, 0.4)
				glow.Speed = NumberRange.new(0.5, 1)
				glow.Rate = 12
				glow.Parent = fa
			end

			-- падение соперника (не финал — быстро встаёт)
			local function enemyFall(fdir, final)
				if not hasDummy then
					return
				end
				task.spawn(function()
					local gp = atY(dummyHome.Position + fdir * 2.2, H.g(dummyHome.Position).Y + 0.55)
					local lie = CFrame.lookAt(gp, gp - fdir) * CFrame.Angles(math.rad(90), 0, 0)
					task.wait(0.05)
					moveDummy(lie, 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
					dpose(D.Down, 0.3)
					task.wait(0.3)
					dpose(D.Down, 0.1)
					task.wait(final and 1.3 or 0.55)
					moveDummy(dummyHome, 0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
					dpose(D.Guard, 0.45)
				end)
			end

			-- бег к точке: спринт-клип по кругу, лепестки на шагах
			local function runTo(toPos, look0, dur)
				local from = h.Position
				local rdir = unitFlat(toPos - from, look0)
				local t0 = os.clock()
				local lastClip, lastStep = -1, -1
				local cs = math.clamp((toPos - from).Magnitude / dur / 13, 1, 1.8)
				while true do
					local t = os.clock() - t0
					local a = math.clamp(t / dur, 0, 1)
					-- разгон (первые 20%) и мягкий стоп (последние 15%), скорость без скачков
					local f
					if a < 0.2 then
						f = a * a / 0.4
					elseif a < 0.85 then
						f = a - 0.1
					else
						f = 0.75 + (a - 0.85) - (a - 0.85) ^ 2 / 0.3
					end
					local e = math.clamp(f / 0.825, 0, 1)
					local look = rdir
					if t < 0.2 then
						look = look0:Lerp(rdir, t / 0.2) -- разворот на старте
						look = look.Magnitude > 0.01 and look.Unit or rdir
					end
					h.CFrame = yawCF(from:Lerp(toPos, e), look)
					if lastClip < 0 or t - lastClip >= SPRINT_CYCLE / cs - 0.01 then
						lastClip = t
						BX.clip("MX_Sprint", cs)
					end
					if t - lastStep > 0.14 then
						lastStep = t
						if footPetals then
							footPetals:Emit(2)
						end
					end
					if a >= 1 then
						break
					end
					RunService.Heartbeat:Wait()
				end
				return rdir
			end

			-- удар по мячу (общий для старта и ударов с разворота): ждём стопу у мяча, вспышка, стоп-кадр
			local function contact(bp, kd, strong)
				if rFoot then
					local w0, best = os.clock(), 1e9
					while os.clock() - w0 < 0.14 do
						ball.at(bp)
						local d = (rFoot.Position - bp).Magnitude
						if d <= 1.25 or d > best + 0.05 then
							break
						end
						best = math.min(best, d)
						RunService.Heartbeat:Wait()
					end
				end
				ball.at(bp)
				bigFlash(bp)
				if rFoot then
					footBeam(rFoot, ball.core)
					local pb = petalBurst(rFoot)
					pb.Size = ns(0, 0.15, 0.4, 0.5, 1, 0.08)
					pb:Emit(strong and 40 or 25)
					Debris:AddItem(pb, 1.2)
				end
				Cam.shake = strong and 9 or 7
				sound("SubBoom", 0.9, strong and 1.1 or 1.3)
				sound("Impact", 0.9, 1.4)
				hitstop(3 / 30)
				task.spawn(function()
					for _ = 1, strong and 5 or 3 do
						local fp = rFoot and rFoot.Position or bp
						bolt(fp)
						bolt(bp)
						Cam.shake = math.max(Cam.shake, 6)
						task.wait(0.05)
					end
				end)
				local fz = os.clock()
				local hcf = h.CFrame
				while os.clock() - fz < 3 / 30 do
					h.CFrame = hcf
					ball.at(bp)
					RunService.Heartbeat:Wait()
				end
			end

			-----------------------------------------------------------------
			-- ФАЗА 1: гарант-удар с места — мяч отскакивает вбок на 16+ ст.
			-----------------------------------------------------------------
			local B = SPOTS[1]
			local k1 = unitFlat(B - spot.Position, dir)
			local k1r = k1:Cross(up)
			local bp0 = ground(spot.Position + k1 * 1.3 + k1r * 0.6)
			ball.at(bp0)
			tweenCam(shotKickLow(bp0, k1), 0.35, 64)
			BX.clip("V_Magnus_Kick", 1)
			local c0 = os.clock()
			while os.clock() - c0 < KICK_CONTACT + LAG do
				local a = math.clamp((os.clock() - c0) / 0.3, 0, 1)
				h.CFrame = yawCF(spot.Position, dir:Lerp(k1, sine(a)).Unit)
				ball.at(bp0)
				RunService.Heartbeat:Wait()
			end
			contact(bp0, k1, false)
			-- мяч: дугой далеко вбок, мягкий отскок на точку
			local land = B - k1 * 2
			ball.launch(land, 0.8)
			followCam(function()
				local bpp = ball.pos
				return CFrame.lookAt(spot.Position - k1 * 3 + k1r * 5 + up * 2.6, bpp)
			end, 0.25, 62)
			task.wait(0.55)
			-- ФАЗА 2: бег к мячу (камера сбоку, движется с ним)
			local strikes, grades = 0, {}
			local lookNow = k1
			local runToB = function(Bp, lookFrom, dur)
				local kd = kickDir(Bp)
				local stand = standFor(Bp, kd)
				followCam(shotRun(unitFlat(stand - h.Position, lookFrom)), 0.35, 60)
				return runTo(stand, lookFrom, dur), kd, stand
			end
			-- пока герой бежит, мяч долетает и подскакивает
			task.spawn(function()
				ball.wait()
				ball.launch(B, 0.35)
				ball.wait()
				ball.at(B)
			end)
			local rdir, kd, stand = runToB(B, lookNow, RUN1_T)

			while true do
				strikes += 1
				local final = strikes >= MAX_STRIKES
				-----------------------------------------------------------------
				-- ФАЗА 3: подготовка — стоп, разворот корпуса, кольца, прицел; кадр на ногу и мяч
				-----------------------------------------------------------------
				ball.wait()
				ball.at(B)
				rings = ballRings(function()
					return ball.pos
				end)
				tweenCam(shotPrep(B, kd), 0.25, 56)
				local eye = XH.eyeOn(headFn)
				eye.close(0.35)
				sound("Tick", 0.7, 1.1)
				BX.clip("V_Magnus_Turn", 1)
				local t0 = os.clock()
				while os.clock() - t0 < TURN_CONTACT + LAG do
					local a = math.clamp((os.clock() - t0) / 0.28, 0, 1)
					local look = rdir:Lerp(kd, sine(a))
					h.CFrame = yawCF(stand, look.Magnitude > 0.01 and look.Unit or kd)
					ball.at(B)
					RunService.Heartbeat:Wait()
				end
				h.CFrame = yawCF(stand, kd)
				-----------------------------------------------------------------
				-- ФАЗА 4: удар с разворота + IMPACT, мяч резко в соперника, камера провожает
				-----------------------------------------------------------------
				if rings then
					rings.blast()
				end
				impactText()
				contact(B, kd, true)
				if strikes == 1 then
					BX.title("Event Horizon", aura, 0.8)
				end
				local tp = chest()
				local fdir = unitFlat(tp - B, kd)
				followCam(function()
					local bpp = ball.pos
					return CFrame.lookAt(bpp - fdir * 5 + up * 1.8, bpp + fdir * 2)
				end, 0.15, 66)
				ball.launch(tp, math.max((tp - B).Magnitude / 70, 0.2), { side = Vector3.new(0, 70, 0), fire = true })
				sound("Whoosh", 1, 1.2)
				ball.wait()
				-----------------------------------------------------------------
				-- ФАЗА 5: попадание — кадр на соперника, стоп-кадр, взрыв лепестков, падение
				-----------------------------------------------------------------
				tweenCam(shotEnemy(fdir), 0.2, 58)
				hitstop(2 / 30)
				local g = grades[strikes] or "GOOD"
				SN.iframe(aura, tp, "hit", ball)
				SN.pop(aura, tp, final)
				bigFlash(tp)
				do
					local a = Instance.new("Attachment")
					a.WorldPosition = tp
					a.Parent = workspace.Terrain
					local pe = petalBurst(a)
					pe:Emit(final and 80 or 45)
					Debris:AddItem(a, 1.3)
				end
				-- урон: 1-й удар гарантирует половину ульты (27 из 54); 2-й и 3-й добавляют до 11 и 16 по качеству нажатия
				local base = ({ 27, 11, 16 })[strikes] or 11
				local rr = XH.ratio()
				task.spawn(impact, aura, tp, math.floor(base * (strikes == 1 and 1 or (0.6 + 0.4 * rr))), g, { push = 1.5, big = true, boom = true, shake = 1 })
				enemyFall(fdir, final)
				if final then
					break
				end
				-----------------------------------------------------------------
				-- ФАЗА 6: мяч отскакивает на другую сторону; бег обратно с разворотом (кнопки)
				-----------------------------------------------------------------
				local nextB = SPOTS[(strikes % 2) + 1]
				ball.launch(nextB, 1.1)
				task.wait(0.25)
				local qteDone, qres = false, nil
				task.spawn(function()
					qres = runBar(aura, {
						duration = 1.0,
						zones = { 0.7 },
						onResolve = function(_, r)
							if r ~= "MISS" then
								sound("Tick", 0.6, 1.6)
							end
						end,
					})
					qteDone = true
				end)
				B = nextB
				rdir, kd, stand = runToB(B, kd, RUN_BACK_T)
				local w0 = os.clock()
				while not qteDone and os.clock() - w0 < 0.6 do
					RunService.Heartbeat:Wait()
				end
				local res = qres and qres[1] or "MISS"
				grades[strikes + 1] = res
				if res == "MISS" then
					-- кнопка не прожата: цикл обрывается, мяч уходит мимо
					sound("Tick", 0.6, 0.7)
					ball.wait()
					ball.drop()
					break
				end
			end

			-----------------------------------------------------------------
			-- ФИНАЛ: камера на соперника (герой и позиция боя — за камерой), герой возвращается на место
			-----------------------------------------------------------------
			task.wait(0.5)
			if char then
				char:PivotTo(HOME)
			end
			h.CFrame = HOME
			for _, a in ipairs(extra) do
				for _, c in ipairs(a:GetChildren()) do
					if c:IsA("ParticleEmitter") then
						c.Enabled = false
					end
				end
				Debris:AddItem(a, 0.8)
			end
			task.wait(0.6)
			tweenCam(CFrame.lookAt(spot.Position + right * 10 + up * 2.6 - dir * 3, spot.Position + dir * 3 + up * 0.4), 0.5, 60)
			bar.close()
			bar = nil
			task.wait(0.5)
			stopTween()
			pcall(function()
				RunService:UnbindFromRenderStep(RS_NAME)
			end)
			camera.CameraType = Enum.CameraType.Custom
			if hum then
				hum.WalkSpeed, hum.JumpPower, hum.JumpHeight = oldWS, oldJP, oldJH
				hum = nil
			end
			SN.sideCam(1, 12, 2.5, 60, 5)
			settle()
			ball.kill()
			XH.giveBall(ground(spot.Position + dir * 1.4), 0.4)
		end)
		pcall(function()
			RunService:UnbindFromRenderStep(RS_NAME)
		end)
		if camTween then
			camTween:Cancel()
		end
		if bar then
			bar.close()
		end
		if hum then
			hum.WalkSpeed, hum.JumpPower, hum.JumpHeight = oldWS, oldJP, oldJH
		end
		if track then
			track:destroy()
		end
		for _, a in ipairs(extra) do
			if a.Parent then
				for _, c in ipairs(a:GetChildren()) do
					if c:IsA("ParticleEmitter") then
						c.Enabled = false
					end
				end
				Debris:AddItem(a, 0.8)
			end
		end
		if rings then
			rings.kill()
		end
		if dummyHome ~= nil then
			task.delay(1.5, function()
				dummyLocked = wasLocked
			end)
		end
		if camera.CameraType == Enum.CameraType.Scriptable and not camShot then
			camera.CameraType = Enum.CameraType.Custom
		end
		BXSMOOTH_K, BXCLIPBLEND = oldK, oldB
		if not ok then
			error(err, 0)
		end
	end
end)() end
