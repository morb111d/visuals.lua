--// Visual Menu  |  player / world / effects
--// Всё работает только визуально и только у тебя (клиентские изменения).
--// Открыть / закрыть меню: End

local Players      = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UIS          = game:GetService("UserInputService")
local lp           = Players.LocalPlayer

---------------------------------------------------------------------
-- ID
---------------------------------------------------------------------
local IDS = {
	Head     = 15093053680,
	RightLeg = 139607718,
	LeftLeg  = 139607673,
}

local state = {
	headless = false,
	legR     = false,
	legL     = false,
	noHair   = false,
	noFace   = false,
}

---------------------------------------------------------------------
-- Защита от дублей
---------------------------------------------------------------------
local env = (getgenv and getgenv()) or _G

-- мобильный режим: определяется сам (только сенсор, без клавиатуры);
-- принудительно: getgenv().VisualMenuMobile = true / false перед запуском
local MOBILE = UIS.TouchEnabled and not UIS.KeyboardEnabled
if env.VisualMenuMobile ~= nil then MOBILE = env.VisualMenuMobile and true or false end
local ROW = MOBILE and 26 or 16 -- высота строк под палец
if env.__VisualMenuCleanup then
	pcall(env.__VisualMenuCleanup)
end
if env.__VisualMenuGui then
	pcall(function() env.__VisualMenuGui:Destroy() end)
end

-- все внешние подключения собираем, чтобы при eject их отключить
local conns = {}
local ejected = false
local function bind(signal, fn)
	local c = signal:Connect(fn)
	table.insert(conns, c)
	return c
end

---------------------------------------------------------------------
-- Хранилище оригиналов (чтобы всё можно было вернуть назад)
---------------------------------------------------------------------
local saved, clones, detached = {}, {}, {}
for _, f in ipairs({ "headless", "legR", "legL", "hair", "face" }) do
	saved[f], clones[f], detached[f] = {}, {}, {}
end

local function setProp(feature, inst, prop, value)
	local s = saved[feature][inst]
	if not s then
		s = {}
		saved[feature][inst] = s
	end
	if s[prop] == nil then
		s[prop] = inst[prop]
	end
	inst[prop] = value
end

local function restore(feature)
	for inst, props in pairs(saved[feature]) do
		if inst.Parent then
			for p, v in pairs(props) do
				pcall(function() inst[p] = v end)
			end
		end
	end
	saved[feature] = {}
	for _, c in ipairs(clones[feature]) do
		pcall(function() c:Destroy() end)
	end
	clones[feature] = {}
	-- возвращаем снятые родные CharacterMesh
	for _, d in ipairs(detached[feature]) do
		pcall(function() d.inst.Parent = d.parent end)
	end
	detached[feature] = {}
end

---------------------------------------------------------------------
-- Загрузка ассетов
---------------------------------------------------------------------
local cache = {}

local function loadPart(id, fallbackSize)
	if cache[id] then return cache[id] end
	local part

	local ok, objs = pcall(function()
		return game:GetObjects("rbxassetid://" .. id)
	end)
	if ok and objs and objs[1] then
		local o = objs[1]
		if o:IsA("BasePart") then
			part = o
		else
			part = o:FindFirstChildWhichIsA("BasePart", true)
		end
	end

	if not part then
		-- запасной вариант: считаем, что id это меш
		part = Instance.new("Part")
		part.Size = fallbackSize
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.FileMesh
		m.MeshId = "rbxassetid://" .. id
		m.Parent = part
	end

	cache[id] = part
	return part
end

local function attachClone(feature, target, src, offset)
	local c = src:Clone()
	c.Name = "VisualClone"
	c.Anchored = false
	c.CanCollide = false
	c.CanTouch = false
	c.CanQuery = false
	c.Massless = true
	c.Transparency = 0
	c.CFrame = target.CFrame * offset
	c.Parent = target
	local w = Instance.new("WeldConstraint")
	w.Part0 = target
	w.Part1 = c
	w.Parent = c
	table.insert(clones[feature], c)
end

---------------------------------------------------------------------
-- Логика визуала
---------------------------------------------------------------------
local function applyHeadless(char)
	restore("headless")
	if not state.headless then return end
	local head = char:FindFirstChild("Head")
	if not head then return end

	-- убираем лицо
	for _, d in ipairs(head:GetChildren()) do
		if d:IsA("Decal") then
			setProp("headless", d, "Transparency", 1)
		end
	end

	local src = loadPart(IDS.Head, Vector3.new(2, 1, 1))
	local sm = head:FindFirstChildOfClass("SpecialMesh")

	if sm and not head:IsA("MeshPart") then
		local meshId, texId
		local srcMesh = src:FindFirstChildOfClass("SpecialMesh")
		if src:IsA("MeshPart") then
			meshId, texId = src.MeshId, src.TextureID
		elseif srcMesh then
			meshId, texId = srcMesh.MeshId, srcMesh.TextureId
		end
		if meshId and meshId ~= "" then
			setProp("headless", sm, "MeshId", meshId)
			setProp("headless", sm, "TextureId", texId or "")
			return
		end
	end

	-- голова-MeshPart (динамическая): прячем оригинал и клеим новую
	setProp("headless", head, "Transparency", 1)
	attachClone("headless", head, src, CFrame.new())
end

-- Korblox ноги (только R6), каждая нога включается отдельно
-- Id меша/текстуры Korblox (правая нога) из проверенного скрипта
local KORBLOX_MESH_ID    = "rbxassetid://101851696"
local KORBLOX_TEXTURE_ID = "rbxassetid://101851254"
local KORBLOX_COLOR      = Color3.fromRGB(64, 64, 64)

local ASSET = "http://www.roblox.com/asset/?id="

local legCfg = {
	legR = { id = IDS.RightLeg, part = Enum.BodyPart.RightLeg, limb = "Right Leg",
		mesh = KORBLOX_MESH_ID, texture = KORBLOX_TEXTURE_ID,
		-- R15 (из присланного скрипта)
		r15 = {
			{ part = "RightFoot",     mesh = 902942089, hide = true },
			{ part = "RightLowerLeg", mesh = 902942093, hide = true },
			{ part = "RightUpperLeg", mesh = 902942096, tex = 902843398 },
		} },
	-- R6: меш берётся из ассета 139607673 (SpecialMesh на ноге)
	legL = { id = IDS.LeftLeg,  part = Enum.BodyPart.LeftLeg,  limb = "Left Leg",
		prefix = "Left",
		-- R15 (из присланного скрипта)
		r15 = {
			{ part = "LeftFoot",     mesh = 902942077, hide = true },
			{ part = "LeftLowerLeg", mesh = 902942101, tex = 902842271 },
			{ part = "LeftUpperLeg", mesh = 902942082, tex = 902842271 },
		} },
}

-- MeshId/TextureID у MeshPart в обычных условиях только для чтения,
-- поэтому пробуем сначала обычную запись, потом sethiddenproperty (если есть в экзекьюторе)
local function setMeshProp(feature, inst, prop, value)
	local ok = pcall(setProp, feature, inst, prop, value)
	if not ok and sethiddenproperty then
		pcall(sethiddenproperty, inst, prop, value)
	end
end

-- Достаём настоящий MeshId/текстуру из ассета ноги (внутри него лежит CharacterMesh)
local function toAssetUrl(v)
	if type(v) == "number" then
		return v ~= 0 and ("rbxassetid://" .. v) or nil
	end
	if type(v) == "string" and v ~= "" and v ~= "0" then
		return v
	end
	return nil
end

-- у новых CharacterMesh данные могут лежать в Content (MeshContent), а MeshId быть 0
local function readContent(inst, prop)
	local ok, uri = pcall(function() return inst[prop].Uri end)
	if ok and type(uri) == "string" and uri ~= "" then return uri end
	return nil
end

local function describeObjects(objs)
	local t = {}
	for _, o in ipairs(objs) do
		table.insert(t, o.ClassName .. ":" .. o.Name)
		for _, d in ipairs(o:GetDescendants()) do
			table.insert(t, "   " .. d.ClassName .. ":" .. d.Name)
		end
	end
	return table.concat(t, "\n")
end

local function extractFromRoot(root)
	local list = { root }
	for _, d in ipairs(root:GetDescendants()) do table.insert(list, d) end

	for _, o in ipairs(list) do
		if o:IsA("CharacterMesh") then
			local mesh = toAssetUrl(o.MeshId) or readContent(o, "MeshContent")
			if mesh then
				local tex = toAssetUrl(o.OverlayTextureId) or readContent(o, "OverlayTextureContent")
					or toAssetUrl(o.BaseTextureId) or readContent(o, "BaseTextureContent")
				return { mesh = mesh, texture = tex, how = "CharacterMesh" }
			end
		elseif o:IsA("SpecialMesh") and o.MeshId ~= "" then
			return { mesh = o.MeshId, texture = o.TextureId ~= "" and o.TextureId or nil, how = "SpecialMesh" }
		end
	end
end

local cmCache = {}
local function getLegAssetData(id)
	if cmCache[id] ~= nil then return cmCache[id] or nil end

	local roots = {}
	local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
	if ok and objs then
		roots = objs
	else
		warn("[visual] GetObjects не сработал для " .. id .. ": " .. tostring(objs))
		-- запасной способ загрузки
		local ok2, model = pcall(function()
			return game:GetService("InsertService"):LoadAsset(id)
		end)
		if ok2 and model then roots = { model } end
	end

	local result
	for _, r in ipairs(roots) do
		result = extractFromRoot(r)
		if result then break end
	end

	if result then
		print("[visual] нога " .. id .. ": данные взяты из " .. result.how)
	else
		warn("[visual] в ассете " .. id .. " не нашлось меша. Содержимое:\n" .. describeObjects(roots))
	end

	cmCache[id] = result or false
	return result
end

