if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local plr = Players.LocalPlayer
while not plr do
	task.wait(0.1)
	plr = Players.LocalPlayer
end

-- config utama
local LICENSE_KEY = "" -- isi key kalau mau langsung bypass, contoh: "VERON-W-XXXXXX-XXXX"
local LOGO_FILE = "veron_v.png"
local WORKSPACE_DIR = "VeronHub_SlayEgg"

local KEY_SALT = "CHIMERA_VERON_SAWIT_2026"
local KEY_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local DAY_SECONDS = 86400
local WEEK_SECONDS = 604800
local MONTH_SECONDS = 2592000 -- 30 hari
local LICENSE_FILE = WORKSPACE_DIR .. "/license.dat"
local USED_FILE = WORKSPACE_DIR .. "/used_keys.dat"

-- setelan Slay Steal an Egg
local TP_HOP_STUDS = 42     -- jarak tiap hop (42 stud / 0.10s = 420 stud/detik)
local TP_HOP_WAIT = 0.10    -- jeda antar hop agar stabil 420 stud/detik (tidak tergantung FPS)
local TP_HOP_RETRY = 2      -- ulang hop jika ditarik balik
local TP_HOP_TOLERANCE = 8  -- toleransi selisih posisi setelah hop
local AREA_STAGE_PAUSE = 0.6 -- jeda tiap sampai di satu area sebelum lanjut ke area berikutnya
local SLAY_RB_PAUSE_MIN = 2.0
local SLAY_RB_PAUSE_MAX = 3.0
local SLAY_HIT_WAIT = 0.16
local SLAY_POST_EGG_MIN = 0.08
local SLAY_POST_EGG_MAX = 0.15
local SLAY_STUCK_SEC = 5
local SLAY_RESPAWN_TIMEOUT = 4
local DIRECT_TP_DIST = 120 -- jarak > 120 stud dari base otomatis respawn + direct TP
local GLIDE_SPEED_MOUNT = 680 -- kecepatan glide saat memakai mount (stud/detik)
local GLIDE_SPEED_BASE = 620  -- kecepatan glide tanpa mount (stud/detik)
local BASE_Z_THRESHOLD = -15 -- Z > -15 dianggap masih di area base/SafeZone
local SHELL_RANGE = 40

-- daftar rarity pet
local RARITIES = {
	"Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Divine",
	"Cosmic", "Secret", "Celestial", "Impossible", "Abyssal", "Demonic", "Seraphic"
}

-- daftar area dari GameWorld.Zones (urut dari dekat ke jauh pada sumbu -Z)
local AREAS = {
	{id = "Meadow", z = -55.0},
	{id = "Sahara", z = -183.5},
	{id = "Frost", z = -348.5},
	{id = "Clouds", z = -566.5},
	{id = "Lake", z = -852.0},
	{id = "Coral", z = -1204.5},
	{id = "Volcanic", z = -1693.5},
	{id = "CherryBlossom", z = -2284.5},
	{id = "Space", z = -2875.5},
	{id = "Shroom", z = -3466.5},
	{id = "Paradise", z = -4057.5},
	{id = "Rift", z = -4803.0},
	{id = "Prismatic", z = -5823.0}
}

local pal = {
	backdrop = Color3.fromRGB(15, 11, 13),
	panel = Color3.fromRGB(22, 15, 18),
	row = Color3.fromRGB(28, 19, 23),
	rowHover = Color3.fromRGB(36, 24, 29),
	inputBg = Color3.fromRGB(13, 9, 11),
	border = Color3.fromRGB(58, 22, 30),
	accent = Color3.fromRGB(185, 28, 54),
	accentBright = Color3.fromRGB(224, 48, 78),
	offSw = Color3.fromRGB(46, 32, 38),
	text = Color3.fromRGB(242, 236, 238),
	muted = Color3.fromRGB(168, 146, 154),
	ok = Color3.fromRGB(95, 215, 135),
	err = Color3.fromRGB(235, 75, 95)
}

-- Langsung gunakan PlayerGui agar selalu tampil di Delta Mobile
local uiParent = plr:FindFirstChild("PlayerGui") or plr:WaitForChild("PlayerGui", 10)
if not uiParent then
	local okCore = pcall(function()
		local _ = CoreGui.Name
	end)
	if okCore then
		uiParent = CoreGui
	end
end
if not uiParent then return end

-- bersihin sisa ui lama kalau script di-re-execute
local rootsToClean = {uiParent}
pcall(function() table.insert(rootsToClean, CoreGui) end)
if type(gethui) == "function" then
	pcall(function() table.insert(rootsToClean, gethui()) end)
end

for _, root in ipairs(rootsToClean) do
	if root then
		pcall(function()
			for _, v in ipairs(root:GetChildren()) do
				if string.find(v.Name, "VeronSlayEgg") or string.find(v.Name, "VeronMountSawit") then
					v:Destroy()
				end
			end
		end)
	end
end

local logoAsset = ""
if LOGO_FILE ~= "" then
	if string.find(LOGO_FILE, "^rbxassetid://") then
		logoAsset = LOGO_FILE
	elseif type(getcustomasset) == "function" then
		local ok, res = pcall(getcustomasset, LOGO_FILE)
		if ok and type(res) == "string" then logoAsset = res end
	end
end

local function formatRemaining(sec)
	sec = math.max(0, math.floor(sec))
	local days = math.floor(sec / 86400)
	local hours = math.floor((sec % 86400) / 3600)
	local mins = math.floor((sec % 3600) / 60)
	if days > 0 then
		return string.format("%dd %dh", days, hours)
	elseif hours > 0 then
		return string.format("%dh %dm", hours, mins)
	else
		return string.format("%dm", math.max(1, mins))
	end
end

