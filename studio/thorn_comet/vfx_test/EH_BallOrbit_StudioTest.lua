-- EH_BallOrbit — изолированный тест переносимости в Roblox Studio (Edit, через MCP execute_luau / плагин).
-- НЕ трогает AbilityTest / v23 / BXAnims. Создаёт workspace.EH_VFXTest с мячом и терновой орбитой.
-- Данные: Blender отдаёт export/EH_BallOrbit_game.json и EH_BallOrbit_tex.json по http://127.0.0.1:8771
-- (HttpEnabled включается только на время загрузки и возвращается в false).
-- Меши: EditableMesh -> AssetService:CreateMeshPartAsync (только превью; для игры меши/текстуры надо загрузить ассетами).
local HttpService = game:GetService("HttpService")
local AssetService = game:GetService("AssetService")
local RS = game:GetService("ReplicatedStorage")

local BASE = "http://127.0.0.1:8771/"
local function fetch(name)
	local was = HttpService.HttpEnabled
	HttpService.HttpEnabled = true
	local ok, body = pcall(function()
		return HttpService:GetAsync(BASE .. name, true)
	end)
	HttpService.HttpEnabled = was
	assert(ok, body)
	return HttpService:JSONDecode(body)
end

local function hexImage(hex, size)
	local buf = buffer.create(size * size * 4)
	for i = 0, size * size * 4 - 1 do
		buffer.writeu8(buf, i, tonumber(string.sub(hex, i * 2 + 1, i * 2 + 2), 16))
	end
	local img = AssetService:CreateEditableImage({ Size = Vector2.new(size, size) })
	img:WritePixelsBuffer(Vector2.zero, Vector2.new(size, size), buf)
	return img
end

local function buildMesh(seg)
	local em = AssetService:CreateEditableMesh()
	local v, n, t, uv = seg.v, seg.n, seg.t, seg.uv
	local vid, nid = {}, {}
	for i = 1, #v, 3 do
		local k = (i + 2) // 3
		vid[k] = em:AddVertex(Vector3.new(v[i], v[i + 1], v[i + 2]))
		nid[k] = em:AddNormal(Vector3.new(n[i], n[i + 1], n[i + 2]))
	end
	for i = 1, #t, 3 do
		local a, b, c = t[i] + 1, t[i + 1] + 1, t[i + 2] + 1
		local f = em:AddTriangle(vid[a], vid[b], vid[c])
		em:SetFaceNormals(f, { nid[a], nid[b], nid[c] })
		local j = (i - 1) * 2 -- uv: 2 числа на угол треугольника
		local u1 = em:AddUV(Vector2.new(uv[j + 1], uv[j + 2]))
		local u2 = em:AddUV(Vector2.new(uv[j + 3], uv[j + 4]))
		local u3 = em:AddUV(Vector2.new(uv[j + 5], uv[j + 6]))
		em:SetFaceUVs(f, { u1, u2, u3 })
	end
	return em
end

local function rigCF(cols)
	return CFrame.fromMatrix(Vector3.zero, Vector3.new(table.unpack(cols[1])), Vector3.new(table.unpack(cols[2])), Vector3.new(table.unpack(cols[3])))
end

return function(origin: Vector3, opts)
	opts = opts or {}
	local data = fetch("EH_BallOrbit_game.json")
	local tex = fetch("EH_BallOrbit_tex.json")
	local atlas = hexImage(tex.atlas, tex.size)
	local emask = hexImage(tex.emask, tex.size)
	local old = workspace:FindFirstChild("EH_VFXTest")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Model")
	root.Name = "EH_VFXTest"
	root.Parent = workspace
	-- мяч масштаба (игровой SoccerBall, если есть)
	pcall(function()
		local SB = require(RS.Shared.FX.SoccerBall)
		local m, core = SB.build(1.25, root)
		if m and m:IsA("Model") then
			m:PivotTo(CFrame.new(origin))
		elseif core then
			core.CFrame = CFrame.new(origin)
		end
	end)
	local rigs = {}
	for name, cols in pairs(data.rigs) do
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = root
		rigs[name] = { cf = CFrame.new(origin) * rigCF(cols), folder = folder }
	end
	local made = 0
	for _, seg in ipairs(data.segs) do
		local isRim = string.find(seg.name, "_rim") ~= nil
		if isRim and opts.noRim then
			continue
		end
		local em = buildMesh(seg)
		local mp = AssetService:CreateMeshPartAsync(Content.fromObject(em))
		mp.Name = seg.name
		mp.Anchored, mp.CanCollide, mp.CanQuery, mp.CanTouch, mp.CastShadow = true, false, false, false, false
		local rig = rigs[seg.rig]
		mp.CFrame = rig.cf * CFrame.new(seg.c[1], seg.c[2], seg.c[3])
		if isRim then
			-- кромка: ForceField даёт fresnel-подобное свечение силуэта
			mp.Material = Enum.Material.ForceField
			mp.Color = opts.rimColor or Color3.fromRGB(150, 70, 255)
			mp.Transparency = opts.rimT or 0
		else
			local sa = Instance.new("SurfaceAppearance")
			sa.ColorMapContent = Content.fromObject(atlas)
			sa.EmissiveMaskContent = Content.fromObject(emask)
			sa.EmissiveStrength = opts.emis or 3
			sa.EmissiveTint = Color3.new(1, 1, 1)
			sa.Parent = mp
			mp.Material = Enum.Material.SmoothPlastic
		end
		mp.Parent = rig.folder
		made += 1
	end
	return made
end