-- Ассет 139607673 содержит только R15-части (LeftUpperLeg / LeftLowerLeg / LeftFoot).
-- Для R6 собираем из них ногу: стыкуем части по их же RigAttachment-ам,
-- растягиваем по высоте до длины R6-ноги и привариваем к родной ноге.
local legPartsCache = {}
local function getR15LegParts(id, prefix)
	if legPartsCache[id] ~= nil then return legPartsCache[id] or nil end

	local res
	local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
	if ok and objs then
		local found = {}
		for _, o in ipairs(objs) do
			local list = { o }
			for _, d in ipairs(o:GetDescendants()) do list[#list + 1] = d end
			for _, d in ipairs(list) do
				if d:IsA("MeshPart") then
					for _, n in ipairs({ "UpperLeg", "LowerLeg", "Foot" }) do
						if d.Name == prefix .. n and not found[n] then
							found[n] = d
						end
					end
				end
			end
		end
		if found.UpperLeg and found.LowerLeg and found.Foot then res = found end
	end
	legPartsCache[id] = res or false
	return res
end

local function buildR15LegOnR6(feature, limb, parts, prefix)
	local U, Lw, F = parts.UpperLeg, parts.LowerLeg, parts.Foot
	local hipU   = U:FindFirstChild(prefix .. "HipRigAttachment")
	local kneeU  = U:FindFirstChild(prefix .. "KneeRigAttachment")
	local kneeL  = Lw:FindFirstChild(prefix .. "KneeRigAttachment")
	local ankleL = Lw:FindFirstChild(prefix .. "AnkleRigAttachment")
	local ankleF = F:FindFirstChild(prefix .. "AnkleRigAttachment")
	if not (hipU and kneeU and kneeL and ankleL and ankleF) then return false end

	-- раскладка частей относительно верхней части ноги
	local cfU = CFrame.new()
	local cfL = (cfU * kneeU.CFrame) * kneeL.CFrame:Inverse()
	local cfF = (cfL * ankleL.CFrame) * ankleF.CFrame:Inverse()
	local hipPos = (cfU * hipU.CFrame).Position

	local bottom = math.huge
	for _, it in ipairs({ { U, cfU }, { Lw, cfL }, { F, cfF } }) do
		bottom = math.min(bottom, it[2].Position.Y - it[1].Size.Y / 2)
	end
	local span = hipPos.Y - bottom
	if span < 0.1 then return false end

	-- растяжение по высоте: бедро -> верх R6-ноги, подошва -> низ R6-ноги
	local k = limb.Size.Y / span
	local top = CFrame.new(0, limb.Size.Y / 2, 0)

	for _, it in ipairs({ { U, cfU }, { Lw, cfL }, { F, cfF } }) do
		local part, cf = it[1], it[2]
		local rel = cf.Position - hipPos

		local c = part:Clone()
		for _, ch in ipairs(c:GetChildren()) do
			if not ch:IsA("SurfaceAppearance") then ch:Destroy() end
		end
		c.Anchored = false
		c.CanCollide = false
		c.CanTouch = false
		c.CanQuery = false
		c.Massless = true
		c.Transparency = 0
		c.Size = Vector3.new(part.Size.X, part.Size.Y * k, part.Size.Z)
		c.CFrame = limb.CFrame * top * CFrame.new(rel.X, rel.Y * k, rel.Z) * (cf - cf.Position)
		c.Parent = limb

		local w = Instance.new("WeldConstraint")
		w.Part0 = limb
		w.Part1 = c
		w.Parent = c
		table.insert(clones[feature], c)
	end

	setProp(feature, limb, "Transparency", 1) -- прячем родную ногу
	return true
end

local function applyLeg(feature)
	return function(char)
		restore(feature)
		local cfg = legCfg[feature]
		if not state[feature] then return end

		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum then return end

		-- R15: меняем меши и текстуры у частей ноги (как в присланном скрипте)
		if hum.RigType == Enum.HumanoidRigType.R15 then
			for _, e in ipairs(cfg.r15) do
				local part = char:FindFirstChild(e.part)
				if part and part:IsA("MeshPart") then
					setMeshProp(feature, part, "MeshId", ASSET .. e.mesh)
					if e.tex then
						setMeshProp(feature, part, "TextureID", "http://roblox.com/asset/?id=" .. e.tex)
					end
					if e.hide then
						setProp(feature, part, "Transparency", 1)
					end
				end
			end
			return
		end

		if hum.RigType ~= Enum.HumanoidRigType.R6 then return end

		local limb = char:FindFirstChild(cfg.limb)
		if not limb then return end

		-- левая нога: собираем из R15-частей ассета
		if not cfg.mesh and cfg.prefix then
			local parts = getR15LegParts(cfg.id, cfg.prefix)
			if parts and buildR15LegOnR6(feature, limb, parts, cfg.prefix) then
				print("[visual] левая нога собрана из частей ассета " .. cfg.id)
				return
			end
		end

		-- что ставим
		local meshId, texId, scale = cfg.mesh, cfg.texture, Vector3.new(1, 1, 1)
		if not meshId then
			local data = getLegAssetData(cfg.id)
			if data then
				meshId = data.mesh
				texId = data.texture or KORBLOX_TEXTURE_ID
			else
				-- запасной вариант: зеркальный меш правой ноги
				warn("[visual] левая нога: меш не найден, ставлю зеркальную правую")
				meshId = KORBLOX_MESH_ID
				texId = KORBLOX_TEXTURE_ID
				scale = Vector3.new(-1, 1, 1)
			end
		end

		-- снимаем родной CharacterMesh этой ноги, чтобы не конфликтовал
		for _, c in ipairs(char:GetChildren()) do
			if c:IsA("CharacterMesh") and c.BodyPart == cfg.part then
				table.insert(detached[feature], { inst = c, parent = char })
				c.Parent = nil
			end
		end
		-- и родной SpecialMesh на самой ноге
		for _, c in ipairs(limb:GetChildren()) do
			if c:IsA("SpecialMesh") then
				table.insert(detached[feature], { inst = c, parent = limb })
				c.Parent = nil
			end
		end

		setProp(feature, limb, "Color", KORBLOX_COLOR)

		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.FileMesh
		sm.MeshId = meshId
		sm.TextureId = texId or ""
		sm.Scale = scale
		sm.Parent = limb
		table.insert(clones[feature], sm)
	end
end

local function accType(acc)
	local ok, t = pcall(function() return acc.AccessoryType end)
	return ok and t or nil
end

local function hideAccessory(feature, acc)
	for _, d in ipairs(acc:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
			setProp(feature, d, "Transparency", 1)
		end
	end
end

local function applyHair(char)
	restore("hair")
	if not state.noHair then return end
	for _, a in ipairs(char:GetChildren()) do
		if a:IsA("Accessory") and accType(a) == Enum.AccessoryType.Hair then
			hideAccessory("hair", a)
		end
	end
end

local function applyFace(char)
	restore("face")
	if not state.noFace then return end
	local faceTypes = {
		[Enum.AccessoryType.Face]    = true,
		[Enum.AccessoryType.Eyebrow] = true,
		[Enum.AccessoryType.Eyelash] = true,
	}
	for _, a in ipairs(char:GetChildren()) do
		if a:IsA("Accessory") and faceTypes[accType(a)] then
			hideAccessory("face", a)
		end
	end
end

local appliers = {
	headless = applyHeadless,
	legR     = applyLeg("legR"),
	legL     = applyLeg("legL"),
	hair     = applyHair,
	face     = applyFace,
}

local function applyFeature(name)
	if ejected then return end
	local char = lp.Character
	if char then
		task.spawn(appliers[name], char)
	end
end

local function applyAll()
	for name in pairs(appliers) do
		applyFeature(name)
	end
end

local charToken = 0
local function onCharacter(char)
	charToken += 1
	local my = charToken
	for k in pairs(saved) do
		saved[k], clones[k], detached[k] = {}, {}, {}
	end
	task.wait(1.5) -- ждём загрузку внешности
	if ejected or my ~= charToken or lp.Character ~= char then return end
	applyAll()

	bind(char.ChildAdded, function(c)
		if c:IsA("Accessory") then
			task.wait(0.25)
			if lp.Character == char then
				applyFeature("hair")
				applyFeature("face")
			end
		end
	end)
end

bind(lp.CharacterAdded, onCharacter)
if lp.Character then task.spawn(onCharacter, lp.Character) end

---------------------------------------------------------------------
-- Shaders (клиентское освещение, свои пресеты; ничего не качается из сети)
---------------------------------------------------------------------
local Lighting   = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local function C(r, g, b) return Color3.fromRGB(r, g, b) end

-- clock, brightness, ambient, outdoor, exposure, shift
-- cc = {brightness, contrast, saturation, tint}; bloom = {intensity, size, threshold}
-- rays = {intensity, spread} или nil; atm = {density, offset, color, decay, glare, haze}
local PRESETS = {
	morning = {
		clock = 7, brightness = 2.2, ambient = C(70, 70, 90), outdoor = C(120, 120, 140),
		exposure = 0.1, shift = C(255, 200, 150),
		cc = { 0.02, 0.10, 0.15, C(255, 238, 220) }, bloom = { 0.35, 24, 1.8 },
		rays = { 0.12, 0.8 }, atm = { 0.30, 0.25, C(230, 200, 180), C(255, 170, 120), 0.4, 1.2 },
	},
	midday = {
		clock = 12, brightness = 3, ambient = C(90, 90, 100), outdoor = C(130, 130, 140),
		exposure = 0, shift = C(255, 255, 255),
		cc = { 0, 0.12, 0.20, C(255, 252, 245) }, bloom = { 0.30, 24, 2 },
		rays = { 0.08, 0.6 }, atm = { 0.25, 0, C(199, 215, 240), C(120, 110, 90), 0, 0.8 },
	},
	afternoon = {
		clock = 16.5, brightness = 2.6, ambient = C(90, 80, 80), outdoor = C(140, 120, 110),
		exposure = 0.1, shift = C(255, 210, 160),
		cc = { 0.02, 0.12, 0.20, C(255, 235, 210) }, bloom = { 0.40, 28, 1.6 },
		rays = { 0.15, 0.9 }, atm = { 0.30, 0.10, C(235, 200, 170), C(255, 150, 80), 0.6, 1.5 },
	},
	evening = {
		clock = 18.3, brightness = 1.8, ambient = C(80, 60, 80), outdoor = C(120, 90, 110),
		exposure = 0.1, shift = C(255, 150, 100),
		cc = { 0, 0.15, 0.25, C(255, 215, 200) }, bloom = { 0.50, 30, 1.4 },
		rays = { 0.20, 0.9 }, atm = { 0.35, 0.15, C(230, 150, 130), C(255, 110, 70), 1, 2 },
	},
	night = {
		clock = 22, brightness = 1.2, ambient = C(40, 45, 70), outdoor = C(50, 60, 90),
		exposure = 0.25, shift = C(120, 140, 200),
		cc = { 0.02, 0.15, 0.05, C(205, 220, 255) }, bloom = { 0.45, 28, 1.2 },
		rays = nil, atm = { 0.35, 0, C(60, 70, 110), C(40, 50, 80), 0, 1.5 },
	},
	midnight = {
		clock = 0, brightness = 0.8, ambient = C(25, 30, 55), outdoor = C(35, 40, 70),
		exposure = 0.3, shift = C(90, 110, 180),
		cc = { -0.02, 0.20, -0.05, C(190, 205, 255) }, bloom = { 0.50, 30, 1 },
		rays = nil, atm = { 0.40, 0, C(30, 35, 70), C(20, 25, 50), 0, 2 },
	},
}
local PRESET_ORDER = { "default", "morning", "midday", "afternoon", "evening", "night", "midnight" }

local LIGHT_PROPS = {
	"ClockTime", "Brightness", "Ambient", "OutdoorAmbient", "ExposureCompensation",
	"ColorShift_Top", "EnvironmentDiffuseScale", "EnvironmentSpecularScale", "GlobalShadows",
}
local ATM_PROPS = { "Density", "Offset", "Color", "Decay", "Glare", "Haze" }
local POST_CLASSES = {
	"BloomEffect", "BlurEffect", "ColorCorrectionEffect", "DepthOfFieldEffect", "SunRaysEffect",
}

local shaders = {
	active = false, preset = nil, future = false,
	backup = nil, made = {}, disabled = {}, fx = nil,
	atm = nil, atmOwn = false, atmBackup = nil, techBackup = nil,
}

local function setTechnology(on)
	if not sethiddenproperty then return end
	if on then
		if shaders.techBackup == nil and gethiddenproperty then
			local ok, v = pcall(gethiddenproperty, Lighting, "Technology")
			if ok then shaders.techBackup = v end
		end
		pcall(sethiddenproperty, Lighting, "Technology", Enum.Technology.Future)
	elseif shaders.techBackup ~= nil then
		pcall(sethiddenproperty, Lighting, "Technology", shaders.techBackup)
		shaders.techBackup = nil
	end
end

local function enableShaders()
	if shaders.active then return end
	shaders.active = true

	-- бэкап освещения
	shaders.backup = {}
	for _, p in ipairs(LIGHT_PROPS) do
		shaders.backup[p] = Lighting[p]
	end

	-- выключаем собственные пост-эффекты игры, чтобы не накладывались
	for _, c in ipairs(Lighting:GetChildren()) do
		for _, cls in ipairs(POST_CLASSES) do
			if c:IsA(cls) and c.Enabled then
				table.insert(shaders.disabled, c)
				c.Enabled = false
			end
		end
	end

	-- наши эффекты
	local function mk(class)
		local i = Instance.new(class)
		i.Name = "vm_" .. class
		i.Parent = Lighting
		table.insert(shaders.made, i)
		return i
	end
	shaders.fx = {
		cc = mk("ColorCorrectionEffect"),
		bloom = mk("BloomEffect"),
		rays = mk("SunRaysEffect"),
	}

	-- атмосфера: меняем существующую (с бэкапом) или создаём свою
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		shaders.atmBackup = {}
		for _, p in ipairs(ATM_PROPS) do shaders.atmBackup[p] = atm[p] end
		shaders.atmOwn = false
	else
		atm = mk("Atmosphere")
		shaders.atmOwn = true
	end
	shaders.atm = atm

	if shaders.future then setTechnology(true) end
end

local function disableShaders()
	if not shaders.active then return end
	shaders.active = false

	if shaders.backup then
		for p, v in pairs(shaders.backup) do pcall(function() Lighting[p] = v end) end
		shaders.backup = nil
	end
	if shaders.atm and not shaders.atmOwn and shaders.atmBackup then
		for p, v in pairs(shaders.atmBackup) do pcall(function() shaders.atm[p] = v end) end
	end
	shaders.atmBackup, shaders.atm = nil, nil

	for _, i in ipairs(shaders.made) do pcall(function() i:Destroy() end) end
	shaders.made, shaders.fx = {}, nil

	for _, c in ipairs(shaders.disabled) do pcall(function() c.Enabled = true end) end
	shaders.disabled = {}

	setTechnology(false)
end

local function stepShaders()
	local p = shaders.active and shaders.preset and PRESETS[shaders.preset]
	if not p then return end
	local fx = shaders.fx
	if not fx then return end

	Lighting.ClockTime = p.clock
	Lighting.Brightness = p.brightness
	Lighting.Ambient = p.ambient
	Lighting.OutdoorAmbient = p.outdoor
	Lighting.ExposureCompensation = p.exposure
	Lighting.ColorShift_Top = p.shift

	fx.cc.Enabled = true
	fx.cc.Brightness, fx.cc.Contrast, fx.cc.Saturation, fx.cc.TintColor =
		p.cc[1], p.cc[2], p.cc[3], p.cc[4]

	fx.bloom.Enabled = true
	fx.bloom.Intensity, fx.bloom.Size, fx.bloom.Threshold = p.bloom[1], p.bloom[2], p.bloom[3]

	if p.rays then
		fx.rays.Enabled = true
		fx.rays.Intensity, fx.rays.Spread = p.rays[1], p.rays[2]
	else
		fx.rays.Enabled = false
	end

	local a, ap = shaders.atm, p.atm
	if a and ap then
		a.Density, a.Offset, a.Color, a.Decay, a.Glare, a.Haze =
			ap[1], ap[2], ap[3], ap[4], ap[5], ap[6]
	end
end

local shaderConn = RunService.RenderStepped:Connect(stepShaders)

local function selectPreset(name)
	if name == "default" then
		shaders.preset = nil
		disableShaders()
	else
		shaders.preset = name
		enableShaders()
	end
end

---------------------------------------------------------------------
-- FOV (только у тебя, игра может его сбрасывать, поэтому держим каждый кадр)
---------------------------------------------------------------------
local fov = { enabled = false, value = 70, orig = nil }

local function currentCam()
	return workspace.CurrentCamera
end

local function setFovEnabled(on)
	fov.enabled = on
	local cam = currentCam()
	if on then
		if cam and fov.orig == nil then fov.orig = cam.FieldOfView end
	else
		if cam and fov.orig ~= nil then cam.FieldOfView = fov.orig end
		fov.orig = nil
	end
end

local fovConn = RunService.RenderStepped:Connect(function()
	if not fov.enabled then return end
	local cam = currentCam()
	if cam then
		if fov.orig == nil then fov.orig = cam.FieldOfView end
		cam.FieldOfView = fov.value
	end
end)

do
	local cam = currentCam()
	if cam then fov.value = math.clamp(math.floor(cam.FieldOfView + 0.5), 30, 120) end
end

env.__VisualMenuCleanup = function()
	pcall(function() shaderConn:Disconnect() end)
	pcall(function() fovConn:Disconnect() end)
	pcall(setFovEnabled, false)
	pcall(disableShaders)
end

---------------------------------------------------------------------
-- UI
---------------------------------------------------------------------
local BG     = Color3.fromRGB(12, 12, 15)
local PANEL  = Color3.fromRGB(16, 16, 20)
local STROKE = Color3.fromRGB(44, 44, 52)
local TXT    = Color3.fromRGB(205, 205, 212)
local DIM    = Color3.fromRGB(120, 120, 130)
local ACCENT = Color3.fromRGB(125, 135, 255)
local FONT   = Enum.Font.Code

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

local function tw(obj, t, props, style, dir)
	local tween = TweenService:Create(
		obj,
		TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out),
		props
	)
	tween:Play()
	return tween
end

local function getParent()
	if gethui then
		local ok, ui = pcall(gethui)
		if ok and ui then return ui end
	end
	local ok, cg = pcall(function()
		local g = Instance.new("ScreenGui")
		g.Parent = game:GetService("CoreGui")
		g:Destroy()
		return game:GetService("CoreGui")
	end)
	if ok and cg then return cg end
	return lp:WaitForChild("PlayerGui")
end

local gui = new("ScreenGui", {
	Name = "VisualMenu",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
gui.Parent = getParent()
env.__VisualMenuGui = gui

-- окно
local win = new("CanvasGroup", {
	Name = "Window",
	Size = UDim2.fromOffset(380, 330),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = BG,
	BorderSizePixel = 0,
	GroupTransparency = 1,
	Visible = false,
}, gui)
new("UIStroke", { Color = STROKE, Thickness = 1 }, win)
local scale = new("UIScale", { Scale = 0.9 }, win)

-- заголовок (за него таскаем окно)
local titleBar = new("Frame", {
	Size = UDim2.new(1, 0, 0, 20),
	BackgroundColor3 = PANEL,
	BorderSizePixel = 0,
	Active = true,
}, win)
new("TextLabel", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Font = FONT,
	TextSize = 12,
	TextColor3 = DIM,
	Text = MOBILE and "visual.lua  |  tap [menu] to hide" or "visual.lua  |  End - hide",
}, titleBar)

-- вкладки
local tabBar = new("Frame", {
	Position = UDim2.fromOffset(0, 20),
	Size = UDim2.new(1, 0, 0, 24),
	BackgroundColor3 = BG,
	BorderSizePixel = 0,
}, win)
new("Frame", {
	Position = UDim2.new(0, 0, 1, -1),
	Size = UDim2.new(1, 0, 0, 1),
	BackgroundColor3 = STROKE,
	BorderSizePixel = 0,
}, tabBar)

local tabNames = { "player", "world", "effects", "esp", "options" }
local tabButtons, pages = {}, {}
local line = new("Frame", {
	Size = UDim2.new(1 / #tabNames, 0, 0, 2),
	Position = UDim2.new(0, 0, 1, -2),
	BackgroundColor3 = ACCENT,
	BorderSizePixel = 0,
	ZIndex = 3,
}, tabBar)

local content = new("Frame", {
	Position = UDim2.fromOffset(0, 45),
	Size = UDim2.new(1, 0, 1, -45),
	BackgroundTransparency = 1,
}, win)

-- реестр настроек для конфигов: toggle / slider / cycle регистрируются сами
local cfgReg = { order = {}, map = {}, page = "", section = "", skip = false }

function cfgReg.add(text, get, set)
	if cfgReg.skip then return end
	local key = cfgReg.page .. "/" .. cfgReg.section .. "/" .. tostring(text)
	local n = 2
	local base = key
	while cfgReg.map[key] do
		key = base .. "#" .. n
		n += 1
	end
	cfgReg.map[key] = { get = get, set = set }
	cfgReg.order[#cfgReg.order + 1] = key
end

function cfgReg.snapshot()
	local vals = {}
	for _, key in ipairs(cfgReg.order) do
		local ok, v = pcall(cfgReg.map[key].get)
		if ok and v ~= nil then vals[key] = v end
	end
	return vals
end

function cfgReg.apply(vals)
	for _, key in ipairs(cfgReg.order) do
		local v = vals[key]
		if v ~= nil then
			local ok, err = pcall(cfgReg.map[key].set, v)
			if not ok then warn("[visual] config '" .. key .. "': " .. tostring(err)) end
		end
	end
end

local function newPage(name)
	cfgReg.page = name
	cfgReg.section = ""
	local page = new("CanvasGroup", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
	}, content)
	local scroll = new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = STROKE,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, page)
	new("UIListLayout", { Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
	new("UIPadding", {
		PaddingTop = UDim.new(0, 12), PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
	}, scroll)
	pages[name] = page
	return scroll
end

local function section(parent, title)
	cfgReg.section = title
	local box = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = PANEL,
		BorderSizePixel = 0,
	}, parent)
	new("UIStroke", { Color = STROKE, Thickness = 1 }, box)

	local holder = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, box)
	new("UIPadding", {
		PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
	}, holder)
	new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, holder)

	local lbl = new("TextLabel", {
		Position = UDim2.fromOffset(8, -7),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = BG,
		BorderSizePixel = 0,
		Font = FONT,
		TextSize = 12,
		TextColor3 = TXT,
		Text = title,
		ZIndex = 2,
	}, box)
	new("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }, lbl)
	return holder
end

local function toggle(parent, text, default, callback)
	local value = default or false

	local row = new("TextButton", {
		Size = UDim2.new(1, 0, 0, ROW),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
	}, parent)

	local glow = new("Frame", {
		Size = UDim2.fromOffset(15, 15),
		Position = UDim2.new(0, -3, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = ACCENT,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, row)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, glow)

	local box = new("Frame", {
		Size = UDim2.fromOffset(9, 9),
		Position = UDim2.new(0, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = Color3.fromRGB(22, 22, 28),
		BorderSizePixel = 0,
	}, row)
	local boxStroke = new("UIStroke", { Color = STROKE, Thickness = 1 }, box)

	local label = new("TextLabel", {
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -18, 1, 0),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = DIM,
		Text = text,
	}, row)

	local hover = false
	local function render(instant)
		local t = instant and 0 or 0.2
		tw(box, t, { BackgroundColor3 = value and ACCENT or Color3.fromRGB(22, 22, 28) })
		tw(boxStroke, t, { Color = value and ACCENT or STROKE })
		tw(glow, t, { BackgroundTransparency = value and 0.78 or 1 })
		tw(label, t, { TextColor3 = value and Color3.fromRGB(240, 240, 255) or (hover and TXT or DIM) })
	end
	render(true)

	row.MouseEnter:Connect(function() hover = true; render() end)
	row.MouseLeave:Connect(function() hover = false; render() end)
	row.MouseButton1Click:Connect(function()
		value = not value
		render()
		-- маленький "пульс" свечения при включении
		if value then
			glow.Size = UDim2.fromOffset(11, 11)
			glow.Position = UDim2.new(0, -1, 0.5, 0)
			tw(glow, 0.3, { Size = UDim2.fromOffset(15, 15), Position = UDim2.new(0, -3, 0.5, 0) },
				Enum.EasingStyle.Back)
		end
		callback(value)
	end)

	cfgReg.add(text, function() return value end, function(v)
		v = v and true or false
		if v == value then return end
		value = v
		render(true)
		callback(value)
	end)

	local handle = {}
	function handle.set(v)
		value = v and true or false
		render()
	end
	return handle
end

local function slider(parent, text, min, max, default, callback)
	local value = math.clamp(default, min, max)
	local KW, KH = MOBILE and 8 or 5, MOBILE and 16 or 10

	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, MOBILE and 44 or 30),
		BackgroundTransparency = 1,
	}, parent)

	new("TextLabel", {
		Size = UDim2.new(1, -40, 0, 14),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = DIM,
		Text = text,
	}, row)
	local valLabel = new("TextLabel", {
		Position = UDim2.new(1, -40, 0, 0),
		Size = UDim2.fromOffset(40, 14),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = TXT,
		Text = tostring(value),
	}, row)

	local track = new("Frame", {
		Position = UDim2.fromOffset(0, MOBILE and 26 or 19),
		Size = UDim2.new(1, 0, 0, MOBILE and 8 or 6),
		BackgroundColor3 = Color3.fromRGB(22, 22, 28),
		BorderSizePixel = 0,
		Active = true,
	}, row)
	new("UIStroke", { Color = STROKE, Thickness = 1 }, track)

	local fill = new("Frame", {
		Size = UDim2.fromScale((value - min) / (max - min), 1),
		BackgroundColor3 = ACCENT,
		BorderSizePixel = 0,
	}, track)
	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(KW, KH),
		BackgroundColor3 = Color3.fromRGB(235, 235, 255),
		BorderSizePixel = 0,
	}, fill)

	local function render()
		local rel = (value - min) / (max - min)
		tw(fill, 0.08, { Size = UDim2.fromScale(rel, 1) }, Enum.EasingStyle.Quad)
		valLabel.Text = tostring(value)
	end

	local dragging = false
	local function setFromX(x)
		local w = track.AbsoluteSize.X
		if w <= 0 then return end
		local rel = math.clamp((x - track.AbsolutePosition.X) / w, 0, 1)
		local v = math.floor(min + (max - min) * rel + 0.5)
		if v ~= value then
			value = v
			render()
			callback(value)
		end
	end

	-- невидимая зона касания во всю ширину под подписью (дорожка слишком тонкая для пальца)
	local hit = new("Frame", {
		Position = UDim2.fromOffset(0, 12),
		Size = UDim2.new(1, 0, 1, -12),
		BackgroundTransparency = 1,
		Active = true,
	}, row)
	local lockedScroll
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			-- на время перетаскивания страница не должна прокручиваться
			lockedScroll = row:FindFirstAncestorWhichIsA("ScrollingFrame")
			if lockedScroll then lockedScroll.ScrollingEnabled = false end
			tw(knob, 0.15, { Size = UDim2.fromOffset(KW + 2, KH + 2) })
			setFromX(input.Position.X)
		end
	end)
	bind(UIS.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			setFromX(input.Position.X)
		end
	end)
	bind(UIS.InputEnded, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			if lockedScroll then
				lockedScroll.ScrollingEnabled = true
				lockedScroll = nil
			end
			tw(knob, 0.15, { Size = UDim2.fromOffset(KW, KH) })
		end
	end)

	cfgReg.add(text, function() return value end, function(v)
		value = math.clamp(tonumber(v) or value, min, max)
		render()
		callback(value)
	end)
end

local function button(parent, text, callback)
	local b = new("TextButton", {
		Size = UDim2.new(1, 0, 0, MOBILE and 32 or 22),
		BackgroundColor3 = Color3.fromRGB(22, 22, 28),
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = FONT,
		TextSize = 12,
		TextColor3 = TXT,
		Text = text,
	}, parent)
	local st = new("UIStroke", { Color = STROKE, Thickness = 1 }, b)
	b.MouseEnter:Connect(function() tw(st, 0.15, { Color = ACCENT }) end)
	b.MouseLeave:Connect(function() tw(st, 0.15, { Color = STROKE }) end)
	b.MouseButton1Click:Connect(function() callback(b) end)
	return b
end

local function note(parent, text)
	new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = DIM,
		Text = text,
	}, parent)
end

-- страница player
local playerScroll = newPage("player")
local sCharacter = section(playerScroll, "character")
toggle(sCharacter, "headless toggle", false, function(v)
	state.headless = v
	applyFeature("headless")
end)
toggle(sCharacter, "korblox right leg toggle", false, function(v)
	state.legR = v
	applyFeature("legR")
end)
toggle(sCharacter, "korblox left leg toggle", false, function(v)
	state.legL = v
	applyFeature("legL")
end)

local sAcc = section(playerScroll, "accessories")
toggle(sAcc, "remove my hair", false, function(v)
	state.noHair = v
	applyFeature("hair")
end)
toggle(sAcc, "remove my face accessories", false, function(v)
	state.noFace = v
	applyFeature("face")
end)

-- === add accessory: свой аксессуар по ID (голова / лицо), только визуально у тебя ===
local accMod = { slot = "auto", items = {}, added = {}, id = "" }

function accMod.parse(text)
	local id = tostring(text or ""):match("%d+")
	return id and tonumber(id) or nil
end

-- загрузка ассета: game:GetObjects (эксекутор), запасной вариант — InsertService
function accMod.fetch(id)
	local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
	if not (ok and type(objs) == "table" and objs[1]) then
		local ok2, model = pcall(function() return game:GetService("InsertService"):LoadAsset(id) end)
		if not (ok2 and model) then return nil end
		objs = { model }
	end
	local root = objs[1]
	local acc = root:IsA("Accoutrement") and root or root:FindFirstChildWhichIsA("Accoutrement", true)
	if not acc then
		pcall(function() root:Destroy() end)
		return nil
	end
	local out = acc:Clone()
	pcall(function() root:Destroy() end)
	return out
end

function accMod.attach(tpl, slot)
	local char = lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return false end

	local acc = tpl:Clone()
	local handle = acc:FindFirstChild("Handle")
	if handle and slot ~= "auto" then
		-- голова = HatAttachment, лицо = FaceFrontAttachment
		local att = handle:FindFirstChildWhichIsA("Attachment")
		if att then
			att.Name = (slot == "head") and "HatAttachment" or "FaceFrontAttachment"
		end
	end

	local ok = pcall(function() hum:AddAccessory(acc) end)
	if not ok then
		acc.Parent = char -- движок сам приварит аксессуар к персонажу
	end
	accMod.added[#accMod.added + 1] = acc
	return true
end

function accMod.removeAdded()
	for _, a in ipairs(accMod.added) do
		pcall(function() a:Destroy() end)
	end
	accMod.added = {}
end

function accMod.clear()
	accMod.removeAdded()
	accMod.items = {}
end

local sAdd = section(playerScroll, "add accessory")

local accIdBox = new("TextBox", {
	Size = UDim2.new(1, 0, 0, 22),
	BackgroundColor3 = Color3.fromRGB(22, 22, 28),
	BorderSizePixel = 0,
	Font = FONT,
	TextSize = 12,
	TextColor3 = TXT,
	PlaceholderText = "accessory id (roblox catalog id)",
	PlaceholderColor3 = DIM,
	Text = "",
	ClearTextOnFocus = false,
	TextXAlignment = Enum.TextXAlignment.Left,
}, sAdd)
new("UIStroke", { Color = STROKE, Thickness = 1 }, accIdBox)
new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, accIdBox)
cfgReg.add("accessory id", function() return accIdBox.Text end, function(v) accIdBox.Text = tostring(v) end)

local accSlotHandles = {}
for _, nm in ipairs({ "auto", "head", "face" }) do
	local h
	h = toggle(sAdd, "slot: " .. nm, nm == "auto", function(v)
		if not v then
			h.set(true) -- радио-режим
			return
		end
		for other, oh in pairs(accSlotHandles) do
			if other ~= nm then oh.set(false) end
		end
		accMod.slot = nm
	end)
	accSlotHandles[nm] = h
end

local accStatus = new("TextLabel", {
	Size = UDim2.new(1, 0, 0, 14),
	BackgroundTransparency = 1,
	Font = FONT,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	TextColor3 = DIM,
	Text = "enter an id, pick a slot, press add",
}, sAdd)