local function computeKeySig(tierCode, payload)
	local raw = KEY_SALT .. ":" .. tierCode .. ":" .. payload
	local sum = 0
	for i = 1, #raw do
		sum = (sum + string.byte(raw, i) * i) % 32768
	end
	local out = {}
	for i = 1, 4 do
		local idx = ((sum + i * 7) % #KEY_ALPHABET) + 1
		out[i] = string.sub(KEY_ALPHABET, idx, idx)
	end
	return table.concat(out)
end

local TIERS = {
	D = {plan = "PER DAY", badge = "1 DAY", seconds = DAY_SECONDS, msg = "Per Day license active (24h)"},
	W = {plan = "PER WEEK", badge = "7 DAYS", seconds = WEEK_SECONDS, msg = "Per Week license active (7d)"},
	M = {plan = "PER MONTH", badge = "1 MONTH", seconds = MONTH_SECONDS, msg = "Per Month license active (30d)"}
}

-- penyimpanan lokal
local function hasFs()
	return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
end

local function ensureDir()
	if type(makefolder) == "function" then
		pcall(makefolder, WORKSPACE_DIR)
	end
end

local function readText(path)
	if not hasFs() then return nil end
	local okE, exists = pcall(isfile, path)
	if not okE or not exists then return nil end
	local okR, raw = pcall(readfile, path)
	if okR and type(raw) == "string" then return raw end
	return nil
end

local function saveLicense(info)
	if not hasFs() or not info or not info.key then return end
	ensureDir()
	pcall(writefile, LICENSE_FILE, info.key .. "|" .. tostring(info.expiresAt or 0))
end

local function loadSavedLicense()
	local raw = readText(LICENSE_FILE)
	if not raw then return nil end
	local key, exp = string.match(raw, "^%s*([^|%s]+)|(%d+)%s*$")
	if not key then return nil end
	exp = tonumber(exp)
	return key, ((exp and exp > 0) and exp or nil)
end

local function clearSavedLicense()
	if type(delfile) == "function" and type(isfile) == "function" then
		pcall(function()
			if isfile(LICENSE_FILE) then delfile(LICENSE_FILE) end
		end)
	elseif hasFs() then
		pcall(writefile, LICENSE_FILE, "")
	end
end

local function isKeyUsed(k)
	local raw = readText(USED_FILE)
	if not raw then return false end
	for line in string.gmatch(raw, "[^\r\n]+") do
		if line == k then return true end
	end
	return false
end

local function markKeyUsed(k)
	if not hasFs() then return end
	ensureDir()
	local raw = readText(USED_FILE) or ""
	if raw ~= "" and string.sub(raw, -1) ~= "\n" then raw = raw .. "\n" end
	pcall(writefile, USED_FILE, raw .. k .. "\n")
end

local function validateLicense(rawKey, savedExpiry, fromSave)
	local k = string.upper(string.gsub(tostring(rawKey or ""), "%s+", ""))
	if k == "" then
		return false, nil, "Enter license key"
	end

	local tier, payload, sig = string.match(k, "^VERON%-([DWML])%-([A-Z0-9]+)%-([A-Z0-9]+)$")
	if not tier or #payload ~= 6 or #sig ~= 4 then
		return false, nil, "Invalid license key"
	end

	if computeKeySig(tier, payload) ~= sig then
		return false, nil, "Invalid license key"
	end

	local now = os.time()
	if tier == "L" then
		return true, {
			key = k,
			plan = "LIFETIME",
			badge = "LIFETIME",
			remainingText = "Unlimited",
			expiresAt = nil
		}, "Lifetime license active"
	end

	local t = TIERS[tier]
	if not t then
		return false, nil, "Invalid license key"
	end

	local exp
	if fromSave then
		if not savedExpiry then
			return false, nil, "Saved license invalid"
		end
		exp = math.min(savedExpiry, now + t.seconds)
		if exp <= now then
			return false, nil, "License expired, enter new key"
		end
	else
		if isKeyUsed(k) then
			return false, nil, "Key already used"
		end
		exp = now + t.seconds
	end

	return true, {
		key = k,
		plan = t.plan,
		badge = t.badge,
		remainingText = formatRemaining(exp - now),
		expiresAt = exp
	}, t.msg
end

local function round(inst, px)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = inst
	return c
end

local function stroke(inst, col, thick)
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = thick or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function makeVMark(parent, size, x, y, z, keepOriginalTint)
	local wrap = Instance.new("Frame")
	wrap.Position = UDim2.fromOffset(x, y)
	wrap.Size = UDim2.fromOffset(size, size)
	wrap.BackgroundTransparency = 1
	wrap.ZIndex = z or 8
	wrap.Parent = parent

	if logoAsset ~= "" then
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = logoAsset
		img.ImageColor3 = keepOriginalTint and Color3.new(1, 1, 1) or pal.accentBright
		img.ScaleType = Enum.ScaleType.Fit
		img.ZIndex = (z or 8) + 1
		img.Parent = wrap
	else
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Text = "V"
		lbl.Font = Enum.Font.GothamBlack
		lbl.TextSize = math.max(12, math.floor(size * 0.85))
		lbl.TextColor3 = pal.accentBright
		lbl.ZIndex = (z or 8) + 1
		lbl.Parent = wrap
	end
	return wrap
end

local function dragify(win, handle)
	local dragging = false
	local dragInput = nil
	local originPos = nil
	local originWindowPos = nil

	handle.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragInput = inp
			originPos = inp.Position
			originWindowPos = win.Position

			inp.Changed:Connect(function()
				if inp.UserInputState == Enum.UserInputState.End then
					dragging = false
					dragInput = nil
				end
			end)
		end
	end)

	UIS.InputChanged:Connect(function(inp)
		if dragging and (inp == dragInput or inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local d = inp.Position - originPos
			win.Position = UDim2.new(
				originWindowPos.X.Scale,
				originWindowPos.X.Offset + d.X,
				originWindowPos.Y.Scale,
				originWindowPos.Y.Offset + d.Y
			)
		end
	end)
end

local function getHrp()
	return plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
end

local function getHum()
	return plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
end

local function findCFrame(inst)
	if not inst then return nil end
	if inst:IsA("BasePart") then return inst.CFrame end
	if inst:IsA("Model") then
		if inst.PrimaryPart then return inst.PrimaryPart.CFrame end
		local ok, cf = pcall(inst.GetPivot, inst)
		if ok and cf then return cf end
		local part = inst:FindFirstChildWhichIsA("BasePart", true)
		if part then return part.CFrame end
	end
	return nil
end

local noclipTransit = false
local noclipConn = nil

local function applyCharNoclip(on)
	local ch = plr.Character
	if not ch then return end
	for _, p in ipairs(ch:GetDescendants()) do
		if p:IsA("BasePart") then
			if on then
				p.CanCollide = false
			elseif p.Name == "HumanoidRootPart" or p.Name == "Torso" or p.Name == "UpperTorso" or p.Name == "LowerTorso" or p.Name == "Head" then
				p.CanCollide = true
			end
		end
	end
end

local function setCharNoclip(on)
	noclipTransit = (on == true)
	if noclipTransit then
		if not noclipConn then
			noclipConn = RunService.Stepped:Connect(function()
				if noclipTransit then
					applyCharNoclip(true)
				end
			end)
		end
		applyCharNoclip(true)
	else
		applyCharNoclip(false)
	end
end

local tpPad = nil
local function setTpPad(pos)
	if not pos then
		if tpPad then
			pcall(function() tpPad:Destroy() end)
			tpPad = nil
		end
		return
	end
	if not tpPad or not tpPad.Parent then
		tpPad = Instance.new("Part")
		tpPad.Name = "VeronTpPad"
		tpPad.Size = Vector3.new(26, 1, 26)
		tpPad.Anchored = true
		tpPad.CanCollide = true
		tpPad.Transparency = 1
		tpPad.Parent = workspace
	end
	tpPad.CFrame = CFrame.new(pos.X, pos.Y - 3.5, pos.Z)
end

-- hop adaptif realtime (berhenti sementara di posisi saat ini jika tarikan balik, tanpa mengulang dari awal)
local function validTp(targetCf, shouldStopFn, onPauseFn, keepPad)
	local hrp = getHrp()
	if not hrp or not targetCf then
		if not keepPad then setTpPad(nil) end
		return false, false
	end
	if shouldStopFn and shouldStopFn() then
		if not keepPad then setTpPad(nil) end
		return false, false
	end

	local dest = Vector3.new(targetCf.Position.X, math.max(targetCf.Position.Y + 3, 4), targetCf.Position.Z)
	local curHop = TP_HOP_STUDS
	local cleanHops = 0
	local retries = 0
	local pauseCount = 0

	local function cleanupTp()
		if not keepPad then
			setTpPad(nil)
			setCharNoclip(false)
		end
	end

	while true do
		if shouldStopFn and shouldStopFn() then
			cleanupTp()
			return false, false
		end

		hrp = getHrp()
		if not hrp then
			setTpPad(nil)
			setCharNoclip(false)
			return false, false
		end

		local cur = hrp.Position
		local delta = dest - cur
		local dist = delta.Magnitude
		local isFinal = dist <= curHop
		local nextPos = isFinal and dest or (cur + delta.Unit * curHop)
		nextPos = Vector3.new(nextPos.X, math.max(nextPos.Y, 4), nextPos.Z)

		setCharNoclip(true)
		setTpPad(nextPos)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(nextPos)
		task.wait(TP_HOP_WAIT)

		hrp = getHrp()
		if not hrp then
			setTpPad(nil)
			setCharNoclip(false)
			return false, false
		end

		local diff = hrp.Position - nextPos
		local errDist = Vector3.new(diff.X, diff.Y * 0.5, diff.Z).Magnitude
		if errDist > TP_HOP_TOLERANCE then
			retries = retries + 1
			cleanHops = 0
			curHop = math.max(20, math.floor(curHop * 0.75))
			if retries > TP_HOP_RETRY then
				pauseCount = pauseCount + 1
				if pauseCount > 5 then
					cleanupTp()
					return false, true
				end
				local pauseSec = SLAY_RB_PAUSE_MIN + math.random() * (SLAY_RB_PAUSE_MAX - SLAY_RB_PAUSE_MIN)
				if onPauseFn then
					pcall(onPauseFn, pauseSec, hrp.Position)
				end
				local tPause = os.clock()
				while (os.clock() - tPause) < pauseSec do
					if shouldStopFn and shouldStopFn() then
						cleanupTp()
						return false, false
					end
					local curH = getHrp()
					if curH then setTpPad(curH.Position) end
					task.wait(0.1)
				end
				retries = 0
			else
				task.wait(0.05)
			end
		else
			retries = 0
			pauseCount = 0
			cleanHops = cleanHops + 1
			if cleanHops >= 4 and curHop < TP_HOP_STUDS then
				curHop = math.min(TP_HOP_STUDS, curHop + 4)
				cleanHops = 0
			end
			if isFinal then
				cleanupTp()
				return true, false
			end
		end
	end
end

-- helper khusus Slay Steal an Egg
local function getEggsFolder()
	local gw = workspace:FindFirstChild("GameWorld")
	local gg = gw and gw:FindFirstChild("GuardianGrove")
	return gg and gg:FindFirstChild("Eggs")
end

local function getGuardianGroveFolder()
	local gw = workspace:FindFirstChild("GameWorld")
	return gw and gw:FindFirstChild("GuardianGrove")
end

local function getSafeZoneCFrame()
	local gw = workspace:FindFirstChild("GameWorld")
	local sz = gw and (gw:FindFirstChild("SafeZone", true) or gw:FindFirstChild("Base", true))
	if sz then
		local cf = findCFrame(sz)
		if cf then return cf end
	end
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("SpawnLocation") then
			return obj.CFrame
		end
	end
	return CFrame.new(0, 10, 10)
end

local function getSwordShopSideCFrame()
	local gw = workspace:FindFirstChild("GameWorld")
	local stalls = gw and gw:FindFirstChild("Stalls")
	local gearStall = stalls and stalls:FindFirstChild("GearStall")
	if gearStall then
		local anchor = gearStall:FindFirstChild("PromptAnchor")
			or (gearStall:FindFirstChild("StudShop") and gearStall.StudShop:FindFirstChild("Pad"))
			or gearStall
		local cf = findCFrame(anchor)
		if cf then
			return CFrame.new(cf.Position + Vector3.new(6, 0, 0))
		end
	end
	return CFrame.new(-76.1, 4.0, 15.2)
end

local function getAreaBounds(areaId, fallbackZ)
	local gw = workspace:FindFirstChild("GameWorld")
	local zones = gw and gw:FindFirstChild("Zones")
	local zFolder = zones and zones:FindFirstChild(areaId)
	local floorPart = zFolder and zFolder:FindFirstChild("Floor")
	if floorPart and floorPart:IsA("BasePart") then
		return floorPart.Position, floorPart.Size
	end
	if floorPart then
		local cf = findCFrame(floorPart)
		if cf then
			return cf.Position, Vector3.new(260, 1, 180)
		end
	end
	return Vector3.new(0, 0, fallbackZ or -55), Vector3.new(260, 1, 180)
end

-- hitung waypoint adaptif berdasarkan lebar (Size.X) & panjang (Size.Z) area serta garis arah tujuan
local function getAreaCFrame(areaId, fallbackZ, fromPos, destPos)
	local center, size = getAreaBounds(areaId, fallbackZ)
	local halfX = math.max(0, size.X * 0.5 - 6)
	local halfZ = math.max(0, size.Z * 0.5 - 6)
	local topY = center.Y + (size.Y * 0.5) + 3

	local wx = center.X
	local wz = center.Z

	if fromPos and destPos then
		local dz = destPos.Z - fromPos.Z
		local t = 0.5
		if math.abs(dz) > 1 then
			t = math.clamp((center.Z - fromPos.Z) / dz, 0, 1)
		end
		local lineX = fromPos.X + (destPos.X - fromPos.X) * t
		wx = math.clamp(lineX, center.X - halfX, center.X + halfX)

		-- geser titik Z mengikuti arah gerak dalam batas lebar/panjang area (tidak kaku di tengah)
		local dirZ = (destPos.Z < fromPos.Z) and -1 or 1
		wz = math.clamp(center.Z + dirZ * (halfZ * 0.35), center.Z - halfZ, center.Z + halfZ)
	end

	return CFrame.new(wx, topY, wz)
end

-- teleport bertahap per area (Meadow -> ... -> Prismatic) dengan waypoint adaptif & realtime
local function stageTp(targetCf, shouldStopFn, onPauseFn, onStageFn)
	local hrp = getHrp()
	if not hrp or not targetCf then return false, false end
	if shouldStopFn and shouldStopFn() then return false, false end

	local curZ = hrp.Position.Z
	local destPos = targetCf.Position
	local destZ = destPos.Z
	local stages = {}

	if destZ < curZ then
		-- bergerak maju ke area lebih dalam (-Z): Meadow -> Prismatic
		for i = 1, #AREAS do
			local a = AREAS[i]
			local c, s = getAreaBounds(a.id, a.z)
			local halfZ = math.max(20, s.Z * 0.5 - 6)
			if c.Z < (curZ - halfZ) and c.Z > (destZ + halfZ) then
				table.insert(stages, a)
			end
		end
	elseif destZ > curZ then
		-- bergerak mundur ke arah base/SafeZone (+Z): Prismatic -> Meadow
		for i = #AREAS, 1, -1 do
			local a = AREAS[i]
			local c, s = getAreaBounds(a.id, a.z)
			local halfZ = math.max(20, s.Z * 0.5 - 6)
			if c.Z > (curZ + halfZ) and c.Z < (destZ - halfZ) then
				table.insert(stages, a)
			end
		end
	end

	for _, a in ipairs(stages) do
		if shouldStopFn and shouldStopFn() then
			return false, false
		end
		hrp = getHrp()
		if not hrp then
			return false, false
		end
		if onStageFn then
			pcall(onStageFn, a.id)
		end
		local areaCf = getAreaCFrame(a.id, a.z, hrp.Position, destPos)
		local okStage, hitRb = validTp(areaCf, shouldStopFn, onPauseFn, true)
		if hitRb then
			setTpPad(nil)
			setCharNoclip(false)
			return false, true
		end
		if not okStage then
			setTpPad(nil)
			return false, false
		end

		-- jeda sebentar setelah sampai di area sebelum lanjut ke area berikutnya (jaga pijakan agar tidak jatuh saat map streaming)
		local tWait = os.clock()
		while (os.clock() - tWait) < AREA_STAGE_PAUSE do
			if shouldStopFn and shouldStopFn() then
				setTpPad(nil)
				setCharNoclip(false)
				return false, false
			end
			local curH = getHrp()
			if curH then
				setTpPad(curH.Position)
				curH.AssemblyLinearVelocity = Vector3.zero
			end
			task.wait(0.1)
		end
	end

	local okFinal, rbFinal = validTp(targetCf, shouldStopFn, onPauseFn, false)
	setTpPad(nil)
	setCharNoclip(false)
	return okFinal, rbFinal
end

local function directTpAfterRespawn(targetCf, shouldStopFn, holdSec)
	local hrp = getHrp()
	if not hrp or not targetCf then
		setTpPad(nil)
		setCharNoclip(false)
		return false
	end
	if shouldStopFn and shouldStopFn() then
		setTpPad(nil)
		setCharNoclip(false)
		return false
	end

	local dest = Vector3.new(targetCf.Position.X, math.max(targetCf.Position.Y + 3, 4), targetCf.Position.Z)
	setCharNoclip(true)
	setTpPad(dest)

	local holdDur = tonumber(holdSec) or 0.22
	local tHold = os.clock()
	while (os.clock() - tHold) < holdDur do
		if shouldStopFn and shouldStopFn() then
			setTpPad(nil)
			setCharNoclip(false)
			return false
		end
		hrp = getHrp()
		if not hrp then
			setTpPad(nil)
			setCharNoclip(false)
			return false
		end
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(dest)
		setTpPad(dest)
		RunService.Heartbeat:Wait()
	end

	setTpPad(nil)
	setCharNoclip(false)
	hrp = getHrp()
	if not hrp then return false end
	local diff = hrp.Position - dest
	local errDist = Vector3.new(diff.X, diff.Y * 0.5, diff.Z).Magnitude
	return errDist <= 35
end

local function isMountActive()
	local hum = getHum()
	if hum and hum.SeatPart then
		return true
	end
	local ch = plr.Character
	if ch then
		if ch:GetAttribute("Mounted") == true or ch:GetAttribute("IsMounted") == true or ch:GetAttribute("Mount") ~= nil then
			return true
		end
	end
	local pg = plr:FindFirstChild("PlayerGui")
	local mb = pg and pg:FindFirstChild("MountButton")
	if mb then
		local offHolder = mb:FindFirstChild("OffHolder")
		local dragonFly = offHolder and offHolder:FindFirstChild("DragonFly")
		if dragonFly and dragonFly:IsA("GuiObject") and dragonFly.Visible then
			return true
		end
		local holder = mb:FindFirstChild("Holder")
		local rideBtn = holder and holder:FindFirstChild("Ride")
		local lbl = rideBtn and rideBtn:FindFirstChild("Label")
		if lbl and lbl:IsA("TextLabel") then
			local txt = string.lower(tostring(lbl.Text or ""))
			if string.find(txt, "dismount", 1, true) or string.find(txt, "unmount", 1, true) or string.find(txt, "off", 1, true) then
				return true
			end
		end
	end
	return false
end

local function ensureMountActive()
	if isMountActive() then return true end
	local pg = plr:FindFirstChild("PlayerGui")
	local mb = pg and pg:FindFirstChild("MountButton")
	local holder = mb and mb:FindFirstChild("Holder")
	local rideBtn = holder and holder:FindFirstChild("Ride")
	if rideBtn and rideBtn:IsA("GuiButton") and rideBtn.Visible then
		if type(firesignal) == "function" then
			pcall(firesignal, rideBtn.MouseButton1Click)
			pcall(firesignal, rideBtn.Activated)
			task.wait(0.05)
			if isMountActive() then return true end
		end
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local mountRemote = remotes and remotes:FindFirstChild("Mounts")
	if mountRemote and mountRemote:IsA("RemoteEvent") then
		pcall(function() mountRemote:FireServer("Mount") end)
		task.wait(0.05)
		if isMountActive() then return true end
		pcall(function() mountRemote:FireServer() end)
		task.wait(0.04)
	end
	return isMountActive()
end

local function glideTp(targetOrFn, shouldStopFn, speedStuds)
	local hrp = getHrp()
	local initCf = (type(targetOrFn) == "function") and targetOrFn() or targetOrFn
	if not hrp or not initCf then
		setTpPad(nil)
		setCharNoclip(false)
		return false, false
	end
	if shouldStopFn and shouldStopFn() then
		setTpPad(nil)
		setCharNoclip(false)
		return false, false
	end

	local speed = tonumber(speedStuds) or (isMountActive() and GLIDE_SPEED_MOUNT or GLIDE_SPEED_BASE)
	local curPos = hrp.Position
	local rbStrikes = 0

	setCharNoclip(true)
	setTpPad(curPos)

	while true do
		if shouldStopFn and shouldStopFn() then
			setTpPad(nil)
			setCharNoclip(false)
			return false, false
		end

		local dt = RunService.Heartbeat:Wait()
		dt = math.clamp(dt, 0.005, 0.05)

		hrp = getHrp()
		if not hrp then
			setTpPad(nil)
			setCharNoclip(false)
			return false, false
		end

		local liveCf = (type(targetOrFn) == "function") and targetOrFn() or targetOrFn
		if not liveCf then
			setTpPad(nil)
			setCharNoclip(false)
			return false, false
		end
		local dest = Vector3.new(liveCf.Position.X, math.max(liveCf.Position.Y + 3, 4), liveCf.Position.Z)

		-- deteksi jika server menarik balik posisi secara signifikan
		if (hrp.Position - curPos).Magnitude > 34 then
			rbStrikes = rbStrikes + 1
			curPos = hrp.Position
			if rbStrikes >= 3 then
				setTpPad(nil)
				setCharNoclip(false)
				return false, true
			end
		else
			rbStrikes = 0
		end

		local delta = dest - curPos
		local dist = delta.Magnitude
		local stepDist = speed * dt

		if dist <= stepDist or dist <= 6 then
			curPos = dest
			setTpPad(curPos)
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			hrp.CFrame = CFrame.new(curPos)
			RunService.Heartbeat:Wait()
			setTpPad(nil)
			setCharNoclip(false)
			local hEnd = getHrp()
			if not hEnd then return false, false end
			local diff = hEnd.Position - dest
			local errDist = Vector3.new(diff.X, diff.Y * 0.5, diff.Z).Magnitude
			return errDist <= 35, errDist > 35
		end

		curPos = curPos + delta.Unit * stepDist
		curPos = Vector3.new(curPos.X, math.max(curPos.Y, 4), curPos.Z)
		setTpPad(curPos)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(curPos)
	end
end

local function autoRespawn(shouldStopFn)
	local oldChar = plr.Character
	local hum = getHum()
	if hum and hum.Health > 0 then
		pcall(function() hum.Health = 0 end)
	end
	local t0 = os.clock()
	while (os.clock() - t0) < SLAY_RESPAWN_TIMEOUT do
		if shouldStopFn and shouldStopFn() then return false end
		local ch = plr.Character
		local nh = getHum()
		local nr = getHrp()
		if ch and ch ~= oldChar and nh and nr and nh.Health > 0 then
			return true
		end
		RunService.Heartbeat:Wait()
	end
	return getHrp() ~= nil
end

local visualDecoy = nil
local visualCamAnchor = nil
local visualMaskConn = nil

local function stopVisualRespawnMask()
	if visualMaskConn then
		pcall(function() visualMaskConn:Disconnect() end)
		visualMaskConn = nil
	end
	if visualDecoy then
		pcall(function() visualDecoy:Destroy() end)
		visualDecoy = nil
	end
	if visualCamAnchor then
		pcall(function() visualCamAnchor:Destroy() end)
		visualCamAnchor = nil
	end
	local ch = plr.Character
	if ch then
		for _, d in ipairs(ch:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then
				pcall(function() d.LocalTransparencyModifier = 0 end)
			end
		end
	end
	local cam = workspace.CurrentCamera
	local hum = getHum()
	if cam and hum then
		pcall(function()
			cam.CameraType = Enum.CameraType.Custom
			cam.CameraSubject = hum
		end)
	end
end

local function startVisualRespawnMask()
	stopVisualRespawnMask()
	local ch = plr.Character
	local hrp = getHrp()
	local cam = workspace.CurrentCamera
	if not ch or not hrp or not cam then return end

	local anchor = Instance.new("Part")
	anchor.Name = "VeronCamAnchor"
	anchor.Size = Vector3.new(2, 2, 1)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.Transparency = 1
	anchor.CFrame = hrp.CFrame
	anchor.Parent = workspace
	visualCamAnchor = anchor

	local prevArch = ch.Archivable
	ch.Archivable = true
	local okClone, cloned = pcall(function() return ch:Clone() end)
	ch.Archivable = prevArch

	local camTarget = anchor
	if okClone and cloned then
		cloned.Name = "VeronVisualDecoy"
		for _, d in ipairs(cloned:GetDescendants()) do
			if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
			elseif d:IsA("Humanoid") then
				d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
		end
		cloned.Parent = workspace
		visualDecoy = cloned
		local dHum = cloned:FindFirstChildOfClass("Humanoid")
		if dHum then camTarget = dHum end
	end

	local function hideRealChar(c)
		if not c then return end
		for _, d in ipairs(c:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then
				pcall(function() d.LocalTransparencyModifier = 1 end)
			elseif d:IsA("Sound") then
				pcall(function() d.Volume = 0 end)
			end
		end
	end

	hideRealChar(ch)
	visualMaskConn = RunService.RenderStepped:Connect(function()
		local curCam = workspace.CurrentCamera
		if curCam and camTarget and camTarget.Parent then
			pcall(function()
				curCam.CameraType = Enum.CameraType.Custom
				curCam.CameraSubject = camTarget
			end)
		end
		if plr.Character then
			hideRealChar(plr.Character)
		end
	end)
end

local function respawnDirectTp(targetCf, shouldStopFn, onStatusFn, maskVisual, holdSec)
	if not targetCf then return false end
	if shouldStopFn and shouldStopFn() then return false end
	if onStatusFn then pcall(onStatusFn, maskVisual and "Syncing..." or "Respawning...") end
	if maskVisual then
		local humNow = getHum()
		if humNow and humNow.Health > 0 then
			pcall(function() humNow.Health = 0 end)
		end
		task.spawn(startVisualRespawnMask)
	end
	local okSpawn = autoRespawn(shouldStopFn)
	if not okSpawn then
		if maskVisual then stopVisualRespawnMask() end
		return false
	end
	if shouldStopFn and shouldStopFn() then
		if maskVisual then stopVisualRespawnMask() end
		return false
	end
	if onStatusFn then pcall(onStatusFn, "Direct TP -> tujuan...") end
	local okTp = directTpAfterRespawn(targetCf, shouldStopFn, holdSec)
	if maskVisual then
		stopVisualRespawnMask()
	end
	return okTp
end

local function isPickUpPrompt(prompt)
	if not prompt or not prompt:IsA("ProximityPrompt") then return false end
	local eggPromptAttr = prompt:GetAttribute("EggPrompt")
	if eggPromptAttr ~= nil then
		return tostring(eggPromptAttr) == "PickUp"
	end
	local actTxt = string.lower(tostring(prompt.ActionText or ""))
	if string.find(actTxt, "hatch", 1, true)
		or string.find(actTxt, "skip", 1, true)
		or string.find(actTxt, "grow", 1, true)
		or string.find(actTxt, "menu", 1, true)
		or string.find(actTxt, "buy", 1, true)
		or string.find(actTxt, "sell", 1, true)
		or string.find(actTxt, "equip", 1, true)
		or string.find(actTxt, "open", 1, true) then
		return false
	end
	return string.find(actTxt, "pick", 1, true) ~= nil
		or string.find(actTxt, "hold", 1, true) ~= nil
		or string.find(actTxt, "steal", 1, true) ~= nil
		or string.find(actTxt, "grab", 1, true) ~= nil
end

local function triggerPrompt(prompt)
	if not prompt or not prompt.Parent then return false end
	if type(fireproximityprompt) == "function" then
		local ok = pcall(fireproximityprompt, prompt)
		if ok then return true end
	end
	pcall(function()
		prompt:InputHoldBegin()
		task.wait((prompt.HoldDuration or 0) + 0.08)
		prompt:InputHoldEnd()
	end)
	return true
end

local function resolveZoneFromZ(zPos)
	local bestId = AREAS[1].id
	local bestDist = math.huge
	for _, a in ipairs(AREAS) do
		local d = math.abs(zPos - a.z)
		if d < bestDist then
			bestDist = d
			bestId = a.id
		end
	end
	return bestId
end

local function getEggInfo(eggModel)
	local info = {
		name = eggModel.Name,
		rarity = "",
		income = 0,
		hp = nil,
		zone = ""
	}

	local function scanAttrs(inst)
		if not inst then return end
		for k, v in pairs(inst:GetAttributes()) do
			local lk = string.lower(k)
			if lk == "rarity" or lk == "tier" then
				if type(v) == "string" and v ~= "" then info.rarity = v end
			elseif lk == "zoneid" or lk == "zone" or lk == "area" then
				if type(v) == "string" and v ~= "" then info.zone = v end
			elseif lk == "eggpower" or lk == "power" or lk == "income" or lk == "value" or lk == "cps" then
				local n = tonumber(v)
				if n and n > info.income then info.income = n end
			elseif lk == "hp" or lk == "health" then
				local n = tonumber(v)
				if n then info.hp = n end
			elseif lk == "eggtype" or lk == "petid" or lk == "species" then
				if type(v) == "string" and v ~= "" then
					info.name = info.name .. " " .. v
				end
			end
		end
	end

	scanAttrs(eggModel)
	for _, desc in ipairs(eggModel:GetDescendants()) do
		if desc:IsA("TextLabel") then
			local txt = tostring(desc.Text or "")
			if desc.Name == "Rarity" and txt ~= "" then
				info.rarity = txt
			elseif string.find(string.lower(desc.Name), "income") or string.find(txt, "/s", 1, true) then
				local clean = string.gsub(txt, "[^%d%.]", "")
				local n = tonumber(clean)
				if n and n > info.income then info.income = n end
			elseif txt ~= "" and string.len(txt) < 40 then
				info.name = info.name .. " " .. txt
			end
		end
		scanAttrs(desc)
	end

	if info.zone == "" then
		local cf = findCFrame(eggModel)
		if cf then
			info.zone = resolveZoneFromZ(cf.Position.Z)
		end
	end

	return info
end

local function eggAlive(e)
	if not e or not e.Parent then return false end
	if e:GetAttribute("EggType") == nil then return false end
	if (tonumber(e:GetAttribute("HP")) or 0) <= 0 then return false end
	return e:GetAttribute("State") ~= "Empty"
end

local function getWeapon()
	local ch = plr.Character
	if ch then
		local t = ch:FindFirstChildOfClass("Tool")
		if t then return t end
	end
	local bp = plr:FindFirstChild("Backpack")
	return bp and bp:FindFirstChildOfClass("Tool")
end

local function openHub(licenseInfo)
	local sg = Instance.new("ScreenGui")
	sg.Name = "VeronSlayEggHub"
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 9999
	sg.Parent = uiParent

	local win = Instance.new("Frame")
	win.Size = UDim2.fromOffset(396, 286)
	win.Position = UDim2.new(0.5, -198, 0.5, -143)
	win.BackgroundColor3 = pal.backdrop
	win.BorderSizePixel = 0
	win.Parent = sg
	round(win, 10)
	stroke(win, pal.border, 1.2)

	local topAccent = Instance.new("Frame")
	topAccent.Size = UDim2.new(0, 3, 1, 0)
	topAccent.BackgroundColor3 = pal.accentBright
	topAccent.BorderSizePixel = 0
	topAccent.ZIndex = 6
	topAccent.Parent = win
	round(topAccent, 2)

	local header = Instance.new("Frame")
	header.Position = UDim2.fromOffset(10, 6)
	header.Size = UDim2.new(1, -18, 0, 34)
	header.BackgroundTransparency = 1
	header.ZIndex = 7
	header.Parent = win
	dragify(win, header)

	makeVMark(header, 24, 0, 5, 8, true)

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Position = UDim2.fromOffset(30, 1)
	titleLbl.Size = UDim2.new(1, -150, 0, 17)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Text = "Veron Hub • Slay Steal an Egg"
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 12.5
	titleLbl.TextColor3 = pal.text
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.ZIndex = 8
	titleLbl.Parent = header

	local subLbl = Instance.new("TextLabel")
	subLbl.Position = UDim2.fromOffset(30, 18)
	subLbl.Size = UDim2.new(1, -150, 0, 14)
	subLbl.BackgroundTransparency = 1
	subLbl.Text = (licenseInfo.plan or "ACTIVE") .. " • " .. (licenseInfo.remainingText or "")
	subLbl.Font = Enum.Font.GothamMedium
	subLbl.TextSize = 9.5
	subLbl.TextColor3 = pal.muted
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.ZIndex = 8
	subLbl.Parent = header

	local minBtn = Instance.new("TextButton")
	minBtn.AnchorPoint = Vector2.new(1, 0.5)
	minBtn.Position = UDim2.new(1, -28, 0.5, 0)
	minBtn.Size = UDim2.fromOffset(24, 24)
	minBtn.BackgroundColor3 = pal.row
	minBtn.BorderSizePixel = 0
	minBtn.Text = "-"
	minBtn.Font = Enum.Font.GothamBold
	minBtn.TextSize = 14
	minBtn.TextColor3 = pal.muted
	minBtn.ZIndex = 9
	minBtn.Parent = header
	round(minBtn, 6)
	stroke(minBtn, pal.border, 1)

	local closeBtn = Instance.new("TextButton")
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, 0, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(24, 24)
	closeBtn.BackgroundColor3 = pal.row
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "×"
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 13
	closeBtn.TextColor3 = pal.muted
	closeBtn.ZIndex = 9
	closeBtn.Parent = header
	round(closeBtn, 6)
	stroke(closeBtn, pal.border, 1)

	-- tombol mini saat di-minimize
	local miniBtn = Instance.new("TextButton")
	miniBtn.Size = UDim2.fromOffset(44, 44)
	miniBtn.Position = UDim2.new(0, 16, 0.5, -22)
	miniBtn.BackgroundColor3 = pal.backdrop
	miniBtn.BorderSizePixel = 0
	miniBtn.Text = ""
	miniBtn.Visible = false
	miniBtn.ZIndex = 20
	miniBtn.Parent = sg
	round(miniBtn, 10)
	stroke(miniBtn, pal.accentBright, 1.4)
	makeVMark(miniBtn, 26, 9, 9, 21, true)
	dragify(miniBtn, miniBtn)

	minBtn.MouseButton1Click:Connect(function()
		win.Visible = false
		miniBtn.Visible = true
	end)
	miniBtn.MouseButton1Click:Connect(function()
		miniBtn.Visible = false
		win.Visible = true
	end)

	local body = Instance.new("Frame")
	body.Position = UDim2.fromOffset(10, 44)
	body.Size = UDim2.new(1, -20, 1, -72)
	body.BackgroundTransparency = 1
	body.ZIndex = 6
	body.Parent = win

	local sidebar = Instance.new("Frame")
	sidebar.Size = UDim2.new(0, 88, 1, 0)
	sidebar.BackgroundColor3 = pal.panel
	sidebar.BorderSizePixel = 0
	sidebar.ZIndex = 7
	sidebar.Parent = body
	round(sidebar, 8)
	stroke(sidebar, pal.border, 1)

	local sideLay = Instance.new("UIListLayout")
	sideLay.Padding = UDim.new(0, 5)
	sideLay.Parent = sidebar

	local sidePad = Instance.new("UIPadding")
	sidePad.PaddingTop = UDim.new(0, 6)
	sidePad.PaddingLeft = UDim.new(0, 6)
	sidePad.PaddingRight = UDim.new(0, 6)
	sidePad.Parent = sidebar

	local contentPanel = Instance.new("Frame")
	contentPanel.Position = UDim2.fromOffset(94, 0)
	contentPanel.Size = UDim2.new(1, -94, 1, 0)
	contentPanel.BackgroundColor3 = pal.panel
	contentPanel.BorderSizePixel = 0
	contentPanel.ZIndex = 7
	contentPanel.Parent = body
	round(contentPanel, 8)
	stroke(contentPanel, pal.border, 1)

	local statusBar = Instance.new("Frame")
	statusBar.Position = UDim2.new(0, 10, 1, -24)
	statusBar.Size = UDim2.new(1, -20, 0, 18)
	statusBar.BackgroundTransparency = 1
	statusBar.ZIndex = 7
	statusBar.Parent = win

	local statusLbl = Instance.new("TextLabel")
	statusLbl.Size = UDim2.fromScale(1, 1)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Text = "Ready • Respawn Direct TP"
	statusLbl.Font = Enum.Font.GothamMedium
	statusLbl.TextSize = 10
	statusLbl.TextColor3 = pal.muted
	statusLbl.TextXAlignment = Enum.TextXAlignment.Left
	statusLbl.ZIndex = 8
	statusLbl.Parent = statusBar

	local pages = {}
	local navItems = {}

	local function makeCategory(label, idx, useScroll)
		local navBtn = Instance.new("TextButton")
		navBtn.Size = UDim2.new(1, 0, 0, 32)
		navBtn.BackgroundColor3 = pal.row
		navBtn.BorderSizePixel = 0
		navBtn.Text = ""
		navBtn.ZIndex = 8
		navBtn.Parent = sidebar
		round(navBtn, 7)
		local st = stroke(navBtn, pal.border, 1)

		local activeBar = Instance.new("Frame")
		activeBar.Position = UDim2.fromOffset(4, 6)
		activeBar.Size = UDim2.fromOffset(3, 20)
		activeBar.BackgroundColor3 = pal.accentBright
		activeBar.BorderSizePixel = 0
		activeBar.Visible = false
		activeBar.ZIndex = 9
		activeBar.Parent = navBtn
		round(activeBar, 2)

		local txt = Instance.new("TextLabel")
		txt.Position = UDim2.fromOffset(11, 0)
		txt.Size = UDim2.new(1, -14, 1, 0)
		txt.BackgroundTransparency = 1
		txt.Text = label
		txt.Font = Enum.Font.GothamBold
		txt.TextSize = 11
		txt.TextColor3 = pal.muted
		txt.TextXAlignment = Enum.TextXAlignment.Left
		txt.ZIndex = 9
		txt.Parent = navBtn

		local page
		if useScroll then
			page = Instance.new("ScrollingFrame")
			page.ScrollBarThickness = 3
			page.ScrollBarImageColor3 = pal.accent
			page.CanvasSize = UDim2.fromOffset(0, 0)
			local lay = Instance.new("UIListLayout")
			lay.Padding = UDim.new(0, 5)
			lay.Parent = page
			lay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
				page.CanvasSize = UDim2.fromOffset(0, lay.AbsoluteContentSize.Y + 6)
			end)
		else
			page = Instance.new("Frame")
		end

		page.Name = "Page_" .. idx
		page.Position = UDim2.fromOffset(6, 6)
		page.Size = UDim2.new(1, -12, 1, -12)
		page.BackgroundTransparency = 1
		page.Visible = false
		page.ZIndex = 7
		page.Parent = contentPanel

		pages[idx] = page
		navItems[idx] = {
			btn = navBtn,
			stroke = st,
			bar = activeBar,
			txt = txt,
			label = label
		}
		return page
	end

	local slayPage = makeCategory("Slay", 1, true)
	local filterPage = makeCategory("Filter", 2, false)
	local sellPage = makeCategory("Sell", 3, false)

	local function selectCategory(idx)
		for i, p in ipairs(pages) do
			p.Visible = (i == idx)
			local item = navItems[i]
			local active = (i == idx)
			item.bar.Visible = active
			item.btn.BackgroundColor3 = active and pal.rowHover or pal.row
			item.stroke.Color = active and pal.accent or pal.border
			item.txt.TextColor3 = active and pal.text or pal.muted
		end
		statusLbl.Text = navItems[idx].label .. " Features"
	end

	for i, item in ipairs(navItems) do
		item.btn.MouseButton1Click:Connect(function()
			selectCategory(i)
		end)
	end

	-- state fitur & filter
	local act = {
		autoSteal = false,
		autoBreak = false,
		shellMagnet = false,
		autoSell = false
	}
	local sellSession = 0

	local selectedAreas = {}
	for _, a in ipairs(AREAS) do
		selectedAreas[a.id] = false
	end

	local selectedRarities = {}
	for _, r in ipairs(RARITIES) do
		selectedRarities[r] = false
	end

	local filterState = {
		minIncome = 0,
		petName = ""
	}

	local sellSelectedRarities = {}
	for _, r in ipairs(RARITIES) do
		sellSelectedRarities[r] = false
	end
	local sellFilterState = {
		maxIncome = 0,
		petName = ""
	}
	local sellSelectedUids = {}
	local scannedInvPets = {}

	local stealBusy = false
	local rubberbandPausedUntil = 0
	local breakSession = 0
	local areaTpToken = 0

	local function makeItemCard(parentPage, labelText)
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, 0, 0, 32)
		card.BackgroundColor3 = pal.row
		card.BorderSizePixel = 0
		card.ZIndex = 8
		card.Parent = parentPage
		round(card, 7)
		local st = stroke(card, pal.border, 1)

		local lbl = Instance.new("TextLabel")
		lbl.Position = UDim2.fromOffset(10, 0)
		lbl.Size = UDim2.new(1, -86, 1, 0)
		lbl.BackgroundTransparency = 1
		lbl.Text = labelText
		lbl.Font = Enum.Font.GothamMedium
		lbl.TextSize = 11
		lbl.TextColor3 = pal.text
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 9
		lbl.Parent = card
		return card, st, lbl
	end

	local function addToggle(parentPage, labelText, key, cb)
		local card, cStroke = makeItemCard(parentPage, labelText)
		local sw = Instance.new("TextButton")
		sw.AnchorPoint = Vector2.new(1, 0.5)
		sw.Position = UDim2.new(1, -6, 0.5, 0)
		sw.Size = UDim2.fromOffset(48, 20)
		sw.BackgroundColor3 = pal.offSw
		sw.BorderSizePixel = 0
		sw.Text = ""
		sw.ZIndex = 9
		sw.Parent = card
		round(sw, 99)
		local swStroke = stroke(sw, pal.border, 1)

		local knob = Instance.new("Frame")
		knob.AnchorPoint = Vector2.new(0, 0.5)
		knob.Position = UDim2.fromOffset(3, 10)
		knob.Size = UDim2.fromOffset(14, 14)
		knob.BackgroundColor3 = pal.muted
		knob.BorderSizePixel = 0
		knob.ZIndex = 10
		knob.Parent = sw
		round(knob, 99)

		local tag = Instance.new("TextLabel")
		tag.Position = UDim2.fromOffset(19, 0)
		tag.Size = UDim2.new(1, -21, 1, 0)
		tag.BackgroundTransparency = 1
		tag.Text = "OFF"
		tag.Font = Enum.Font.GothamBold
		tag.TextSize = 9
		tag.TextColor3 = pal.muted
		tag.ZIndex = 10
		tag.Parent = sw

		local function setVisual(on)
			if on then
				sw.BackgroundColor3 = pal.accent
				swStroke.Color = pal.accentBright
				cStroke.Color = pal.accent
				knob.Position = UDim2.new(1, -17, 0.5, 0)
				knob.BackgroundColor3 = Color3.new(1, 1, 1)
				tag.Position = UDim2.fromOffset(4, 0)
				tag.Text = "ON"
				tag.TextColor3 = Color3.new(1, 1, 1)
			else
				sw.BackgroundColor3 = pal.offSw
				swStroke.Color = pal.border
				cStroke.Color = pal.border
				knob.Position = UDim2.fromOffset(3, 10)
				knob.BackgroundColor3 = pal.muted
				tag.Position = UDim2.fromOffset(19, 0)
				tag.Text = "OFF"
				tag.TextColor3 = pal.muted
			end
		end

		sw.MouseButton1Click:Connect(function()
			act[key] = not act[key]
			setVisual(act[key])
			if cb then cb(act[key]) end
		end)

		return setVisual
	end

	local function addInfoRow(parentPage, leftText, rightText)
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, 0, 0, 28)
		card.BackgroundColor3 = pal.inputBg
		card.BorderSizePixel = 0
		card.ZIndex = 8
		card.Parent = parentPage
		round(card, 7)
		stroke(card, pal.border, 1)

		local l = Instance.new("TextLabel")
		l.Position = UDim2.fromOffset(10, 0)
		l.Size = UDim2.new(0.55, -10, 1, 0)
		l.BackgroundTransparency = 1
		l.Text = leftText
		l.Font = Enum.Font.GothamMedium
		l.TextSize = 10
		l.TextColor3 = pal.muted
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.ZIndex = 9
		l.Parent = card

		local r = Instance.new("TextLabel")
		r.Position = UDim2.new(0.55, 0, 0, 0)
		r.Size = UDim2.new(0.45, -10, 1, 0)
		r.BackgroundTransparency = 1
		r.Text = rightText
		r.Font = Enum.Font.GothamBold
		r.TextSize = 10
		r.TextColor3 = pal.accentBright
		r.TextXAlignment = Enum.TextXAlignment.Right
		r.ZIndex = 9
		r.Parent = card
		return r
	end

	-- helper cek filter area & pet
	local function anyAreaChecked()
		for _, v in pairs(selectedAreas) do
			if v then return true end
		end
		return false
	end

	local function anyRarityChecked()
		for _, v in pairs(selectedRarities) do
			if v then return true end
		end
		return false
	end

	local function areaAllowed(zoneName)
		if not anyAreaChecked() then
			return true
		end
		return selectedAreas[tostring(zoneName or "")] == true
	end

	local function petMatchesFilter(info)
		local hasRarity = anyRarityChecked()
		local hasIncome = (filterState.minIncome > 0)
		local hasName = (filterState.petName ~= "")

		if not hasRarity and not hasIncome and not hasName then
			return true
		end

		if hasRarity and info.rarity ~= "" then
			for r, on in pairs(selectedRarities) do
				if on and string.lower(info.rarity) == string.lower(r) then
					return true
				end
			end
		end

		if hasIncome and info.income >= filterState.minIncome then
			return true
		end

		if hasName and string.find(string.lower(info.name), string.lower(filterState.petName), 1, true) then
			return true
		end

		return false
	end

	local function targetAllowed(eggModel)
		local info = getEggInfo(eggModel)
		if not areaAllowed(info.zone) then
			return false, info
		end
		return petMatchesFilter(info), info
	end

	-- jeda rubberband (2-3 detik, toggle UI tetap menyala)
	local function triggerRubberbandPause(reasonText)
		local pauseSec = SLAY_RB_PAUSE_MIN + math.random() * (SLAY_RB_PAUSE_MAX - SLAY_RB_PAUSE_MIN)
		rubberbandPausedUntil = os.clock() + pauseSec
		statusLbl.Text = string.format("Rubberband (%s) • jeda %.1fs", reasonText or "tarik", pauseSec)
		task.wait(pauseSec)
	end

	local function waitIfRubberbandPaused()
		local rem = rubberbandPausedUntil - os.clock()
		if rem > 0 then
			task.wait(rem)
		end
	end

	-- ==========================================
	-- TAB FILTER (2 SUB-TAB: PET/RARITY & AREA)
	-- ==========================================
	local subBar = Instance.new("Frame")
	subBar.Size = UDim2.new(1, 0, 0, 26)
	subBar.BackgroundTransparency = 1
	subBar.ZIndex = 8
	subBar.Parent = filterPage

	local petSubBtn = Instance.new("TextButton")
	petSubBtn.Position = UDim2.fromOffset(0, 0)
	petSubBtn.Size = UDim2.new(0.5, -3, 1, 0)
	petSubBtn.BackgroundColor3 = pal.accent
	petSubBtn.BorderSizePixel = 0
	petSubBtn.Text = "Pet & Rarity"
	petSubBtn.Font = Enum.Font.GothamBold
	petSubBtn.TextSize = 10.5
	petSubBtn.TextColor3 = Color3.new(1, 1, 1)
	petSubBtn.ZIndex = 9
	petSubBtn.Parent = subBar
	round(petSubBtn, 6)
	local petSubStroke = stroke(petSubBtn, pal.accentBright, 1)

	local areaSubBtn = Instance.new("TextButton")
	areaSubBtn.Position = UDim2.new(0.5, 3, 0, 0)
	areaSubBtn.Size = UDim2.new(0.5, -3, 1, 0)
	areaSubBtn.BackgroundColor3 = pal.row
	areaSubBtn.BorderSizePixel = 0
	areaSubBtn.Text = "Area (0/13)"
	areaSubBtn.Font = Enum.Font.GothamBold
	areaSubBtn.TextSize = 10.5
	areaSubBtn.TextColor3 = pal.muted
	areaSubBtn.ZIndex = 9
	areaSubBtn.Parent = subBar
	round(areaSubBtn, 6)
	local areaSubStroke = stroke(areaSubBtn, pal.border, 1)

	local petFilterContainer = Instance.new("Frame")
	petFilterContainer.Position = UDim2.fromOffset(0, 32)
	petFilterContainer.Size = UDim2.new(1, 0, 1, -32)
	petFilterContainer.BackgroundTransparency = 1
	petFilterContainer.Visible = true
	petFilterContainer.ZIndex = 8
	petFilterContainer.Parent = filterPage

	local areaFilterContainer = Instance.new("Frame")
	areaFilterContainer.Position = UDim2.fromOffset(0, 32)
	areaFilterContainer.Size = UDim2.new(1, 0, 1, -32)
	areaFilterContainer.BackgroundTransparency = 1
	areaFilterContainer.Visible = false
	areaFilterContainer.ZIndex = 8
	areaFilterContainer.Parent = filterPage

	local function selectFilterSub(which)
		local isPet = (which == "pet")
		petFilterContainer.Visible = isPet
		areaFilterContainer.Visible = not isPet

		petSubBtn.BackgroundColor3 = isPet and pal.accent or pal.row
		petSubBtn.TextColor3 = isPet and Color3.new(1, 1, 1) or pal.muted
		petSubStroke.Color = isPet and pal.accentBright or pal.border

		areaSubBtn.BackgroundColor3 = (not isPet) and pal.accent or pal.row
		areaSubBtn.TextColor3 = (not isPet) and Color3.new(1, 1, 1) or pal.muted
		areaSubStroke.Color = (not isPet) and pal.accentBright or pal.border
	end

	petSubBtn.MouseButton1Click:Connect(function() selectFilterSub("pet") end)
	areaSubBtn.MouseButton1Click:Connect(function() selectFilterSub("area") end)

	-- --- ISI SUB-TAB PET & RARITY ---
	local petInputRow = Instance.new("Frame")
	petInputRow.Size = UDim2.new(1, 0, 0, 26)
	petInputRow.BackgroundTransparency = 1
	petInputRow.ZIndex = 8
	petInputRow.Parent = petFilterContainer

	local incBox = Instance.new("TextBox")
	incBox.Position = UDim2.fromOffset(0, 0)
	incBox.Size = UDim2.new(0.45, -3, 1, 0)
	incBox.BackgroundColor3 = pal.inputBg
	incBox.BorderSizePixel = 0
	incBox.ClearTextOnFocus = false
	incBox.PlaceholderText = "Min Income (0)"
	incBox.PlaceholderColor3 = pal.muted
	incBox.Text = ""
	incBox.Font = Enum.Font.GothamMedium
	incBox.TextSize = 10
	incBox.TextColor3 = pal.text
	incBox.ZIndex = 9
	incBox.Parent = petInputRow
	round(incBox, 6)
	stroke(incBox, pal.border, 1)

	local nameBox = Instance.new("TextBox")
	nameBox.Position = UDim2.new(0.45, 3, 0, 0)
	nameBox.Size = UDim2.new(0.55, -3, 1, 0)
	nameBox.BackgroundColor3 = pal.inputBg
	nameBox.BorderSizePixel = 0
	nameBox.ClearTextOnFocus = false
	nameBox.PlaceholderText = "Pet / Egg Name"
	nameBox.PlaceholderColor3 = pal.muted
	nameBox.Text = ""
	nameBox.Font = Enum.Font.GothamMedium
	nameBox.TextSize = 10
	nameBox.TextColor3 = pal.text
	nameBox.ZIndex = 9
	nameBox.Parent = petInputRow
	round(nameBox, 6)
	stroke(nameBox, pal.border, 1)

	incBox:GetPropertyChangedSignal("Text"):Connect(function()
		local n = tonumber(string.gsub(incBox.Text, "[^%d%.]", "")) or 0
		filterState.minIncome = n
	end)

	nameBox:GetPropertyChangedSignal("Text"):Connect(function()
		filterState.petName = string.gsub(nameBox.Text, "^%s*(.-)%s*$", "%1")
	end)

	local rarityHeader = Instance.new("Frame")
	rarityHeader.Position = UDim2.fromOffset(0, 31)
	rarityHeader.Size = UDim2.new(1, 0, 0, 22)
	rarityHeader.BackgroundTransparency = 1
	rarityHeader.ZIndex = 8
	rarityHeader.Parent = petFilterContainer

	local rarityCountLbl = Instance.new("TextLabel")
	rarityCountLbl.Position = UDim2.fromOffset(2, 0)
	rarityCountLbl.Size = UDim2.new(1, -96, 1, 0)
	rarityCountLbl.BackgroundTransparency = 1
	rarityCountLbl.Text = "Rarity Pet (0/14 • All)"
	rarityCountLbl.Font = Enum.Font.GothamBold
	rarityCountLbl.TextSize = 10
	rarityCountLbl.TextColor3 = pal.muted
	rarityCountLbl.TextXAlignment = Enum.TextXAlignment.Left
	rarityCountLbl.ZIndex = 9
	rarityCountLbl.Parent = rarityHeader

	local rarityAllBtn = Instance.new("TextButton")
	rarityAllBtn.AnchorPoint = Vector2.new(1, 0.5)
	rarityAllBtn.Position = UDim2.new(1, -46, 0.5, 0)
	rarityAllBtn.Size = UDim2.fromOffset(42, 20)
	rarityAllBtn.BackgroundColor3 = pal.row
	rarityAllBtn.BorderSizePixel = 0
	rarityAllBtn.Text = "All"
	rarityAllBtn.Font = Enum.Font.GothamBold
	rarityAllBtn.TextSize = 9.5
	rarityAllBtn.TextColor3 = pal.text
	rarityAllBtn.ZIndex = 9
	rarityAllBtn.Parent = rarityHeader
	round(rarityAllBtn, 5)
	stroke(rarityAllBtn, pal.border, 1)

	local rarityClearBtn = Instance.new("TextButton")
	rarityClearBtn.AnchorPoint = Vector2.new(1, 0.5)
	rarityClearBtn.Position = UDim2.new(1, 0, 0.5, 0)
	rarityClearBtn.Size = UDim2.fromOffset(42, 20)
	rarityClearBtn.BackgroundColor3 = pal.row
	rarityClearBtn.BorderSizePixel = 0
	rarityClearBtn.Text = "Clear"
	rarityClearBtn.Font = Enum.Font.GothamBold
	rarityClearBtn.TextSize = 9.5
	rarityClearBtn.TextColor3 = pal.muted
	rarityClearBtn.ZIndex = 9
	rarityClearBtn.Parent = rarityHeader
	round(rarityClearBtn, 5)
	stroke(rarityClearBtn, pal.border, 1)

	local rarityScroll = Instance.new("ScrollingFrame")
	rarityScroll.Position = UDim2.fromOffset(0, 56)
	rarityScroll.Size = UDim2.new(1, 0, 1, -56)
	rarityScroll.BackgroundColor3 = pal.inputBg
	rarityScroll.BorderSizePixel = 0
	rarityScroll.ScrollBarThickness = 3
	rarityScroll.ScrollBarImageColor3 = pal.accent
	rarityScroll.CanvasSize = UDim2.fromOffset(0, 0)
	rarityScroll.ZIndex = 8
	rarityScroll.Parent = petFilterContainer
	round(rarityScroll, 7)
	stroke(rarityScroll, pal.border, 1)

	local rarityLay = Instance.new("UIListLayout")
	rarityLay.Padding = UDim.new(0, 4)
	rarityLay.Parent = rarityScroll

	local rarityPad = Instance.new("UIPadding")
	rarityPad.PaddingTop = UDim.new(0, 5)
	rarityPad.PaddingBottom = UDim.new(0, 5)
	rarityPad.PaddingLeft = UDim.new(0, 5)
	rarityPad.PaddingRight = UDim.new(0, 6)
	rarityPad.Parent = rarityScroll

	rarityLay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		rarityScroll.CanvasSize = UDim2.fromOffset(0, rarityLay.AbsoluteContentSize.Y + 10)
	end)

	-- --- ISI SUB-TAB AREA ---
	local areaHeader = Instance.new("Frame")
	areaHeader.Position = UDim2.fromOffset(0, 0)
	areaHeader.Size = UDim2.new(1, 0, 0, 22)
	areaHeader.BackgroundTransparency = 1
	areaHeader.ZIndex = 8
	areaHeader.Parent = areaFilterContainer

	local areaCountLbl = Instance.new("TextLabel")
	areaCountLbl.Position = UDim2.fromOffset(2, 0)
	areaCountLbl.Size = UDim2.new(1, -96, 1, 0)
	areaCountLbl.BackgroundTransparency = 1
	areaCountLbl.Text = "Pilih Area (0/13 • All)"
	areaCountLbl.Font = Enum.Font.GothamBold
	areaCountLbl.TextSize = 10
	areaCountLbl.TextColor3 = pal.muted
	areaCountLbl.TextXAlignment = Enum.TextXAlignment.Left
	areaCountLbl.ZIndex = 9
	areaCountLbl.Parent = areaHeader

	local areaAllBtn = Instance.new("TextButton")
	areaAllBtn.AnchorPoint = Vector2.new(1, 0.5)
	areaAllBtn.Position = UDim2.new(1, -46, 0.5, 0)
	areaAllBtn.Size = UDim2.fromOffset(42, 20)
	areaAllBtn.BackgroundColor3 = pal.row
	areaAllBtn.BorderSizePixel = 0
	areaAllBtn.Text = "All"
	areaAllBtn.Font = Enum.Font.GothamBold
	areaAllBtn.TextSize = 9.5
	areaAllBtn.TextColor3 = pal.text
	areaAllBtn.ZIndex = 9
	areaAllBtn.Parent = areaHeader
	round(areaAllBtn, 5)
	stroke(areaAllBtn, pal.border, 1)

	local areaClearBtn = Instance.new("TextButton")
	areaClearBtn.AnchorPoint = Vector2.new(1, 0.5)
	areaClearBtn.Position = UDim2.new(1, 0, 0.5, 0)
	areaClearBtn.Size = UDim2.fromOffset(42, 20)
	areaClearBtn.BackgroundColor3 = pal.row
	areaClearBtn.BorderSizePixel = 0
	areaClearBtn.Text = "Clear"
	areaClearBtn.Font = Enum.Font.GothamBold
	areaClearBtn.TextSize = 9.5
	areaClearBtn.TextColor3 = pal.muted
	areaClearBtn.ZIndex = 9
	areaClearBtn.Parent = areaHeader
	round(areaClearBtn, 5)
	stroke(areaClearBtn, pal.border, 1)

	local areaScroll = Instance.new("ScrollingFrame")
	areaScroll.Position = UDim2.fromOffset(0, 26)
	areaScroll.Size = UDim2.new(1, 0, 1, -26)
	areaScroll.BackgroundColor3 = pal.inputBg
	areaScroll.BorderSizePixel = 0
	areaScroll.ScrollBarThickness = 3
	areaScroll.ScrollBarImageColor3 = pal.accent
	areaScroll.CanvasSize = UDim2.fromOffset(0, 0)
	areaScroll.ZIndex = 8
	areaScroll.Parent = areaFilterContainer
	round(areaScroll, 7)
	stroke(areaScroll, pal.border, 1)

	local areaLay = Instance.new("UIListLayout")
	areaLay.Padding = UDim.new(0, 4)
	areaLay.Parent = areaScroll

	local areaPad = Instance.new("UIPadding")
	areaPad.PaddingTop = UDim.new(0, 5)
	areaPad.PaddingBottom = UDim.new(0, 5)
	areaPad.PaddingLeft = UDim.new(0, 5)
	areaPad.PaddingRight = UDim.new(0, 6)
	areaPad.Parent = areaScroll

	areaLay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		areaScroll.CanvasSize = UDim2.fromOffset(0, areaLay.AbsoluteContentSize.Y + 10)
	end)

	-- builder checkbox reusable untuk Area (+ tombol TP) & Rarity Pet
	local function makeCheckboxRow(parentScroll, titleText, subText, initialChecked, onChanged, onTp)
		local rowBtn = Instance.new("TextButton")
		rowBtn.Size = UDim2.new(1, 0, 0, 26)
		rowBtn.BackgroundColor3 = pal.row
		rowBtn.BorderSizePixel = 0
		rowBtn.Text = ""
		rowBtn.ZIndex = 9
		rowBtn.Parent = parentScroll
		round(rowBtn, 6)
		local rowStroke = stroke(rowBtn, pal.border, 1)

		local box = Instance.new("Frame")
		box.AnchorPoint = Vector2.new(0, 0.5)
		box.Position = UDim2.new(0, 7, 0.5, 0)
		box.Size = UDim2.fromOffset(15, 15)
		box.BackgroundColor3 = pal.inputBg
		box.BorderSizePixel = 0
		box.ZIndex = 10
		box.Parent = rowBtn
		round(box, 4)
		local boxStroke = stroke(box, pal.border, 1)

		local checkMark = Instance.new("TextLabel")
		checkMark.Size = UDim2.fromScale(1, 1)
		checkMark.BackgroundTransparency = 1
		checkMark.Text = "✓"
		checkMark.Font = Enum.Font.GothamBold
		checkMark.TextSize = 11
		checkMark.TextColor3 = Color3.new(1, 1, 1)
		checkMark.Visible = false
		checkMark.ZIndex = 11
		checkMark.Parent = box

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Position = UDim2.fromOffset(28, 0)
		nameLbl.Size = UDim2.new(1, onTp and -130 or -90, 1, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Text = titleText
		nameLbl.Font = Enum.Font.GothamMedium
		nameLbl.TextSize = 10.5
		nameLbl.TextColor3 = pal.text
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.ZIndex = 10
		nameLbl.Parent = rowBtn

		if subText and subText ~= "" then
			local metaLbl = Instance.new("TextLabel")
			metaLbl.AnchorPoint = Vector2.new(1, 0.5)
			metaLbl.Position = UDim2.new(1, onTp and -46 or -8, 0.5, 0)
			metaLbl.Size = UDim2.fromOffset(54, 18)
			metaLbl.BackgroundTransparency = 1
			metaLbl.Text = subText
			metaLbl.Font = Enum.Font.Code
			metaLbl.TextSize = 9.5
			metaLbl.TextColor3 = pal.muted
			metaLbl.TextXAlignment = Enum.TextXAlignment.Right
			metaLbl.ZIndex = 10
			metaLbl.Parent = rowBtn
		end

		if onTp then
			local tpBtn = Instance.new("TextButton")
			tpBtn.AnchorPoint = Vector2.new(1, 0.5)
			tpBtn.Position = UDim2.new(1, -6, 0.5, 0)
			tpBtn.Size = UDim2.fromOffset(34, 18)
			tpBtn.BackgroundColor3 = pal.accent
			tpBtn.BorderSizePixel = 0
			tpBtn.Text = "TP"
			tpBtn.Font = Enum.Font.GothamBold
			tpBtn.TextSize = 9.5
			tpBtn.TextColor3 = Color3.new(1, 1, 1)
			tpBtn.ZIndex = 11
			tpBtn.Parent = rowBtn
			round(tpBtn, 4)
			stroke(tpBtn, pal.accentBright, 1)
			tpBtn.MouseButton1Click:Connect(function()
				onTp()
			end)
		end

		local checked = initialChecked == true
		local function applyVisual(val)
			checked = val == true
			if checked then
				box.BackgroundColor3 = pal.accent
				boxStroke.Color = pal.accentBright
				rowStroke.Color = pal.accent
				checkMark.Visible = true
			else
				box.BackgroundColor3 = pal.inputBg
				boxStroke.Color = pal.border
				rowStroke.Color = pal.border
				checkMark.Visible = false
			end
		end

		applyVisual(checked)

		rowBtn.MouseButton1Click:Connect(function()
			applyVisual(not checked)
			if onChanged then onChanged(checked) end
		end)

		return applyVisual
	end

	local function refreshRarityCounter()
		local c = 0
		for _, r in ipairs(RARITIES) do
			if selectedRarities[r] then c = c + 1 end
		end
		rarityCountLbl.Text = string.format("Rarity Pet (%d/%d • %s)", c, #RARITIES, c == 0 and "All" or "Filtered")
	end

	local function refreshAreaCounter()
		local c = 0
		for _, a in ipairs(AREAS) do
			if selectedAreas[a.id] then c = c + 1 end
		end
		areaCountLbl.Text = string.format("Pilih Area (%d/%d • %s)", c, #AREAS, c == 0 and "All" or "Filtered")
		areaSubBtn.Text = string.format("Area (%d/%d)", c, #AREAS)
	end

	local raritySetters = {}
	for _, r in ipairs(RARITIES) do
		raritySetters[r] = makeCheckboxRow(rarityScroll, r, nil, selectedRarities[r], function(val)
			selectedRarities[r] = val
			refreshRarityCounter()
		end)
	end

	local areaSetters = {}
	for i, a in ipairs(AREAS) do
		local distTag = string.format("Z:%d", math.floor(a.z))
		areaSetters[a.id] = makeCheckboxRow(areaScroll, string.format("%02d. %s", i, a.id), distTag, selectedAreas[a.id], function(val)
			selectedAreas[a.id] = val
			refreshAreaCounter()
		end, function()
			areaTpToken = areaTpToken + 1
			local myTok = areaTpToken
			statusLbl.Text = "Respawn -> TP Area " .. a.id .. "..."
			task.spawn(function()
				local cf = getAreaCFrame(a.id, a.z)
				local okTp = respawnDirectTp(cf, function() return areaTpToken ~= myTok end, function(msg)
					statusLbl.Text = string.format("Area %s: %s", a.id, msg)
				end)
				if areaTpToken == myTok then
					statusLbl.Text = okTp and ("Sampai di Area " .. a.id) or ("TP " .. a.id .. " gagal/dihentikan")
				end
			end)
		end)
	end

	rarityAllBtn.MouseButton1Click:Connect(function()
		for _, r in ipairs(RARITIES) do
			selectedRarities[r] = true
			if raritySetters[r] then raritySetters[r](true) end
		end
		refreshRarityCounter()
	end)

	rarityClearBtn.MouseButton1Click:Connect(function()
		for _, r in ipairs(RARITIES) do
			selectedRarities[r] = false
			if raritySetters[r] then raritySetters[r](false) end
		end
		refreshRarityCounter()
	end)

	areaAllBtn.MouseButton1Click:Connect(function()
		for _, a in ipairs(AREAS) do
			selectedAreas[a.id] = true
			if areaSetters[a.id] then areaSetters[a.id](true) end
		end
		refreshAreaCounter()
	end)

	areaClearBtn.MouseButton1Click:Connect(function()
		for _, a in ipairs(AREAS) do
			selectedAreas[a.id] = false
			if areaSetters[a.id] then areaSetters[a.id](false) end
		end
		refreshAreaCounter()
	end)

	refreshRarityCounter()
	refreshAreaCounter()

	-- ==========================================
	-- LOGIKA SLAY (AUTO STEAL & AUTO BREAK)
	-- ==========================================
	local skippedPrompts = {}
	local heldOrStolenPets = {}

	local function markHeldOrStolen(em)
		if em and em.Parent then
			heldOrStolenPets[em] = os.clock()
		end
	end

	local function stealEgg(eggModel, prompt)
		if stealBusy or not act.autoSteal then return end
		if not eggModel or not eggModel.Parent or not prompt or not prompt.Parent then return end
		if plr.Character and eggModel:IsDescendantOf(plr.Character) then
			markHeldOrStolen(eggModel)
			return
		end
		local isPreviouslyHeld = heldOrStolenPets[eggModel] ~= nil
		if not isPreviouslyHeld and skippedPrompts[prompt] and skippedPrompts[prompt] > os.clock() then
			return
		end
		if not prompt.Enabled or not isPickUpPrompt(prompt) then return end
		-- hanya curi pet yang muncul setelah egg pecah (abaikan egg yang masih punya HP > 0)
		if eggModel:GetAttribute("EggType") ~= nil and (tonumber(eggModel:GetAttribute("HP")) or 0) > 0 then
			return
		end

		local okFilter, info = targetAllowed(eggModel)
		if not okFilter and not isPreviouslyHeld then return end

		stealBusy = true
		local safeCf = getSafeZoneCFrame()
		local stoleOk = false
		local liveTargetFn = function()
			if not eggModel or not eggModel.Parent then return nil end
			if plr.Character and eggModel:IsDescendantOf(plr.Character) then return nil end
			return findCFrame(eggModel)
		end

		for attempt = 1, 2 do
			if not act.autoSteal or not eggModel.Parent or not prompt.Parent then break end
			waitIfRubberbandPaused()

			local targetCf = findCFrame(eggModel)
			if not targetCf then break end

			local stopFn = function() return not act.autoSteal end
			local hrpNow = getHrp()
			local curDist = hrpNow and (targetCf.Position - hrpNow.Position).Magnitude or math.huge
			local okTp = false
			local zoneTag = (info and info.zone ~= "" and info.zone) or resolveZoneFromZ(targetCf.Position.Z)

			if curDist <= (DIRECT_TP_DIST - 5) then
				statusLbl.Text = string.format("%s [%s] %s (%d/2)", isPreviouslyHeld and "Re-Grab" or "Fast Steal", zoneTag, eggModel.Name, attempt)
				okTp = directTpAfterRespawn(targetCf, stopFn, 0.02)
			elseif attempt == 1 then
				statusLbl.Text = string.format("%s [%s] %s", isPreviouslyHeld and "Re-Grab Glide" or "Glide Steal", zoneTag, eggModel.Name)
				local hitRbGo = false
				okTp, hitRbGo = glideTp(liveTargetFn, stopFn)
				if not okTp and hitRbGo and act.autoSteal then
					statusLbl.Text = string.format("Glide tertahan, fallback Respawn (%s)...", eggModel.Name)
				end
			else
				local latestCf = findCFrame(eggModel) or targetCf
				statusLbl.Text = string.format("Steal [%s] %s (%d/2)", zoneTag, eggModel.Name, attempt)
				okTp = respawnDirectTp(latestCf, stopFn, function(msg)
					statusLbl.Text = string.format("Steal %s: %s", eggModel.Name, msg)
				end, true, 0.02)
			end

			if not okTp then
				if stopFn() or not eggModel.Parent or not prompt.Parent then break end
			else
				pcall(function() prompt.MaxActivationDistance = 25 end)
				triggerPrompt(prompt)
				task.wait(0.03)
				if prompt.Parent and prompt.Enabled then
					triggerPrompt(prompt)
					task.wait(0.03)
				end

				if (not prompt.Parent) or (not prompt.Enabled) or (plr.Character and eggModel:IsDescendantOf(plr.Character)) then
					markHeldOrStolen(eggModel)
				end

				local hrpBack = getHrp()
				local backDist = hrpBack and (safeCf.Position - hrpBack.Position).Magnitude or math.huge
				local okBack = false
				local hitRbBack = false
				if backDist <= (DIRECT_TP_DIST - 5) then
					statusLbl.Text = "Steal • Fast Return SafeZone..."
					okBack = directTpAfterRespawn(safeCf, stopFn, 0.06)
				else
					statusLbl.Text = "Steal • Glide Return SafeZone..."
					okBack, hitRbBack = glideTp(safeCf, stopFn)
				end
				if not okBack and act.autoSteal then
					statusLbl.Text = "Glide tertahan, fallback SafeZone..."
					okBack, hitRbBack = stageTp(safeCf, stopFn, function(sec)
						statusLbl.Text = string.format("Return jeda %.1fs...", sec)
					end, function(stageName)
						statusLbl.Text = string.format("Return -> lewat %s...", stageName)
					end)
				end
				if hitRbBack then
					triggerRubberbandPause("steal-back")
				end
				if okBack then
					task.wait(0.04)
					local eggCfNow = eggModel.Parent and findCFrame(eggModel) or nil
					local inChar = plr.Character and eggModel:IsDescendantOf(plr.Character)
					local atSafe = eggCfNow and eggCfNow.Position.Z > 5 and (not prompt.Enabled)
					local delivered = (not prompt.Parent)
						or (not prompt:IsDescendantOf(workspace))
						or (not eggModel.Parent)
						or inChar
						or atSafe
					if delivered then
						stoleOk = true
						if atSafe or not eggModel.Parent then
							heldOrStolenPets[eggModel] = nil
						end
						statusLbl.Text = "Stole Pet: " .. eggModel.Name
						break
					end
				end
			end
		end

		if not stoleOk and prompt and prompt.Parent and not heldOrStolenPets[eggModel] then
			skippedPrompts[prompt] = os.clock() + 15
		end
		stopVisualRespawnMask()
		stealBusy = false
	end

	local trackedPrompts = {}
	local function hookPrompt(prompt)
		if trackedPrompts[prompt] or not isPickUpPrompt(prompt) then return end
		if plr.Character and prompt:IsDescendantOf(plr.Character) then return end
		trackedPrompts[prompt] = true

		local function checkAndSteal()
			if not act.autoSteal or stealBusy or not prompt.Enabled then return end
			local eggModel = prompt:FindFirstAncestorOfClass("Model")
			if eggModel then
				task.spawn(stealEgg, eggModel, prompt)
			end
		end

		prompt:GetPropertyChangedSignal("Enabled"):Connect(checkAndSteal)
		local eggModel = prompt:FindFirstAncestorOfClass("Model")
		if eggModel then
			eggModel:GetAttributeChangedSignal("HP"):Connect(checkAndSteal)
			eggModel:GetAttributeChangedSignal("State"):Connect(checkAndSteal)
		end
		if prompt.Enabled then
			checkAndSteal()
		end
	end

	local function watchCharForHeldPet(ch)
		if not ch then return end
		ch.DescendantAdded:Connect(function(desc)
			if desc:IsA("ProximityPrompt") and isPickUpPrompt(desc) then
				local em = desc:FindFirstAncestorOfClass("Model")
				if em and em ~= ch then
					markHeldOrStolen(em)
					hookPrompt(desc)
				end
			end
		end)
	end
	if plr.Character then watchCharForHeldPet(plr.Character) end
	plr.CharacterAdded:Connect(watchCharForHeldPet)

	local function scanAllPrompts()
		local root = workspace:FindFirstChild("GameWorld") or workspace
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("ProximityPrompt") then
				hookPrompt(desc)
			end
		end
		-- juga scan workspace langsung untuk pet yang terjatuh di luar GameWorld
		if root ~= workspace then
			for _, child in ipairs(workspace:GetChildren()) do
				if child ~= root and child:IsA("Model") then
					for _, desc in ipairs(child:GetDescendants()) do
						if desc:IsA("ProximityPrompt") then
							hookPrompt(desc)
						end
					end
				end
			end
		end
	end

	task.spawn(function()
		scanAllPrompts()
		workspace.DescendantAdded:Connect(function(desc)
			if desc:IsA("ProximityPrompt") then
				hookPrompt(desc)
			elseif desc:IsA("Model") and (not plr.Character or desc ~= plr.Character) then
				for _, d in ipairs(desc:GetDescendants()) do
					if d:IsA("ProximityPrompt") then
						hookPrompt(d)
					end
				end
			end
		end)
		local lastFullScan = os.clock()
		while sg.Parent do
			local nowT = os.clock()
			if (nowT - lastFullScan) >= 1.5 then
				lastFullScan = nowT
				scanAllPrompts()
			end
			if act.autoSteal and not stealBusy then
				local hrpScan = getHrp()
				local bestHeldEm, bestHeldP, bestHeldDist = nil, nil, math.huge
				local bestEm, bestP, bestDist = nil, nil, math.huge

				for p in pairs(trackedPrompts) do
					if not p.Parent or not p:IsDescendantOf(workspace) then
						trackedPrompts[p] = nil
						skippedPrompts[p] = nil
					elseif p.Enabled then
						local em = p:FindFirstAncestorOfClass("Model")
						if em and em.Parent and (not plr.Character or not em:IsDescendantOf(plr.Character)) then
							local cf = findCFrame(em)
							local d = (hrpScan and cf) and (cf.Position - hrpScan.Position).Magnitude or 99999
							if heldOrStolenPets[em] then
								skippedPrompts[p] = nil
								if d < bestHeldDist then
									bestHeldDist = d
									bestHeldEm = em
									bestHeldP = p
								end
							elseif not skippedPrompts[p] or skippedPrompts[p] <= nowT then
								if d < bestDist then
									bestDist = d
									bestEm = em
									bestP = p
								end
							end
						end
					end
				end

				local pickEm = bestHeldEm or bestEm
				local pickP = bestHeldP or bestP
				if pickEm and pickP then
					task.spawn(stealEgg, pickEm, pickP)
				end
			end
			task.wait(0.05)
		end
	end)

	local skippedEggs = {}
	local function findNearestFilteredEgg(hrp, ignoreSkip)
		local folder = getEggsFolder()
		if not folder then return nil, math.huge end
		local now = os.clock()
		local best, bestD = nil, math.huge
		for _, e in ipairs(folder:GetChildren()) do
			if e:IsA("Model") and eggAlive(e) then
				local skipUntil = skippedEggs[e]
				if ignoreSkip or not skipUntil or skipUntil <= now then
					if skipUntil and skipUntil <= now then
						skippedEggs[e] = nil
					end
					local okFilter = targetAllowed(e)
					if okFilter then
						local cf = findCFrame(e)
						if cf then
							local d = (cf.Position - hrp.Position).Magnitude
							if d < bestD then
								bestD = d
								best = e
							end
						end
					end
				end
			end
		end
		if not best and not ignoreSkip then
			return findNearestFilteredEgg(hrp, true)
		end
		return best, bestD
	end



	local function getFirstSelectedArea()
		for _, a in ipairs(AREAS) do
			if selectedAreas[a.id] then
				return a
			end
		end
		return nil
	end

	local function breakLoop(sid, justRespawned)
		local lastTarget = nil
		local sameTargetCount = 0

		while act.autoBreak and breakSession == sid do
			waitIfRubberbandPaused()
			if stealBusy then
				task.wait(0.15)
			else
				local hrp = getHrp()
				local hum = getHum()
				if not hrp or not hum or hum.Health <= 0 or hum.Health < hum.MaxHealth then
					RunService.Heartbeat:Wait()
				else
					local egg = findNearestFilteredEgg(hrp)
					if not egg then
						justRespawned = false
						statusLbl.Text = "Auto Break: no matching egg"
						task.wait(0.35)
					else
						if egg == lastTarget then
							sameTargetCount = sameTargetCount + 1
						else
							lastTarget = egg
							sameTargetCount = 1
						end

						if sameTargetCount >= 3 then
							statusLbl.Text = "Target stuck, ganti target..."
							skippedEggs[egg] = os.clock() + 10
							lastTarget = nil
							sameTargetCount = 0
							task.wait(0.15)
						else
							local cf = findCFrame(egg)
							if cf then
								local radius = tonumber(egg:GetAttribute("HitRadius")) or 4
								local zoneTag = tostring(egg:GetAttribute("ZoneId") or "")
								local destCf = cf * CFrame.new(0, 0, radius)
								local stopFn = function()
									return (not act.autoBreak) or stealBusy or breakSession ~= sid
								end
								local inBase = (hrp.Position.Z > BASE_Z_THRESHOLD)
								local okTp, hitRb = false, false

								if justRespawned then
									justRespawned = false
									if inBase then
										statusLbl.Text = string.format("Direct TP -> %s (%s)", egg.Name, zoneTag)
										okTp = directTpAfterRespawn(destCf, stopFn)
									else
										statusLbl.Text = string.format("Go -> %s (%s)", egg.Name, zoneTag)
										okTp, hitRb = validTp(destCf, stopFn, function(sec)
											statusLbl.Text = string.format("Break jeda %.1fs...", sec)
										end)
									end
								elseif inBase then
									statusLbl.Text = string.format("Base -> Respawn TP %s (%s)", egg.Name, zoneTag)
									okTp = respawnDirectTp(destCf, stopFn, function(msg)
										statusLbl.Text = string.format("%s (%s): %s", egg.Name, zoneTag, msg)
									end)
								else
									statusLbl.Text = string.format("Go -> %s (%s)", egg.Name, zoneTag)
									okTp, hitRb = validTp(destCf, stopFn, function(sec)
										statusLbl.Text = string.format("Break jeda %.1fs...", sec)
									end)
								end

								if hitRb then
									triggerRubberbandPause("break")
								elseif not okTp then
									skippedEggs[egg] = os.clock() + 4
									task.wait(0.1)
								elseif okTp then
									local lastHp = tonumber(egg:GetAttribute("HP")) or 0
									local lastHpTime = os.clock()
									local lastRealtimeScan = os.clock()
									statusLbl.Text = string.format("Breaking %s (%s)", egg.Name, zoneTag)

									while act.autoBreak and breakSession == sid and not stealBusy and egg.Parent and eggAlive(egg) do
										waitIfRubberbandPaused()
										hrp = getHrp()
										hum = getHum()
										if not hrp or not hum or hum.Health <= 0 then break end

										local curCf = findCFrame(egg)
										if not curCf then break end

										local nowScan = os.clock()
										if (nowScan - lastRealtimeScan) >= 0.35 then
											lastRealtimeScan = nowScan
											local curDist = (curCf.Position - hrp.Position).Magnitude
											if curDist > 25 or (nowScan - lastHpTime) >= 2.0 then
												local nearer, nearerDist = findNearestFilteredEgg(hrp)
												if nearer and nearer ~= egg and (nearerDist + 8) < curDist then
													statusLbl.Text = string.format("Realtime switch -> %s", nearer.Name)
													break
												end
											end
										end

										if (curCf.Position - hrp.Position).Magnitude > (radius + 6) then
											local _, rbHit = validTp(curCf * CFrame.new(0, 0, radius), function()
												return (not act.autoBreak) or stealBusy
											end)
											if rbHit then
												triggerRubberbandPause("chase")
												break
											end
										end

										local tool = getWeapon()
										if tool then
											if tool.Parent ~= plr.Character then
												pcall(function() hum:EquipTool(tool) end)
											end
											pcall(function() tool:Activate() end)
										end

										local curHp = tonumber(egg:GetAttribute("HP")) or 0
										if curHp < lastHp then
											lastHp = curHp
											lastHpTime = os.clock()
										elseif (os.clock() - lastHpTime) >= SLAY_STUCK_SEC then
											skippedEggs[egg] = os.clock() + 10
											statusLbl.Text = "Egg HP stuck, pindah target..."
											break
										end

										task.wait(SLAY_HIT_WAIT)
									end

									task.wait(SLAY_POST_EGG_MIN + math.random() * (SLAY_POST_EGG_MAX - SLAY_POST_EGG_MIN))
								end
							end
						end
					end
				end
			end
		end
		if not act.autoBreak then
			statusLbl.Text = "Auto Break OFF"
		end
	end

	local function shellLoop()
		while act.shellMagnet do
			local hrp = getHrp()
			local folder = getEggsFolder()
			if hrp and folder and type(fireproximityprompt) == "function" then
				for _, e in ipairs(folder:GetChildren()) do
					if not act.shellMagnet then break end
					if e:IsA("Model") then
						local info = getEggInfo(e)
						if areaAllowed(info.zone) then
							local shell = e:FindFirstChild("Shell")
							local pp = shell and shell:FindFirstChildOfClass("ProximityPrompt")
							if pp and pp.Enabled and isPickUpPrompt(pp) and shell:IsA("BasePart") and (shell.Position - hrp.Position).Magnitude <= SHELL_RANGE then
								pcall(function() pp.MaxActivationDistance = SHELL_RANGE + 10 end)
								pcall(fireproximityprompt, pp)
							end
						end
					end
				end
			end
			task.wait(0.35)
		end
	end

	local function tpBesideSwordShop(stopFn)
		local hrp = getHrp()
		if not hrp or hrp.Position.Z <= 5 then
			return
		end
		local shopCf = getSwordShopSideCFrame()
		statusLbl.Text = "TP -> Sebelah Sword Shop..."
		local okTp, hitRb = validTp(shopCf, stopFn)
		if hitRb then
			triggerRubberbandPause("shop")
			validTp(shopCf, stopFn)
		elseif okTp then
			statusLbl.Text = "Di sebelah Sword Shop (GearStall)"
		end
	end

	local function fireGuiButton(btn)
		if not btn or not btn.Parent then return false end
		local fired = false
		if type(firesignal) == "function" then
			local ok1 = pcall(firesignal, btn.Activated)
			local ok2 = pcall(firesignal, btn.MouseButton1Click)
			if ok1 or ok2 then fired = true end
		end
		if not fired and type(getconnections) == "function" then
			pcall(function()
				for _, conn in ipairs(getconnections(btn.Activated)) do
					conn:Fire()
					fired = true
				end
				for _, conn in ipairs(getconnections(btn.MouseButton1Click)) do
					conn:Fire()
					fired = true
				end
			end)
		end
		return fired
	end

	local function collectButtonText(btn)
		local parts = { string.lower(tostring(btn.Name or "")) }
		if btn:IsA("TextButton") and btn.Text ~= "" then
			table.insert(parts, string.lower(tostring(btn.Text)))
		end
		for _, d in ipairs(btn:GetDescendants()) do
			if d:IsA("TextLabel") and d.Text ~= "" then
				table.insert(parts, string.lower(tostring(d.Text)))
			end
		end
		return table.concat(parts, " ")
	end

	local function hasInventoryAncestor(inst)
		local cur = inst.Parent
		while cur and cur ~= uiParent do
			local ln = string.lower(cur.Name)
			if string.find(ln, "inv", 1, true)
				or string.find(ln, "bag", 1, true)
				or string.find(ln, "backpack", 1, true)
				or string.find(ln, "sell", 1, true)
				or string.find(ln, "pet", 1, true)
				or string.find(ln, "tas", 1, true) then
				return true
			end
			cur = cur.Parent
		end
		return false
	end

	local function getPenPetUids()
		local penUids = {}
		local penCount = 0
		local gw = workspace:FindFirstChild("GameWorld")
		local plots = gw and gw:FindFirstChild("Plots")
		if not plots then return penUids, penCount end

		for _, plot in ipairs(plots:GetChildren()) do
			local penPets = plot:FindFirstChild("PenPets")
			if penPets then
				local plotOwner = plot:GetAttribute("OwnerId") or plot:GetAttribute("Owner")
				for _, petModel in ipairs(penPets:GetChildren()) do
					local ownerId = petModel:GetAttribute("OwnerId") or plotOwner
					if ownerId == nil or tonumber(ownerId) == plr.UserId or tostring(ownerId) == plr.Name then
						local uid = petModel:GetAttribute("PetUid") or petModel:GetAttribute("Uid") or petModel:GetAttribute("UID")
						if uid ~= nil then
							penUids[tostring(uid)] = true
						end
						penCount = penCount + 1
					end
				end
			end
		end
		return penUids, penCount
	end

	local function extractPetMeta(inst, sourceTag)
		local uid = inst:GetAttribute("PetUid") or inst:GetAttribute("Uid") or inst:GetAttribute("UID")
		local petId = inst:GetAttribute("PetId") or inst:GetAttribute("Species") or inst:GetAttribute("DisplayName")
		local rarity = tostring(inst:GetAttribute("Rarity") or "")
		local income = tonumber(inst:GetAttribute("PetIncome") or inst:GetAttribute("Income") or inst:GetAttribute("Cps") or 0) or 0
		local nameStr = tostring(petId or inst.Name)

		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("TextLabel") and d.Text ~= "" then
				local txt = tostring(d.Text)
				local lName = string.lower(d.Name)
				if rarity == "" then
					for _, r in ipairs(RARITIES) do
						if string.lower(txt) == string.lower(r) then
							rarity = r
							break
						end
					end
				end
				if income == 0 and (string.find(lName, "income", 1, true) or string.find(txt, "/s", 1, true)) then
					local clean = string.gsub(txt, "[^%d%.]", "")
					local n = tonumber(clean)
					if n and n > 0 then income = n end
				end
			end
		end

		local key = (uid ~= nil and tostring(uid)) or (sourceTag .. ":" .. inst:GetFullName())
		return {
			key = key,
			uid = uid,
			name = nameStr,
			rarity = rarity,
			income = income,
			source = sourceTag,
			inst = inst
		}
	end

	local function getInventoryPanel()
		local pg = plr:FindFirstChild("PlayerGui")
		local inv = pg and pg:FindFirstChild("Inventory")
		local win = inv and inv:FindFirstChild("Window")
		return win and win:FindFirstChild("Panel")
	end

	local function isCardProtected(card, btn, penUids)
		local uid = card:GetAttribute("PetUid") or card:GetAttribute("Uid") or (btn and (btn:GetAttribute("PetUid") or btn:GetAttribute("Uid")))
		if uid ~= nil and penUids[tostring(uid)] then
			return true
		end
		if card:GetAttribute("InPen") == true or card:GetAttribute("Placed") == true or card:GetAttribute("Equipped") == true or card:GetAttribute("Locked") == true then
			return true
		end
		for _, d in ipairs(card:GetDescendants()) do
			local ln = string.lower(d.Name)
			if (ln == "lock" or ln == "locked" or ln == "equipped" or ln == "inpen" or ln == "placed") and d:IsA("GuiObject") and d.Visible then
				return true
			end
		end
		return false
	end

	local function scanInventoryPets()
		local penUids, penCount = getPenPetUids()
		local found = {}
		local seenKeys = {}

		local panel = getInventoryPanel()
		local cardsFrame = panel and panel:FindFirstChild("Cards")
		if cardsFrame then
			local idx = 0
			for _, card in ipairs(cardsFrame:GetChildren()) do
				local btn = card:FindFirstChild("Button")
				local nameLbl = btn and btn:FindFirstChild("Name")
				if btn and btn:IsA("GuiButton") and nameLbl and nameLbl:IsA("TextLabel") and nameLbl.Text ~= "" then
					idx = idx + 1
					if not isCardProtected(card, btn, penUids) then
						local rarity = tostring(nameLbl:GetAttribute("RarityFX") or card:GetAttribute("Rarity") or "")
						local income = tonumber(card:GetAttribute("PetIncome") or card:GetAttribute("Income") or 0) or 0
						local uid = card:GetAttribute("PetUid") or card:GetAttribute("Uid") or btn:GetAttribute("PetUid")
						local key = (uid ~= nil and tostring(uid)) or string.format("%s#%d", nameLbl.Text, idx)
						if not seenKeys[key] then
							seenKeys[key] = true
							table.insert(found, {
								key = key,
								uid = uid,
								name = tostring(nameLbl.Text),
								rarity = rarity,
								income = income,
								source = "Cards",
								inst = card,
								btn = btn
							})
						end
					end
				end
			end
		end

		scannedInvPets = found
		return found, penCount
	end

	local function anySellRarityChecked()
		for _, v in pairs(sellSelectedRarities) do
			if v then return true end
		end
		return false
	end

	local function anySellUidChecked()
		for _, v in pairs(sellSelectedUids) do
			if v then return true end
		end
		return false
	end

	local function hasSellFilterActive()
		return anySellUidChecked() or anySellRarityChecked() or (sellFilterState.maxIncome > 0) or (sellFilterState.petName ~= "")
	end

	local function petMatchesSellFilter(petMeta)
		if anySellUidChecked() then
			if sellSelectedUids[petMeta.key] then return true end
			if not anySellRarityChecked() and sellFilterState.maxIncome <= 0 and sellFilterState.petName == "" then
				return false
			end
		end

		local hasR = anySellRarityChecked()
		local hasInc = (sellFilterState.maxIncome > 0)
		local hasNm = (sellFilterState.petName ~= "")
		if not hasR and not hasInc and not hasNm then
			return not anySellUidChecked()
		end

		if hasR and petMeta.rarity ~= "" then
			local rOk = false
			for r, on in pairs(sellSelectedRarities) do
				if on and string.lower(petMeta.rarity) == string.lower(r) then
					rOk = true
					break
				end
			end
			if not rOk then return false end
		elseif hasR then
			return false
		end

		if hasInc and petMeta.income > sellFilterState.maxIncome then
			return false
		end

		if hasNm and not string.find(string.lower(petMeta.name), string.lower(sellFilterState.petName), 1, true) then
			return false
		end

		return true
	end

	local function autoSellOnce()
		local penUids, penCount = getPenPetUids()
		local panel = getInventoryPanel()
		if not panel then
			return false, "Panel Inventory tidak ditemukan"
		end

		local petsTab = panel:FindFirstChild("PetsTab")
		if petsTab and petsTab:IsA("GuiButton") then
			fireGuiButton(petsTab)
			task.wait(0.06)
		end

		local invPets = scanInventoryPets()
		if #invPets == 0 then
			return false, string.format("Inventory kosong (%d di Pen aman)", penCount)
		end

		local targets = {}
		for _, p in ipairs(invPets) do
			local uidStr = p.uid ~= nil and tostring(p.uid) or ""
			if (uidStr == "" or not penUids[uidStr]) and petMatchesSellFilter(p) then
				table.insert(targets, p)
			end
		end

		if #targets == 0 then
			return false, string.format("0 pet cocok filter (%d di Pen aman)", penCount)
		end

		local sellBtn = panel:FindFirstChild("Sell")
		local cancelBtn = panel:FindFirstChild("Cancel")
		if not sellBtn or not sellBtn:IsA("GuiButton") then
			return false, "Tombol Sell tidak ditemukan"
		end

		-- Pastikan mode Sell dalam kondisi bersih sebelum memilih kartu pet
		local sellEnabledObj = sellBtn:FindFirstChild("SellEnabled")
		if (sellEnabledObj and sellEnabledObj:IsA("GuiObject") and sellEnabledObj.Visible)
			or (cancelBtn and cancelBtn:IsA("GuiObject") and cancelBtn.Visible) then
			if cancelBtn and cancelBtn:IsA("GuiButton") then
				fireGuiButton(cancelBtn)
				task.wait(0.08)
			end
		end

		-- 1. Masuk ke mode pilih jual
		fireGuiButton(sellBtn)
		task.wait(0.1)

		-- 2. Pilih kartu pet yang lolos filter & bukan di Pen
		local clickedCount = 0
		for _, pet in ipairs(targets) do
			if pet.btn and pet.btn.Parent then
				if fireGuiButton(pet.btn) then
					clickedCount = clickedCount + 1
					task.wait(0.04)
				end
			end
		end

		if clickedCount == 0 then
			if cancelBtn and cancelBtn:IsA("GuiButton") then
				fireGuiButton(cancelBtn)
			end
			return false, "Gagal memilih kartu pet"
		end

		-- 3. Konfirmasi jual
		task.wait(0.1)
		fireGuiButton(sellBtn)
		task.wait(0.15)
		return true, string.format("Terjual %d pet (%d Pen aman)", clickedCount, penCount)
	end

	local function autoSellLoop(sid)
		while act.autoSell and sellSession == sid do
			local ok, msg = autoSellOnce()
			if ok then
				statusLbl.Text = "Auto Sell • " .. msg
			elseif not act.autoBreak and not act.autoSteal then
				statusLbl.Text = "Auto Sell • " .. msg
			end
			local tWait = os.clock()
			while (os.clock() - tWait) < 1.5 do
				if not act.autoSell or sellSession ~= sid then return end
				task.wait(0.15)
			end
		end
	end

	-- ==========================================
	-- ISI TAB SLAY
	-- ==========================================
	addToggle(slayPage, "Auto Steal (Priority)", "autoSteal", function(on)
		if on then
			statusLbl.Text = "Auto Steal ON -> Sword Shop..."
			task.spawn(function()
				tpBesideSwordShop(function() return not act.autoSteal end)
				if act.autoSteal then
					statusLbl.Text = "Auto Steal ON (Scanning...)"
					scanAllPrompts()
				end
			end)
		else
			stealBusy = false
			stopVisualRespawnMask()
			statusLbl.Text = "Auto Steal OFF"
		end
	end)

	addToggle(slayPage, "Auto Break Eggs", "autoBreak", function(on)
		breakSession = breakSession + 1
		local sid = breakSession
		if on then
			rubberbandPausedUntil = 0
			if not act.autoSteal then
				stealBusy = false
			end
			task.spawn(function()
				local stopFn = function() return (not act.autoBreak) or breakSession ~= sid end
				local hrp = getHrp()
				local didRespawn = false

				if not hrp or hrp.Position.Z > BASE_Z_THRESHOLD then
					statusLbl.Text = "Auto Break ON • Respawning dari Base..."
					local okSpawn = autoRespawn(stopFn)
					if not okSpawn or stopFn() then return end
					didRespawn = true

					hrp = getHrp()
					local egg = hrp and findNearestFilteredEgg(hrp) or nil
					if egg then
						local cf = findCFrame(egg)
						if cf then
							local radius = tonumber(egg:GetAttribute("HitRadius")) or 4
							statusLbl.Text = "Direct TP -> " .. egg.Name
							directTpAfterRespawn(cf * CFrame.new(0, 0, radius), stopFn)
						end
					else
						local selArea = getFirstSelectedArea()
						if selArea then
							statusLbl.Text = "Direct TP -> Area " .. selArea.id
							directTpAfterRespawn(getAreaCFrame(selArea.id, selArea.z), stopFn)
							task.wait(0.4)
						end
					end
				end

				if act.autoBreak and breakSession == sid then
					statusLbl.Text = "Auto Break ON"
					breakLoop(sid, didRespawn)
				end
			end)
		else
			statusLbl.Text = "Auto Break OFF"
		end
	end)

	addToggle(slayPage, "Shell Magnet (Range 40)", "shellMagnet", function(on)
		if on then
			statusLbl.Text = "Shell Magnet ON"
			task.spawn(shellLoop)
		else
			statusLbl.Text = "Shell Magnet OFF"
		end
	end)

	-- ==========================================
	-- TAB SELL (AUTO SELL, SCAN INVENTORY & FILTER)
	-- ==========================================
	local sellTopRow = Instance.new("Frame")
	sellTopRow.Size = UDim2.new(1, 0, 0, 32)
	sellTopRow.BackgroundTransparency = 1
	sellTopRow.ZIndex = 8
	sellTopRow.Parent = sellPage

	local sellAutoHolder = Instance.new("Frame")
	sellAutoHolder.Size = UDim2.new(1, -112, 1, 0)
	sellAutoHolder.BackgroundTransparency = 1
	sellAutoHolder.ZIndex = 8
	sellAutoHolder.Parent = sellTopRow

	addToggle(sellAutoHolder, "Auto Sell", "autoSell", function(on)
		sellSession = sellSession + 1
		local sid = sellSession
		if on then
			statusLbl.Text = "Auto Sell ON"
			task.spawn(autoSellLoop, sid)
		else
			statusLbl.Text = "Auto Sell OFF"
		end
	end)

	local sellScanBtn = Instance.new("TextButton")
	sellScanBtn.AnchorPoint = Vector2.new(1, 0.5)
	sellScanBtn.Position = UDim2.new(1, -56, 0.5, 0)
	sellScanBtn.Size = UDim2.fromOffset(50, 28)
	sellScanBtn.BackgroundColor3 = pal.row
	sellScanBtn.BorderSizePixel = 0
	sellScanBtn.Text = "Scan"
	sellScanBtn.Font = Enum.Font.GothamBold
	sellScanBtn.TextSize = 10
	sellScanBtn.TextColor3 = pal.text
	sellScanBtn.ZIndex = 9
	sellScanBtn.Parent = sellTopRow
	round(sellScanBtn, 6)
	stroke(sellScanBtn, pal.border, 1)

	local sellNowTopBtn = Instance.new("TextButton")
	sellNowTopBtn.AnchorPoint = Vector2.new(1, 0.5)
	sellNowTopBtn.Position = UDim2.new(1, 0, 0.5, 0)
	sellNowTopBtn.Size = UDim2.fromOffset(50, 28)
	sellNowTopBtn.BackgroundColor3 = pal.accent
	sellNowTopBtn.BorderSizePixel = 0
	sellNowTopBtn.Text = "Sell"
	sellNowTopBtn.Font = Enum.Font.GothamBold
	sellNowTopBtn.TextSize = 10
	sellNowTopBtn.TextColor3 = Color3.new(1, 1, 1)
	sellNowTopBtn.ZIndex = 9
	sellNowTopBtn.Parent = sellTopRow
	round(sellNowTopBtn, 6)
	stroke(sellNowTopBtn, pal.accentBright, 1)

	local sellSubBar = Instance.new("Frame")
	sellSubBar.Position = UDim2.fromOffset(0, 36)
	sellSubBar.Size = UDim2.new(1, 0, 0, 24)
	sellSubBar.BackgroundTransparency = 1
	sellSubBar.ZIndex = 8
	sellSubBar.Parent = sellPage

	local sellInvSubBtn = Instance.new("TextButton")
	sellInvSubBtn.Position = UDim2.fromOffset(0, 0)
	sellInvSubBtn.Size = UDim2.new(0.5, -3, 1, 0)
	sellInvSubBtn.BackgroundColor3 = pal.accent
	sellInvSubBtn.BorderSizePixel = 0
	sellInvSubBtn.Text = "Inventory (0)"
	sellInvSubBtn.Font = Enum.Font.GothamBold
	sellInvSubBtn.TextSize = 10
	sellInvSubBtn.TextColor3 = Color3.new(1, 1, 1)
	sellInvSubBtn.ZIndex = 9
	sellInvSubBtn.Parent = sellSubBar
	round(sellInvSubBtn, 6)
	local sellInvSubStroke = stroke(sellInvSubBtn, pal.accentBright, 1)

	local sellFiltSubBtn = Instance.new("TextButton")
	sellFiltSubBtn.Position = UDim2.new(0.5, 3, 0, 0)
	sellFiltSubBtn.Size = UDim2.new(0.5, -3, 1, 0)
	sellFiltSubBtn.BackgroundColor3 = pal.row
	sellFiltSubBtn.BorderSizePixel = 0
	sellFiltSubBtn.Text = "Filter Sell"
	sellFiltSubBtn.Font = Enum.Font.GothamBold
	sellFiltSubBtn.TextSize = 10
	sellFiltSubBtn.TextColor3 = pal.muted
	sellFiltSubBtn.ZIndex = 9
	sellFiltSubBtn.Parent = sellSubBar
	round(sellFiltSubBtn, 6)
	local sellFiltSubStroke = stroke(sellFiltSubBtn, pal.border, 1)

	local sellInvContainer = Instance.new("Frame")
	sellInvContainer.Position = UDim2.fromOffset(0, 64)
	sellInvContainer.Size = UDim2.new(1, 0, 1, -64)
	sellInvContainer.BackgroundTransparency = 1
	sellInvContainer.Visible = true
	sellInvContainer.ZIndex = 8
	sellInvContainer.Parent = sellPage

	local sellFiltContainer = Instance.new("Frame")
	sellFiltContainer.Position = UDim2.fromOffset(0, 64)
	sellFiltContainer.Size = UDim2.new(1, 0, 1, -64)
	sellFiltContainer.BackgroundTransparency = 1
	sellFiltContainer.Visible = false
	sellFiltContainer.ZIndex = 8
	sellFiltContainer.Parent = sellPage

	local function selectSellSub(which)
		local isInv = (which == "inv")
		sellInvContainer.Visible = isInv
		sellFiltContainer.Visible = not isInv
		sellInvSubBtn.BackgroundColor3 = isInv and pal.accent or pal.row
		sellInvSubBtn.TextColor3 = isInv and Color3.new(1, 1, 1) or pal.muted
		sellInvSubStroke.Color = isInv and pal.accentBright or pal.border
		sellFiltSubBtn.BackgroundColor3 = (not isInv) and pal.accent or pal.row
		sellFiltSubBtn.TextColor3 = (not isInv) and Color3.new(1, 1, 1) or pal.muted
		sellFiltSubStroke.Color = (not isInv) and pal.accentBright or pal.border
	end

	sellInvSubBtn.MouseButton1Click:Connect(function() selectSellSub("inv") end)
	sellFiltSubBtn.MouseButton1Click:Connect(function() selectSellSub("filter") end)

	-- Sub-tab Inventory (Scan + Checkbox per pet non-Pen)
	local sellInvHeader = Instance.new("Frame")
	sellInvHeader.Size = UDim2.new(1, 0, 0, 20)
	sellInvHeader.BackgroundTransparency = 1
	sellInvHeader.ZIndex = 8
	sellInvHeader.Parent = sellInvContainer

	local sellInvInfoLbl = Instance.new("TextLabel")
	sellInvInfoLbl.Position = UDim2.fromOffset(2, 0)
	sellInvInfoLbl.Size = UDim2.new(1, -92, 1, 0)
	sellInvInfoLbl.BackgroundTransparency = 1
	sellInvInfoLbl.Text = "Tekan Scan (Pen aman)"
	sellInvInfoLbl.Font = Enum.Font.GothamMedium
	sellInvInfoLbl.TextSize = 9.5
	sellInvInfoLbl.TextColor3 = pal.muted
	sellInvInfoLbl.TextXAlignment = Enum.TextXAlignment.Left
	sellInvInfoLbl.ZIndex = 9
	sellInvInfoLbl.Parent = sellInvHeader

	local sellInvAllBtn = Instance.new("TextButton")
	sellInvAllBtn.AnchorPoint = Vector2.new(1, 0.5)
	sellInvAllBtn.Position = UDim2.new(1, -44, 0.5, 0)
	sellInvAllBtn.Size = UDim2.fromOffset(40, 18)
	sellInvAllBtn.BackgroundColor3 = pal.row
	sellInvAllBtn.BorderSizePixel = 0
	sellInvAllBtn.Text = "All"
	sellInvAllBtn.Font = Enum.Font.GothamBold
	sellInvAllBtn.TextSize = 9
	sellInvAllBtn.TextColor3 = pal.text
	sellInvAllBtn.ZIndex = 9
	sellInvAllBtn.Parent = sellInvHeader
	round(sellInvAllBtn, 4)
	stroke(sellInvAllBtn, pal.border, 1)

	local sellInvClrBtn = Instance.new("TextButton")
	sellInvClrBtn.AnchorPoint = Vector2.new(1, 0.5)
	sellInvClrBtn.Position = UDim2.new(1, 0, 0.5, 0)
	sellInvClrBtn.Size = UDim2.fromOffset(40, 18)
	sellInvClrBtn.BackgroundColor3 = pal.row
	sellInvClrBtn.BorderSizePixel = 0
	sellInvClrBtn.Text = "Clear"
	sellInvClrBtn.Font = Enum.Font.GothamBold
	sellInvClrBtn.TextSize = 9
	sellInvClrBtn.TextColor3 = pal.muted
	sellInvClrBtn.ZIndex = 9
	sellInvClrBtn.Parent = sellInvHeader
	round(sellInvClrBtn, 4)
	stroke(sellInvClrBtn, pal.border, 1)

	local sellInvScroll = Instance.new("ScrollingFrame")
	sellInvScroll.Position = UDim2.fromOffset(0, 24)
	sellInvScroll.Size = UDim2.new(1, 0, 1, -24)
	sellInvScroll.BackgroundColor3 = pal.inputBg
	sellInvScroll.BorderSizePixel = 0
	sellInvScroll.ScrollBarThickness = 3
	sellInvScroll.ScrollBarImageColor3 = pal.accent
	sellInvScroll.CanvasSize = UDim2.fromOffset(0, 0)
	sellInvScroll.ZIndex = 8
	sellInvScroll.Parent = sellInvContainer
	round(sellInvScroll, 7)
	stroke(sellInvScroll, pal.border, 1)

	local sellInvLay = Instance.new("UIListLayout")
	sellInvLay.Padding = UDim.new(0, 4)
	sellInvLay.Parent = sellInvScroll

	local sellInvPad = Instance.new("UIPadding")
	sellInvPad.PaddingTop = UDim.new(0, 5)
	sellInvPad.PaddingBottom = UDim.new(0, 5)
	sellInvPad.PaddingLeft = UDim.new(0, 5)
	sellInvPad.PaddingRight = UDim.new(0, 6)
	sellInvPad.Parent = sellInvScroll

	sellInvLay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		sellInvScroll.CanvasSize = UDim2.fromOffset(0, sellInvLay.AbsoluteContentSize.Y + 10)
	end)

	local sellUidSetters = {}
	local function renderScannedInventory()
		for _, ch in ipairs(sellInvScroll:GetChildren()) do
			if ch:IsA("GuiObject") then ch:Destroy() end
		end
		sellUidSetters = {}
		local list, penCount = scanInventoryPets()
		sellInvSubBtn.Text = string.format("Inventory (%d)", #list)
		sellInvInfoLbl.Text = string.format("%d di tas • %d di Pen aman", #list, penCount)
		for _, p in ipairs(list) do
			local subTag = (p.rarity ~= "" and p.rarity or p.source)
			sellUidSetters[p.key] = makeCheckboxRow(sellInvScroll, p.name, subTag, sellSelectedUids[p.key] == true, function(val)
				sellSelectedUids[p.key] = val
			end)
		end
		statusLbl.Text = string.format("Scan: %d pet di tas (%d di Pen aman)", #list, penCount)
	end

	sellScanBtn.MouseButton1Click:Connect(renderScannedInventory)
	sellNowTopBtn.MouseButton1Click:Connect(function()
		local ok, msg = autoSellOnce()
		statusLbl.Text = (ok and "Sell • " or "Sell • ") .. msg
		task.delay(0.35, renderScannedInventory)
	end)

	sellInvAllBtn.MouseButton1Click:Connect(function()
		for _, p in ipairs(scannedInvPets) do
			sellSelectedUids[p.key] = true
			if sellUidSetters[p.key] then sellUidSetters[p.key](true) end
		end
	end)

	sellInvClrBtn.MouseButton1Click:Connect(function()
		for k in pairs(sellSelectedUids) do
			sellSelectedUids[k] = false
			if sellUidSetters[k] then sellUidSetters[k](false) end
		end
	end)

	-- Sub-tab Filter Sell (Max Income, Nama Pet, Rarity yang mau dijual)
	local sellInputRow = Instance.new("Frame")
	sellInputRow.Size = UDim2.new(1, 0, 0, 24)
	sellInputRow.BackgroundTransparency = 1
	sellInputRow.ZIndex = 8
	sellInputRow.Parent = sellFiltContainer

	local sellMaxIncBox = Instance.new("TextBox")
	sellMaxIncBox.Position = UDim2.fromOffset(0, 0)
	sellMaxIncBox.Size = UDim2.new(0.45, -3, 1, 0)
	sellMaxIncBox.BackgroundColor3 = pal.inputBg
	sellMaxIncBox.BorderSizePixel = 0
	sellMaxIncBox.ClearTextOnFocus = false
	sellMaxIncBox.PlaceholderText = "Max Inc (0=All)"
	sellMaxIncBox.PlaceholderColor3 = pal.muted
	sellMaxIncBox.Text = ""
	sellMaxIncBox.Font = Enum.Font.GothamMedium
	sellMaxIncBox.TextSize = 9.5
	sellMaxIncBox.TextColor3 = pal.text
	sellMaxIncBox.ZIndex = 9
	sellMaxIncBox.Parent = sellInputRow
	round(sellMaxIncBox, 6)
	stroke(sellMaxIncBox, pal.border, 1)

	local sellNameBox = Instance.new("TextBox")
	sellNameBox.Position = UDim2.new(0.45, 3, 0, 0)
	sellNameBox.Size = UDim2.new(0.55, -3, 1, 0)
	sellNameBox.BackgroundColor3 = pal.inputBg
	sellNameBox.BorderSizePixel = 0
	sellNameBox.ClearTextOnFocus = false
	sellNameBox.PlaceholderText = "Sell Pet Name"
	sellNameBox.PlaceholderColor3 = pal.muted
	sellNameBox.Text = ""
	sellNameBox.Font = Enum.Font.GothamMedium
	sellNameBox.TextSize = 9.5
	sellNameBox.TextColor3 = pal.text
	sellNameBox.ZIndex = 9
	sellNameBox.Parent = sellInputRow
	round(sellNameBox, 6)
	stroke(sellNameBox, pal.border, 1)

	sellMaxIncBox:GetPropertyChangedSignal("Text"):Connect(function()
		sellFilterState.maxIncome = tonumber(string.gsub(sellMaxIncBox.Text, "[^%d%.]", "")) or 0
	end)

	sellNameBox:GetPropertyChangedSignal("Text"):Connect(function()
		sellFilterState.petName = string.gsub(sellNameBox.Text, "^%s*(.-)%s*$", "%1")
	end)

	local sellRarHeader = Instance.new("Frame")
	sellRarHeader.Position = UDim2.fromOffset(0, 28)
	sellRarHeader.Size = UDim2.new(1, 0, 0, 20)
	sellRarHeader.BackgroundTransparency = 1
	sellRarHeader.ZIndex = 8
	sellRarHeader.Parent = sellFiltContainer

	local sellRarCountLbl = Instance.new("TextLabel")
	sellRarCountLbl.Position = UDim2.fromOffset(2, 0)
	sellRarCountLbl.Size = UDim2.new(1, -92, 1, 0)
	sellRarCountLbl.BackgroundTransparency = 1
	sellRarCountLbl.Text = "Rarity Dijual (0/14 • All)"
	sellRarCountLbl.Font = Enum.Font.GothamBold
	sellRarCountLbl.TextSize = 9.5
	sellRarCountLbl.TextColor3 = pal.muted
	sellRarCountLbl.TextXAlignment = Enum.TextXAlignment.Left
	sellRarCountLbl.ZIndex = 9
	sellRarCountLbl.Parent = sellRarHeader

	local sellRarAllBtn = Instance.new("TextButton")
	sellRarAllBtn.AnchorPoint = Vector2.new(1, 0.5)
	sellRarAllBtn.Position = UDim2.new(1, -44, 0.5, 0)
	sellRarAllBtn.Size = UDim2.fromOffset(40, 18)
	sellRarAllBtn.BackgroundColor3 = pal.row
	sellRarAllBtn.BorderSizePixel = 0
	sellRarAllBtn.Text = "All"
	sellRarAllBtn.Font = Enum.Font.GothamBold
	sellRarAllBtn.TextSize = 9
	sellRarAllBtn.TextColor3 = pal.text
	sellRarAllBtn.ZIndex = 9
	sellRarAllBtn.Parent = sellRarHeader
	round(sellRarAllBtn, 4)
	stroke(sellRarAllBtn, pal.border, 1)

	local sellRarClrBtn = Instance.new("TextButton")
	sellRarClrBtn.AnchorPoint = Vector2.new(1, 0.5)
	sellRarClrBtn.Position = UDim2.new(1, 0, 0.5, 0)
	sellRarClrBtn.Size = UDim2.fromOffset(40, 18)
	sellRarClrBtn.BackgroundColor3 = pal.row
	sellRarClrBtn.BorderSizePixel = 0
	sellRarClrBtn.Text = "Clear"
	sellRarClrBtn.Font = Enum.Font.GothamBold
	sellRarClrBtn.TextSize = 9
	sellRarClrBtn.TextColor3 = pal.muted
	sellRarClrBtn.ZIndex = 9
	sellRarClrBtn.Parent = sellRarHeader
	round(sellRarClrBtn, 4)
	stroke(sellRarClrBtn, pal.border, 1)

	local sellRarScroll = Instance.new("ScrollingFrame")
	sellRarScroll.Position = UDim2.fromOffset(0, 52)
	sellRarScroll.Size = UDim2.new(1, 0, 1, -52)
	sellRarScroll.BackgroundColor3 = pal.inputBg
	sellRarScroll.BorderSizePixel = 0
	sellRarScroll.ScrollBarThickness = 3
	sellRarScroll.ScrollBarImageColor3 = pal.accent
	sellRarScroll.CanvasSize = UDim2.fromOffset(0, 0)
	sellRarScroll.ZIndex = 8
	sellRarScroll.Parent = sellFiltContainer
	round(sellRarScroll, 7)
	stroke(sellRarScroll, pal.border, 1)

	local sellRarLay = Instance.new("UIListLayout")
	sellRarLay.Padding = UDim.new(0, 4)
	sellRarLay.Parent = sellRarScroll

	local sellRarPad = Instance.new("UIPadding")
	sellRarPad.PaddingTop = UDim.new(0, 5)
	sellRarPad.PaddingBottom = UDim.new(0, 5)
	sellRarPad.PaddingLeft = UDim.new(0, 5)
	sellRarPad.PaddingRight = UDim.new(0, 6)
	sellRarPad.Parent = sellRarScroll

	sellRarLay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		sellRarScroll.CanvasSize = UDim2.fromOffset(0, sellRarLay.AbsoluteContentSize.Y + 10)
	end)

	local function refreshSellRarityCounter()
		local c = 0
		for _, r in ipairs(RARITIES) do
			if sellSelectedRarities[r] then c = c + 1 end
		end
		sellRarCountLbl.Text = string.format("Rarity Dijual (%d/%d • %s)", c, #RARITIES, c == 0 and "All" or "Filtered")
	end

	local sellRarSetters = {}
	for _, r in ipairs(RARITIES) do
		sellRarSetters[r] = makeCheckboxRow(sellRarScroll, r, nil, sellSelectedRarities[r], function(val)
			sellSelectedRarities[r] = val
			refreshSellRarityCounter()
		end)
	end

	sellRarAllBtn.MouseButton1Click:Connect(function()
		for _, r in ipairs(RARITIES) do
			sellSelectedRarities[r] = true
			if sellRarSetters[r] then sellRarSetters[r](true) end
		end
		refreshSellRarityCounter()
	end)

	sellRarClrBtn.MouseButton1Click:Connect(function()
		for _, r in ipairs(RARITIES) do
			sellSelectedRarities[r] = false
			if sellRarSetters[r] then sellRarSetters[r](false) end
		end
		refreshSellRarityCounter()
	end)

	refreshSellRarityCounter()

	addInfoRow(slayPage, "Travel Method", "Fast Glide (No Respawn)")
	addInfoRow(slayPage, "Auto Break Start", "Auto Respawn -> Target")
	addInfoRow(slayPage, "Rubberband Guard", "Glide -> Respawn Fallback")

	selectCategory(1)

	closeBtn.MouseButton1Click:Connect(function()
		for k in pairs(act) do act[k] = false end
		sellSession = sellSession + 1
		stealBusy = false
		stopVisualRespawnMask()
		setTpPad(nil)
		setCharNoclip(false)
		if noclipConn then
			noclipConn:Disconnect()
			noclipConn = nil
		end
		sg:Destroy()
	end)
end

-- Keyless mode: launch hub directly
openHub({ plan = "KEYLESS", remainingText = "Free Access" })