local accBusy = false
button(sAdd, "Add accessory", function()
	if accBusy then return end
	local id = accMod.parse(accIdBox.Text)
	if not id then
		accStatus.Text = "invalid id"
		return
	end
	accBusy = true
	accStatus.Text = "loading " .. id .. "..."
	task.spawn(function()
		local tpl = accMod.fetch(id)
		if ejected then return end
		if not tpl then
			accStatus.Text = "failed to load " .. id
		elseif accMod.attach(tpl, accMod.slot) then
			accMod.items[#accMod.items + 1] = { tpl = tpl, slot = accMod.slot }
			accStatus.Text = "added: " .. tpl.Name .. " (" .. accMod.slot .. ")"
		else
			accStatus.Text = "no character yet"
		end
		accBusy = false
	end)
end)
button(sAdd, "Remove added accessories", function()
	accMod.clear()
	accStatus.Text = "removed"
end)

-- после респавна возвращаем добавленные аксессуары
bind(lp.CharacterAdded, function()
	if #accMod.items == 0 then return end
	task.delay(1, function()
		if ejected then return end
		accMod.removeAdded()
		for _, it in ipairs(accMod.items) do
			accMod.attach(it.tpl, it.slot)
		end
	end)
end)


-- === show my server position: чамс-клон там, где тебя видит сервер ===
-- Сервер видит твоего персонажа с задержкой ~ пинг/2 (дорога клиент -> сервер).
-- Поэтому записываем позы своего персонажа и показываем клон с этой задержкой.
accMod.ghost = {
	on = false,
	mode = "half ping", -- "half ping" | "full ping"
	color = Color3.fromRGB(255, 255, 255),
	transparency = 0.4,
	model = nil,
	hl = nil,
	src = nil,
	pairs = {},
	hist = {},
	hidden = false,
	rootIdx = nil,
	pingMs = 0,
	pingAcc = 0,
	nextTry = 0,
	label = nil,
}

do
	local gh = accMod.ghost

	local function readPing()
		local ok, v = pcall(function()
			return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		if ok and tonumber(v) then return tonumber(v) end
		local ok2, p = pcall(function() return lp:GetNetworkPing() * 1000 end)
		return (ok2 and tonumber(p)) or 0
	end

	function gh.destroy()
		if gh.model then pcall(function() gh.model:Destroy() end) end
		if gh.hl then pcall(function() gh.hl:Destroy() end) end
		gh.model, gh.hl, gh.src, gh.rootIdx = nil, nil, nil, nil
		gh.pairs, gh.hist, gh.hidden = {}, {}, false
	end

	function gh.restyle()
		for _, pr in ipairs(gh.pairs) do
			if pr.dst.Parent then
				pr.dst.Color = gh.color
				pr.dst.Transparency = (pr.orig >= 1) and 1 or gh.transparency
			end
		end
		if gh.hl then
			gh.hl.FillColor = gh.color
			gh.hl.OutlineColor = gh.color
		end
	end

	local function setHidden(state)
		if gh.hidden == state then return end
		gh.hidden = state
		if gh.hl then gh.hl.Enabled = not state end
		for _, pr in ipairs(gh.pairs) do
			if pr.dst.Parent then pr.dst.LocalTransparencyModifier = state and 1 or 0 end
		end
	end

	function gh.build(char)
		gh.destroy()

		local was = char.Archivable
		char.Archivable = true
		local ok, clone = pcall(function() return char:Clone() end)
		char.Archivable = was
		if not ok or not clone then return false end

		-- пары «исходная часть <-> часть клона» (до очистки клона)
		local srcParts, dstParts = {}, {}
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") then srcParts[#srcParts + 1] = d end
		end
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then dstParts[#dstParts + 1] = d end
		end

		local list = {}
		if #srcParts == #dstParts then
			for i, s in ipairs(srcParts) do list[i] = { src = s, dst = dstParts[i] } end
		else
			-- запасной вариант: сопоставление по пути из имён
			for _, s in ipairs(srcParts) do
				local names, p = {}, s
				while p and p ~= char do
					table.insert(names, 1, p.Name)
					p = p.Parent
				end
				local cur = clone
				for _, nm in ipairs(names) do
					cur = cur and cur:FindFirstChild(nm)
				end
				if cur and cur:IsA("BasePart") then list[#list + 1] = { src = s, dst = cur } end
			end
		end

		-- убираем из клона всё лишнее: скрипты, звуки, эффекты, текстуры, инструменты, Humanoid
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("Trail")
				or d:IsA("Beam") or d:IsA("Light") or d:IsA("Decal") or d:IsA("Texture")
				or d:IsA("SurfaceAppearance") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic")
				or d:IsA("BillboardGui") or d:IsA("SurfaceGui") or d:IsA("Highlight") or d:IsA("ForceField")
				or d:IsA("Tool") or d:IsA("Humanoid") then
				pcall(function() d:Destroy() end)
			end
		end

		-- плоский цвет + без физики
		local pairsOk = {}
		for _, pr in ipairs(list) do
			local p = pr.dst
			if p.Parent then
				pr.orig = p.Transparency
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				p.CastShadow = false
				p.Material = Enum.Material.SmoothPlastic
				p.Reflectance = 0
				if p:IsA("MeshPart") then pcall(function() p.TextureID = "" end) end
				pairsOk[#pairsOk + 1] = pr
				if pr.src.Name == "HumanoidRootPart" and pr.src.Parent == char then
					gh.rootIdx = #pairsOk
				end
			end
		end
		gh.pairs = pairsOk

		clone.Name = "ServerPosGhost"
		clone.Parent = workspace.CurrentCamera or workspace
		gh.model = clone
		gh.src = char
		gh.hl = new("Highlight", {
			Name = "ServerPosGhostHl",
			Adornee = clone,
			DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
			FillTransparency = 0.5,
			OutlineTransparency = 0,
		}, gui)
		gh.restyle()
		return true
	end

	bind(RunService.Heartbeat, function(dt)
		if ejected then return end

		if not gh.on then
			if gh.model then gh.destroy() end
			return
		end

		local char = lp.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root then
			if gh.model then gh.destroy() end
			return
		end

		if gh.src ~= char or not gh.model or not gh.model.Parent then
			if os.clock() < gh.nextTry then return end
			if not gh.build(char) then
				gh.nextTry = os.clock() + 1
				return
			end
		end

		-- пинг (сглаженно), раз в 0.25 с
		gh.pingAcc += dt
		if gh.pingAcc >= 0.25 then
			gh.pingAcc = 0
			local p = readPing()
			gh.pingMs = (gh.pingMs == 0) and p or (gh.pingMs * 0.5 + p * 0.5)
			if gh.label then
				local delay = gh.pingMs * ((gh.mode == "full ping") and 1 or 0.5)
				gh.label.Text = string.format("ping: %d ms, shown delay: %d ms", gh.pingMs, delay)
			end
		end

		-- запись текущих поз
		local now = os.clock()
		local entry = { t = now, cf = {} }
		for i, pr in ipairs(gh.pairs) do
			if pr.src.Parent then entry.cf[i] = pr.src.CFrame end
		end
		local h = gh.hist
		h[#h + 1] = entry
		while #h > 2 and h[2].t < now - 1.5 do table.remove(h, 1) end

		-- поза с задержкой
		local delay = (gh.pingMs / 1000) * ((gh.mode == "full ping") and 1 or 0.5)
		local target = now - math.clamp(delay, 0, 1.2)
		local a, b
		for i = #h, 1, -1 do
			if h[i].t <= target then
				a, b = h[i], h[i + 1]
				break
			end
		end
		if not a then a = h[1] end
		local alpha = 0
		if b and b.t > a.t then alpha = math.clamp((target - a.t) / (b.t - a.t), 0, 1) end

		for i, pr in ipairs(gh.pairs) do
			local cfa = a.cf[i]
			if cfa and pr.dst.Parent then
				local cfb = b and b.cf[i]
				pr.dst.CFrame = cfb and cfa:Lerp(cfb, alpha) or cfa
			end
		end

		-- если клон совпадает с настоящим персонажем (стоишь на месте) — прячем
		local rp = gh.rootIdx and gh.pairs[gh.rootIdx]
		if rp and rp.dst.Parent then
			setHidden((rp.dst.Position - root.Position).Magnitude < 0.4)
		end
	end)
end

-- страница world
local worldScroll = newPage("world")
local sShaders = section(worldScroll, "shaders")
local presetHandles = {}
for _, name in ipairs(PRESET_ORDER) do
	local h
	h = toggle(sShaders, name, name == "default", function(v)
		if not v then
			-- радио-режим: выбранный пресет нельзя просто выключить
			h.set(true)
			return
		end
		for other, oh in pairs(presetHandles) do
			if other ~= name then oh.set(false) end
		end
		selectPreset(name)
	end)
	presetHandles[name] = h
end

local sCamera = section(worldScroll, "camera")
toggle(sCamera, "custom fov", false, function(v)
	setFovEnabled(v)
end)
slider(sCamera, "fov", 30, 120, fov.value, function(v)
	fov.value = v
end)

local sShaderOpt = section(worldScroll, "shaders settings")
toggle(sShaderOpt, "future lighting", false, function(v)
	shaders.future = v
	if shaders.active then setTechnology(v) end
end)

-- страница effects
local effectsScroll = newPage("effects")
local sEffects = section(effectsScroll, "effects")

---------------------------------------------------------------------
-- Killer predict / Killer stats (HUD, только у тебя)
-- Всё берётся из того, что сервер и так реплицирует клиенту:
--   * Player: AllowKiller / KillerChance / SelectedKiller (атрибуты)
--   * Character мана в раунде: атрибуты Killer / MorphedKiller
--   * Script-ы "<Perk> <lvl>" внутри персонажа мана = его перки
---------------------------------------------------------------------
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local USE_DISPLAY_NAME  = false -- true = показывать DisplayName вместо username

local killerCfg = { predict = false, stats = false }

local function plrName(plr)
	return USE_DISPLAY_NAME and plr.DisplayName or plr.Name
end

local function esc(s)
	return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local C_DIM = "#" .. DIM:ToHex()
local C_TXT = "#" .. Color3.fromRGB(240, 240, 255):ToHex()
local C_ACC = "#" .. ACCENT:ToHex()

-- плавное появление / скрытие HUD-блока
local function fadeHud(frame, on)
	if frame:GetAttribute("shown") == on then return end
	frame:SetAttribute("shown", on)
	if on then
		frame.Visible = true
		tw(frame, 0.25, { GroupTransparency = 0 })
	else
		tw(frame, 0.2, { GroupTransparency = 1 }).Completed:Connect(function()
			if frame:GetAttribute("shown") == false then
				frame.Visible = false
			end
		end)
	end
end

-- === killer predict: плашка сверху по центру ===
local predictBox = new("CanvasGroup", {
	Name = "KillerPredict",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 14),
	Size = UDim2.fromOffset(0, 0),
	AutomaticSize = Enum.AutomaticSize.XY,
	BackgroundColor3 = BG,
	BorderSizePixel = 0,
	GroupTransparency = 1,
	Visible = false,
}, gui)
predictBox:SetAttribute("shown", false)
new("UIStroke", { Color = STROKE, Thickness = 1 }, predictBox)
local predictLabel = new("TextLabel", {
	Size = UDim2.fromOffset(0, 0),
	AutomaticSize = Enum.AutomaticSize.XY,
	BackgroundTransparency = 1,
	Font = FONT,
	TextSize = 13,
	RichText = true,
	TextColor3 = TXT,
	Text = "",
}, predictBox)
new("UIPadding", {
	PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6),
	PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
}, predictLabel)

local lastPredictText
local function setPredict(text)
	if text == lastPredictText then return end
	lastPredictText = text
	if text then predictLabel.Text = text end
	fadeHud(predictBox, text ~= nil)
end

-- === killer stats: окошко слева ===
local statsBox = new("CanvasGroup", {
	Name = "KillerStats",
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 14, 0.4, 0),
	Size = UDim2.fromOffset(230, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = BG,
	BorderSizePixel = 0,
	GroupTransparency = 1,
	Visible = false,
}, gui)
statsBox:SetAttribute("shown", false)
new("UIStroke", { Color = STROKE, Thickness = 1 }, statsBox)
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, statsBox)

local statsTitle = new("Frame", {
	Size = UDim2.new(1, 0, 0, 20),
	BackgroundColor3 = PANEL,
	BorderSizePixel = 0,
	LayoutOrder = 1,
}, statsBox)
new("TextLabel", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Font = FONT,
	TextSize = 12,
	TextColor3 = DIM,
	Text = "killer stats",
}, statsTitle)

local statsBody = new("Frame", {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	LayoutOrder = 2,
}, statsBox)
new("UIPadding", {
	PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
	PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
}, statsBody)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, statsBody)

local function statRow(key, order)
	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		LayoutOrder = order,
	}, statsBody)
	new("TextLabel", {
		Size = UDim2.fromScale(0.3, 1),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = DIM,
		Text = key,
	}, row)
	return new("TextLabel", {
		Position = UDim2.fromScale(0.3, 0),
		Size = UDim2.fromScale(0.7, 1),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = TXT,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "-",
	}, row)
end

local playerVal = statRow("player", 1)
local typeVal   = statRow("killer", 2)

new("Frame", {
	Size = UDim2.new(1, 0, 0, 1),
	BackgroundColor3 = STROKE,
	BorderSizePixel = 0,
	LayoutOrder = 3,
}, statsBody)
new("TextLabel", {
	Size = UDim2.new(1, 0, 0, 14),
	BackgroundTransparency = 1,
	Font = FONT,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = DIM,
	Text = "perks",
	LayoutOrder = 4,
}, statsBody)

local perksHolder = new("Frame", {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	LayoutOrder = 5,
}, statsBody)
new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, perksHolder)

-- иконки перков: ReplicatedStorage.Killers.<killer | !General>.Perks.<perk>.<lvl>
local perkIndex
local function perkIcon(name, level)
	if not perkIndex then
		perkIndex = {}
		pcall(function()
			local root = ReplicatedStorage:FindFirstChild("Killers")
			if not root then return end
			for _, k in ipairs(root:GetChildren()) do
				local perks = k:FindFirstChild("Perks")
				if perks then
					for _, f in ipairs(perks:GetChildren()) do
						if f:IsA("Folder") and not perkIndex[f.Name] then
							perkIndex[f.Name] = f
						end
					end
				end
			end
		end)
	end
	local f = perkIndex[name]
	local img = f and f:FindFirstChild(tostring(level))
	if img and img:IsA("ImageLabel") and img.Image ~= "" then
		return img.Image
	end
	return nil
end

local function clearPerks()
	for _, c in ipairs(perksHolder:GetChildren()) do
		if not c:IsA("UIListLayout") then c:Destroy() end
	end
end

local function addPerkRow(name, level, icon, order)
	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		LayoutOrder = order,
	}, perksHolder)
	local textX = 0
	if icon then
		new("ImageLabel", {
			Size = UDim2.fromOffset(16, 16),
			Position = UDim2.new(0, 0, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundTransparency = 1,
			Image = icon,
		}, row)
		textX = 22
	end
	new("TextLabel", {
		Position = UDim2.fromOffset(textX, 0),
		Size = UDim2.new(1, -(textX + 28), 1, 0),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = TXT,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = name,
	}, row)
	new("TextLabel", {
		Position = UDim2.new(1, -28, 0, 0),
		Size = UDim2.fromOffset(28, 18),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = ACCENT,
		Text = "lv" .. tostring(level),
	}, row)
end

-- перки мана = Script-ы вида "King's Scourge 3" в его персонаже
local function readPerks(char)
	local out = {}
	for _, c in ipairs(char:GetChildren()) do
		if c:IsA("LuaSourceContainer") then
			local name, lvl = c.Name:match("^(.-)%s+(%d+)$")
			if name and name ~= "" then
				out[#out + 1] = { name = name, level = tonumber(lvl) or 1 }
			end
		end
	end
	return out
end

local lastStatsSig
local function setStats(plr, char)
	if not (plr and char) then
		lastStatsSig = nil
		fadeHud(statsBox, false)
		return
	end
	local kType = char:GetAttribute("MorphedKiller") or plr:GetAttribute("SelectedKiller") or "?"
	local perks = readPerks(char)

	local parts = { tostring(plr.UserId), tostring(kType) }
	for _, p in ipairs(perks) do
		parts[#parts + 1] = p.name .. ":" .. p.level
	end
	local sig = table.concat(parts, "|")

	if sig ~= lastStatsSig then
		lastStatsSig = sig
		playerVal.Text = plrName(plr)
		typeVal.Text = tostring(kType)
		clearPerks()
		if #perks == 0 then
			new("TextLabel", {
				Size = UDim2.new(1, 0, 0, 14),
				BackgroundTransparency = 1,
				Font = FONT,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = DIM,
				Text = "none",
			}, perksHolder)
		else
			for i, p in ipairs(perks) do
				addPerkRow(p.name, p.level, perkIcon(p.name, p.level), i)
			end
		end
	end
	fadeHud(statsBox, true)
end

-- настоящий ман (когда раунд уже загрузился)
local function getKillerChar()
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		-- ман = персонаж с атрибутом MorphedKiller (тип мана: Veil, Slasher, ...);
		-- атрибут "Killer = true" есть только у мана типа "Killer"
		if char and (char:GetAttribute("MorphedKiller") ~= nil or char:GetAttribute("Killer") == true) then
			return plr, char
		end
	end
end

-- прогноз до раунда: у кого больше KillerChance среди тех, кто не отключил AllowKiller
local function predictKiller()
	local list, total = {}, 0
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr:GetAttribute("AllowKiller") ~= false then
			local c = tonumber(plr:GetAttribute("KillerChance")) or 0
			if c > 0 then
				list[#list + 1] = { plr = plr, chance = c }
				total += c
			end
		end
	end
	if #list == 0 then return nil end
	table.sort(list, function(a, b)
		if a.chance ~= b.chance then return a.chance > b.chance end
		return a.plr.Name < b.plr.Name
	end)
	local ties = {}
	for _, e in ipairs(list) do
		if e.chance == list[1].chance then ties[#ties + 1] = e.plr end
	end
	return list[1], ties, total
end

local function updateKillerHud()
	if ejected then return end
	if not (killerCfg.predict or killerCfg.stats) then
		setPredict(nil)
		setStats(nil)
		return
	end

	local kplr, kchar = getKillerChar()

	if killerCfg.predict then
		if kplr then
			-- раунд идёт, ман известен точно
			setPredict(string.format('<font color="%s">killer</font>  <font color="%s">%s</font>',
				C_DIM, C_ACC, esc(plrName(kplr))))
		else
			local top, ties, total = predictKiller()
			if not top then
				setPredict(nil)
			else
				local pct = math.floor(top.chance / total * 100 + 0.5)
				if #ties == 1 then
					setPredict(string.format(
						'<font color="%s">killer predict</font>  <font color="%s">%s</font>  <font color="%s">%d%%</font>',
						C_DIM, C_ACC, esc(plrName(top.plr)), C_TXT, pct))
				else
					local names = {}
					for i = 1, math.min(#ties, 3) do names[i] = esc(plrName(ties[i])) end
					local extra = #ties > 3 and (" +" .. (#ties - 3)) or ""
					setPredict(string.format(
						'<font color="%s">killer predict</font>  <font color="%s">%s%s</font>  <font color="%s">(tie, %d%%)</font>',
						C_DIM, C_ACC, table.concat(names, " / "), extra, C_DIM, pct))
				end
			end
		end
	else
		setPredict(nil)
	end

	if killerCfg.stats and kplr then
		setStats(kplr, kchar)
	else
		setStats(nil)
	end
end

-- === чамсы на мана: обычный белый Highlight ===
local chams = { killer = false, hl = nil }

local function updateChams()
	if ejected then return end
	local _, kchar = nil, nil
	if chams.killer then
		_, kchar = getKillerChar()
	end
	if kchar then
		if not chams.hl or not chams.hl.Parent then
			chams.hl = new("Highlight", {
				Name = "KillerChams",
				-- как на референсе: ровная светло-серая заливка + яркий белый контур
				FillColor = Color3.fromRGB(175, 175, 175),
				OutlineColor = Color3.new(1, 1, 1),
				FillTransparency = 0.2,
				OutlineTransparency = 0,
				-- AlwaysOnTop = виден сквозь стены
				DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
			}, gui)
		end
		if chams.hl.Adornee ~= kchar then chams.hl.Adornee = kchar end
		chams.hl.Enabled = true
	elseif chams.hl then
		chams.hl.Adornee = nil
		chams.hl.Enabled = false
	end
end

toggle(sEffects, "killer chams (white)", false, function(v)
	chams.killer = v
	updateChams()
end)

-- === movement trail: несколько стилей (Trail / частицы), видно только тебе ===
local trailMod = {
	on = false,
	objs = {},
	trails = {},
	emitters = {},
	char = nil,
	style = "stripes",
	styles = { "stripes", "ribbon", "feet", "rainbow", "sparkles" },
	color = Color3.fromRGB(255, 255, 255),
	color2 = Color3.fromRGB(255, 255, 255), -- конец градиента
	width = 0.3,  -- множитель ширины
	life = 0.6,   -- длина следа, сек
	count = 2,    -- число полос (stripes / rainbow)
	glow = 0.5,   -- свечение 0..1
	rainbow = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 60, 60)),
		ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 150, 50)),
		ColorSequenceKeypoint.new(0.34, Color3.fromRGB(255, 230, 70)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 230, 90)),
		ColorSequenceKeypoint.new(0.67, Color3.fromRGB(80, 230, 230)),
		ColorSequenceKeypoint.new(0.84, Color3.fromRGB(70, 130, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(170, 90, 255)),
	}),
}

function trailMod.destroy()
	for _, o in ipairs(trailMod.objs) do
		pcall(function() o:Destroy() end)
	end
	trailMod.objs, trailMod.trails, trailMod.emitters, trailMod.char = {}, {}, {}, nil
end

function trailMod.restyle()
	local style = trailMod.style
	local taper = style ~= "stripes" and style ~= "rainbow"
	for _, tr in ipairs(trailMod.trails) do
		tr.Color = (style == "rainbow") and trailMod.rainbow or ColorSequence.new(trailMod.color, trailMod.color2)
		tr.Lifetime = trailMod.life
		tr.LightEmission = trailMod.glow
		tr.WidthScale = taper
			and NumberSequence.new({ NumberSequenceKeypoint.new(0, trailMod.width), NumberSequenceKeypoint.new(1, 0) })
			or NumberSequence.new(trailMod.width)
	end
	for _, em in ipairs(trailMod.emitters) do
		em.Color = ColorSequence.new(trailMod.color, trailMod.color2)
		em.Lifetime = NumberRange.new(trailMod.life * 0.8, trailMod.life * 1.4)
		em.LightEmission = trailMod.glow
		em.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2 + trailMod.width),
			NumberSequenceKeypoint.new(1, 0),
		})
	end
end

-- часть тела: R15-имя, запасное R6-имя; второй результат = это R6
function trailMod.part(char, r15, r6)
	local p = char:FindFirstChild(r15)
	if p and p:IsA("BasePart") then return p, false end
	p = char:FindFirstChild(r6)
	if p and p:IsA("BasePart") then return p, true end
	return nil, false
end

function trailMod.addTrail(part, pos, gap)
	local a0 = new("Attachment", { Name = "trail0", Position = pos + Vector3.new(0, gap / 2, 0) }, part)
	local a1 = new("Attachment", { Name = "trail1", Position = pos - Vector3.new(0, gap / 2, 0) }, part)
	local tr = new("Trail", {
		Name = "trailFx",
		Attachment0 = a0,
		Attachment1 = a1,
		FaceCamera = true,
		MinLength = 0.05,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, part)
	tr:SetAttribute("vm", true)
	trailMod.objs[#trailMod.objs + 1] = a0
	trailMod.objs[#trailMod.objs + 1] = a1
	trailMod.objs[#trailMod.objs + 1] = tr
	trailMod.trails[#trailMod.trails + 1] = tr
end

function trailMod.addSparkles(part, pos)
	local att = new("Attachment", { Name = "sparkAtt", Position = pos }, part)
	local em = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Rate = 40,
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		LightInfluence = 0,
		LockedToPart = false,
		Orientation = Enum.ParticleOrientation.FacingCamera,
		Enabled = false,
	}, att)
	em:SetAttribute("vm", true)
	trailMod.objs[#trailMod.objs + 1] = att
	trailMod.emitters[#trailMod.emitters + 1] = em
end

function trailMod.build(char)
	trailMod.destroy()
	trailMod.char = char
	local style = trailMod.style

	if style == "stripes" or style == "rainbow" then
		-- полосы на поясе (при двух — по бокам)
		local part, r6 = trailMod.part(char, "LowerTorso", "Torso")
		if part then
			local y = r6 and (-part.Size.Y / 2 + 0.3) or 0
			local n = math.max(1, trailMod.count)
			for i = 1, n do
				local x = (n == 1) and 0 or ((i - 1) / (n - 1) - 0.5) * part.Size.X
				trailMod.addTrail(part, Vector3.new(x, y, 0), 1)
			end
		end
	elseif style == "ribbon" then
		-- одна широкая лента от спины
		local part = trailMod.part(char, "UpperTorso", "Torso")
		if part then
			trailMod.addTrail(part, Vector3.new(0, 0, part.Size.Z / 2), math.max(1.2, part.Size.Y))
		end
	elseif style == "feet" then
		-- тонкая линия за каждой ногой
		for _, nm in ipairs({ { "LeftFoot", "Left Leg" }, { "RightFoot", "Right Leg" } }) do
			local part, r6 = trailMod.part(char, nm[1], nm[2])
			if part then
				local y = r6 and (-part.Size.Y / 2 + 0.2) or 0
				trailMod.addTrail(part, Vector3.new(0, y, 0), 0.5)
			end
		end
	elseif style == "sparkles" then
		-- искры у ног и на поясе (только пока двигаешься)
		for _, nm in ipairs({ { "LeftFoot", "Left Leg" }, { "RightFoot", "Right Leg" } }) do
			local part, r6 = trailMod.part(char, nm[1], nm[2])
			if part then
				trailMod.addSparkles(part, Vector3.new(0, r6 and (-part.Size.Y / 2 + 0.2) or 0, 0))
			end
		end
		local waist = trailMod.part(char, "LowerTorso", "Torso")
		if waist then trailMod.addSparkles(waist, Vector3.new(0, 0, 0)) end
	end
	trailMod.restyle()
end

function trailMod.update()
	if ejected then return end
	local char = lp.Character
	if not trailMod.on or not char then
		if #trailMod.objs > 0 then trailMod.destroy() end
		return
	end
	local first = trailMod.objs[1]
	if trailMod.char ~= char or not first or not first.Parent then
		trailMod.build(char)
	end
end

-- искры идут только пока ты двигаешься
bind(RunService.Heartbeat, function()
	if #trailMod.emitters == 0 then return end
	local root = trailMod.char and trailMod.char:FindFirstChild("HumanoidRootPart")
	local moving = false
	if root then
		local v = root.AssemblyLinearVelocity
		moving = Vector3.new(v.X, 0, v.Z).Magnitude > 2
	end
	for _, em in ipairs(trailMod.emitters) do
		if em.Enabled ~= moving then em.Enabled = moving end
	end
end)

do
	local acc = 0
	bind(RunService.Heartbeat, function(dt)
		acc += dt
		if acc < 0.35 then return end
		acc = 0
		pcall(trailMod.update)
		pcall(updateChams)
		local ok, err = pcall(updateKillerHud)
		if not ok then warn("[visual] killer hud: " .. tostring(err)) end
	end)
end

---------------------------------------------------------------------
-- ESP (вкладка "esp"): настройки + встроенная ESP-библиотека
-- Библиотека стартует лениво — при первом включении "esp enabled".
---------------------------------------------------------------------
local espCfg = (function()
	local Color3_fromRGB = Color3.fromRGB
	local IsA = game.IsA
	local table_insert = table.insert

	local function deepcopy(t)
		local r = {}
		for k, v in pairs(t) do
			r[k] = (type(v) == "table") and deepcopy(v) or v
		end
		return r
	end

	local cfg = {
        Players = {
            Enabled = false,
            LocalPlayer = false,

            Font = "Tahoma",
            FontSize = 12,
            FontType = "lowercase", -- uppercase, lowercase, none

            MaxDistance = math.huge,
            RefreshRate = 30,

            BoundingBox = {
                Enabled = true,
                DynamicBox = true, -- may drop fps
                IncludeAccessories = false,
                Type = "2D", -- 2D, Corner
                
                Rotation = 90,
                Color = {Color3_fromRGB(216, 126, 157), Color3_fromRGB(216, 126, 157)},
                Transparency = {0, 0},

                Glow = {
                    Enabled = false,
                    Rotation = 90,
                    Color = {Color3_fromRGB(216, 126, 157), Color3_fromRGB(216, 126, 157)},
                    Transparency = {0.75, 0.75},
                },

                Fill = {
                    Enabled = true,
                    Rotation = 90,
                    Color = {Color3_fromRGB(216, 126, 157), Color3_fromRGB(216, 126, 157)},
                    Transparency = {1, 0.5},
                },
            },

            Bars = {
                HealthBar = {
                    Enabled = true,
                    Position = "Left",
                    Color = {Color3_fromRGB(131, 245, 78), Color3_fromRGB(255, 255, 0), Color3_fromRGB(252, 71, 77)},

                    Type = function(Player, CharacterObjects)
                        if not IsA(Player, "Player") then return end

                        local Humanoid = CharacterObjects.Humanoid
                        if not Humanoid then return end

                        return Humanoid.Health / Humanoid.MaxHealth -- what value the bar follows
                    end,

                    Text = {
                        Enabled = true,
                        FollowBar = true,
                        Ending = "",
                        Position = "Left", -- // will ignore if FollowBar is true
                        Color = Color3_fromRGB(255, 255, 255),
                        Transparency = 0,

                        Type = function(Player, CharacterObjects)
                            if not IsA(Player, "Player") then return end

                            local Humanoid = CharacterObjects.Humanoid
                            if not Humanoid then return end

                            return Humanoid.Health, Humanoid.Health ~= Humanoid.MaxHealth -- Value the text follows, Value the text turns visible if follow bar is on
                        end,
                    },
                },

                ArmorBar = {
                    Enabled = true,
                    Position = "Bottom",
                    Color = {Color3_fromRGB(52, 131, 235), Color3_fromRGB(52, 131, 235), Color3_fromRGB(52, 131, 235)},

                    Type = function(Player, CharacterObjects)
                        if not IsA(Player, "Player") then return end

                        local Humanoid = CharacterObjects.Humanoid
                            if not Humanoid then return end

                        return Humanoid.Health / Humanoid.MaxHealth -- what value the bar follows
                    end,

                    Text = {
                        Enabled = true,
                        FollowBar = true,
                        Ending = "%",
                        Position = "Left", -- // will ignore if FollowBar is true
                        Color = Color3_fromRGB(255, 255, 255),
                        Transparency = 0,

                        Type = function(Player, CharacterObjects)
                            if not IsA(Player, "Player") then return end

                            local Humanoid = CharacterObjects.Humanoid
                            if not Humanoid then return end

                            return Humanoid.Health, Humanoid.Health ~= Humanoid.MaxHealth -- value the text follows, value the text turns visible if follow bar is on
                        end,
                    },
                },
            },

            Chams = {
                Enabled = true,
                DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
                Fill = {Color3_fromRGB(216, 126, 157), 0.5},
                Outline = {Color3_fromRGB(0, 0, 0), 0.5},
            },

            Name = {
                Enabled = true,
                UseDisplay = true,
                Position = "Top",
                Color = Color3_fromRGB(255, 255, 255),
                Transparency = 0,
            },

            Distance = {
                Enabled = true,
                Ending = "st",
                Position = "Bottom",
                Color = Color3_fromRGB(255, 255, 255),
                Transparency = 0,
            },

            Weapon = {
                Enabled = true,
                Position = "Bottom",
                Color = Color3_fromRGB(255, 255, 255),
                Transparency = 0,
            },

            Flags = {
                Enabled = true,
                Position = "Right",
                Color = Color3_fromRGB(255, 255, 255),
                Transparency = 0,

                Type = function(Player, CharacterObjects)
                    local Flags = {}

                    if not IsA(Player, "Player") then return Flags end

                    local Humanoid = CharacterObjects.Humanoid
                    if not Humanoid then return end

                    if Humanoid.MoveDirection.Magnitude > 0 then
                        table_insert(Flags, "moving")
                    end

                    if Humanoid.Jump then
                        table_insert(Flags, "jumping")
                    end

                    return Flags -- return a table for it to work
                end
            },
        },
	}

	-- === ESP на генераторы (Workspace.Map ... Model "Generator") ===
	local G = deepcopy(cfg.Players)
	local gold = Color3_fromRGB(255, 230, 70)
	local function progress(Target)
		return tonumber(Target:GetAttribute("RepairProgress")) or 0
	end

	G.Enabled = false
	G.LocalPlayer = true
	G.HideCompleted = false
	-- невидимые/подземные части не должны растягивать бокс
	G.IgnoreParts = {
		["RootPart"] = true, ["Gen Invis"] = true,
		["GeneratorPoint2"] = true, ["GeneratorPoint3"] = true, ["GeneratorPoint4"] = true,
	}
	G.BoundingBox.Color = {gold, gold}
	G.BoundingBox.Fill.Color = {gold, gold}
	G.BoundingBox.Glow.Color = {gold, gold}
	G.Chams.Fill = {gold, 0.5}
	G.Weapon.Enabled = false

	G.Bars = {
		ProgressBar = {
			Enabled = true,
			NonPlayer = true,
			Position = "Left",
			Color = {Color3_fromRGB(131, 245, 78), Color3_fromRGB(255, 255, 0), Color3_fromRGB(252, 71, 77)},

			Type = function(Target, CharacterObjects)
				return math.clamp(progress(Target) / 100, 0, 1)
			end,

			Text = {
				Enabled = true,
				FollowBar = true,
				Ending = "%",
				Position = "Left",
				Color = Color3_fromRGB(255, 255, 255),
				Transparency = 0,

				Type = function(Target, CharacterObjects)
					local p = progress(Target)
					return p, p < 100
				end,
			},
		},
	}

	G.Flags.Type = function(Target, CharacterObjects)
		local Flags = {}
		local p = progress(Target)

		if p >= 100 then
			table_insert(Flags, "done")
		else
			local n = tonumber(Target:GetAttribute("PlayersRepairingCount")) or 0
			if n > 0 then table_insert(Flags, "repairing x" .. n) end
			if Target:GetAttribute("ProgressPaused") == true then table_insert(Flags, "paused") end
		end

		local kicks = tonumber(Target:GetAttribute("kickcount")) or 0
		if kicks > 0 then table_insert(Flags, "kicked x" .. kicks) end

		return Flags
	end

	G.Name.Override = "Generator"

	-- === ESP на паллеты (Model "Newpallet", PrimaryPart hitbox) ===
	local Pl = deepcopy(cfg.Players)
	local orange = Color3_fromRGB(255, 150, 50)
	Pl.Enabled = false
	Pl.LocalPlayer = true
	Pl.Bars = {}
	Pl.Weapon.Enabled = false
	Pl.Flags.Enabled = false
	Pl.BoundingBox.Color = {orange, orange}
	Pl.BoundingBox.Fill.Color = {orange, orange}
	Pl.BoundingBox.Glow.Color = {orange, orange}
	Pl.Chams.Fill = {orange, 0.5}
	Pl.Name.Override = "Pallet"

	-- === ESP на окна (Model "Window", PrimaryPart inviswall) ===
	local Wn = deepcopy(cfg.Players)
	local cyan = Color3_fromRGB(80, 230, 230)
	Wn.Enabled = false
	Wn.LocalPlayer = true
	Wn.Bars = {}
	Wn.Weapon.Enabled = false
	Wn.Flags.Enabled = false
	Wn.ProxyChams = true -- Highlight не видит невидимые части окна
	Wn.ProxyScale = 0.6 -- размер панели относительно inviswall
	Wn.ProxyDepth = 0.5 -- толщина панели по оси прохода, студы
	Wn.IgnoreTransparency = true -- стены окна невидимые (inviswall)
	Wn.IgnoreParts = { ["VaultTrigger"] = true } -- триггеры стоят по бокам и растягивали бы бокс
	Wn.BoundingBox.Color = {cyan, cyan}
	Wn.BoundingBox.Fill.Color = {cyan, cyan}
	Wn.BoundingBox.Glow.Color = {cyan, cyan}
	Wn.Chams.Fill = {cyan, 0.5}
	Wn.Name.Override = "Window"

	-- === ESP на мана (отдельно от игроков; ман = персонаж с атрибутом Killer) ===
	local K = deepcopy(cfg.Players)
	local red = Color3_fromRGB(255, 60, 60)
	K.Enabled = false
	K.LocalPlayer = false
	K.BoundingBox.Color = {red, red}
	K.BoundingBox.Fill.Color = {red, red}
	K.BoundingBox.Glow.Color = {red, red}
	K.Chams.Fill = {red, 0.5}
	K.Chams.Outline = {red, 0.5}
	K.Bars.ArmorBar.Enabled = false
	cfg.Killer = K

	cfg.Pallets = Pl
	cfg.Windows = Wn
	cfg.Generators = G
	return cfg
end)()

local espMod = { lib = nil }

function espMod.start()
	if espMod.lib then return espMod.lib end
	if ejected then error("menu ejected") end

	local LPH_NO_VIRTUALIZE = function(Func) return Func end

	local game = game
	local GetService = game.GetService
	local Service = function(Name)
	    local s = GetService(game, Name); return cloneref and cloneref(s) or s
	end

	local Players = Service("Players")
	local RunService = Service("RunService")
	local HttpService = Service("HttpService")
	local Workspace = Service("Workspace")

	local Instance_new = Instance.new
	local Color3_fromRGB, Color3_new, Color3_fromHSV, Color3_fromHex = Color3.fromRGB, Color3.new, Color3.fromHSV, Color3.fromHex
	local table_clear, table_insert, table_remove, table_unpack, table_find, table_sort, table_concat = table.clear, table.insert, table.remove, table.unpack, table.find, table.sort, table.concat
	local string_find, string_match, string_format, string_gsub, string_lower, string_upper, string_sub = string.find, string.match, string.format, string.gsub, string.lower, string.upper, string.sub
	local task_wait, task_spawn, task_delay, task_defer = task.wait, task.spawn, task.delay, task.defer
	local coroutine_wrap, coroutine_close, coroutine_create, coroutine_resume = coroutine.wrap, coroutine.close, coroutine.create, coroutine.resume
	local os_clock, os_date = os.clock, os.date
	local Vector2_new, Vector3_new, Vector3_one, Vector3_zero = Vector2.new, Vector3.new, Vector3.one, Vector3.zero
	local UDim2_new, UDim2_fromScale, UDim2_fromOffset, UDim_new = UDim2.new, UDim2.fromScale, UDim2.fromOffset, UDim.new
	local CFrame_Angles, CFrame_new = CFrame.Angles, CFrame.new
	local math_clamp, math_round, math_floor, math_huge, math_sin, math_cos, math_pi, math_min, math_deg, math_max, math_random = math.clamp, math.round, math.floor, math.huge, math.sin, math.cos, math.pi, math.min, math.deg, math.max, math.random
	local Rect_new, Font_new, ColorSequence_new, ColorSequenceKeypoint_new, TweenInfo_new, NumberSequence_new, NumberSequenceKeypoint_new = Rect.new, Font.new, ColorSequence.new, ColorSequenceKeypoint.new, TweenInfo.new, NumberSequence.new, NumberSequenceKeypoint.new
	local FindFirstChild, GetChildren, GetDescendants, WaitForChild, FindFirstChildWhichIsA, IsA = game.FindFirstChild, game.GetChildren, game.GetDescendants, game.WaitForChild, game.FindFirstChildWhichIsA, game.IsA


	local ESP = {
		Settings = espCfg,
		Connections = {},
		Errors = {},
		Objects = {},
		Targets = {},
		Folder = "ESP",
		Font = nil,
		Holder = nil,
	}

	local Client = Players.LocalPlayer
	local Camera = FindFirstChildWhichIsA(Workspace, "Camera")
	local Viewport = Camera.ViewportSize
	local ConnectionsTable = ESP.Connections
	local ObjectsTable = ESP.Objects
	local DrawingsTable = ESP.Drawings
	local FolderLocation = ESP.Folder
	local ESPErrors = ESP.Errors
	local ESPSettings = ESP.Settings
	local WorldToViewportPoint = Camera.WorldToViewportPoint
	local ExecutorName = (getexecutorname and getexecutorname()) or ""


	local Fonts = { Loaded = {} }
	local function P(p) return (p:gsub("\\", "/")) end

	local FontsToDownload = {
	    ["Tahoma"] = {Link = "https://github.com/LuckyHub1/LuckyHub/raw/main/zekton_rg.ttf"},
	    ["Minecraftia"] = {Link = "https://github.com/LuckyHub1/LuckyHub/raw/refs/heads/main/Minecraftia.ttf"},
	    ["Silkscreen"] = {Link = "https://github.com/LuckyHub1/LuckyHub/raw/refs/heads/main/Silkscreen.ttf"},
	}

	-- шрифты (нужны writefile/getcustomasset/HttpGet); если чего-то нет — берём встроенный шрифт
	pcall(function()
	    local baseFolder = P(FolderLocation)
	    local fontsFolder = P(FolderLocation .. "/Fonts")

	    if not isfolder(baseFolder) then makefolder(baseFolder) end
	    if not isfolder(fontsFolder) then makefolder(fontsFolder) end

	    for Name, Table in FontsToDownload do
	        local ttfPath  = P(fontsFolder .. "/" .. Name .. ".ttf")
	        local fontPath = P(fontsFolder .. "/" .. Name .. ".font")

	        if not isfile(ttfPath) then
	            pcall(writefile, ttfPath, game:HttpGet(Table.Link))
	        end

	        if not isfile(fontPath) or ExecutorName == "Potassium" then
	            local Config = {
	                name = Name,
	                faces = {{
	                    name = "Regular",
	                    weight = 9e9,
	                    style = "normal",
	                    assetId = getcustomasset(ttfPath)
	                }}
	            }

	            pcall(writefile, fontPath, HttpService:JSONEncode(Config))
	        end
	    end

	    for _, FontPath in listfiles(fontsFolder) do
	        FontPath = P(FontPath)

	        local Name = string_match(FontPath, fontsFolder .. "/(.+)%.font")
	        if Name then
	            local ok, asset = pcall(getcustomasset, FontPath)

	            if ok then
	                Fonts.Loaded[Name] = Font_new(asset, Enum.FontWeight.Regular)
	            end
	        end
	    end
	end)

	for Name in FontsToDownload do
	    if not Fonts.Loaded[Name] then
	        Fonts.Loaded[Name] = Font.fromEnum(Enum.Font.SourceSans)
	    end
	end

	local TextObjectNames = {"TargetName", "Distance", "Flags", "Weapon", "HealthBarText", "ArmorBarText", "ProgressBarText"}


	local Utility = {}; do
	    function Utility.AddConnection(Signal, Function)
	        local Connection = Signal:Connect(function(...)
	            local Args = {...}
            
	            local Success, Message = pcall(function() coroutine_wrap(Function)(table_unpack(Args)) end)
            
	            if not Success and not ESPErrors[Message] then
	                local ErrorMessage = string_format("[ERROR] | An error has occured:\n%s", Message)

	                warn(ErrorMessage)
                
	                ESPErrors[Message] = Message
                
	                if ConnectionsTable[Connection] then
	                    ConnectionsTable[Connection] = nil
	                end
                
	                return Connection and Connection:Disconnect()
	            end
	        end)
        
	        if Connection and ConnectionsTable then
	            table_insert(ConnectionsTable, Connection)
	        end
        
	        return Connection
	    end

	    function Utility.CreateObject(Type, Properties, Hidden)
	        local Hidden = Hidden or false
	        local Object = Instance_new(Type)

	        for Index, Value in Properties do
	            Object[Index] = Value
	        end

	        table_insert(ObjectsTable, Object)

	        return Object
	    end

	    function Utility.CalculateBox(ESPSettings, Target, RootPart, Parts)
	        local MinX, MinY, MaxX, MaxY = 9000, 9000, -9000, -9000
	        local BoxWidth, BoxHeight = 0, 0
	        local Position, OnScreen = WorldToViewportPoint(Camera, RootPart.Position)

	        if ESPSettings.BoundingBox.DynamicBox then
	            for _, Part in Parts do
	                if IsA(Part, "BasePart") and Part.Name ~= "HumanoidRootPart" and (ESPSettings.IgnoreTransparency or Part.Transparency ~= 1) and not (ESPSettings.IgnoreParts and ESPSettings.IgnoreParts[Part.Name]) then
	                    local PartCFrame = Part.CFrame
	                    local PartSize = Part.Size
	                    local Corners = {
	                        PartCFrame * Vector3_new(PartSize.X / 2, PartSize.Y / 2, PartSize.Z / 2),
	                        PartCFrame * Vector3_new(-PartSize.X / 2, PartSize.Y / 2, PartSize.Z / 2),
	                        PartCFrame * Vector3_new(PartSize.X / 2, -PartSize.Y / 2, PartSize.Z / 2),
	                        PartCFrame * Vector3_new(-PartSize.X / 2, -PartSize.Y / 2, PartSize.Z / 2),
	                        PartCFrame * Vector3_new(PartSize.X / 2, PartSize.Y / 2, -PartSize.Z / 2),
	                        PartCFrame * Vector3_new(-PartSize.X / 2, PartSize.Y / 2, -PartSize.Z / 2),
	                        PartCFrame * Vector3_new(PartSize.X / 2, -PartSize.Y / 2, -PartSize.Z / 2),
	                        PartCFrame * Vector3_new(-PartSize.X / 2, -PartSize.Y / 2, -PartSize.Z / 2),
	                    }

	                    for _, Corner in Corners do
	                        local ScreenPosition, OnScreen = WorldToViewportPoint(Camera, Corner)

	                        MinX = math_min(MinX, ScreenPosition.X)
	                        MinY = math_min(MinY, ScreenPosition.Y)
	                        MaxX = math_max(MaxX, ScreenPosition.X)
	                        MaxY = math_max(MaxY, ScreenPosition.Y)
	                    end
	                end
	            end
            
	            BoxWidth, BoxHeight = MaxX - MinX, MaxY - MinY
	        else
	            local Scale = (RootPart.Size.Y * Camera.ViewportSize.Y) / (Position.Z * 2)

	            BoxWidth, BoxHeight = 3 * Scale, 4.5 * Scale
	            MinX, MinY = Position.X - (BoxWidth / 2), Position.Y - (BoxHeight / 2)
	        end

	        return BoxWidth, BoxHeight, MinX, MinY, OnScreen
	    end

	    function Utility.GetFontType(ESPSettings, Text)
	        local FontType = string_lower(ESPSettings.FontType)

	        if FontType == "uppercase" then
	            return string_upper(Text)
	        elseif FontType == "lowercase" then
	            return string_lower(Text)
	        else
	            return Text
	        end
	    end
	end

	local PlayerHelper = {}; do
	    function PlayerHelper.GetCharacter(Player)
	        if not Player then return nil end
        
	        local Character = Player.Character

	        --[[
	            if CurrentGame == "Phantom Forces" then
	                Character = ...
	            elseif CurrentGame == "Bad Business" then
	                Character = ...
	            end
	        ]]

	        return Character
	    end

	    function PlayerHelper.GetChildren(Character)
	        if not Character then return {} end
        
	        local Children = Character:GetChildren()

	        return Children
	    end

	    function PlayerHelper.GetDescendants(Character)
	        if not Character then return {} end
        
	        local Descendants = Character:GetDescendants()

	        return Descendants
	    end

	    function PlayerHelper.GetTool(Player)
	        if not Player then return nil end
        
	        --[[
	            return nil to use the default way (connections)

	            if CurrentGame == "Phantom Forces" then
	                return ...
	            elseif CurrentGame == "Bad Business" then
	                return ...
	            end 
	        ]]

	        return nil
	    end
	end

	do -- Functions
	    local TextAlignments = {
	        ["Left"] = "Right",
	        ["Right"] = "Left",
	        ["Top"] = "Center",
	        ["Bottom"] = "Center",
	    }

	    local Layout = {
	        {UDim2_new(0, -1, 0, -1), UDim2_new(0.3, 0, 0, 1), Vector2_new(0, 0), 0},
	        {UDim2_new(0, -1, 0, -1), UDim2_new(0, 1, 0.3, 0), Vector2_new(0, 0), 180},

	        {UDim2_new(1, 1, 0, -1), UDim2_new(0.3, 0, 0, 1), Vector2_new(1, 0), 0},
	        {UDim2_new(1, 1, 0, -1), UDim2_new(0, 1, 0.3, 0), Vector2_new(1, 0), 180},

	        {UDim2_new(0, -1, 1, 1), UDim2_new(0.3, 0, 0, 1), Vector2_new(0, 1), 0},
	        {UDim2_new(0, -1, 1, 1), UDim2_new(0, 1, 0.3, 0), Vector2_new(0, 1), -180},

	        {UDim2_new(1, 1, 1, 1), UDim2_new(0.3, 0, 0, 1), Vector2_new(1, 1), 0},
	        {UDim2_new(1, 1, 1, 1), UDim2_new(0, 1, 0.3, 0), Vector2_new(1, 1), -180},
	    }

	    ESP.Holder = Utility.CreateObject("ScreenGui", {
		Name = "\n",
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Global,
		ResetOnSpawn = false,
		DisplayOrder = 10000,
		IgnoreGuiInset = true,
		Parent = (gethui and gethui()) or getParent()
	})

	-- у окон все части невидимые, а `inviswall` — большая стена между триггерами.
	-- Строим по ней уменьшенную невидимую панель-прокси и подсвечиваем её SelectionBox'ом
	-- (виден сквозь стены). Бокс ESP считается по этой же панели.
	local function ProxyParts(Objects, Settings)
	    if Settings.ProxyChams then
	        local Proxy = Objects["Highlight"]
	        local Part = Proxy and Proxy.ProxyPart
	        if Part then return {Part} end
	    end
	    return nil
	end

	local function CreateProxyChams(Target, Settings)
	    local Holder = Workspace.CurrentCamera or Workspace

	    local ProxyPart = Utility.CreateObject("Part", {
	        Name = "VisualProxy",
	        Anchored = true,
	        CanCollide = false,
	        CanQuery = false,
	        CanTouch = false,
	        CastShadow = false,
	        Transparency = 1,
	        Size = Vector3.new(1, 1, 1),
	        Parent = Holder,
	    })

	    local Box = Utility.CreateObject("SelectionBox", {
	        Parent = ESP.Holder,
	        LineThickness = 0.03,
	        SurfaceTransparency = 0.5,
	        Transparency = 0.5,
	        Visible = false,
	    })

	    local function ResolvePart()
	        return FindFirstChild(Target, "inviswall") or Target.PrimaryPart or FindFirstChildWhichIsA(Target, "BasePart")
	    end

	    local Src = ResolvePart()
	    local DepthAxis

	    -- ось «прохода» через окно: по линии между триггерами (или триггер -> стена)
	    local function ComputeAxis()
	        local Triggers = {}
	        for _, Child in GetChildren(Target) do
	            if Child.Name == "VaultTrigger" and IsA(Child, "BasePart") then
	                Triggers[#Triggers + 1] = Child
	            end
	        end

	        local Dir
	        if #Triggers >= 2 then
	            Dir = Triggers[1].Position - Triggers[2].Position
	        elseif #Triggers == 1 then
	            Dir = Triggers[1].Position - Src.Position
	        end
	        if Dir then Dir = Vector3.new(Dir.X, 0, Dir.Z) end

	        if Dir and Dir.Magnitude > 0.01 then
	            local Local = Src.CFrame:VectorToObjectSpace(Dir.Unit)
	            local AX, AY, AZ = math.abs(Local.X), math.abs(Local.Y), math.abs(Local.Z)
	            DepthAxis = (AX >= AY and AX >= AZ) and "X" or ((AY >= AZ) and "Y" or "Z")
	        else
	            local S = Src.Size
	            DepthAxis = (S.X <= S.Y and S.X <= S.Z) and "X" or ((S.Y <= S.Z) and "Y" or "Z")
	        end
	    end

	    local function Refresh()
	        if not Src or not Src.Parent then
	            Src = ResolvePart()
	            DepthAxis = nil
	        end
	        if not Src then return nil end
	        if not DepthAxis then ComputeAxis() end

	        local S = Src.Size
	        local Scale = math.clamp(Settings.ProxyScale or 1, 0.05, 1)
	        local Size = {X = S.X * Scale, Y = S.Y * Scale, Z = S.Z * Scale}
	        Size[DepthAxis] = math.clamp(Settings.ProxyDepth or S[DepthAxis], 0.05, S[DepthAxis])

	        ProxyPart.Size = Vector3.new(Size.X, Size.Y, Size.Z)
	        ProxyPart.CFrame = Src.CFrame
	        if not ProxyPart.Parent then ProxyPart.Parent = Holder end
	        if Box.Adornee ~= ProxyPart then Box.Adornee = ProxyPart end
	        return ProxyPart
	    end

	    Refresh()

	    -- интерфейс как у Highlight, чтобы остальной код библиотеки не менять
	    local Map = {
	        Enabled = "Visible",
	        FillColor = "SurfaceColor3",
	        FillTransparency = "SurfaceTransparency",
	        OutlineColor = "Color3",
	        OutlineTransparency = "Transparency",
	    }

	    return setmetatable({}, {
	        __newindex = function(_, Key, Value)
	            local Property = Map[Key]
	            if Property then
	                if Key == "Enabled" and Value then Refresh() end
	                Box[Property] = Value
	            end
	        end,
	        __index = function(_, Key)
	            if Key == "Destroy" then
	                return function()
	                    Box:Destroy()
	                    ProxyPart:Destroy()
	                end
	            end
	            if Key == "ProxyPart" then return Refresh() end
	            local Property = Map[Key]
	            if Property then return Box[Property] end
	            return nil
	        end,
	    })
	end


	    function ESP.AddTarget(Target, Type)
	        if Target == nil then return end
	        if not ESP.Targets[Type] then ESP.Targets[Type] = {} end
	        if ESP.Targets[Type][Target] then return end

	        local TargetInfo = {
	            Objects = {},
	            CharacterObjects = {},
	            CharacterConnection = nil,
	            ToolConnection = {Added = nil, Removed = nil},
	            CurrentTool = "none",
	            LastTick = os_clock()
	        }

	        local IsPlayer = IsA(Target, "Player")
	        local IsBasePart = IsA(Target, "BasePart")
	        local Objects = TargetInfo.Objects
	        local LastTick = TargetInfo.LastTick
	        local ToolConnection = TargetInfo.ToolConnection
	        local CharacterObjects = TargetInfo.CharacterObjects
	        local ESPSettings = ESPSettings[Type]
	        local ESPFont = Fonts.Loaded[ESPSettings.Font]
	        local ESPFontSize = ESPSettings.FontSize
	        local ESPHolder = ESP.Holder

	        CharacterObjects.Character = if IsPlayer then (PlayerHelper.GetCharacter(Target)) else Target
	        CharacterObjects.Children = PlayerHelper.GetChildren(CharacterObjects.Character)
	        CharacterObjects.Descendants = PlayerHelper.GetDescendants(CharacterObjects.Character)

	        if IsPlayer and CharacterObjects.Character then
	            CharacterObjects.HumanoidRootPart = CharacterObjects.Character:FindFirstChild("HumanoidRootPart")
	            CharacterObjects.Humanoid = CharacterObjects.Character:FindFirstChildWhichIsA("Humanoid")
	        end

	        do -- Functions
	            function TargetInfo.Init()
	                if #Objects > 0 then return end

	                if IsPlayer then
	                    TargetInfo.CharacterConnection = Utility.AddConnection(Target.CharacterAdded, function(Character)
	                        CharacterObjects.Character = Character
	                        CharacterObjects.HumanoidRootPart = WaitForChild(Character, "HumanoidRootPart", 10)
	                        CharacterObjects.Humanoid = WaitForChild(Character, "Humanoid", 10)
	                        CharacterObjects.Children = PlayerHelper.GetChildren(Character)
	                        CharacterObjects.Descendants = PlayerHelper.GetDescendants(Character)

	                        local Highlight = Objects["Highlight"]; do
	                            Highlight.Adornee = CharacterObjects.Character
	                        end
	                        if ToolConnection.Added then ToolConnection.Added:Disconnect() end
	                        if ToolConnection.Removed then ToolConnection.Removed:Disconnect() end
	                        TargetInfo.CurrentTool = "none"
	                        for _, Child in GetChildren(Character) do
	                            if IsA(Child, "Tool") then TargetInfo.CurrentTool = Child.Name end
	                        end
	                        ToolConnection.Added = Utility.AddConnection(Character.ChildAdded, function(Child)
	                            if IsA(Child, "Tool") then TargetInfo.CurrentTool = Child.Name end
	                        end)
	                        ToolConnection.Removed = Utility.AddConnection(Character.ChildRemoved, function(Child)
	                            if IsA(Child, "Tool") then TargetInfo.CurrentTool = "none" end
	                        end)
	                    end)

	                    if CharacterObjects.Character then
	                        ToolConnection.Added = Utility.AddConnection(CharacterObjects.Character.ChildAdded, function(Child)
	                            if IsA(Child, "Tool") then 
	                                TargetInfo.CurrentTool = Child.Name
	                            end 
	                        end)
                        
	                        ToolConnection.Removed = Utility.AddConnection(CharacterObjects.Character.ChildRemoved, function(Child)
	                            if IsA(Child, "Tool") then 
	                                TargetInfo.CurrentTool = "none"
	                            end 
	                        end)
	                    end
	                end

	                Objects["Highlight"] = (ESPSettings.ProxyChams and CreateProxyChams(Target, ESPSettings)) or Utility.CreateObject("Highlight", {Parent = ESPHolder, Adornee = CharacterObjects.Character})
	                Objects["TargetHolder"] = Utility.CreateObject("Frame", {Parent = ESPHolder, Visible = true, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                Objects["TopHolder"] = Utility.CreateObject("Frame", {Parent = Objects["TargetHolder"], AutomaticSize = Enum.AutomaticSize.Y, Visible = true, BackgroundTransparency = 1, AnchorPoint = Vector2_new(0, 1), Position = UDim2_new(0, -2, 0, -5), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(1, 4, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                Objects["BottomHolder"] = Utility.CreateObject("Frame", {Parent = Objects["TargetHolder"], AutomaticSize = Enum.AutomaticSize.Y, Visible = true, BackgroundTransparency = 1, Position = UDim2_new(0, -2, 1, 3), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(1, 4, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                Objects["LeftHolder"] = Utility.CreateObject("Frame", {Parent = Objects["TargetHolder"], AutomaticSize = Enum.AutomaticSize.X, Visible = true, BackgroundTransparency = 1, AnchorPoint = Vector2_new(1, 0), Position = UDim2_new(0, -4, 0, -2), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 1, 4), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                Objects["RightHolder"] = Utility.CreateObject("Frame", {Parent = Objects["TargetHolder"], AutomaticSize = Enum.AutomaticSize.X, Visible = true, BackgroundTransparency = 1, Position = UDim2_new(1, 8, 0, -2), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 1, 4), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
                
	                do -- Text Holders
	                    Objects["TopTextHolder"] = Utility.CreateObject("Frame", {Parent = Objects["TopHolder"], AutomaticSize = Enum.AutomaticSize.Y, Visible = true, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(1, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["TopTextHolder"], VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim_new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIPadding", {Parent = Objects["TopTextHolder"], PaddingBottom = UDim_new(0, 2)})

	                    Objects["BottomTextHolder"] = Utility.CreateObject("Frame", {Parent = Objects["BottomHolder"], LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.Y, Visible = true, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(1, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["BottomTextHolder"], HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim_new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIPadding", {Parent = Objects["BottomTextHolder"], PaddingTop = UDim_new(0, 2)})

	                    Objects["LeftTextHolder"] = Utility.CreateObject("Frame", {Parent = Objects["LeftHolder"], AutomaticSize = Enum.AutomaticSize.XY, Visible = true, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(1, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["LeftTextHolder"], HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim_new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIPadding", {Parent = Objects["LeftTextHolder"], PaddingTop = UDim_new(0, -3)})

	                    Objects["RightTextHolder"] = Utility.CreateObject("Frame", {Parent = Objects["RightHolder"], LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.XY, Visible = true, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["RightTextHolder"], HorizontalAlignment = Enum.HorizontalAlignment.Left, Padding = UDim_new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIPadding", {Parent = Objects["RightTextHolder"], PaddingTop = UDim_new(0, -3)})
	                end

	                do -- Bar Holders
	                    Objects["TopBarHolder"] = Utility.CreateObject("Frame", {Visible = false, Parent = Objects["TopHolder"], AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(1, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["TopBarHolder"], HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim_new(0, 1), VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder})

	                    Objects["BottomBarHolder"] = Utility.CreateObject("Frame", {Visible = false, Parent = Objects["BottomHolder"], AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(1, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["BottomBarHolder"], HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim_new(0, 1), VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIPadding", {Parent = Objects["BottomBarHolder"], PaddingTop = UDim_new(0, 2)})

	                    Objects["LeftBarHolder"] = Utility.CreateObject("Frame", {Visible = false, Parent = Objects["LeftHolder"], AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 1, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["LeftBarHolder"], FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim_new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIPadding", {Parent = Objects["LeftBarHolder"], PaddingRight = UDim_new(0, 1)})

	                    Objects["RightBarHolder"] = Utility.CreateObject("Frame", {Visible = false, Parent = Objects["RightHolder"], AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 1, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["RightBarHolder"], FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Left, Padding = UDim_new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIPadding", {Parent = Objects["RightBarHolder"], PaddingLeft = UDim_new(0, -3)})
	                end
                
	                do -- List Layouts
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["TopHolder"], VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim_new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["BottomHolder"], Padding = UDim_new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIPadding", {Parent = Objects["LeftHolder"], PaddingRight = UDim_new(0, 1)})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["LeftHolder"], FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Left, Padding = UDim_new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder})
	                    Utility.CreateObject("UIListLayout", {Parent = Objects["RightHolder"], FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Left, Padding = UDim_new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder})
	                end

	                do -- Box
	                    Objects["BoxGlow"] = Utility.CreateObject("ImageLabel", {Parent = Objects["TargetHolder"], Image = "rbxassetid://110204605000367", ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect_new(Vector2_new(21, 21), Vector2_new(79, 79)), AutomaticSize = Enum.AutomaticSize.XY, ImageTransparency = 0.65, ResampleMode = Enum.ResamplerMode.Pixelated, Visible = true, BackgroundTransparency = 1, Position = UDim2_new(0, -21, 0, -21), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Objects["BoxGlowGradient"] = Utility.CreateObject("UIGradient", {Parent = Objects["BoxGlow"], Rotation = 90, Color = ColorSequence_new{ColorSequenceKeypoint_new(0, Color3_fromRGB(0, 0, 0)), ColorSequenceKeypoint_new(1, Color3_fromRGB(0, 0, 0))}, Transparency = NumberSequence_new{NumberSequenceKeypoint_new(0, 0), NumberSequenceKeypoint_new(1, 0)}})
	                    Utility.CreateObject("UIPadding", {Parent = Objects["BoxGlow"], PaddingTop = UDim_new(0, 21), PaddingBottom = UDim_new(0, 20), PaddingLeft = UDim_new(0, 21), PaddingRight = UDim_new(0, 20)})

	                    Objects["BoxOutlineHolder"] = Utility.CreateObject("Frame", {Parent = Objects["BoxGlow"], Visible = false, BackgroundTransparency = 1, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Objects["BoxOutline"] = Utility.CreateObject("UIStroke", {Parent = Objects["BoxOutlineHolder"], Thickness = 3, LineJoinMode = Enum.LineJoinMode.Miter})
	                    Objects["BoxOutlineGradient"] = Utility.CreateObject("UIGradient", {Parent = Objects["BoxOutline"], Rotation = 90, Color = ColorSequence_new{ColorSequenceKeypoint_new(0, Color3_fromRGB(0, 0, 0)), ColorSequenceKeypoint_new(1, Color3_fromRGB(0, 0, 0))}, Transparency = NumberSequence_new{NumberSequenceKeypoint_new(0, 0), NumberSequenceKeypoint_new(1, 0)}})

	                    Objects["BoxInlineHolder"] = Utility.CreateObject("Frame", {Parent = Objects["BoxGlow"], Visible = false, BackgroundTransparency = 1, Position = UDim2_new(0, -1, 0, -1), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Objects["BoxInline"] = Utility.CreateObject("UIStroke", {Parent = Objects["BoxInlineHolder"], Color = Color3_fromRGB(255, 255, 255), LineJoinMode = Enum.LineJoinMode.Miter})
	                    Objects["BoxInlineGradient"] = Utility.CreateObject("UIGradient", {Parent = Objects["BoxInline"], Rotation = 90, Color = ColorSequence_new{ColorSequenceKeypoint_new(0, Color3_fromRGB(0, 0, 0)), ColorSequenceKeypoint_new(1, Color3_fromRGB(255, 255, 255))}, Transparency = NumberSequence_new{NumberSequenceKeypoint_new(0, 0), NumberSequenceKeypoint_new(1, 0)}})

	                    Objects["BoxFill"] = Utility.CreateObject("Frame", {Parent = Objects["BoxGlow"], Visible = false, BackgroundTransparency = 0, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                    Objects["BoxFillGradient"] = Utility.CreateObject("UIGradient", {Parent = Objects["BoxFill"], Rotation = 90, Color = ColorSequence_new{ColorSequenceKeypoint_new(0, Color3_fromRGB(0, 0, 0)), ColorSequenceKeypoint_new(1, Color3_fromRGB(255, 255, 255))}, Transparency = NumberSequence_new{NumberSequenceKeypoint_new(0, 1), NumberSequenceKeypoint_new(1, 1)}})
	                end

	                do -- ConerBox
	                    Objects["CornerHolder"] = Utility.CreateObject("Frame", {Parent = Objects["BoxGlow"], Visible = false, BackgroundTransparency = 1, Position = UDim2_new(0, -1, 0, -1), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})

	                    for i = 1, 8 do
	                        Objects["Line_" .. i] = Utility.CreateObject("Frame", {Parent = Objects["CornerHolder"], Visible = false, BackgroundTransparency = 0, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(0, 0, 0, 0), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                        Utility.CreateObject("UIStroke", {Parent = Objects["Line_" .. i], Thickness = 1, LineJoinMode = Enum.LineJoinMode.Miter})
	                    end
	                end

	                do -- Bars
	                    for BarName, Bar in ESPSettings.Bars do
	                        Objects[BarName .. "Outline"] = Utility.CreateObject("Frame", {Parent = Objects[Bar.Position .. "BarHolder"], ZIndex = 5, LayoutOrder = 0, Visible = true, BackgroundTransparency = 0, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(1, 0, 0, 1), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(0, 0, 0)})
	                        Utility.CreateObject("UIStroke", {Parent = Objects[BarName .. "Outline"], Thickness = 1, LineJoinMode = Enum.LineJoinMode.Miter})

	                        Objects[BarName] = Utility.CreateObject("Frame", {Parent = Objects[BarName .. "Outline"], ZIndex = 6, LayoutOrder = 0, Visible = true, BackgroundTransparency = 0, Position = UDim2_new(0, 0, 0, 0), BorderColor3 = Color3_fromRGB(0, 0, 0), Size = UDim2_new(1, 0, 0, 1), BorderSizePixel = 0, BackgroundColor3 = Color3_fromRGB(255, 255, 255)})
	                        Objects[BarName .. "Gradient"] = Utility.CreateObject("UIGradient", {Parent = Objects[BarName], Rotation = 90, Color = ColorSequence_new{ColorSequenceKeypoint_new(0, Color3_fromRGB(0, 0, 0)), ColorSequenceKeypoint_new(0, Color3_fromRGB(0, 0, 0)), ColorSequenceKeypoint_new(1, Color3_fromRGB(255, 255, 255))}, Transparency = NumberSequence_new{NumberSequenceKeypoint_new(0, 0), NumberSequenceKeypoint_new(1, 0)}})
                    
	                        Objects[BarName .. "Text"] = Utility.CreateObject("TextLabel", {
	                            Parent = Objects[Bar.Position .. "TextHolder"],
	                            FontFace = ESPFont,
	                            TextSize = ESPFontSize,
	                            LayoutOrder = 2,
	                            TextColor3 = Color3_fromRGB(255, 255, 255),
	                            Text = "",
	                            AnchorPoint = Vector2_new(0, 1),
	                            BorderSizePixel = 0,
	                            Visible = false,
	                            BackgroundTransparency = 1,
	                            ZIndex = 5,
	                            AutomaticSize = Enum.AutomaticSize.Y,
	                            Size = UDim2_new(1, 0, 0, 0)
	                        }); Utility.CreateObject("UIStroke", {Parent = Objects[BarName .. "Text"], Color = Color3_fromRGB(0, 0, 0), LineJoinMode = Enum.LineJoinMode.Miter})
	                    end
	                end

	                do -- Texts
	                    Objects["TargetName"] = Utility.CreateObject("TextLabel", {
	                        Parent = Objects["TopTextHolder"],
	                        FontFace = ESPFont,
	                        TextSize = ESPFontSize,
	                        LayoutOrder = 2,
	                        TextColor3 = Color3_fromRGB(255, 255, 255),
	                        Text = "",
	                        AnchorPoint = Vector2_new(0, 1),
	                        BorderSizePixel = 0,
	                        Visible = false,
	                        BackgroundTransparency = 1,
	                        ZIndex = 5,
	                        AutomaticSize = Enum.AutomaticSize.Y,
	                        Size = UDim2_new(1, 0, 0, 0)
	                    }); Utility.CreateObject("UIStroke", {Parent = Objects["TargetName"], Color = Color3_fromRGB(0, 0, 0), LineJoinMode = Enum.LineJoinMode.Miter})

	                    Objects["Distance"] = Utility.CreateObject("TextLabel", {
	                        Parent = Objects["BottomTextHolder"],
	                        FontFace = ESPFont,
	                        TextSize = ESPFontSize,
	                        LayoutOrder = 2,
	                        TextColor3 = Color3_fromRGB(255, 255, 255),
	                        Text = "",
	                        AnchorPoint = Vector2_new(0, 1),
	                        BorderSizePixel = 0,
	                        Visible = false,
	                        BackgroundTransparency = 1,
	                        ZIndex = 5,
	                        AutomaticSize = Enum.AutomaticSize.Y,
	                        Size = UDim2_new(1, 0, 0, 0)
	                    }); Utility.CreateObject("UIStroke", {Parent = Objects["Distance"], Color = Color3_fromRGB(0, 0, 0), LineJoinMode = Enum.LineJoinMode.Miter})

	                    Objects["Flags"] = Utility.CreateObject("TextLabel", {
	                        Parent = Objects["RightTextHolder"],
	                        FontFace = ESPFont,
	                        TextSize = ESPFontSize,
	                        LayoutOrder = 2,
	                        TextColor3 = Color3_fromRGB(255, 255, 255),
	                        Text = "",
	                        AnchorPoint = Vector2_new(0, 1),
	                        BorderSizePixel = 0,
	                        Visible = false,
	                        BackgroundTransparency = 1,
	                        ZIndex = 5,
	                        AutomaticSize = Enum.AutomaticSize.Y,
	                        Size = UDim2_new(1, 0, 0, 0)
	                    }); Utility.CreateObject("UIStroke", {Parent = Objects["Flags"], Color = Color3_fromRGB(0, 0, 0), LineJoinMode = Enum.LineJoinMode.Miter})

	                    Objects["Weapon"] = Utility.CreateObject("TextLabel", {
	                        Parent = Objects["BottomTextHolder"],
	                        FontFace = ESPFont,
	                        TextSize = ESPFontSize,
	                        LayoutOrder = 2,
	                        TextColor3 = Color3_fromRGB(255, 255, 255),
	                        Text = "none",
	                        AnchorPoint = Vector2_new(0, 1),
	                        BorderSizePixel = 0,
	                        Visible = false,
	                        BackgroundTransparency = 1,
	                        ZIndex = 5,
	                        AutomaticSize = Enum.AutomaticSize.Y,
	                        Size = UDim2_new(1, 0, 0, 0)
	                    }); Utility.CreateObject("UIStroke", {Parent = Objects["Weapon"], Color = Color3_fromRGB(0, 0, 0), LineJoinMode = Enum.LineJoinMode.Miter})
	                end

	                ESP.Targets[Type][Target] = TargetInfo
	            end

	            function TargetInfo.Update()
	                if (os_clock() - LastTick) < (1 / ESPSettings.RefreshRate) then return end

	                if not ESPSettings.Enabled then
	                    if Objects["TargetHolder"].Visible then Objects["TargetHolder"].Visible = false end
	                    if Objects["Highlight"].Enabled then Objects["Highlight"].Enabled = false end
	                    return
	                end

	                Camera = Workspace.CurrentCamera or Camera

	                if ESPSettings.HideCompleted and not IsPlayer and (tonumber(Target:GetAttribute("RepairProgress")) or 0) >= 100 then
	                    if Objects["TargetHolder"].Visible then Objects["TargetHolder"].Visible = false end
	                    if Objects["Highlight"].Enabled then Objects["Highlight"].Enabled = false end
	                    return
	                end

	                if Type == "Players" and IsPlayer and ESP.Settings.Killer and ESP.Settings.Killer.Enabled then
	                    local KillerChar = CharacterObjects.Character
	                    if KillerChar and (KillerChar:GetAttribute("MorphedKiller") ~= nil or KillerChar:GetAttribute("Killer") == true) then
	                        if Objects["TargetHolder"].Visible then Objects["TargetHolder"].Visible = false end
	                        if Objects["Highlight"].Enabled then Objects["Highlight"].Enabled = false end
	                        return
	                    end
	                end

	                do
	                    local Size = ESPSettings.FontSize
	                    local Face = Fonts.Loaded[ESPSettings.Font]

	                    for _, Name in ipairs(TextObjectNames) do
	                        local Obj = Objects[Name]

	                        if Obj then
	                            if Obj.TextSize ~= Size then Obj.TextSize = Size end
	                            if Face and Obj.FontFace ~= Face then Obj.FontFace = Face end
	                        end
	                    end
	                end
	                if not CharacterObjects.Children then return end
	                if not CharacterObjects.Descendants then return end

	                local CurrentChildren = PlayerHelper.GetChildren(CharacterObjects.Character)
	                local CurrentDescendants = PlayerHelper.GetDescendants(CharacterObjects.Character)

	                if #CharacterObjects.Children ~= #CurrentChildren then
	                    CharacterObjects.Children = CurrentChildren

	                    return
	                end

	                if #CharacterObjects.Descendants ~= #CurrentDescendants then
	                    CharacterObjects.Descendants = CurrentDescendants

	                    return
	                end

	                LastTick = os_clock()
	                Objects["TargetHolder"].Visible = false
	                Objects["Highlight"].Enabled = false

	                if (not ESPSettings.LocalPlayer) and Target == Client then return end
	                if not CharacterObjects.Character then return end
	                if IsPlayer then
	                    if not CharacterObjects.HumanoidRootPart then
	                        if CharacterObjects.Character then
	                            CharacterObjects.HumanoidRootPart = FindFirstChild(CharacterObjects.Character, "HumanoidRootPart")
	                        end

	                        return
	                    end
                    
	                    if not CharacterObjects.Humanoid then
	                        if CharacterObjects.Character then
	                            CharacterObjects.Humanoid = FindFirstChildWhichIsA(CharacterObjects.Character, "Humanoid")
	                        end

	                        return
	                    end
	                else
	                    if not CharacterObjects.HumanoidRootPart then
	                        if IsA(Target, "BasePart") then
	                            CharacterObjects.HumanoidRootPart = Target
	                        elseif CharacterObjects.Character then
	                            local Ch = CharacterObjects.Character
	                            CharacterObjects.HumanoidRootPart = Ch.PrimaryPart or FindFirstChild(Ch, "HitBox") or FindFirstChild(Ch, "RootPart") or FindFirstChildWhichIsA(Ch, "BasePart")
	                        end

	                        return
	                    end
	                end

	                local Distance = (Camera.CFrame.Position - CharacterObjects.HumanoidRootPart.Position).Magnitude
	                if Distance > ESPSettings.MaxDistance then return end

	                local BodyParts = if ESPSettings.BoundingBox.IncludeAccessories then CharacterObjects.Descendants else CharacterObjects.Children
	                local BoxWidth, BoxHeight, BoxPositionX, BoxPositionY, OnScreen = Utility.CalculateBox(ESPSettings, Target, CharacterObjects.HumanoidRootPart, (if IsBasePart then {Target} else (ProxyParts(Objects, ESPSettings) or BodyParts)))
                
	                if not OnScreen then
	                    Objects["TargetHolder"].Visible = false
	                    Objects["Highlight"].Enabled = false
	                    return
	                end

	                local BoxSize, BoxPosition = UDim2_fromOffset(math_floor(BoxWidth), math_floor(BoxHeight)), UDim2_fromOffset(math_floor(BoxPositionX), math_floor(BoxPositionY))
	                local TargetHolder = Objects["TargetHolder"]; do
	                    TargetHolder.Visible = true
	                    if TargetHolder.Position ~= BoxPosition then TargetHolder.Position = BoxPosition end
	                    if TargetHolder.Size ~= BoxSize then TargetHolder.Size = BoxSize end
	                end

	                local BoxOutline, BoxInline, BoxFill, BoxGlow = Objects["BoxOutline"], Objects["BoxInline"], Objects["BoxFill"], Objects["BoxGlow"]; do
	                    local BoxEnabled, BoxColor, BoxTransparency, BoxRotation, BoxType = ESPSettings.BoundingBox.Enabled, ESPSettings.BoundingBox.Color, ESPSettings.BoundingBox.Transparency, ESPSettings.BoundingBox.Rotation, ESPSettings.BoundingBox.Type

	                    if BoxEnabled then
	                        local BoxGlowGradient = Objects["BoxGlowGradient"]; do
	                            local BoxGlowEnabled, BoxGlowColor, BoxGlowTransparency, BoxGlowRotation = ESPSettings.BoundingBox.Glow.Enabled, ESPSettings.BoundingBox.Glow.Color, ESPSettings.BoundingBox.Glow.Transparency, ESPSettings.BoundingBox.Glow.Rotation

	                            if BoxGlowEnabled then
	                                BoxGlow.ImageTransparency = 0
	                                BoxGlowGradient.Rotation = BoxGlowRotation
	                                BoxGlowGradient.Color = ColorSequence_new{ColorSequenceKeypoint_new(0, BoxGlowColor[1]), ColorSequenceKeypoint_new(1, BoxGlowColor[2])}
	                                BoxGlowGradient.Transparency = NumberSequence_new{NumberSequenceKeypoint_new(0, BoxGlowTransparency[1]), NumberSequenceKeypoint_new(1, BoxGlowTransparency[2])}
	                            else
	                                BoxGlow.ImageTransparency = 1
	                            end
	                        end

	                        if BoxType == "2D" then
	                            BoxOutline.Parent.Visible = true
	                            BoxOutline.Parent.Size = UDim2_fromOffset(BoxWidth, BoxHeight)
	                            BoxInline.Parent.Visible = true
	                            BoxInline.Parent.Size = UDim2_fromOffset(BoxWidth + 2, BoxHeight + 2)

	                            local BoxInlineGradient, BoxOutlineGradient = Objects["BoxInlineGradient"], Objects["BoxOutlineGradient"]; do
	                                BoxInlineGradient.Color = ColorSequence_new{ColorSequenceKeypoint_new(0, BoxColor[1]), ColorSequenceKeypoint_new(1, BoxColor[2])}
	                                BoxInlineGradient.Transparency = NumberSequence_new{NumberSequenceKeypoint_new(0, BoxTransparency[1]), NumberSequenceKeypoint_new(1, BoxTransparency[2])}
	                                BoxInlineGradient.Rotation = BoxRotation

	                                BoxOutlineGradient.Transparency = NumberSequence_new{NumberSequenceKeypoint_new(0, BoxTransparency[1]), NumberSequenceKeypoint_new(1, BoxTransparency[2])}
	                                BoxOutlineGradient.Rotation = BoxRotation
	                            end

	                            local BoxFillGradient = Objects["BoxFillGradient"]; do
	                                local BoxFillColor, BoxFillTransparency, BoxFillRotation = ESPSettings.BoundingBox.Fill.Color, ESPSettings.BoundingBox.Fill.Transparency, ESPSettings.BoundingBox.Fill.Rotation

	                                BoxFill.Visible = ESPSettings.BoundingBox.Fill.Enabled
	                                BoxFill.Size = UDim2_fromOffset(BoxWidth, BoxHeight)
	                                BoxFillGradient.Rotation = BoxFillRotation
	                                BoxFillGradient.Color = ColorSequence_new{ColorSequenceKeypoint_new(0, BoxFillColor[1]), ColorSequenceKeypoint_new(1, BoxFillColor[2])}
	                                BoxFillGradient.Transparency = NumberSequence_new{NumberSequenceKeypoint_new(0, BoxFillTransparency[1]), NumberSequenceKeypoint_new(1, BoxFillTransparency[2])}
	                            end
	                        else
	                            local CornerHolder = Objects["CornerHolder"]; do
	                                CornerHolder.Visible = true
	                                CornerHolder.Size = UDim2_fromOffset(BoxWidth + 2, BoxHeight + 2)
	                            end

	                            for i = 1, 8 do
	                                local Line = Objects["Line_" .. i]
	                                local Stroke = Line.UIStroke
	                                local LayoutPosition = Layout[i]
	                                local Position, Size, AnchorPoint, Rotation = LayoutPosition[1], LayoutPosition[2], LayoutPosition[3], LayoutPosition[4]

	                                Stroke.Transparency = BoxTransparency[1]

	                                Line.Position = Position
	                                Line.Rotation = Rotation
	                                Line.BackgroundColor3 = BoxColor[1]
	                                Line.BackgroundTransparency = BoxTransparency[1]
	                                Line.Size = Size
	                                Line.AnchorPoint = AnchorPoint
	                                Line.Visible = true
	                            end
	                        end
	                    else
	                        BoxGlow.ImageTransparency = 1
	                        BoxOutline.Parent.Visible = false
	                        BoxInline.Parent.Visible = false
	                        BoxFill.Visible = false

	                        for i = 1, 8 do
	                            local Line = Objects["Line_" .. i]
                            
	                            Line.Visible = false
	                        end
	                    end
	                end

	                for BarName, BarInfo in ESPSettings.Bars do
	                    local Bar, BarOutline, BarGradient = Objects[BarName], Objects[BarName .. "Outline"], Objects[BarName .. "Gradient"]; do
	                        local BarEnabled, BarColor, BarTransparency = BarInfo.Enabled, BarInfo.Color, BarInfo.Transparency
	                        local NewParent = Objects[`{BarInfo.Position}BarHolder`]

	                        if BarEnabled and (IsPlayer or BarInfo.NonPlayer) then
	                            local BarValue = BarInfo.Type(Target, CharacterObjects)
	                            local BarSizes = {
	                                ["Top"] = UDim2_new(BarValue, 0, 0, 1),
	                                ["Bottom"] = UDim2_new(BarValue, 0, 0, 1),
	                                ["Left"] = UDim2_new(0, 1, BarValue, 0),
	                                ["Right"] = UDim2_new(0, 1, BarValue, 0),
	                            }

	                            local OutlineSizes = {
	                                ["Top"] = UDim2_new(1, 0, 0, 1),
	                                ["Bottom"] = UDim2_new(1, 0, 0, 1),
	                                ["Left"] = UDim2_new(0, 1, 1, 0),
	                                ["Right"] = UDim2_new(0, 1, 1, 0),
	                            }

	                            local GradientRotations = {
	                                ["Top"] = {-180, Vector2_new(1 - BarValue, 0)},
	                                ["Bottom"] = {-180, Vector2_new(1 - BarValue, 0)},
	                                ["Left"] = {90, Vector2_new(0, BarValue - 1)},
	                                ["Right"] = {90, Vector2_new(0, BarValue - 1)},
	                            }

	                            local BarPositions = {
	                                ["Top"] = {Vector2_new(0, 0), UDim2_new(0, 0, 0, 0)},
	                                ["Bottom"] = {Vector2_new(0, 0), UDim2_new(0, 0, 0, 0)},
	                                ["Left"] = {Vector2_new(0, 1), UDim2_new(0, 0, 1, 0)},
	                                ["Right"] = {Vector2_new(0, 1), UDim2_new(0, 0, 1, 0)},
	                            }

	                            NewParent.Visible = true

	                            Bar.AnchorPoint = BarPositions[BarInfo.Position][1]
	                            Bar.Position = BarPositions[BarInfo.Position][2]
	                            Bar.Size = BarSizes[BarInfo.Position]

	                            BarOutline.Parent = NewParent
	                            BarOutline.Size = OutlineSizes[BarInfo.Position]

	                            BarGradient.Rotation = GradientRotations[BarInfo.Position][1]
	                            BarGradient.Offset = GradientRotations[BarInfo.Position][2]
	                            BarGradient.Color = ColorSequence_new{ColorSequenceKeypoint_new(0, BarColor[1]), ColorSequenceKeypoint_new(0, BarColor[2]), ColorSequenceKeypoint_new(1, BarColor[3])}
	                        else
	                            NewParent.Visible = false
	                        end
	                    end

	                    local BarText = Objects[BarName .. "Text"]; do
	                        local BarTextEnabled, BarTextColor, BarTextTransparency = BarInfo.Text.Enabled, BarInfo.Text.Color, BarInfo.Text.Transparency
	                        local AnchorPoints = {
	                            ["Top"] = Vector2_new(0, 0.5),
	                            ["Bottom"] = Vector2_new(0, 0.5),
	                            ["Left"] = Vector2_new(0.5, 0),
	                            ["Right"] = Vector2_new(0.5, 0),
	                        }

	                        local Alignments = {
	                            ["Top"] = Enum.TextXAlignment.Right,
	                            ["Bottom"] = Enum.TextXAlignment.Right,
	                            ["Left"] = Enum.TextXAlignment.Center,
	                            ["Right"] = Enum.TextXAlignment.Center,
	                        }

	                        if BarTextEnabled and (IsPlayer or BarInfo.NonPlayer) then
	                            local TextValue, TextVisible = BarInfo.Text.Type(Target, CharacterObjects)

	                            BarText.Text = `{tostring(math_floor(TextValue))}{BarInfo.Text.Ending}`
	                            BarText.TextColor3 = BarTextColor
	                            BarText.TextTransparency = BarTextTransparency
	                            BarText.UIStroke.Transparency = BarTextTransparency

	                            if BarInfo.Text.FollowBar then
	                                BarText.Visible = TextVisible
	                                BarText.Parent = Bar
	                                BarText.ZIndex = 10
	                                BarText.TextXAlignment = Alignments[BarInfo.Position]
	                                BarText.AnchorPoint = AnchorPoints[BarInfo.Position]
	                            else
	                                BarText.Visible = true
	                                BarText.Parent = Objects[`{BarInfo.Text.Position}TextHolder`]
	                                BarText.TextXAlignment = TextAlignments[BarInfo.Text.Position]
	                                BarText.AnchorPoint = Vector2_new(0, 0)
	                            end
	                        else
	                            BarText.Visible = false
	                        end
	                    end
	                end

	                local Chams = Objects["Highlight"]; do
	                    local ChamsEnabled, ChamsFill, ChamsOutline = ESPSettings.Chams.Enabled, ESPSettings.Chams.Fill, ESPSettings.Chams.Outline
                    
	                    if ChamsEnabled then
	                        Chams.Enabled = true
	                        Chams.DepthMode = ESPSettings.Chams.DepthMode
	                        Chams.FillColor = ChamsFill[1]
	                        Chams.FillTransparency = ChamsFill[2]
	                        Chams.OutlineColor = ChamsOutline[1]
	                        Chams.OutlineTransparency = ChamsOutline[2]
	                    else
	                        Chams.Enabled = false
	                    end
	                end

	                local NameText = Objects["TargetName"]; do
	                    local NameEnabled, NameColor, NameTransparency = ESPSettings.Name.Enabled, ESPSettings.Name.Color, ESPSettings.Name.Transparency
                    
	                    if NameEnabled then
	                        local TargetName = ESPSettings.Name.Override or (if ESPSettings.Name.UseDisplay then (IsPlayer and Target.DisplayName or Target.Name) else Target.Name)

	                        NameText.Visible = true
	                        NameText.Text = Utility.GetFontType(ESPSettings, TargetName)
	                        NameText.TextXAlignment = TextAlignments[ESPSettings.Name.Position]
	                        NameText.Parent = Objects[`{ESPSettings.Name.Position}TextHolder`]
	                        NameText.TextColor3 = NameColor
	                        NameText.TextTransparency = NameTransparency
	                        NameText.UIStroke.Transparency = NameTransparency
	                    else
	                        NameText.Visible = false
	                    end
	                end

	                local DistanceText = Objects["Distance"]; do
	                    local DistanceEnabled, DistanceColor, DistanceTransparency = ESPSettings.Distance.Enabled, ESPSettings.Distance.Color, ESPSettings.Distance.Transparency
                    
	                    if DistanceEnabled then
	                        DistanceText.Visible = true
	                        DistanceText.TextXAlignment = TextAlignments[ESPSettings.Distance.Position]
	                        DistanceText.Parent = Objects[`{ESPSettings.Distance.Position}TextHolder`]
	                        DistanceText.TextColor3 = DistanceColor
	                        DistanceText.TextTransparency = DistanceTransparency
	                        DistanceText.UIStroke.Transparency = DistanceTransparency
	                        DistanceText.Text = Utility.GetFontType(ESPSettings, `{tostring(math_floor(Distance))}{ESPSettings.Distance.Ending}`)
	                    else
	                        DistanceText.Visible = false
	                    end
	                end

	                local WeaponText = Objects["Weapon"]; do
	                    local WeaponEnabled, WeaponColor, WeaponTransparency = ESPSettings.Weapon.Enabled, ESPSettings.Weapon.Color, ESPSettings.Weapon.Transparency
                    
	                    if IsPlayer and WeaponEnabled then
	                        local Tool = PlayerHelper.GetTool(Target) or TargetInfo.CurrentTool

	                        WeaponText.Visible = true
	                        WeaponText.TextXAlignment = TextAlignments[ESPSettings.Weapon.Position]
	                        WeaponText.Parent = Objects[`{ESPSettings.Weapon.Position}TextHolder`]
	                        WeaponText.TextColor3 = WeaponColor
	                        WeaponText.TextTransparency = WeaponTransparency
	                        WeaponText.UIStroke.Transparency = WeaponTransparency
	                        WeaponText.Text = Utility.GetFontType(ESPSettings, Tool)
	                    else
	                        WeaponText.Visible = false
	                    end
	                end

	                local FlagsText = Objects["Flags"]; do
	                    local FlagsEnabled, FlagsColor, FlagsTransparency = ESPSettings.Flags.Enabled, ESPSettings.Flags.Color, ESPSettings.Flags.Transparency
                    
	                    if FlagsEnabled then
	                        local Flags = ESPSettings.Flags.Type(Target, CharacterObjects)

	                        FlagsText.Visible = true
	                        FlagsText.TextXAlignment = TextAlignments[ESPSettings.Flags.Position]
	                        FlagsText.Parent = Objects[`{ESPSettings.Flags.Position}TextHolder`]
	                        FlagsText.TextColor3 = FlagsColor
	                        FlagsText.TextTransparency = FlagsTransparency
	                        FlagsText.UIStroke.Transparency = FlagsTransparency
	                        FlagsText.Text = table_concat(Flags, "\n")
	                    else
	                        FlagsText.Visible = false
	                    end
	                end
	            end

	            function TargetInfo.Remove()
	                for _, Object in Objects do
	                    Object:Destroy()
	                end

	                if TargetInfo.CharacterConnection then
	                    TargetInfo.CharacterConnection:Disconnect()
	                    TargetInfo.CharacterConnection = nil
	                end

	                if ToolConnection.Added then
	                    ToolConnection.Added:Disconnect()
	                    ToolConnection.Added = nil
	                end

	                if ToolConnection.Removed then
	                    ToolConnection.Removed:Disconnect()
	                    ToolConnection.Removed = nil
	                end

	                ESP.Targets[Type][Target] = nil
	            end
	        end

	        TargetInfo.Init()
	    end
    
	    function ESP.RemoveTarget(NewTarget, Type)
	        for Type, _ in ESP.Settings do
	            for Target, TargetInfo in ESP.Targets[Type] do
	                if Target == NewTarget then
	                    TargetInfo.Remove()
	                end
	            end
	        end
	    end

	    function ESP.Init()
	        for Type, _ in ESPSettings do
	            if not ESP.Targets[Type] then ESP.Targets[Type] = {} end
	        end
	    end

	    function ESP.Unload()
	        for _, Connection in ConnectionsTable do
	            Connection:Disconnect()
	        end

	        for _, Object in ObjectsTable do
	            Object:Destroy()
	        end

	        Fonts.Loaded = {}
	    end
	end

	do -- Connections
	    ESP.Init()

	    for _, Player in Players:GetPlayers() do
	        ESP.AddTarget(Player, "Players")
	    end

	    Utility.AddConnection(Players.PlayerAdded, LPH_NO_VIRTUALIZE(function(Player)
	        Player.CharacterAdded:Wait()

	        ESP.AddTarget(Player, "Players")
	    end))

	    Utility.AddConnection(Players.PlayerRemoving, LPH_NO_VIRTUALIZE(function(Player)
	        ESP.RemoveTarget(Player, "Players")
	    end))

	    Utility.AddConnection(RunService.PreRender, LPH_NO_VIRTUALIZE(function()
	        for Type, _ in ESP.Settings do
	            for _, Target in ESP.Targets[Type] do
	                Target.Update()
	            end
	        end
	    end))
	end


	-- === поиск объектов карты: Workspace.Map -> генераторы / паллеты / окна ===
	do
	    local ScanAcc = 0

	    local Categories = {
	        {Type = "Generators", Match = function(Obj)
	            return Obj.Name == "Generator" and IsA(Obj, "Model") and Obj:GetAttribute("RepairProgress") ~= nil
	        end},
	        {Type = "Pallets", Match = function(Obj)
	            return Obj.Name == "Newpallet" and IsA(Obj, "Model")
	        end},
	        {Type = "Windows", Match = function(Obj)
	            return Obj.Name == "Window" and IsA(Obj, "Model") and FindFirstChild(Obj, "inviswall") ~= nil
	        end},
	    }

	    Utility.AddConnection(RunService.Heartbeat, function(Delta)
	        ScanAcc += Delta
	        if ScanAcc < 1.5 then return end
	        ScanAcc = 0

	        local Active = {}
	        for _, Category in ipairs(Categories) do
	            local CategorySettings = ESP.Settings[Category.Type]
	            if CategorySettings and CategorySettings.Enabled then
	                Active[#Active + 1] = Category
	            end
	        end
	        if #Active == 0 then return end

	        local Seen = {}
	        local Map = FindFirstChild(Workspace, "Map")

	        if Map then
	            for _, Obj in GetDescendants(Map) do
	                for _, Category in ipairs(Active) do
	                    if Category.Match(Obj) then
	                        Seen[Obj] = true

	                        if not ESP.Targets[Category.Type][Obj] then
	                            ESP.AddTarget(Obj, Category.Type)
	                        end
	                        break
	                    end
	                end
	            end
	        end

	        for _, Category in ipairs(Active) do
	            for Target, TargetInfo in ESP.Targets[Category.Type] do
	                if not Seen[Target] or not Target.Parent then
	                    TargetInfo.Remove()
	                end
	            end
	        end
	    end)
	end

	-- === ман: игрок, чей персонаж имеет атрибут Killer = true ===
	do
	    local KillerAcc = 0

	    Utility.AddConnection(RunService.Heartbeat, function(Delta)
	        KillerAcc += Delta
	        if KillerAcc < 0.5 then return end
	        KillerAcc = 0

	        local KillerSettings = ESP.Settings.Killer
	        if not KillerSettings or not KillerSettings.Enabled then return end

	        local KillerPlayer
	        for _, Plr in ipairs(Players:GetPlayers()) do
	            local Char = Plr.Character
	            if Char and (Char:GetAttribute("MorphedKiller") ~= nil or Char:GetAttribute("Killer") == true) then
	                KillerPlayer = Plr
	                break
	            end
	        end

	        for Target, TargetInfo in ESP.Targets.Killer do
	            if Target ~= KillerPlayer then
	                TargetInfo.Remove()
	            end
	        end

	        if KillerPlayer and not ESP.Targets.Killer[KillerPlayer] then
	            ESP.AddTarget(KillerPlayer, "Killer")
	        end
	    end)
	end

	espMod.lib = ESP
	return ESP
	end

function espMod.unload()
	local lib = espMod.lib
	espMod.lib = nil
	if lib and lib.Unload then pcall(lib.Unload) end
end

-- хелперы вкладки esp: выбор значения по клику (ЛКМ вперёд / ПКМ назад)
espMod.colors = {
	names = { "pink", "white", "red", "green", "blue", "cyan", "yellow", "orange", "purple", "black" },
	values = {
		Color3.fromRGB(216, 126, 157), Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 60, 60),
		Color3.fromRGB(90, 230, 90), Color3.fromRGB(70, 130, 255), Color3.fromRGB(80, 230, 230),
		Color3.fromRGB(255, 230, 70), Color3.fromRGB(255, 150, 50), Color3.fromRGB(170, 90, 255),
		Color3.fromRGB(0, 0, 0),
	},
}

function espMod.cycle(parent, text, opts, default, callback, swatches, noReg)
	local idx = table.find(opts, default) or 1
	local row = new("TextButton", {
		Size = UDim2.new(1, 0, 0, ROW),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
	}, parent)
	local label = new("TextLabel", {
		Size = UDim2.fromScale(0.55, 1),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = DIM,
		Text = text,
	}, row)
	local val = new("TextLabel", {
		Position = UDim2.fromScale(0.55, 0),
		Size = UDim2.new(0.45, swatches and -16 or 0, 1, 0),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = ACCENT,
		Text = "",
	}, row)
	local sw
	if swatches then
		sw = new("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(10, 10),
			BorderSizePixel = 0,
		}, row)
		new("UIStroke", { Color = STROKE, Thickness = 1 }, sw)
	end
	local function render()
		val.Text = tostring(opts[idx])
		if sw then sw.BackgroundColor3 = swatches[idx] end
	end
	render()
	row.MouseEnter:Connect(function() tw(label, 0.15, { TextColor3 = TXT }) end)
	row.MouseLeave:Connect(function() tw(label, 0.15, { TextColor3 = DIM }) end)
	row.MouseButton1Click:Connect(function()
		idx = idx % #opts + 1
		render()
		callback(opts[idx], idx)
	end)
	row.MouseButton2Click:Connect(function()
		idx = (idx - 2) % #opts + 1
		render()
		callback(opts[idx], idx)
	end)

	local handle = {}
	function handle.get() return opts[idx] end
	function handle.refresh()
		if idx > #opts then idx = 1 end
		render()
	end
	function handle.set(v, silent)
		local i = table.find(opts, v)
		if i then
			idx = i
			render()
			if not silent then callback(opts[idx], idx) end
		end
	end
	if not noReg then
		cfgReg.add(text, handle.get, function(v) handle.set(v) end)
	end
	return handle
end

function espMod.colorCycle(parent, text, default, apply)
	local c = espMod.colors
	local start = table.find(c.values, default) or 1
	espMod.cycle(parent, text, c.names, c.names[start], function(_, i)
		apply(c.values[i])
	end, c.values)
end

-- вкладка effects: movement trail (стили)
do
	cfgReg.page = "effects"
	local sTrail = section(effectsScroll, "movement trail")
	toggle(sTrail, "trail enabled", false, function(v)
		trailMod.on = v
		trailMod.update()
	end)
	espMod.cycle(sTrail, "trail style", trailMod.styles, trailMod.style, function(v)
		trailMod.style = v
		trailMod.destroy()
		trailMod.update()
	end)
	espMod.colorCycle(sTrail, "color", trailMod.color, function(c)
		trailMod.color = c
		trailMod.restyle()
	end)
	espMod.colorCycle(sTrail, "color 2 (gradient end)", trailMod.color2, function(c)
		trailMod.color2 = c
		trailMod.restyle()
	end)
	slider(sTrail, "width (x0.1)", 1, 30, 3, function(v)
		trailMod.width = v / 10
		trailMod.restyle()
	end)
	slider(sTrail, "length (x0.1 s)", 1, 30, 6, function(v)
		trailMod.life = v / 10
		trailMod.restyle()
	end)
	slider(sTrail, "stripes (stripes / rainbow)", 1, 6, 2, function(v)
		trailMod.count = v
		trailMod.destroy()
		trailMod.update()
	end)
	slider(sTrail, "glow (x0.1)", 0, 10, 5, function(v)
		trailMod.glow = v / 10
		trailMod.restyle()
	end)
	note(sTrail, "rainbow ignores the colors")
end

-- вкладка player: show my server position
do
	cfgReg.page = "player"
	local sSrv = section(playerScroll, "server position")
	local gh = accMod.ghost
	toggle(sSrv, "show my server position", false, function(v)
		gh.on = v
		if not v then gh.destroy() end
	end)
	espMod.cycle(sSrv, "delay", { "half ping", "full ping" }, gh.mode, function(v) gh.mode = v end)
	espMod.colorCycle(sSrv, "ghost color", gh.color, function(c)
		gh.color = c
		gh.restyle()
	end)
	slider(sSrv, "ghost transparency %", 0, 90, 40, function(v)
		gh.transparency = v / 100
		gh.restyle()
	end)
	gh.label = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = DIM,
		Text = "ping: -",
	}, sSrv)
end

-- страница esp
do
	local scroll = newPage("esp")
	local P = espCfg.Players
	local cycle, colorCycle = espMod.cycle, espMod.colorCycle
	local pos4 = { "Top", "Bottom", "Left", "Right" }
	local bar4 = { "Left", "Right", "Top", "Bottom" }
	local function syncObj(k, v)
		for _, n in ipairs({ "Generators", "Pallets", "Windows", "Killer" }) do espCfg[n][k] = v end
	end

	-- общее
	local sMain = section(scroll, "esp")
	local function startLib()
		local ok, err = pcall(espMod.start)
		if not ok then warn("[visual] esp failed to start: " .. tostring(err)) end
		return ok
	end
	local mainToggle
	mainToggle = toggle(sMain, "esp enabled", false, function(v)
		if v and not startLib() then
			P.Enabled = false
			mainToggle.set(false)
			return
		end
		P.Enabled = v
	end)
	toggle(sMain, "show local player", P.LocalPlayer, function(v) P.LocalPlayer = v end)

	local maxDist, unlimited = 1000, true
	local function applyDist()
		P.MaxDistance = unlimited and math.huge or maxDist
		syncObj("MaxDistance", P.MaxDistance)
	end
	toggle(sMain, "unlimited distance", true, function(v) unlimited = v; applyDist() end)
	slider(sMain, "max distance", 50, 3000, maxDist, function(v) maxDist = v; applyDist() end)
	slider(sMain, "refresh rate", 5, 120, P.RefreshRate, function(v) P.RefreshRate = v; syncObj("RefreshRate", v) end)
	slider(sMain, "font size", 8, 20, P.FontSize, function(v) P.FontSize = v; syncObj("FontSize", v) end)
	cycle(sMain, "font", { "Tahoma", "Minecraftia", "Silkscreen" }, P.Font, function(v) P.Font = v; syncObj("Font", v) end)
	cycle(sMain, "text case", { "lowercase", "uppercase", "none" }, P.FontType, function(v) P.FontType = v; syncObj("FontType", v) end)

	-- box
	local B = P.BoundingBox
	local sBox = section(scroll, "box")
	toggle(sBox, "box", B.Enabled, function(v) B.Enabled = v end)
	cycle(sBox, "box type", { "2D", "Corner" }, B.Type, function(v) B.Type = v end)
	toggle(sBox, "dynamic box", B.DynamicBox, function(v) B.DynamicBox = v end)
	toggle(sBox, "include accessories", B.IncludeAccessories, function(v) B.IncludeAccessories = v end)
	colorCycle(sBox, "box color", B.Color[1], function(c) B.Color = { c, c } end)
	slider(sBox, "box transparency", 0, 100, 0, function(v)
		local t = v / 100
		B.Transparency = { t, t }
	end)

	local fillT, fillGradient = 0.5, true
	local function applyFill()
		B.Fill.Transparency = fillGradient and { 1, fillT } or { fillT, fillT }
	end
	toggle(sBox, "fill", B.Fill.Enabled, function(v) B.Fill.Enabled = v end)
	colorCycle(sBox, "fill color", B.Fill.Color[1], function(c) B.Fill.Color = { c, c } end)
	toggle(sBox, "fill gradient", true, function(v) fillGradient = v; applyFill() end)
	slider(sBox, "fill transparency", 0, 100, 50, function(v) fillT = v / 100; applyFill() end)

	toggle(sBox, "glow", B.Glow.Enabled, function(v) B.Glow.Enabled = v end)
	colorCycle(sBox, "glow color", B.Glow.Color[1], function(c) B.Glow.Color = { c, c } end)

	-- bars
	local sBars = section(scroll, "bars")
	for _, def in ipairs({ { "HealthBar", "health" }, { "ArmorBar", "armor" } }) do
		local bar, nm = P.Bars[def[1]], def[2]
		toggle(sBars, nm .. " bar", bar.Enabled, function(v) bar.Enabled = v end)
		cycle(sBars, nm .. " bar position", bar4, bar.Position, function(v) bar.Position = v end)
		toggle(sBars, nm .. " text", bar.Text.Enabled, function(v) bar.Text.Enabled = v end)
		toggle(sBars, nm .. " text follows bar", bar.Text.FollowBar, function(v) bar.Text.FollowBar = v end)
	end

	-- chams
	local C = P.Chams
	local sChams = section(scroll, "chams")
	toggle(sChams, "chams", C.Enabled, function(v) C.Enabled = v end)
	colorCycle(sChams, "fill color", C.Fill[1], function(c) C.Fill = { c, C.Fill[2] } end)
	slider(sChams, "fill transparency", 0, 100, 50, function(v) C.Fill = { C.Fill[1], v / 100 } end)
	colorCycle(sChams, "outline color", C.Outline[1], function(c) C.Outline = { c, C.Outline[2] } end)
	slider(sChams, "outline transparency", 0, 100, 50, function(v) C.Outline = { C.Outline[1], v / 100 } end)
	toggle(sChams, "through walls", true, function(v)
		C.DepthMode = v and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
	end)

	-- текстовые элементы
	local sName = section(scroll, "name")
	toggle(sName, "name", P.Name.Enabled, function(v) P.Name.Enabled = v end)
	toggle(sName, "use display name", P.Name.UseDisplay, function(v) P.Name.UseDisplay = v end)
	cycle(sName, "position", pos4, P.Name.Position, function(v) P.Name.Position = v end)
	colorCycle(sName, "color", P.Name.Color, function(c) P.Name.Color = c end)

	local sDist = section(scroll, "distance")
	toggle(sDist, "distance", P.Distance.Enabled, function(v) P.Distance.Enabled = v end)
	cycle(sDist, "position", pos4, P.Distance.Position, function(v) P.Distance.Position = v end)
	colorCycle(sDist, "color", P.Distance.Color, function(c) P.Distance.Color = c end)

	local sWeapon = section(scroll, "weapon")
	toggle(sWeapon, "weapon", P.Weapon.Enabled, function(v) P.Weapon.Enabled = v end)
	cycle(sWeapon, "position", pos4, P.Weapon.Position, function(v) P.Weapon.Position = v end)
	colorCycle(sWeapon, "color", P.Weapon.Color, function(c) P.Weapon.Color = c end)

	local sFlags = section(scroll, "flags")
	toggle(sFlags, "flags (moving / jumping)", P.Flags.Enabled, function(v) P.Flags.Enabled = v end)
	cycle(sFlags, "position", pos4, P.Flags.Position, function(v) P.Flags.Position = v end)
	colorCycle(sFlags, "color", P.Flags.Color, function(c) P.Flags.Color = c end)
	-- генераторы (Workspace.Map -> Generator)
	local G = espCfg.Generators
	local GB = G.BoundingBox
	local PB = G.Bars.ProgressBar
	local sGen = section(scroll, "generators")
	local genToggle
	genToggle = toggle(sGen, "generators esp", false, function(v)
		if v and not startLib() then
			G.Enabled = false
			genToggle.set(false)
			return
		end
		G.Enabled = v
	end)
	toggle(sGen, "hide completed", false, function(v) G.HideCompleted = v end)
	toggle(sGen, "box", GB.Enabled, function(v) GB.Enabled = v end)
	cycle(sGen, "box type", { "2D", "Corner" }, GB.Type, function(v) GB.Type = v end)
	colorCycle(sGen, "box color", GB.Color[1], function(c) GB.Color = { c, c } end)
	toggle(sGen, "fill", GB.Fill.Enabled, function(v) GB.Fill.Enabled = v end)
	colorCycle(sGen, "fill color", GB.Fill.Color[1], function(c) GB.Fill.Color = { c, c } end)
	toggle(sGen, "glow", GB.Glow.Enabled, function(v) GB.Glow.Enabled = v end)
	colorCycle(sGen, "glow color", GB.Glow.Color[1], function(c) GB.Glow.Color = { c, c } end)
	toggle(sGen, "chams", G.Chams.Enabled, function(v) G.Chams.Enabled = v end)
	colorCycle(sGen, "chams color", G.Chams.Fill[1], function(c)
		G.Chams.Fill = { c, G.Chams.Fill[2] }
		G.Chams.Outline = { c, G.Chams.Outline[2] }
	end)
	toggle(sGen, "through walls", true, function(v)
		G.Chams.DepthMode = v and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
	end)
	toggle(sGen, "progress bar", PB.Enabled, function(v) PB.Enabled = v end)
	cycle(sGen, "bar position", bar4, PB.Position, function(v) PB.Position = v end)
	toggle(sGen, "progress text", PB.Text.Enabled, function(v) PB.Text.Enabled = v end)
	toggle(sGen, "name", G.Name.Enabled, function(v) G.Name.Enabled = v end)
	cycle(sGen, "name position", pos4, G.Name.Position, function(v) G.Name.Position = v end)
	colorCycle(sGen, "name color", G.Name.Color, function(c) G.Name.Color = c end)
	toggle(sGen, "distance", G.Distance.Enabled, function(v) G.Distance.Enabled = v end)
	cycle(sGen, "distance position", pos4, G.Distance.Position, function(v) G.Distance.Position = v end)
	toggle(sGen, "flags (repairing / paused)", G.Flags.Enabled, function(v) G.Flags.Enabled = v end)
	cycle(sGen, "flags position", pos4, G.Flags.Position, function(v) G.Flags.Position = v end)

	-- паллеты и окна (Workspace.Map -> Newpallet / Window)
	local function objectSection(title, O, toggleName, isPlayer, extra)
		local OB = O.BoundingBox
		local s = section(scroll, title)
		local tg
		tg = toggle(s, toggleName, false, function(v)
			if v and not startLib() then
				O.Enabled = false
				tg.set(false)
				return
			end
			O.Enabled = v
		end)
		toggle(s, "box", OB.Enabled, function(v) OB.Enabled = v end)
		cycle(s, "box type", { "2D", "Corner" }, OB.Type, function(v) OB.Type = v end)
		colorCycle(s, "box color", OB.Color[1], function(c) OB.Color = { c, c } end)
		toggle(s, "fill", OB.Fill.Enabled, function(v) OB.Fill.Enabled = v end)
		colorCycle(s, "fill color", OB.Fill.Color[1], function(c) OB.Fill.Color = { c, c } end)
		toggle(s, "glow", OB.Glow.Enabled, function(v) OB.Glow.Enabled = v end)
		colorCycle(s, "glow color", OB.Glow.Color[1], function(c) OB.Glow.Color = { c, c } end)
		toggle(s, "chams", O.Chams.Enabled, function(v) O.Chams.Enabled = v end)
		colorCycle(s, "chams color", O.Chams.Fill[1], function(c)
			O.Chams.Fill = { c, O.Chams.Fill[2] }
			O.Chams.Outline = { c, O.Chams.Outline[2] }
		end)
		toggle(s, "through walls", true, function(v)
			O.Chams.DepthMode = v and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
		end)
		toggle(s, "name", O.Name.Enabled, function(v) O.Name.Enabled = v end)
		cycle(s, "name position", pos4, O.Name.Position, function(v) O.Name.Position = v end)
		colorCycle(s, "name color", O.Name.Color, function(c) O.Name.Color = c end)
		toggle(s, "distance", O.Distance.Enabled, function(v) O.Distance.Enabled = v end)
		cycle(s, "distance position", pos4, O.Distance.Position, function(v) O.Distance.Position = v end)

		if isPlayer then
			local HB = O.Bars.HealthBar
			toggle(s, "health bar", HB.Enabled, function(v) HB.Enabled = v end)
			cycle(s, "health bar position", bar4, HB.Position, function(v) HB.Position = v end)
			toggle(s, "weapon", O.Weapon.Enabled, function(v) O.Weapon.Enabled = v end)
			cycle(s, "weapon position", pos4, O.Weapon.Position, function(v) O.Weapon.Position = v end)
			colorCycle(s, "weapon color", O.Weapon.Color, function(c) O.Weapon.Color = c end)
			toggle(s, "flags (moving / jumping)", O.Flags.Enabled, function(v) O.Flags.Enabled = v end)
			cycle(s, "flags position", pos4, O.Flags.Position, function(v) O.Flags.Position = v end)
		end

		if extra then extra(s) end
	end
	objectSection("killer", espCfg.Killer, "killer esp", true)
	objectSection("pallets", espCfg.Pallets, "pallets esp")
	objectSection("windows", espCfg.Windows, "windows esp", false, function(s)
		slider(s, "window size %", 10, 100, 60, function(v) espCfg.Windows.ProxyScale = v / 100 end)
		slider(s, "window thickness (x0.1)", 1, 30, 5, function(v) espCfg.Windows.ProxyDepth = v / 10 end)
	end)
end

-- === watermark: имя скрипта, FPS и пинг (в стиле меню) ===
do
	local WM_NAME = "visual.lua"
	local wm = { on = false, pos = "top-right", custom = nil, fps = 0, frames = 0, acc = 0, ping = 0 }

	local box = new("CanvasGroup", {
		Name = "Watermark",
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = BG,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		Visible = false,
	}, gui)
	box:SetAttribute("shown", false)
	new("UIStroke", { Color = STROKE, Thickness = 1 }, box)
	local label = new("TextLabel", {
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		RichText = true,
		TextColor3 = TXT,
		Text = "",
	}, box)
	new("UIPadding", {
		PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5),
		PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
	}, label)

	-- topbar Roblox занимает верх экрана, поэтому верхние углы чуть опущены
	local layouts = {
		["top-left"]     = { Vector2.new(0, 0), UDim2.new(0, 14, 0, 64) },
		["top-right"]    = { Vector2.new(1, 0), UDim2.new(1, -14, 0, 64) },
		["bottom-left"]  = { Vector2.new(0, 1), UDim2.new(0, 14, 1, -14) },
		["bottom-right"] = { Vector2.new(1, 1), UDim2.new(1, -14, 1, -14) },
	}
	local function place()
		if wm.custom then
			-- свободная позиция (доли экрана), якорь в левом верхнем углу плашки
			box.AnchorPoint = Vector2.new(0, 0)
			box.Position = UDim2.fromScale(wm.custom.X, wm.custom.Y)
		else
			local l = layouts[wm.pos] or layouts["top-right"]
			box.AnchorPoint = l[1]
			box.Position = l[2]
		end
	end
	place()

	-- перетаскивание: зажми ЛКМ (или палец) на плашке и тяни
	local dragging, dragStart, startAbs = false, nil, nil

	local function setAbs(pos)
		local vp = gui.AbsoluteSize
		local sz = box.AbsoluteSize
		local x = math.clamp(pos.X, 0, math.max(vp.X - sz.X, 0))
		local y = math.clamp(pos.Y, 0, math.max(vp.Y - sz.Y, 0))
		wm.custom = Vector2.new(x / math.max(vp.X, 1), y / math.max(vp.Y, 1))
		place()
	end

	local function isPress(input)
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
	end

	local function beginDrag(input)
		if not isPress(input) or not wm.on then return end
		dragging = true
		dragStart = input.Position
		startAbs = box.AbsolutePosition
	end
	box.Active = true
	box.InputBegan:Connect(beginDrag)
	label.InputBegan:Connect(beginDrag)

	bind(UIS.InputChanged, function(input)
		if not dragging then return end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch then
			local d = input.Position - dragStart
			setAbs(Vector2.new(startAbs.X + d.X, startAbs.Y + d.Y))
		end
	end)
	bind(UIS.InputEnded, function(input)
		if isPress(input) then dragging = false end
	end)

	local function readPing()
		local ok, v = pcall(function()
			return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		if ok and tonumber(v) then return tonumber(v) end
		local ok2, p = pcall(function() return lp:GetNetworkPing() * 1000 end)
		return (ok2 and tonumber(p)) or 0
	end

	local cDim, cTxt, cAcc = "#" .. DIM:ToHex(), "#" .. TXT:ToHex(), "#" .. ACCENT:ToHex()
	local lastText
	local function render()
		local text = string.format(
			'<font color="%s">%s</font>  <font color="%s">|</font>  <font color="%s">%d</font> <font color="%s">fps</font>  <font color="%s">|</font>  <font color="%s">%d</font> <font color="%s">ms</font>',
			cAcc, WM_NAME, cDim, cTxt, wm.fps, cDim, cDim, cTxt, wm.ping, cDim)
		if text ~= lastText then
			lastText = text
			label.Text = text
		end
	end

	-- FPS считаем по кадрам за 0.5 с, пинг читаем в то же время
	bind(RunService.Heartbeat, function(dt)
		if ejected or not wm.on then return end
		wm.frames += 1
		wm.acc += dt
		if wm.acc >= 0.5 then
			wm.fps = math.floor(wm.frames / wm.acc + 0.5)
			wm.ping = math.floor(readPing() + 0.5)
			wm.frames, wm.acc = 0, 0
			render()
		end
	end)

	function wm.setOn(v)
		wm.on = v
		if v then
			wm.ping = math.floor(readPing() + 0.5)
			render()
		end
		fadeHud(box, v)
	end
	function wm.setPos(p)
		wm.pos = p
		wm.custom = nil -- выбор угла отменяет свободную позицию
		place()
	end
	function wm.setCustom(str)
		local x, y = tostring(str or ""):match("^([%-%d%.]+),([%-%d%.]+)$")
		x, y = tonumber(x), tonumber(y)
		if x and y then
			wm.custom = Vector2.new(math.clamp(x, 0, 1), math.clamp(y, 0, 1))
		else
			wm.custom = nil
		end
		place()
	end
	function wm.getCustom()
		local c = wm.custom
		return c and string.format("%.4f,%.4f", c.X, c.Y) or ""
	end

	espMod.wm = wm
end

-- === fps boost: упрощаем графику (всё обратимо, значения запоминаются) ===
do
	local fps = { saved = {}, active = {}, tokens = {}, globalOn = {}, listening = false }
	espMod.fps = fps
	local CHUNK = 400 -- сколько объектов обрабатываем за кадр

	local EFFECT_CLASSES = { "ParticleEmitter", "Trail", "Beam", "Fire", "Smoke", "Sparkles" }
	local LIGHT_CLASSES = { "PointLight", "SpotLight", "SurfaceLight" }
	local POST_CLASSES = { "BloomEffect", "BlurEffect", "ColorCorrectionEffect", "DepthOfFieldEffect", "SunRaysEffect" }

	local function isAny(inst, classes)
		for _, c in ipairs(classes) do
			if inst:IsA(c) then return true end
		end
		return false
	end

	local function isPart(inst)
		return inst:IsA("BasePart") and not inst:IsA("Terrain")
	end

	-- обычные «включено/выключено» свойства (эффекты, свет, пост-обработка)
	local function enabledFeature(classes, scope)
		return {
			scope = scope or "workspace",
			match = function(i) return isAny(i, classes) end,
			apply = function(i, st)
				st.Enabled = i.Enabled
				i.Enabled = false
			end,
			restore = function(i, st)
				i.Enabled = st.Enabled
			end,
		}
	end

	local features = {}

	-- текстуры -> гладкий пластик, без текстур и PBR
	features.textures = {
		scope = "workspace",
		match = function(i)
			return isPart(i) or i:IsA("Decal") or i:IsA("Texture") or i:IsA("SurfaceAppearance")
		end,
		apply = function(i, st)
			if i:IsA("SurfaceAppearance") then
				st.kind, st.Parent = "sa", i.Parent
				i.Parent = nil
			elseif i:IsA("BasePart") then
				st.kind, st.Material = "part", i.Material
				i.Material = Enum.Material.SmoothPlastic
				local ok, mv = pcall(function() return i.MaterialVariant end)
				if ok and mv ~= "" then
					st.MaterialVariant = mv
					pcall(function() i.MaterialVariant = "" end)
				end
				if i:IsA("MeshPart") then
					local ok2, tid = pcall(function() return i.TextureID end)
					if ok2 and tid ~= "" then
						st.TextureID = tid
						pcall(function() i.TextureID = "" end)
					end
				end
			else
				st.kind, st.Transparency = "decal", i.Transparency
				i.Transparency = 1
			end
		end,
		restore = function(i, st)
			if st.kind == "sa" then
				if st.Parent and st.Parent.Parent then i.Parent = st.Parent end
			elseif st.kind == "part" then
				i.Material = st.Material
				if st.MaterialVariant then pcall(function() i.MaterialVariant = st.MaterialVariant end) end
				if st.TextureID then pcall(function() i.TextureID = st.TextureID end) end
			else
				i.Transparency = st.Transparency
			end
		end,
	}

	-- меньше полигонов у мешей
	features.meshes = {
		scope = "workspace",
		match = function(i) return i:IsA("MeshPart") end,
		apply = function(i, st)
			st.RenderFidelity = i.RenderFidelity
			i.RenderFidelity = Enum.RenderFidelity.Performance
		end,
		restore = function(i, st)
			i.RenderFidelity = st.RenderFidelity
		end,
	}

	-- тени у частей (плюс глобальные тени ниже)
	features.shadows = {
		scope = "workspace",
		match = isPart,
		apply = function(i, st)
			st.CastShadow = i.CastShadow
			i.CastShadow = false
		end,
		restore = function(i, st)
			i.CastShadow = st.CastShadow
		end,
	}

	features.effects = enabledFeature(EFFECT_CLASSES)
	features.lights = enabledFeature(LIGHT_CLASSES)
	features.post = enabledFeature(POST_CLASSES, "lighting")

	for name in pairs(features) do fps.saved[name] = {} end

	-- глобальные настройки (с запоминанием прежних значений)
	local globals = {}

	globals.shadows = {
		on = function()
			fps.gs = Lighting.GlobalShadows
			Lighting.GlobalShadows = false
		end,
		off = function()
			if fps.gs ~= nil then Lighting.GlobalShadows = fps.gs end
			fps.gs = nil
		end,
	}

	globals.terrain = {
		on = function()
			local t = workspace:FindFirstChildOfClass("Terrain")
			if not t then return end
			fps.terrain = {
				wave = t.WaterWaveSize, speed = t.WaterWaveSpeed, refl = t.WaterReflectance,
			}
			t.WaterWaveSize, t.WaterWaveSpeed, t.WaterReflectance = 0, 0, 0
			-- трава Terrain: у части эксплойтов свойство скрытое
			local ok, v = pcall(function() return t.Decoration end)
			if not ok and gethiddenproperty then
				ok, v = pcall(gethiddenproperty, t, "Decoration")
			end
			fps.terrain.deco = ok and v or nil
			if not pcall(function() t.Decoration = false end) and sethiddenproperty then
				pcall(sethiddenproperty, t, "Decoration", false)
			end
		end,
		off = function()
			local t = workspace:FindFirstChildOfClass("Terrain")
			local s = fps.terrain
			fps.terrain = nil
			if not (t and s) then return end
			t.WaterWaveSize, t.WaterWaveSpeed, t.WaterReflectance = s.wave, s.speed, s.refl
			if s.deco ~= nil and not pcall(function() t.Decoration = s.deco end) and sethiddenproperty then
				pcall(sethiddenproperty, t, "Decoration", s.deco)
			end
		end,
	}

	globals.quality = {
		on = function()
			local ok, r = pcall(function() return settings().Rendering end)
			if not ok then return end
			fps.q = r.QualityLevel
			pcall(function() r.QualityLevel = Enum.QualityLevel.Level01 end)
		end,
		off = function()
			local ok, r = pcall(function() return settings().Rendering end)
			if ok and fps.q ~= nil then pcall(function() r.QualityLevel = fps.q end) end
			fps.q = nil
		end,
	}

	globals.fpscap = {
		on = function() if setfpscap then pcall(setfpscap, 999) end end,
		off = function() if setfpscap then pcall(setfpscap, 60) end end,
	}

	-- применение к одному объекту (если подходит и ещё не обработан)
	local function process(name, inst)
		local f = features[name]
		local saved = fps.saved[name]
		if saved[inst] or not f.match(inst) then return end
		if inst:GetAttribute("vm") or inst.Name:sub(1, 3) == "vm_" then return end -- наши объекты не трогаем
		if f.scope == "workspace" then
			local cam = workspace.CurrentCamera
			if cam and inst:IsDescendantOf(cam) then return end -- призрак, прокси ESP
		end
		local st = {}
		if pcall(f.apply, inst, st) then saved[inst] = st end
	end

	local function ensureListener()
		if fps.listening then return end
		fps.listening = true
		local function onAdded(inst)
			for name, on in pairs(fps.active) do
				if on then process(name, inst) end
			end
		end
		bind(workspace.DescendantAdded, onAdded)
		bind(Lighting.DescendantAdded, onAdded)
	end

	local function enableFeature(name)
		if fps.active[name] then return end
		fps.active[name] = true
		ensureListener()
		local token = {}
		fps.tokens[name] = token
		task.spawn(function()
			local root = (features[name].scope == "lighting") and Lighting or workspace
			local list = root:GetDescendants()
			for i = 1, #list do
				if fps.tokens[name] ~= token then return end
				process(name, list[i])
				if i % CHUNK == 0 then task.wait() end
			end
		end)
	end

	local function disableFeature(name)
		if not fps.active[name] then return end
		fps.active[name] = nil
		fps.tokens[name] = nil
		local saved = fps.saved[name]
		fps.saved[name] = {}
		task.spawn(function()
			local n = 0
			for inst, st in pairs(saved) do
				pcall(features[name].restore, inst, st)
				n += 1
				if n % CHUNK == 0 then task.wait() end
			end
		end)
	end

	-- name: textures / meshes / shadows / effects / lights / post / terrain / quality / fpscap
	function fps.set(name, on)
		if features[name] then
			if on then enableFeature(name) else disableFeature(name) end
		end
		local g = globals[name]
		if g then
			if on and not fps.globalOn[name] then
				fps.globalOn[name] = true
				pcall(g.on)
			elseif not on and fps.globalOn[name] then
				fps.globalOn[name] = nil
				pcall(g.off)
			end
		end
	end

	function fps.restoreAll()
		for name in pairs(features) do disableFeature(name) end
		for name in pairs(globals) do
			if fps.globalOn[name] then
				fps.globalOn[name] = nil
				pcall(globals[name].off)
			end
		end
	end
end

-- страница options
local optScroll = newPage("options")

local sKiller = section(optScroll, "killer")
toggle(sKiller, "killer predict", false, function(v)
	killerCfg.predict = v
	updateKillerHud()
end)
toggle(sKiller, "killer stats", false, function(v)
	killerCfg.stats = v
	updateKillerHud()
end)

-- === hud: watermark ===
local sHud = section(optScroll, "hud")
toggle(sHud, "watermark (name / fps / ping)", false, function(v) espMod.wm.setOn(v) end)
espMod.cycle(sHud, "watermark position", { "top-right", "top-left", "bottom-right", "bottom-left" }, "top-right",
	function(v) espMod.wm.setPos(v) end)
cfgReg.add("watermark custom position", function() return espMod.wm.getCustom() end, function(v) espMod.wm.setCustom(v) end)
button(sHud, "reset watermark position", function() espMod.wm.setPos(espMod.wm.pos) end)
toggle(sHud, "mobile menu button", UIS.TouchEnabled, function(v) cfgReg.mobile.btn.Visible = v end)
cfgReg.add("menu button position", cfgReg.mobile.getPos, cfgReg.mobile.setPos)
note(sHud, "drag the watermark / the [menu] button to move them")

-- === fps boost ===
local sFps = section(optScroll, "fps boost")
do
	local subs = {}
	toggle(sFps, "fps boost: recommended set", false, function(v)
		for key, s in pairs(subs) do
			if s.master then
				s.handle.set(v)
				espMod.fps.set(key, v)
			end
		end
	end)
	local function sub(label, key, inMaster)
		local h = toggle(sFps, label, false, function(v) espMod.fps.set(key, v) end)
		subs[key] = { handle = h, master = inMaster }
	end
	sub("smooth textures (no textures)", "textures", true)
	sub("low mesh detail", "meshes", true)
	sub("no shadows", "shadows", true)
	sub("no particles / trails / beams", "effects", true)
	sub("no post-processing (bloom, blur...)", "post", true)
	sub("no terrain grass / water waves", "terrain", true)
	sub("lowest graphics quality", "quality", true)
	sub("no lights (may look darker)", "lights", false)
	sub("unlock fps cap", "fpscap", false)
	note(sFps, "everything is restored when switched off")
end

-- === config: save / load / autoload ===
local sCfg = section(optScroll, "config")
do
	local HttpService = game:GetService("HttpService")
	local ROOT = "VisualMenu"
	local DIR = ROOT .. "/configs"
	local AUTO = ROOT .. "/autoload.txt"
	local fsOk = (writefile and readfile and isfile and isfolder and makefolder and listfiles) and true or false

	cfgReg.skip = true -- сами элементы управления конфигом в конфиг не попадают

	local function ensureDirs()
		pcall(function()
			if not isfolder(ROOT) then makefolder(ROOT) end
			if not isfolder(DIR) then makefolder(DIR) end
		end)
	end

	local function cleanName(s)
		local n = tostring(s or ""):gsub("[^%w_%-]", "")
		n = n:sub(1, 32)
		if n == "" then n = "default" end
		return n
	end

	local function saveConfig(name)
		ensureDirs()
		local data = HttpService:JSONEncode({ version = 1, values = cfgReg.snapshot() })
		writefile(DIR .. "/" .. name .. ".json", data)
	end

	local function loadConfig(name)
		local path = DIR .. "/" .. name .. ".json"
		if not isfile(path) then return false, "not found" end
		local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
		if not ok or type(data) ~= "table" or type(data.values) ~= "table" then
			return false, "bad file"
		end
		cfgReg.apply(data.values)
		return true
	end

	local function autoName()
		if not fsOk then return nil end
		local ok, c = pcall(function() return isfile(AUTO) and readfile(AUTO) or "" end)
		c = ok and tostring(c):gsub("%s+", "") or ""
		return c ~= "" and c or nil
	end

	local function listConfigs()
		local out = {}
		if not fsOk then return out end
		ensureDirs()
		local ok, files = pcall(listfiles, DIR)
		if ok and type(files) == "table" then
			for _, f in ipairs(files) do
				local n = tostring(f):match("([^/\\]+)%.json$")
				if n then out[#out + 1] = n end
			end
		end
		table.sort(out)
		return out
	end

	local statusLbl = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = DIM,
		Text = fsOk and "status: ready" or "status: file api not available",
	}, sCfg)
	local function status(t) statusLbl.Text = "status: " .. t end

	local nameBox = new("TextBox", {
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundColor3 = Color3.fromRGB(22, 22, 28),
		BorderSizePixel = 0,
		Font = FONT,
		TextSize = 12,
		TextColor3 = TXT,
		PlaceholderText = "config name",
		PlaceholderColor3 = DIM,
		Text = "default",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, sCfg)
	new("UIStroke", { Color = STROKE, Thickness = 1 }, nameBox)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, nameBox)

	local autoOn = autoName() ~= nil
	local selList = { "(none)" }
	local selector
	local function selected()
		local v = selector.get()
		return v ~= "(none)" and v or nil
	end

	local function writeAuto()
		if not fsOk then return end
		ensureDirs()
		local n = selected()
		if autoOn and n then
			pcall(writefile, AUTO, n)
			status("autoload: " .. n)
		else
			pcall(writefile, AUTO, "")
			status("autoload off")
		end
	end

	local function refreshList(keep)
		local names = listConfigs()
		table.clear(selList)
		if #names == 0 then
			selList[1] = "(none)"
		else
			for _, n in ipairs(names) do selList[#selList + 1] = n end
		end
		if keep then selector.set(keep, true) end
		selector.refresh()
	end

	selector = espMod.cycle(sCfg, "saved configs", selList, "(none)", function(v)
		if v ~= "(none)" then nameBox.Text = v end
		if autoOn then writeAuto() end
	end, nil, true)

	local initial = autoName()
	refreshList(initial)
	if selected() then nameBox.Text = selected() end

	button(sCfg, "save", function()
		if not fsOk then return status("file api not available") end
		local name = cleanName(nameBox.Text)
		local ok, err = pcall(saveConfig, name)
		if ok then
			refreshList(name)
			nameBox.Text = name
			status("saved: " .. name)
			if autoOn then writeAuto() end
		else
			status("save failed")
			warn("[visual] config save: " .. tostring(err))
		end
	end)
	button(sCfg, "load", function()
		if not fsOk then return status("file api not available") end
		local name = selected() or cleanName(nameBox.Text)
		local ok, err = loadConfig(name)
		status(ok and ("loaded: " .. name) or ("load failed: " .. tostring(err)))
	end)
	button(sCfg, "delete", function()
		local name = selected()
		if not (fsOk and name and delfile) then return status("nothing to delete") end
		pcall(delfile, DIR .. "/" .. name .. ".json")
		refreshList()
		status("deleted: " .. name)
		if autoOn then writeAuto() end
	end)
	button(sCfg, "refresh list", function()
		refreshList(selected())
		status("list refreshed")
	end)
	toggle(sCfg, "autoload selected config", autoOn, function(v)
		autoOn = v
		writeAuto()
	end)

	cfgReg.skip = false

	-- автозагрузка при старте (после того, как всё меню построено)
	if initial then
		task.delay(0.6, function()
			if ejected then return end
			local ok, err = loadConfig(initial)
			status(ok and ("autoloaded: " .. initial) or ("autoload failed: " .. tostring(err)))
		end)
	end
end

local sScript = section(optScroll, "script")
do
	local armed = false
	button(sScript, "eject script", function(b)
		if not armed then
			armed = true
			b.Text = "click again to confirm"
			b.TextColor3 = Color3.fromRGB(255, 120, 120)
			task.delay(2.5, function()
				if armed and b.Parent then
					armed = false
					b.Text = "eject script"
					b.TextColor3 = TXT
				end
			end)
			return
		end
		armed = false
		b.Text = "ejecting..."
		if env.__VisualMenuEject then env.__VisualMenuEject() end
	end)
end

-- переключение вкладок
local current
local function selectTab(name, instant)
	if current == name then return end
	local old = current
	current = name

	for i, n in ipairs(tabNames) do
		tw(tabButtons[n], 0.2, { TextColor3 = (n == name) and Color3.fromRGB(240, 240, 255) or DIM })
		if n == name then
			tw(line, instant and 0 or 0.3, { Position = UDim2.new((i - 1) / #tabNames, 0, 1, -2) })
		end
	end

	if old then
		local op = pages[old]
		tw(op, 0.12, { GroupTransparency = 1 }).Completed:Connect(function()
			if current ~= old then op.Visible = false end
		end)
	end

	local p = pages[name]
	p.Visible = true
	if instant then
		p.GroupTransparency = 0
	else
		p.GroupTransparency = 1
		task.delay(0.08, function()
			if current == name then tw(p, 0.25, { GroupTransparency = 0 }) end
		end)
	end
end

for i, n in ipairs(tabNames) do
	local b = new("TextButton", {
		Size = UDim2.new(1 / #tabNames, 0, 1, -2),
		Position = UDim2.new((i - 1) / #tabNames, 0, 0, 0),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 13,
		TextColor3 = DIM,
		Text = n,
		AutoButtonColor = false,
	}, tabBar)
	tabButtons[n] = b
	b.MouseButton1Click:Connect(function() selectTab(n) end)
end

-- открытие / закрытие (End) с анимацией
-- масштаб окна: помещается в экран (на телефоне чуть крупнее, если есть место)
local function fitScale()
	local vp = gui.AbsoluteSize
	local base = MOBILE and 1.1 or 1
	if vp.X <= 0 or vp.Y <= 0 then return base end
	return math.clamp(math.min(base, (vp.X - 16) / 380, (vp.Y - 16) / 330), 0.5, base)
end

local opened = false
local function setOpen(v)
	opened = v
	if v then
		win.Visible = true
		tw(win, 0.25, { GroupTransparency = 0 })
		tw(scale, 0.35, { Scale = fitScale() }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	else
		tw(win, 0.2, { GroupTransparency = 1 })
		tw(scale, 0.2, { Scale = 0.9 * fitScale() }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Connect(function()
			if not opened then win.Visible = false end
		end)
	end
end

bind(UIS.InputBegan, function(input, gpe)
	if gpe then return end
	if input.KeyCode == Enum.KeyCode.End then
		setOpen(not opened)
	end
end)

-- кнопка открытия меню для телефона / планшета (клавиши End там нет)
-- нажатие = открыть/закрыть, перетаскивание = переместить (позиция запоминается в конфиге)
do
	local btn = new("TextButton", {
		Name = "MenuButton",
		Size = UDim2.fromOffset(MOBILE and 64 or 54, MOBILE and 36 or 28),
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.new(0, 10, 0.5, 0),
		BackgroundColor3 = BG,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = FONT,
		TextSize = 13,
		TextColor3 = ACCENT,
		Text = "menu",
		Visible = UIS.TouchEnabled,
	}, gui)
	new("UIStroke", { Color = STROKE, Thickness = 1 }, btn)

	local custom -- Vector2 (доли экрана) или nil
	local pressing, moved, startInput, startAbs = false, false, nil, nil

	local function setAbs(x, y)
		local vp, sz = gui.AbsoluteSize, btn.AbsoluteSize
		x = math.clamp(x, 0, math.max(vp.X - sz.X, 0))
		y = math.clamp(y, 0, math.max(vp.Y - sz.Y, 0))
		custom = Vector2.new(x / math.max(vp.X, 1), y / math.max(vp.Y, 1))
		btn.Position = UDim2.fromScale(custom.X, custom.Y)
	end

	local function isPress(input)
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
	end

	btn.InputBegan:Connect(function(input)
		if not isPress(input) then return end
		pressing, moved = true, false
		startInput = input.Position
		startAbs = btn.AbsolutePosition
	end)
	bind(UIS.InputChanged, function(input)
		if not pressing then return end
		local t = input.UserInputType
		if t ~= Enum.UserInputType.MouseMovement and t ~= Enum.UserInputType.Touch then return end
		local d = input.Position - startInput
		if not moved and d.Magnitude > 8 then moved = true end
		if moved then setAbs(startAbs.X + d.X, startAbs.Y + d.Y) end
	end)
	bind(UIS.InputEnded, function(input)
		if not pressing or not isPress(input) then return end
		pressing = false
		if not moved then setOpen(not opened) end
	end)

	cfgReg.mobile = {
		btn = btn,
		getPos = function() return custom and string.format("%.4f,%.4f", custom.X, custom.Y) or "" end,
		setPos = function(str)
			local x, y = tostring(str or ""):match("^([%-%d%.]+),([%-%d%.]+)$")
			x, y = tonumber(x), tonumber(y)
			if x and y then
				custom = Vector2.new(math.clamp(x, 0, 1), math.clamp(y, 0, 1))
				btn.Position = UDim2.fromScale(custom.X, custom.Y)
			end
		end,
	}
end

-- крестик в заголовке окна (на сенсорных экранах)
if UIS.TouchEnabled then
	local closeBtn = new("TextButton", {
		Size = UDim2.fromOffset(30, 20),
		Position = UDim2.new(1, -30, 0, 0),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Font = FONT,
		TextSize = 14,
		TextColor3 = DIM,
		Text = "x",
	}, titleBar)
	closeBtn.MouseButton1Click:Connect(function() setOpen(false) end)
end

-- подгоняем масштаб окна под размер экрана при его изменении
bind(gui:GetPropertyChangedSignal("AbsoluteSize"), function()
	if opened then scale.Scale = fitScale() end
end)

-- перетаскивание окна
do
	local dragging, dragStart, startPos
	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = win.Position
		end
	end)
	bind(UIS.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			win.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + d.X,
				startPos.Y.Scale, startPos.Y.Offset + d.Y
			)
		end
	end)
	bind(UIS.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

selectTab("player", true)
setOpen(true)

-- полное отключение скрипта: возвращает всё как было и удаляет меню
local function ejectNow()
	if ejected then return end
	ejected = true
	for _, f in ipairs({ "headless", "legR", "legL", "hair", "face" }) do
		pcall(restore, f)
	end
	pcall(function() shaderConn:Disconnect() end)
	pcall(function() fovConn:Disconnect() end)
	pcall(setFovEnabled, false)
	pcall(disableShaders)
	pcall(trailMod.destroy)
	pcall(accMod.clear)
	pcall(function() espMod.fps.restoreAll() end)
	pcall(function() accMod.ghost.destroy() end)
	pcall(espMod.unload)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	conns = {}
	pcall(function() gui:Destroy() end)
	env.__VisualMenuGui = nil
	env.__VisualMenuCleanup = nil
	env.__VisualMenuEject = nil
end

env.__VisualMenuCleanup = ejectNow
env.__VisualMenuEject = function()
	setOpen(false)
	task.delay(0.35, ejectNow)
end
