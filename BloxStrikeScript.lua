-- сделано bot discord или mimo2.5

local function getExecutorEnv()
    if type(getgenv) == "function" then
        local ok, env = pcall(getgenv)
        if ok and type(env) == "table" then
            return env
        end
    end
    return nil
end

local execEnv = getExecutorEnv()
if execEnv and execEnv.FLauncherRB and type(execEnv.FLauncherRB.destroy) == "function" then
    pcall(execEnv.FLauncherRB.destroy)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local LocalPlayer = Players.LocalPlayer

local DrawingLib = Drawing
local RENDER_STEP_NAME = "FLauncherRB_CameraStep"
local CONFIG_FILE = "FLauncherRB_configs.json"
local LEGACY_CONFIG_FILE = "FLauncherRB.json"

local function getAttr(inst, name)
    if inst == nil then
        return nil
    end
    return inst:GetAttribute(name)
end

local function readNumberAttr(inst, name)
    if inst == nil then
        return nil
    end
    local value = inst:GetAttribute(name)
    if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
        return value
    end
    return nil
end

local function normalizeGamemodeValue(mode)
    if type(mode) ~= "string" then
        return ""
    end
    return (string.lower(mode):gsub("[%s_%-]", ""))
end

local cachedGamemodeRaw = nil
local cachedGamemodeNorm = ""
local function normalizeGamemode()
    local raw = getAttr(Workspace, "Gamemode")
    if raw ~= cachedGamemodeRaw then
        cachedGamemodeRaw = raw
        cachedGamemodeNorm = normalizeGamemodeValue(raw)
    end
    return cachedGamemodeNorm
end

local function isFfaModeValue(mode)
    return mode == "deathmatch" or mode == "ffa" or mode == "freeforall"
end

local function isFfaMode()
    return isFfaModeValue(normalizeGamemode())
end

local function isValidCharacter(char)
    return typeof(char) == "Instance" and char.Parent ~= nil and char:IsDescendantOf(Workspace)
end

local function isCharPresentationHidden(char)
    return char ~= nil and char:GetAttribute("ClientCharacterPresentationVisible") == false
end

local function modelBelongsToPlayer(model, plr)
    if Players:GetPlayerFromCharacter(model) == plr then
        return true
    end
    local userId = model:GetAttribute("UserId")
    if userId ~= nil and plr.UserId ~= nil and tostring(userId) == tostring(plr.UserId) then
        return true
    end
    if model.Name == plr.Name then
        local head = model:FindFirstChild("Head")
        if head and head:IsA("BasePart") then
            return true
        end
    end
    return false
end

local getPlayerCharacter
local getPlayerCharacterAny
do
    local cache = setmetatable({}, { __mode = "k" })
    local RESCAN = 0.25

    local function scan(plr, now)
        local entry = cache[plr]
        if entry then
            local model = entry.model
            if model ~= nil then
                if now - entry.at < RESCAN and isValidCharacter(model) then
                    return model
                end
            elseif now - entry.at < RESCAN then
                return nil
            end
        end
        local found = nil
        local folder = Workspace:FindFirstChild("Characters")
        if folder then
            local children = folder:GetChildren()
            for i = 1, #children do
                local model = children[i]
                if isValidCharacter(model) and modelBelongsToPlayer(model, plr) then
                    found = model
                    break
                end
            end
        end
        if entry then
            entry.model = found
            entry.at = now
        else
            cache[plr] = { model = found, at = now }
        end
        return found
    end

    getPlayerCharacter = function(plr)
        local char = plr.Character
        if isValidCharacter(char) then
            return char
        end
        return scan(plr, os.clock())
    end

    getPlayerCharacterAny = function(plr, cachedChar)
        local char = plr.Character
        if typeof(char) == "Instance" then
            return char
        end
        if typeof(cachedChar) == "Instance" and cachedChar.Parent ~= nil then
            return cachedChar
        end
        return scan(plr, os.clock())
    end
end

local function findCharPart(char, names)
    if not char then
        return nil
    end
    for _, name in ipairs(names) do
        local part = char:FindFirstChild(name)
        if part and part:IsA("BasePart") then
            return part
        end
    end
    for _, name in ipairs(names) do
        local part = char:FindFirstChild(name, true)
        if part and part:IsA("BasePart") then
            return part
        end
    end
    return nil
end

local function getHeadPart(char)
    return findCharPart(char, { "Head" })
end

local function getTorsoPart(char)
    return findCharPart(char, { "UpperTorso", "Torso", "LowerTorso" })
end

local function getRootPart(char)
    if not char then
        return nil
    end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not (root and root:IsA("BasePart")) then
        root = char.PrimaryPart
    end
    if root and root:IsA("BasePart") then
        return root
    end
    return getHeadPart(char)
end

local RIG_PART_NAMES = {
    Head = true,
    UpperTorso = true,
    LowerTorso = true,
    Torso = true,
    ["Left Arm"] = true,
    ["Right Arm"] = true,
    ["Left Leg"] = true,
    ["Right Leg"] = true,
    LeftUpperArm = true,
    LeftLowerArm = true,
    LeftHand = true,
    RightUpperArm = true,
    RightLowerArm = true,
    RightHand = true,
    LeftUpperLeg = true,
    LeftLowerLeg = true,
    LeftFoot = true,
    RightUpperLeg = true,
    RightLowerLeg = true,
    RightFoot = true,
}

local RIG_SKIP_NAMES = {
    HumanoidRootPart = true,
    Hitbox = true,
    CollisionCapsule = true,
}

local function scanEspParts(char)
    local named = {}
    local all = {}
    for _, item in ipairs(char:GetDescendants()) do
        if item:IsA("BasePart") and item.Parent then
            local name = item.Name
            if RIG_PART_NAMES[name] then
                named[#named + 1] = item
            end
            if not RIG_SKIP_NAMES[name] then
                all[#all + 1] = item
            end
        end
    end
    if #named > 0 then
        return named
    end
    return all
end

local function isPlayerDead(plr, char)
    if getAttr(plr, "Dead") == true or getAttr(plr, "IsSpectating") == true then
        return true
    end
    if char and getAttr(char, "Dead") == true then
        return true
    end
    return false
end

local function getHealth(plr, char, rig)
    if not char then
        return 0, 100
    end
    if rig then
        local at = rig.hpAt
        if at and (os.clock() - at) < 0.1 then
            return rig.hp, rig.maxHp
        end
    end
    local head, torso, root, hum, hitbox
    if rig then
        head, torso, root, hum, hitbox = rig.head, rig.torso, rig.root, rig.hum, rig.hitbox
    else
        head = getHeadPart(char)
        torso = getTorsoPart(char)
        root = getRootPart(char)
        hitbox = char:FindFirstChild("Hitbox", true)
        hum = char:FindFirstChildOfClass("Humanoid")
    end
    local hp = readNumberAttr(head, "Health")
    if hp == nil then
        hp = readNumberAttr(torso, "Health")
    end
    if hp == nil then
        hp = readNumberAttr(root, "Health")
    end
    if hp == nil then
        hp = readNumberAttr(hitbox, "Health")
    end
    if hp == nil then
        hp = readNumberAttr(char, "Health")
    end
    if hp == nil then
        hp = readNumberAttr(plr, "Health")
    end
    if hp == nil and hum then
        hp = hum.Health
    end
    if hp == nil then
        hp = 100
    end
    if getAttr(char, "Dead") == true or getAttr(plr, "Dead") == true then
        hp = 0
    end
    local maxHp = readNumberAttr(char, "MaxHealth") or readNumberAttr(plr, "MaxHealth")
    if maxHp == nil and hum then
        maxHp = hum.MaxHealth
    end
    if maxHp == nil or maxHp <= 0 then
        maxHp = 100
    end
    if rig then
        rig.hp, rig.maxHp, rig.hpAt = hp, maxHp, os.clock()
    end
    return hp, maxHp
end

local function getTeam(plr)
    local team = getAttr(plr, "Team")
    if team == nil then
        team = plr.Team
    end
    return team
end

local function isTeammate(plr)
    if isFfaMode() then
        return false
    end
    local myTeam = getTeam(LocalPlayer)
    local otherTeam = getTeam(plr)
    if myTeam == nil or otherTeam == nil then
        return false
    end
    if myTeam == otherTeam then
        return true
    end
    if typeof(myTeam) == "Instance" and typeof(otherTeam) == "Instance" and myTeam.TeamColor == otherTeam.TeamColor then
        return true
    end
    return false
end

local COLOR_BG = Color3.fromRGB(18, 18, 24)
local COLOR_PANEL = Color3.fromRGB(26, 26, 34)
local COLOR_LINE = Color3.fromRGB(48, 48, 62)
local COLOR_TEXT = Color3.fromRGB(242, 242, 247)
local COLOR_DIM = Color3.fromRGB(154, 154, 170)
local COLOR_ACCENT = Color3.fromRGB(124, 92, 255)
local COLOR_DANGER = Color3.fromRGB(255, 105, 97)
local FONT = Enum.Font.Gotham
local FONT_MED = Enum.Font.GothamMedium
local FONT_BOLD = Enum.Font.GothamBold

local CONFIG = {
    aim_enabled = true,
    aim_head = true,
    aim_walls = true,
    aim_team = true,
    aim_fov = 160,
    aim_smooth = 3,
    aim_fovcircle = true,
    aim_always = false,
    aim_bind = "mouse:MouseButton2",
    esp_enabled = true,
    esp_names = true,
    esp_dist = true,
    esp_hp = true,
    esp_tracer = true,
    esp_head = true,
    esp_maxdist = 1200,
    esp_grenade_path = true,
    esp_bones = false,
    esp_chams = false,
    esp_team_colors = false,
    esp_vis_colors = false,
    cam_enabled = false,
    cam_fov = 75,
    cam_offset = 0.35,
    skin_enabled = false,
    skin_preset = 1,
    skin_presets = "",
    skin_anim_mode = 2,
    skin_custom_enabled = false,
    skin_custom_kind = 1,
    skin_custom_flag = 1,
    skin_custom_texture = "",
    vis_cc = false,
    vis_tint_hue = 210,
    vis_tint_strength = 0,
    vis_sat = 0,
    vis_bright = 0,
    vis_contrast = 0,
    vis_sky = 1,
    vis_fov_enabled = false,
    vis_fov_lock = true,
    vis_fov = 90,
    util_antiflash = true,
    util_nofog = false,
    util_crosshair = false,
    util_crosshair_size = 9,
    util_crosshair_gap = 4,
    util_fps = false,
    util_grenade_warn = false,
    trig_enabled = false,
    trig_always = false,
    trig_team = true,
    trig_head = false,
    trig_delay = 30,
    trig_interval = 90,
    trig_bind = "key:LeftAlt",
    util_autoreload = false,
    util_radar = false,
    util_radar_range = 150,
}

local DEFAULT_CONFIG = {}
for key, value in pairs(CONFIG) do
    DEFAULT_CONFIG[key] = value
end

local CONFIG_PRESETS = {
    Legit = {
        aim_enabled = true,
        aim_head = true,
        aim_walls = true,
        aim_team = true,
        aim_fov = 90,
        aim_smooth = 6,
        aim_fovcircle = true,
        aim_always = false,
        esp_enabled = true,
        esp_names = true,
        esp_dist = true,
        esp_hp = false,
        esp_tracer = false,
        esp_head = false,
        esp_maxdist = 700,
        esp_grenade_path = true,
        cam_enabled = false,
        vis_cc = false,
        vis_sky = 1,
        vis_fov_enabled = false,
    },
    Rage = {
        aim_enabled = true,
        aim_head = true,
        aim_walls = false,
        aim_team = false,
        aim_fov = 420,
        aim_smooth = 1,
        aim_fovcircle = true,
        aim_always = true,
        esp_enabled = true,
        esp_names = true,
        esp_dist = true,
        esp_hp = true,
        esp_tracer = true,
        esp_head = true,
        esp_maxdist = 2500,
        esp_grenade_path = true,
        cam_enabled = false,
        vis_cc = true,
        vis_tint_hue = 0,
        vis_tint_strength = 30,
        vis_sat = 20,
        vis_bright = 5,
        vis_contrast = 15,
        vis_sky = 7,
        vis_fov_enabled = true,
        vis_fov = 110,
    },
    ["Кино"] = {
        aim_enabled = true,
        aim_head = true,
        aim_walls = true,
        aim_team = true,
        aim_fov = 120,
        aim_smooth = 4,
        aim_fovcircle = false,
        aim_always = false,
        esp_enabled = true,
        esp_names = true,
        esp_dist = false,
        esp_hp = false,
        esp_tracer = false,
        esp_head = false,
        esp_maxdist = 1000,
        esp_grenade_path = true,
        cam_enabled = true,
        cam_fov = 80,
        cam_offset = 0.4,
        vis_cc = true,
        vis_tint_hue = 210,
        vis_tint_strength = 25,
        vis_sat = 15,
        vis_bright = 0,
        vis_contrast = 12,
        vis_sky = 3,
        vis_fov_enabled = false,
        vis_fov = 90,
    },
}

CONFIG._espPalette = {
    [0] = Color3.fromRGB(255, 80, 80),
    [1] = Color3.fromRGB(255, 170, 60),
    [2] = Color3.fromRGB(85, 255, 130),
    [3] = Color3.fromRGB(80, 200, 255),
    [4] = Color3.fromRGB(255, 255, 255),
}

CONFIG._skelPairs = {
    { "Head", "UpperTorso" },
    { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" },
    { "UpperTorso", "RightUpperArm" },
    { "LowerTorso", "LeftUpperLeg" },
    { "LowerTorso", "RightUpperLeg" },
    { "LeftUpperArm", "LeftLowerArm" },
    { "LeftLowerArm", "LeftHand" },
    { "RightUpperArm", "RightLowerArm" },
    { "RightLowerArm", "RightHand" },
    { "LeftUpperLeg", "LeftLowerLeg" },
    { "LeftLowerLeg", "LeftFoot" },
    { "RightUpperLeg", "RightLowerLeg" },
    { "RightLowerLeg", "RightFoot" },
    { "Head", "Torso" },
    { "Torso", "Left Arm" },
    { "Torso", "Right Arm" },
    { "Torso", "Left Leg" },
    { "Torso", "Right Leg" },
}

local aimBindKind = "mouse"
local aimBindInputType = Enum.UserInputType.MouseButton2
local aimBindKeyCode = nil

local function refreshBindCache()
    aimBindKind = "mouse"
    aimBindInputType = Enum.UserInputType.MouseButton2
    aimBindKeyCode = nil
    local kind, name = tostring(CONFIG.aim_bind):match("^(%a+):(.+)$")
    if kind == "key" then
        local code = Enum.KeyCode[name]
        if code then
            aimBindKind = "key"
            aimBindInputType = nil
            aimBindKeyCode = code
        end
    elseif kind == "mouse" then
        local inputType = Enum.UserInputType[name]
        if inputType then
            aimBindInputType = inputType
        end
    end
end

local function clampConfig()
    CONFIG.aim_fov = math.clamp(math.floor((tonumber(CONFIG.aim_fov) or 160) + 0.5), 20, 1000)
    CONFIG.aim_smooth = math.clamp(math.floor((tonumber(CONFIG.aim_smooth) or 3) + 0.5), 1, 20)
    CONFIG.esp_maxdist = math.clamp(math.floor((tonumber(CONFIG.esp_maxdist) or 1200) + 0.5), 50, 5000)
    CONFIG.cam_fov = math.clamp(math.floor((tonumber(CONFIG.cam_fov) or 75) + 0.5), 40, 120)
    CONFIG.cam_offset = math.clamp(tonumber(CONFIG.cam_offset) or 0.35, -2, 3)
    CONFIG.cam_offset = math.floor(CONFIG.cam_offset * 100 + 0.5) / 100
    CONFIG.vis_tint_hue = math.clamp(math.floor((tonumber(CONFIG.vis_tint_hue) or 210) + 0.5), 0, 360)
    CONFIG.vis_tint_strength = math.clamp(math.floor((tonumber(CONFIG.vis_tint_strength) or 0) + 0.5), 0, 100)
    CONFIG.vis_sat = math.clamp(math.floor((tonumber(CONFIG.vis_sat) or 0) + 0.5), -100, 100)
    CONFIG.vis_bright = math.clamp(math.floor((tonumber(CONFIG.vis_bright) or 0) + 0.5), -100, 100)
    CONFIG.vis_contrast = math.clamp(math.floor((tonumber(CONFIG.vis_contrast) or 0) + 0.5), -100, 100)
    CONFIG.vis_sky = math.clamp(math.floor((tonumber(CONFIG.vis_sky) or 1) + 0.5), 1, 7)
    CONFIG.vis_fov = math.clamp(math.floor((tonumber(CONFIG.vis_fov) or 90) + 0.5), 40, 120)
    CONFIG.util_crosshair_size = math.clamp(math.floor((tonumber(CONFIG.util_crosshair_size) or 9) + 0.5), 2, 30)
    CONFIG.util_crosshair_gap = math.clamp(math.floor((tonumber(CONFIG.util_crosshair_gap) or 4) + 0.5), 0, 20)
    CONFIG.trig_delay = math.clamp(math.floor((tonumber(CONFIG.trig_delay) or 30) + 0.5), 0, 300)
    CONFIG.trig_interval = math.clamp(math.floor((tonumber(CONFIG.trig_interval) or 90) + 0.5), 30, 500)
    CONFIG.util_radar_range = math.clamp(math.floor((tonumber(CONFIG.util_radar_range) or 150) + 0.5), 30, 500)
    CONFIG.skin_preset = math.clamp(math.floor((tonumber(CONFIG.skin_preset) or 1) + 0.5), 1, 64)
    local rawPresets = CONFIG.skin_presets
    if type(rawPresets) ~= "string" or rawPresets == "" then
        rawPresets = tostring(CONFIG.skin_preset)
    end
    if rawPresets == "none" then
        CONFIG.skin_presets = "none"
    else
        local seenPresets, presetParts = {}, {}
        for token in string.gmatch(rawPresets, "%d+") do
            local index = tonumber(token)
            if index and index >= 1 and index <= 64 and not seenPresets[index] then
                seenPresets[index] = true
                presetParts[#presetParts + 1] = tostring(index)
            end
        end
        if #presetParts > 0 then
            CONFIG.skin_presets = table.concat(presetParts, ",")
            if not seenPresets[CONFIG.skin_preset] then
                CONFIG.skin_preset = tonumber(presetParts[#presetParts]) or 1
            end
        else
            CONFIG.skin_presets = "none"
        end
    end
    CONFIG.skin_anim_mode = math.clamp(math.floor((tonumber(CONFIG.skin_anim_mode) or 2) + 0.5), 1, 3)
    CONFIG.skin_custom_kind = math.clamp(math.floor((tonumber(CONFIG.skin_custom_kind) or 1) + 0.5), 1, 2)
    CONFIG.skin_custom_flag = math.clamp(math.floor((tonumber(CONFIG.skin_custom_flag) or 1) + 0.5), 1, 8)
    local customTexture = string.gsub(tostring(CONFIG.skin_custom_texture or ""), "[%c]", "")
    customTexture = string.match(customTexture, "^%s*(.-)%s*$") or ""
    if #customTexture > 96 then
        customTexture = string.sub(customTexture, 1, 96)
    end
    CONFIG.skin_custom_texture = customTexture
    local function validBind(value)
        if type(value) ~= "string" then
            return false
        end
        local kind, name = value:match("^(%a+):(.+)$")
        if kind ~= "mouse" and kind ~= "key" then
            return false
        end
        local ok, found = pcall(function()
            if kind == "mouse" then
                return Enum.UserInputType[name]
            end
            return Enum.KeyCode[name]
        end)
        return ok and found ~= nil
    end
    if not validBind(CONFIG.aim_bind) then
        CONFIG.aim_bind = "mouse:MouseButton2"
    end
    if not validBind(CONFIG.trig_bind) then
        CONFIG.trig_bind = "key:LeftAlt"
    end
    refreshBindCache()
end

local function copyConfigValues(source)
    local out = {}
    for key, default in pairs(DEFAULT_CONFIG) do
        local value = source and source[key]
        if type(value) == type(default) then
            out[key] = value
        else
            out[key] = default
        end
    end
    return out
end

local function applyConfigValues(values)
    for key, default in pairs(DEFAULT_CONFIG) do
        local value = values and values[key]
        if type(value) == type(default) then
            CONFIG[key] = value
        else
            CONFIG[key] = default
        end
    end
end

local configProfiles = {}
local activeProfile = "default"

local function ensureConfigProfiles()
    if next(configProfiles) == nil then
        configProfiles["default"] = copyConfigValues(nil)
    end
    if configProfiles[activeProfile] == nil then
        if configProfiles["default"] ~= nil then
            activeProfile = "default"
        else
            activeProfile = next(configProfiles)
        end
    end
end

local function normalizeProfileName(raw)
    if type(raw) ~= "string" then
        return nil
    end
    local name = string.match(raw, "^%s*(.-)%s*$")
    if not name or name == "" or string.find(name, "%c") then
        return nil
    end
    return name
end

local function readJsonFile(path)
    if type(isfile) == "function" and type(readfile) == "function" then
        local okFile, exists = pcall(isfile, path)
        if okFile and exists then
            local ok, data = pcall(function()
                return HttpService:JSONDecode(readfile(path))
            end)
            if ok and type(data) == "table" then
                return data
            end
        end
    end
    return nil
end

local function writeJsonFile(path, data)
    if type(writefile) ~= "function" then
        return
    end
    pcall(function()
        writefile(path, HttpService:JSONEncode(data))
    end)
end

local function loadConfig()
    local data = readJsonFile(CONFIG_FILE)
    local configVersion = 1
    if data and type(data.profiles) == "table" then
        configVersion = tonumber(data.version) or 1
        for name, values in pairs(data.profiles) do
            if type(name) == "string" and name ~= "" and type(values) == "table" then
                configProfiles[name] = copyConfigValues(values)
            end
        end
        if type(data.active) == "string" then
            activeProfile = data.active
        end
    end
    if next(configProfiles) == nil then
        local legacy = readJsonFile(LEGACY_CONFIG_FILE)
        if legacy then
            configProfiles["default"] = copyConfigValues(legacy)
        end
    end
    ensureConfigProfiles()
    applyConfigValues(configProfiles[activeProfile])
    clampConfig()
end

local function saveConfig()
    ensureConfigProfiles()
    configProfiles[activeProfile] = copyConfigValues(CONFIG)
    local profilesOut = {}
    for name, values in pairs(configProfiles) do
        profilesOut[name] = values
    end
    writeJsonFile(CONFIG_FILE, {
        version = 3,
        active = activeProfile,
        profiles = profilesOut,
    })
end

loadConfig()
saveConfig()

local function isBindDown()
    if aimBindKind == "key" then
        return aimBindKeyCode ~= nil and UserInputService:IsKeyDown(aimBindKeyCode)
    end
    return aimBindInputType ~= nil and UserInputService:IsMouseButtonPressed(aimBindInputType)
end

local rbxActiveFn = nil
if type(isrbxactive) == "function" then
    rbxActiveFn = isrbxactive
end

local function isWindowActive()
    local okFocus, focused = pcall(function()
        return UserInputService.WindowFocused == true
    end)
    if okFocus and focused then
        return true
    end
    if rbxActiveFn then
        local ok, active = pcall(rbxActiveFn)
        if ok and active ~= nil then
            return active == true
        end
    end
    return okFocus and focused
end

local AIM_ROOT_OFFSET = Vector3.new(0, 0.8, 0)
local aimRigs = {}

local function getAimRig(plr, char, now)
    local rig = aimRigs[plr]
    if rig and rig.char == char then
        local fresh = (now - rig.scannedAt) <= 0.5
        if rig.head == nil and (now - rig.scannedAt) > 0.1 then
            fresh = false
        end
        if fresh
            and (rig.head == nil or rig.head.Parent == char)
            and (rig.torso == nil or rig.torso.Parent == char)
            and (rig.root == nil or rig.root.Parent == char)
            and (rig.hum == nil or rig.hum.Parent == char)
            and (rig.hitbox == nil or rig.hitbox.Parent == char) then
            return rig
        end
    end
    if not rig then
        rig = {}
        aimRigs[plr] = rig
    end
    rig.char = char
    rig.scannedAt = now
    rig.head = getHeadPart(char)
    rig.torso = getTorsoPart(char)
    rig.root = getRootPart(char)
    rig.hum = char:FindFirstChildOfClass("Humanoid")
    rig.hitbox = char:FindFirstChild("Hitbox", true)
    rig.hpAt = nil
    return rig
end

local function getAimPointFromRig(rig)
    if CONFIG.aim_head and rig.head then
        return rig.head, rig.head.Position
    end
    local torso = rig.torso
    if torso then
        return torso, torso.Position
    end
    local root = rig.root
    if root then
        return root, root.Position + AIM_ROOT_OFFSET
    end
    return nil, nil
end

local function getChestAnchor(char, now)
    if not char or not char.Parent then
        return nil, nil
    end
    local rig = getAimRig(LocalPlayer, char, now or os.clock())
    local torso = rig.torso
    local root = rig.root
    local anchor = torso or root
    if not anchor or not anchor:IsA("BasePart") then
        return nil, nil
    end
    local look = (root and root:IsA("BasePart") and root.CFrame.LookVector) or anchor.CFrame.LookVector
    local pos = anchor.Position
    if anchor.Name == "HumanoidRootPart" or root == anchor and not torso then
        pos = pos + Vector3.new(0, 0.8, 0)
    end
    return pos, look
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function getAimTargetName(plr)
    local name = plr.DisplayName
    if name == nil or name == "" then
        name = plr.Name
    end
    return name
end

local function hasLineOfSight(origin, targetChar, point, cam, localChar, force)
    if not force and not CONFIG.aim_walls then
        return true
    end
    local delta = point - origin
    local total = delta.Magnitude
    if total < 0.05 then
        return true
    end
    local unit = delta / total
    local startDist = 0
    local extras = nil
    local baseFilter = { cam }
    if localChar then
        baseFilter[2] = localChar
    end
    for _ = 1, 5 do
        local startOrigin = origin + unit * startDist
        local remaining = total - startDist
        if remaining < 0.05 then
            return true
        end
        if extras then
            local filter = { cam }
            local n = 1
            if localChar then
                n = 2
                filter[2] = localChar
            end
            for i = 1, #extras do
                n = n + 1
                filter[n] = extras[i]
            end
            rayParams.FilterDescendantsInstances = filter
        else
            rayParams.FilterDescendantsInstances = baseFilter
        end
        local hit = Workspace:Raycast(startOrigin, unit * remaining, rayParams)
        if hit == nil or hit.Instance == nil then
            return true
        end
        if hit.Instance:IsDescendantOf(targetChar) then
            return true
        end
        if hit.Instance.CanCollide ~= false then
            return false
        end
        if not extras then
            extras = {}
        end
        extras[#extras + 1] = hit.Instance
        local advance = 0
        if hit.Position ~= nil then
            advance = (hit.Position - startOrigin):Dot(unit)
        end
        if advance < 0.05 then
            advance = 0.05
        end
        startDist = startDist + advance + 0.05
    end
    return true
end

local function sortByScreenDist(a, b)
    return a.screenDist < b.screenDist
end

local botList = {}
local refreshBotCharacters = nil

local function findAimTarget(cam, localChar, now)
    if refreshBotCharacters then
        refreshBotCharacters(now)
    end
    local vp = cam.ViewportSize
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local fov = CONFIG.aim_fov
    local camPos = cam.CFrame.Position
    local candidates = {}

    local function considerTarget(plr, char)
        if not char or char == localChar or isPlayerDead(plr, char) then
            return
        end
        if isCharPresentationHidden(char) then
            return
        end
        if CONFIG.aim_team and isTeammate(plr) then
            return
        end
        local rig = getAimRig(plr, char, now)
        local hp = getHealth(plr, char, rig)
        if hp <= 0 then
            return
        end
        local _, point = getAimPointFromRig(rig)
        if not point then
            return
        end
        local sp = cam:WorldToViewportPoint(point)
        if sp.Z <= 0.1 then
            return
        end
        local dx, dy = sp.X - center.X, sp.Y - center.Y
        local screenDist = math.sqrt(dx * dx + dy * dy)
        if screenDist <= fov then
            candidates[#candidates + 1] = {
                char = char,
                plr = plr,
                point = point,
                screenDist = screenDist,
            }
        end
    end

    local players = CONFIG._u.players or Players:GetPlayers()
    for i = 1, #players do
        local plr = players[i]
        if plr ~= LocalPlayer then
            considerTarget(plr, getPlayerCharacter(plr))
        end
    end
    for i = 1, #botList do
        local desc = botList[i]
        considerTarget(desc, desc.Character)
    end

    local count = #candidates
    if count == 0 then
        return nil, nil, 0
    end
    if count > 1 then
        table.sort(candidates, sortByScreenDist)
    end

    local origin = camPos
    for i = 1, count do
        local candidate = candidates[i]
        if hasLineOfSight(origin, candidate.char, candidate.point, cam, localChar) then
            return candidate.point, getAimTargetName(candidate.plr), count
        end
    end
    return nil, nil, count
end

local ESP_PROPS = { "box", "hpBg", "hpFill", "name", "dist", "tracer", "headCircle" }
local espStates = {}

local function setCached(obj, cache, key, value)
    if cache[key] ~= value then
        cache[key] = value
        obj[key] = value
    end
end

local function buildEspState()
    local st = {}
    st.box = DrawingLib.new("Square")
    st.box.Filled = false
    st.box.Thickness = 1
    st.box.Color = Color3.fromRGB(255, 255, 255)
    st.box.Transparency = 1
    st.box.Visible = false
    st.box.ZIndex = 2

    st.hpBg = DrawingLib.new("Square")
    st.hpBg.Filled = true
    st.hpBg.Color = Color3.fromRGB(0, 0, 0)
    st.hpBg.Transparency = 0.75
    st.hpBg.Visible = false
    st.hpBg.ZIndex = 3

    st.hpFill = DrawingLib.new("Square")
    st.hpFill.Filled = true
    st.hpFill.Color = Color3.fromRGB(0, 220, 80)
    st.hpFill.Transparency = 1
    st.hpFill.Visible = false
    st.hpFill.ZIndex = 3

    st.name = DrawingLib.new("Text")
    st.name.Text = ""
    st.name.Font = (DrawingLib.Fonts and DrawingLib.Fonts.UI) or 0
    st.name.Size = 13
    st.name.Position = Vector2.new(0, 0)
    st.name.Center = true
    st.name.Outline = true
    st.name.OutlineColor = Color3.fromRGB(0, 0, 0)
    st.name.Color = Color3.fromRGB(255, 255, 255)
    st.name.Visible = false
    st.name.ZIndex = 4

    st.dist = DrawingLib.new("Text")
    st.dist.Text = ""
    st.dist.Font = (DrawingLib.Fonts and DrawingLib.Fonts.UI) or 0
    st.dist.Size = 12
    st.dist.Position = Vector2.new(0, 0)
    st.dist.Center = true
    st.dist.Outline = true
    st.dist.OutlineColor = Color3.fromRGB(0, 0, 0)
    st.dist.Color = Color3.fromRGB(235, 235, 235)
    st.dist.Visible = false
    st.dist.ZIndex = 4

    st.tracer = DrawingLib.new("Line")
    st.tracer.From = Vector2.new(0, 0)
    st.tracer.To = Vector2.new(0, 0)
    st.tracer.Thickness = 1
    st.tracer.Color = Color3.fromRGB(255, 255, 255)
    st.tracer.Transparency = 0.55
    st.tracer.Visible = false
    st.tracer.ZIndex = 1

    st.headCircle = DrawingLib.new("Circle")
    st.headCircle.Position = Vector2.new(0, 0)
    st.headCircle.Radius = 4
    st.headCircle.Thickness = 1
    st.headCircle.Filled = false
    st.headCircle.Color = Color3.fromRGB(255, 255, 255)
    st.headCircle.Transparency = 0.9
    st.headCircle.Visible = false
    st.headCircle.ZIndex = 2

    st.cache = {
        box = {},
        hpBg = {},
        hpFill = {},
        name = {},
        dist = {},
        tracer = {},
        headCircle = {},
    }
    st.char = nil
    st.parts = {}
    st.partsAt = 0
    st.shown = false
    st.snapshot = nil
    st.vel = nil
    st.lastRoot = nil
    st.lastRootT = nil
    st.culledBadPos = nil
    st.shownPos = nil
    st.boneLines = nil
    st.boneCache = nil
    st.boneSource = nil
    st.boneLayout = nil
    st.hl = nil
    st.hlChar = nil
    st.hlState = nil
    st.vis = nil
    st.visAt = nil
    st.visChar = nil
    return st
end

local function hideEspState(st)
    if not st or not st.shown then
        return
    end
    st.shown = false
    for _, key in ipairs(ESP_PROPS) do
        local obj = st[key]
        if obj then
            obj.Visible = false
        end
    end
    if st.boneLines then
        for i = 1, #st.boneLines do
            local ln = st.boneLines[i]
            if ln then
                ln.Visible = false
            end
        end
    end
    if st.hl then
        pcall(function()
            st.hl.Enabled = false
        end)
    end
end

local function destroyEspState(st)
    if not st then
        return
    end
    for _, key in ipairs(ESP_PROPS) do
        local obj = st[key]
        if obj then
            pcall(function() obj:Remove() end)
        end
    end
    if st.boneLines then
        for i = 1, #st.boneLines do
            local ln = st.boneLines[i]
            if ln then
                pcall(function() ln:Remove() end)
            end
        end
        st.boneLines = nil
    end
    if st.hl then
        pcall(function() st.hl:Destroy() end)
        st.hl = nil
        st.hlChar = nil
        st.hlState = nil
    end
end

local function clearEspTracking(st)
    st.snapshot = nil
    st.char = nil
    st.parts = {}
    st.vel = nil
    st.lastRoot = nil
    st.lastRootT = nil
    st.culledBadPos = nil
    st.shownPos = nil
end

local botDescriptors = {}
local botScanAt = -math.huge
local BOT_SCAN_INTERVAL = 0.5

local function botGetAttribute(self, name)
    local model = self.model
    if model then
        return model:GetAttribute(name)
    end
    return nil
end

local function getBotTeam(model)
    local team = model:GetAttribute("Team")
    if team == nil then
        local hum = model:FindFirstChildOfClass("Humanoid")
        if hum then
            team = hum:GetAttribute("Team")
        end
    end
    return team
end

local function isBotCandidateModel(model)
    if typeof(model) ~= "Instance" then
        return false
    end
    if not model:IsDescendantOf(Workspace) then
        return false
    end
    if Players:GetPlayerFromCharacter(model) ~= nil then
        return false
    end
    if string.sub(model.Name, 1, 19) == "EndScreenCharacter_" then
        return false
    end
    if getAttr(model, "Dead") == true then
        return false
    end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if hum then
        local hp = hum.Health
        if type(hp) == "number" and hp <= 0 then
            return false
        end
        return true
    end
    local head = model:FindFirstChild("Head")
    local root = model:FindFirstChild("HumanoidRootPart")
    return (head ~= nil and head:IsA("BasePart")) or (root ~= nil and root:IsA("BasePart"))
end

refreshBotCharacters = (function()
local rejectUntil = setmetatable({}, { __mode = "k" })
return function(now)
    if now - botScanAt < BOT_SCAN_INTERVAL then
        return
    end
    botScanAt = now

    local owned = {}
    local players = CONFIG._u.players or Players:GetPlayers()
    for i = 1, #players do
        local p = players[i]
        local c = p.Character
        if typeof(c) == "Instance" then
            owned[c] = true
        end
        local alt = getPlayerCharacter(p)
        if alt then
            owned[alt] = true
        end
    end

    local seen = {}
    local list = {}
    local function consider(model)
        if seen[model] or owned[model] then
            return
        end
        local rj = rejectUntil[model]
        if rj and now < rj then
            return
        end
        if not isBotCandidateModel(model) then
            rejectUntil[model] = now + 2
            return
        end
        seen[model] = true
        local desc = botDescriptors[model]
        if not desc then
            desc = {
                model = model,
                Character = model,
                Name = model.Name,
                DisplayName = model.Name,
                Team = nil,
                IsBot = true,
            }
            desc.GetAttribute = botGetAttribute
            botDescriptors[model] = desc
        end
        desc.Character = model
        desc.Name = model.Name
        local dn = model:GetAttribute("DisplayName")
        if dn == nil or dn == "" then
            local hum = model:FindFirstChildOfClass("Humanoid")
            if hum and type(hum.DisplayName) == "string" and hum.DisplayName ~= "" then
                dn = hum.DisplayName
            else
                dn = model.Name
            end
        end
        desc.DisplayName = dn
        desc.Team = getBotTeam(model)
        list[#list + 1] = desc
    end

    local folder = Workspace:FindFirstChild("Characters")
    if folder then
        local children = folder:GetChildren()
        for i = 1, #children do
            local child = children[i]
            if child:IsA("Model") then
                consider(child)
            elseif child:IsA("Folder") then
                local subs = child:GetChildren()
                for j = 1, #subs do
                    local sub = subs[j]
                    if sub:IsA("Model") then
                        consider(sub)
                    end
                end
            end
        end
    end
    if type(Workspace.GetChildren) == "function" then
        local wsChildren = Workspace:GetChildren()
        for i = 1, #wsChildren do
            local child = wsChildren[i]
            if child ~= folder and child:IsA("Model") then
                consider(child)
            end
        end
    end

    for model, desc in pairs(botDescriptors) do
        if not seen[model] then
            botDescriptors[model] = nil
            local st = espStates[desc]
            if st then
                destroyEspState(st)
                espStates[desc] = nil
            end
            aimRigs[desc] = nil
        end
    end
    table.clear(botList)
    for i = 1, #list do
        botList[i] = list[i]
    end
end
end)()

local function refreshPartSnap(sp, part)
    local size = part.Size
    local old = sp.size
    if not sp.corners or not old or old.X ~= size.X or old.Y ~= size.Y or old.Z ~= size.Z then
        sp.size = size
        local hx, hy, hz = size.X * 0.5, size.Y * 0.5, size.Z * 0.5
        sp.corners = {
            Vector3.new(-hx, -hy, -hz),
            Vector3.new(hx, -hy, -hz),
            Vector3.new(-hx, hy, -hz),
            Vector3.new(hx, hy, -hz),
            Vector3.new(-hx, -hy, hz),
            Vector3.new(hx, -hy, hz),
            Vector3.new(-hx, hy, hz),
            Vector3.new(hx, hy, hz),
        }
    end
    sp.cf = part.CFrame
    sp.hidden = part.Transparency >= 0.98
    sp.name = part.Name
end

local function computeSnapshotBounds(snap, includeHidden, ox, oy, oz)
    local minX, minY, minZ = math.huge, math.huge, math.huge
    local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
    local any = false
    for i = 1, #snap.parts do
        local sp = snap.parts[i]
        if includeHidden or not sp.hidden then
            local cf = sp.cf
            local corners = sp.corners
            if corners then
                for k = 1, 8 do
                    local w = cf * corners[k]
                    local x, y, z = w.X + ox, w.Y + oy, w.Z + oz
                    if x < minX then minX = x end
                    if y < minY then minY = y end
                    if z < minZ then minZ = z end
                    if x > maxX then maxX = x end
                    if y > maxY then maxY = y end
                    if z > maxZ then maxZ = z end
                    any = true
                end
            end
        end
    end
    return any, minX, minY, minZ, maxX, maxY, maxZ
end

local function updateEspPlayer(plr, st, cam, vp, now)
    st.shownPos = nil
    if plr == LocalPlayer then
        hideEspState(st)
        return false
    end
    if getAttr(plr, "Dead") == true or getAttr(plr, "IsSpectating") == true then
        clearEspTracking(st)
        hideEspState(st)
        return false
    end

    local char = getPlayerCharacterAny(plr, st.char)
    if char and getAttr(char, "Dead") == true then
        clearEspTracking(st)
        hideEspState(st)
        return false
    end

    local hp, maxHp = nil, nil
    local rig = nil
    if char then
        rig = getAimRig(plr, char, now)
        hp, maxHp = getHealth(plr, char, rig)
        if hp <= 0 then
            clearEspTracking(st)
            hideEspState(st)
            return false
        end
    end

    local charLive = false
    local followHidden = false
    local culled = isCharPresentationHidden(char)
    local inWorkspace = char ~= nil and char:IsDescendantOf(Workspace)
    local root = rig and rig.root or nil

    if char and inWorkspace and not culled then
        charLive = true
        st.culledBadPos = nil
    elseif char and inWorkspace then
        local rootPos = root and root.Position
        if rootPos then
            local bad = st.culledBadPos
            local snap = st.snapshot
            if bad and (rootPos - bad).Magnitude <= 64 then
                followHidden = false
            elseif snap and snap.char == char and snap.rootPos then
                local elapsed = now - (snap.t or now)
                local jump = (rootPos - snap.rootPos).Magnitude
                if jump > 48 * math.max(elapsed, 0) + 8 then
                    st.culledBadPos = rootPos
                    followHidden = false
                else
                    followHidden = true
                end
            else
                followHidden = true
            end
        end
    end

    if charLive or followHidden then
        if st.char ~= char then
            st.partsAt = 0
            st.snapshot = nil
            st.vel = nil
            st.lastRoot = nil
            st.lastRootT = nil
            st.culledBadPos = nil
        end
        if st.char ~= char or (now - st.partsAt) > 0.5 then
            st.char = char
            st.partsAt = now
            st.parts = scanEspParts(char)
            st.snapshot = nil
        end

        local rootPos = root and root.Position or char:GetPivot().Position
        if st.lastRoot and st.lastRootT then
            local elapsed = now - st.lastRootT
            if elapsed > 0.004 and elapsed < 0.5 then
                local rawVel = (rootPos - st.lastRoot) / elapsed
                if rawVel.Magnitude > 250 then
                    rawVel = rawVel.Unit * 250
                end
                if st.vel then
                    st.vel = st.vel:Lerp(rawVel, 0.5)
                else
                    st.vel = rawVel
                end
            end
        end
        st.lastRoot = rootPos
        st.lastRootT = now

        local cp = cam.CFrame.Position
        local ddx, ddy, ddz = rootPos.X - cp.X, rootPos.Y - cp.Y, rootPos.Z - cp.Z
        local lim = CONFIG.esp_maxdist + 60
        if ddx * ddx + ddy * ddy + ddz * ddz > lim * lim then
            hideEspState(st)
            return false
        end

        local snap = st.snapshot
        if not snap or snap.char ~= char or #snap.parts ~= #st.parts then
            snap = { char = char, parts = {} }
            st.snapshot = snap
        end
        for i = 1, #st.parts do
            local part = st.parts[i]
            local sp = snap.parts[i]
            if not sp then
                sp = {}
                snap.parts[i] = sp
            end
            refreshPartSnap(sp, part)
        end
        snap.t = now
        snap.rootPos = rootPos
        snap.hp = hp
        snap.maxHp = maxHp
        snap.vel = st.vel
        local head = rig and rig.head or nil
        snap.headPos = head and head.Position or nil
        snap.headSizeY = head and head.Size.Y or nil
    elseif char then
        local snap = st.snapshot
        if not snap or snap.char ~= char then
            local parts = scanEspParts(char)
            if #parts > 0 then
                snap = { char = char, parts = {}, t = now, hp = hp, maxHp = maxHp }
                for i = 1, #parts do
                    local sp = {}
                    refreshPartSnap(sp, parts[i])
                    snap.parts[i] = sp
                end
                snap.rootPos = root and root.Position or (char.Parent and char:GetPivot().Position) or nil
                local head = rig and rig.head or nil
                snap.headPos = head and head.Position or nil
                snap.headSizeY = head and head.Size.Y or nil
                st.snapshot = snap
            end
        else
            snap.hp = hp
            snap.maxHp = maxHp
        end
    end

    local snap = st.snapshot
    if not snap or #snap.parts == 0 then
        hideEspState(st)
        return false
    end
    if hp == nil then
        hp = snap.hp or 100
        maxHp = snap.maxHp or 100
    end

    local offsetX, offsetY, offsetZ = 0, 0, 0
    if not charLive and not followHidden and snap.vel and snap.t then
        local elapsed = math.clamp(now - snap.t, 0, 1.25)
        local v = snap.vel * elapsed
        offsetX, offsetY, offsetZ = v.X, v.Y, v.Z
    end

    local camPos = cam.CFrame.Position
    local basePos = snap.rootPos
    local refX = (basePos and basePos.X or camPos.X) + offsetX
    local refY = (basePos and basePos.Y or camPos.Y) + offsetY
    local refZ = (basePos and basePos.Z or camPos.Z) + offsetZ
    local dxr, dyr, dzr = refX - camPos.X, refY - camPos.Y, refZ - camPos.Z
    local dist = math.sqrt(dxr * dxr + dyr * dyr + dzr * dzr)
    if dist > CONFIG.esp_maxdist then
        hideEspState(st)
        return false
    end

    local any, minPX, minPY, minPZ, maxPX, maxPY, maxPZ =
        computeSnapshotBounds(snap, false, offsetX, offsetY, offsetZ)
    if not any then
        any, minPX, minPY, minPZ, maxPX, maxPY, maxPZ =
            computeSnapshotBounds(snap, true, offsetX, offsetY, offsetZ)
    end
    if not any then
        hideEspState(st)
        return false
    end

    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    local anyPt = false
    for ix = 0, 1 do
        local px = ix == 0 and minPX or maxPX
        for iy = 0, 1 do
            local py = iy == 0 and minPY or maxPY
            for iz = 0, 1 do
                local pz = iz == 0 and minPZ or maxPZ
                local pt = cam:WorldToViewportPoint(Vector3.new(px, py, pz))
                if pt.Z > 0.05 then
                    anyPt = true
                    if pt.X < minX then minX = pt.X end
                    if pt.Y < minY then minY = pt.Y end
                    if pt.X > maxX then maxX = pt.X end
                    if pt.Y > maxY then maxY = pt.Y end
                end
            end
        end
    end

    if not anyPt or minX > maxX or minY > maxY then
        hideEspState(st)
        return false
    end

    local screenW, screenH = vp.X, vp.Y
    if maxX < 0 or minX > screenW or maxY < 0 or minY > screenH then
        hideEspState(st)
        return false
    end
    minX = math.clamp(minX, 0, screenW)
    maxX = math.clamp(maxX, 0, screenW)
    minY = math.clamp(minY, 0, screenH)
    maxY = math.clamp(maxY, 0, screenH)

    local boxW, boxH = maxX - minX, maxY - minY
    if boxW < 2 then
        local bx = (minX + maxX) * 0.5
        minX, maxX = bx - 1, bx + 1
        boxW = 2
    end
    if boxH < 4 then
        local by = (minY + maxY) * 0.5
        minY, maxY = by - 2, by + 2
        boxH = 4
    end
    local cx = (minX + maxX) * 0.5
    local cache = st.cache

    local isMate = isTeammate(plr)
    local visNow = true
    if CONFIG.esp_vis_colors then
        if st.visChar ~= char or not st.visAt or (now - st.visAt) >= 0.12 then
            st.visChar = char
            st.visAt = now
            local los = false
            if charLive and char then
                local lchar = getPlayerCharacter(LocalPlayer)
                local cp = cam.CFrame.Position
                local off = Vector3.new(offsetX, offsetY, offsetZ)
                if snap.headPos then
                    los = hasLineOfSight(cp, char, snap.headPos + off, cam, lchar, true)
                end
                if not los and snap.rootPos then
                    los = hasLineOfSight(cp, char, snap.rootPos + off + Vector3.new(0, 0.6, 0), cam, lchar, true)
                end
            end
            st.vis = los
        end
        visNow = st.vis == true
    end
    local colorState = 4
    if CONFIG.esp_team_colors or CONFIG.esp_vis_colors then
        colorState = isMate and 2 or 0
        if CONFIG.esp_vis_colors and not visNow then
            colorState = colorState + 1
        end
    end
    local col = CONFIG._espPalette[colorState] or CONFIG._espPalette[4]

    st.shown = true
    st.shownPos = Vector3.new(refX, refY, refZ)
    st.box.Visible = true
    setCached(st.box, cache.box, "Position", Vector2.new(minX, minY))
    setCached(st.box, cache.box, "Size", Vector2.new(boxW, boxH))
    setCached(st.box, cache.box, "Color", col)

    if CONFIG.esp_hp then
        local barX, barW = minX - 7, 4
        local hpPct = math.clamp(hp / math.max(maxHp, 1), 0, 1)
        st.hpBg.Visible = true
        setCached(st.hpBg, cache.hpBg, "Position", Vector2.new(barX, minY))
        setCached(st.hpBg, cache.hpBg, "Size", Vector2.new(barW, boxH))
        local fillH = boxH * hpPct
        if fillH > 0.5 then
            st.hpFill.Visible = true
            setCached(st.hpFill, cache.hpFill, "Position", Vector2.new(barX, minY + boxH - fillH))
            setCached(st.hpFill, cache.hpFill, "Size", Vector2.new(barW, fillH))
            setCached(st.hpFill, cache.hpFill, "Color", Color3.fromHSV(0.33 * hpPct, 0.8, 0.95))
        else
            st.hpFill.Visible = false
        end
    else
        st.hpBg.Visible = false
        st.hpFill.Visible = false
    end

    if CONFIG.esp_names then
        local displayName = plr.DisplayName
        if displayName == nil or displayName == "" then displayName = plr.Name end
        st.name.Visible = true
        setCached(st.name, cache.name, "Text", displayName)
        setCached(st.name, cache.name, "Position", Vector2.new(cx, minY - 10))
        setCached(st.name, cache.name, "Color", col)
    else
        st.name.Visible = false
    end

    if CONFIG.esp_dist then
        st.dist.Visible = true
        setCached(st.dist, cache.dist, "Text", tostring(math.floor(dist + 0.5)) .. "m")
        setCached(st.dist, cache.dist, "Position", Vector2.new(cx, maxY + 10))
    else
        st.dist.Visible = false
    end

    if CONFIG.esp_tracer then
        st.tracer.Visible = true
        setCached(st.tracer, cache.tracer, "From", Vector2.new(screenW * 0.5, screenH))
        setCached(st.tracer, cache.tracer, "To", Vector2.new(cx, maxY))
        setCached(st.tracer, cache.tracer, "Color", col)
    else
        st.tracer.Visible = false
    end

    if CONFIG.esp_head then
        if snap.headPos then
            local headPos = snap.headPos + Vector3.new(offsetX, offsetY, offsetZ)
            local headHalf = (snap.headSizeY or 1.2) * 0.5
            local hc = cam:WorldToViewportPoint(headPos)
            local hTop = cam:WorldToViewportPoint(headPos + Vector3.new(0, headHalf, 0))
            local hBot = cam:WorldToViewportPoint(headPos - Vector3.new(0, headHalf, 0))
            local radius = math.abs(hTop.Y - hBot.Y) * 0.5
            if hc.Z > 0.05 and radius > 0.5 then
                st.headCircle.Visible = true
                setCached(st.headCircle, cache.headCircle, "Position", Vector2.new(hc.X, hc.Y))
                setCached(st.headCircle, cache.headCircle, "Radius", math.clamp(radius, 2, 80))
                setCached(st.headCircle, cache.headCircle, "Color", col)
            else
                st.headCircle.Visible = false
            end
        else
            st.headCircle.Visible = false
        end
    else
        st.headCircle.Visible = false
    end

    if CONFIG.esp_bones then
        if st.boneSource ~= snap then
            st.boneSource = snap
            local idx = {}
            for i = 1, #snap.parts do
                local sp = snap.parts[i]
                if sp.name then
                    idx[sp.name] = i
                end
            end
            local layout = {}
            local defs = CONFIG._skelPairs
            for i = 1, #defs do
                local a = idx[defs[i][1]]
                local b = idx[defs[i][2]]
                if a and b then
                    layout[#layout + 1] = { a, b }
                end
            end
            st.boneLayout = layout
        end
        local layout = st.boneLayout or {}
        local lines = st.boneLines
        if not lines then
            lines = {}
            st.boneLines = lines
            st.boneCache = {}
        end
        for i = #lines + 1, #layout do
            local ok, ln = pcall(function()
                return DrawingLib.new("Line")
            end)
            if not ok or not ln then
                break
            end
            ln.Thickness = 1
            ln.Transparency = 0.25
            ln.Color = col
            ln.Visible = false
            ln.ZIndex = 2
            lines[i] = ln
            st.boneCache[i] = {}
        end
        local off = Vector3.new(offsetX, offsetY, offsetZ)
        local snapParts = snap.parts
        for i = 1, #lines do
            local ln = lines[i]
            local pair = layout[i]
            local shown = false
            if ln and pair then
                local sa = snapParts[pair[1]]
                local sb = snapParts[pair[2]]
                if sa and sb and not sa.hidden and not sb.hidden then
                    local pa = cam:WorldToViewportPoint(sa.cf.Position + off)
                    local pb = cam:WorldToViewportPoint(sb.cf.Position + off)
                    if pa.Z > 0.05 and pb.Z > 0.05 then
                        local bc = st.boneCache[i]
                        ln.Visible = true
                        setCached(ln, bc, "From", Vector2.new(pa.X, pa.Y))
                        setCached(ln, bc, "To", Vector2.new(pb.X, pb.Y))
                        setCached(ln, bc, "Color", col)
                        shown = true
                    end
                end
            end
            if not shown and ln then
                ln.Visible = false
            end
        end
    elseif st.boneLines then
        for i = 1, #st.boneLines do
            local ln = st.boneLines[i]
            if ln and ln.Visible then
                ln.Visible = false
            end
        end
    end

    if CONFIG.esp_chams and not isMate then
        local hl = st.hl
        if hl and (st.hlChar ~= char or hl.Parent ~= char) then
            pcall(function() hl:Destroy() end)
            hl = nil
            st.hl = nil
            st.hlChar = nil
            st.hlState = nil
        end
        if not hl then
            local ok, created = pcall(function()
                local h = Instance.new("Highlight")
                h.Name = "FLauncherRB_Chams"
                h.Adornee = char
                h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                h.OutlineColor = Color3.fromRGB(255, 255, 255)
                h.OutlineSize = 1
                h.FillTransparency = 0.55
                h.Parent = char
                return h
            end)
            if ok and created then
                hl = created
                st.hl = hl
                st.hlChar = char
                st.hlState = nil
            end
        end
        if hl then
            if st.hlState ~= colorState or hl.Enabled ~= true then
                st.hlState = colorState
                local fill = col
                if colorState == 4 then
                    fill = CONFIG._espPalette[0]
                end
                pcall(function()
                    hl.FillColor = fill
                    hl.Enabled = true
                end)
            end
        end
    elseif st.hl and st.hl.Enabled then
        st.hlState = nil
        pcall(function()
            st.hl.Enabled = false
        end)
    end
    return true
end

local SOUND_MARK_TTL = 4.0
local SOUND_MARK_MAX = 16
local SOUND_POLL_INTERVAL = 0.1

local soundMarks = {}
local fireMarkByFolder = setmetatable({}, { __mode = "k" })
local soundPollAccum = 0

local function pruneSoundMarks(now)
    for i = #soundMarks, 1, -1 do
        local m = soundMarks[i]
        if now - m.t > SOUND_MARK_TTL then
            if m.folder then
                fireMarkByFolder[m.folder] = nil
            end
            local last = #soundMarks
            if i ~= last then
                soundMarks[i] = soundMarks[last]
            end
            soundMarks[last] = nil
        end
    end
end

local function pollSoundMarks(now)
    local debris = Workspace:FindFirstChild("Debris")
    if debris then
        local children = debris:GetChildren()
        for i = 1, #children do
            local item = children[i]
            if item:IsA("Folder") and string.sub(item.Name, 1, 10) == "VoxelFire_" then
                local parts = item:GetChildren()
                local minX, minY, minZ = math.huge, math.huge, math.huge
                local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
                local any = false
                for j = 1, #parts do
                    local p = parts[j]
                    if p:IsA("BasePart") then
                        local pos = p.Position
                        local sz = p.Size
                        local hx, hy, hz = sz.X * 0.5, sz.Y * 0.5, sz.Z * 0.5
                        if pos.X - hx < minX then minX = pos.X - hx end
                        if pos.Y - hy < minY then minY = pos.Y - hy end
                        if pos.Z - hz < minZ then minZ = pos.Z - hz end
                        if pos.X + hx > maxX then maxX = pos.X + hx end
                        if pos.Y + hy > maxY then maxY = pos.Y + hy end
                        if pos.Z + hz > maxZ then maxZ = pos.Z + hz end
                        any = true
                    end
                end
                if any then
                    local cx, cy, cz = (minX + maxX) * 0.5, (minY + maxY) * 0.5, (minZ + maxZ) * 0.5
                    local hx = math.clamp((maxX - minX) * 0.5, 1, 30)
                    local hy = math.clamp((maxY - minY) * 0.5, 1.8, 30)
                    local hz = math.clamp((maxZ - minZ) * 0.5, 1, 30)
                    local m = fireMarkByFolder[item]
                    if not m then
                        m = {
                            pos = Vector3.new(cx, cy, cz),
                            hx = hx,
                            hy = hy,
                            hz = hz,
                            t = now,
                            born = now,
                            folder = item,
                        }
                        if #soundMarks >= SOUND_MARK_MAX then
                            local old = table.remove(soundMarks, 1)
                            if old and old.folder then
                                fireMarkByFolder[old.folder] = nil
                            end
                        end
                        soundMarks[#soundMarks + 1] = m
                        fireMarkByFolder[item] = m
                    else
                        m.pos = Vector3.new(cx, cy, cz)
                        m.hx = hx
                        m.hy = hy
                        m.hz = hz
                        m.t = now
                    end
                end
            end
        end
    end
    pruneSoundMarks(now)
end

local MARK_PROPS = { "box", "label", "dist", "tracer" }
local markStates = {}

local function buildMarkState()
    local st = {}
    st.box = DrawingLib.new("Square")
    st.box.Filled = false
    st.box.Thickness = 1
    st.box.Color = Color3.fromRGB(255, 176, 64)
    st.box.Transparency = 1
    st.box.Visible = false
    st.box.ZIndex = 2

    st.label = DrawingLib.new("Text")
    st.label.Text = ""
    st.label.Font = (DrawingLib.Fonts and DrawingLib.Fonts.UI) or 0
    st.label.Size = 12
    st.label.Position = Vector2.new(0, 0)
    st.label.Center = true
    st.label.Outline = true
    st.label.OutlineColor = Color3.fromRGB(0, 0, 0)
    st.label.Color = Color3.fromRGB(255, 196, 90)
    st.label.Visible = false
    st.label.ZIndex = 4

    st.dist = DrawingLib.new("Text")
    st.dist.Text = ""
    st.dist.Font = (DrawingLib.Fonts and DrawingLib.Fonts.UI) or 0
    st.dist.Size = 11
    st.dist.Position = Vector2.new(0, 0)
    st.dist.Center = true
    st.dist.Outline = true
    st.dist.OutlineColor = Color3.fromRGB(0, 0, 0)
    st.dist.Color = Color3.fromRGB(235, 235, 235)
    st.dist.Visible = false
    st.dist.ZIndex = 4

    st.tracer = DrawingLib.new("Line")
    st.tracer.From = Vector2.new(0, 0)
    st.tracer.To = Vector2.new(0, 0)
    st.tracer.Thickness = 1
    st.tracer.Color = Color3.fromRGB(255, 176, 64)
    st.tracer.Transparency = 0.65
    st.tracer.Visible = false
    st.tracer.ZIndex = 1

    st.cache = { box = {}, label = {}, dist = {}, tracer = {} }
    st.shown = false
    return st
end

local function hideMarkState(st)
    if not st or not st.shown then
        return
    end
    st.shown = false
    for _, key in ipairs(MARK_PROPS) do
        local obj = st[key]
        if obj then
            obj.Visible = false
        end
    end
end

local function destroyMarkState(st)
    if not st then
        return
    end
    for _, key in ipairs(MARK_PROPS) do
        local obj = st[key]
        if obj then
            pcall(function() obj:Remove() end)
        end
    end
end

local function updateSoundMarks(cam, vp, now, visibleRoots, visibleRootCount, localRootPos)
    local drawn = 0
    if #soundMarks == 0 then
        for i = 1, #markStates do
            hideMarkState(markStates[i])
        end
        return 0
    end
    local camPos = cam.CFrame.Position
    local screenW, screenH = vp.X, vp.Y
    for i = 1, #soundMarks do
        local m = soundMarks[i]
        local age = now - (m.born or m.t)
        if now - m.t <= SOUND_MARK_TTL then
            local pos = m.pos
            local dx, dy, dz = pos.X - camPos.X, pos.Y - camPos.Y, pos.Z - camPos.Z
            local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
            local skip = dist > CONFIG.esp_maxdist or dist < 3
            if not skip and localRootPos then
                local lx, ly, lz = pos.X - localRootPos.X, pos.Y - localRootPos.Y, pos.Z - localRootPos.Z
                if lx * lx + ly * ly + lz * lz <= 16 then
                    skip = true
                end
            end
            if not skip then
                local cxw = pos.X
                local cyw = pos.Y
                local czw = pos.Z
                local hx = m.hx or 1
                local hy = m.hy or 1.8
                local hz = m.hz or 1
                local minX, minY = math.huge, math.huge
                local maxX, maxY = -math.huge, -math.huge
                local anyPt = false
                for ix = -1, 1, 2 do
                    local px = cxw + ix * hx
                    for iy = -1, 1, 2 do
                        local py = cyw + iy * hy
                        for iz = -1, 1, 2 do
                            local pz = czw + iz * hz
                            local pt = cam:WorldToViewportPoint(Vector3.new(px, py, pz))
                            if pt.Z > 0.05 then
                                anyPt = true
                                if pt.X < minX then minX = pt.X end
                                if pt.Y < minY then minY = pt.Y end
                                if pt.X > maxX then maxX = pt.X end
                                if pt.Y > maxY then maxY = pt.Y end
                            end
                        end
                    end
                end
                if anyPt and minX <= maxX and minY <= maxY
                    and not (maxX < 0 or minX > screenW or maxY < 0 or minY > screenH) then
                    minX = math.clamp(minX, 0, screenW)
                    maxX = math.clamp(maxX, 0, screenW)
                    minY = math.clamp(minY, 0, screenH)
                    maxY = math.clamp(maxY, 0, screenH)
                    local boxW, boxH = maxX - minX, maxY - minY
                    if boxW < 2 then
                        local bx = (minX + maxX) * 0.5
                        minX, maxX = bx - 1, bx + 1
                        boxW = 2
                    end
                    if boxH < 4 then
                        local by = (minY + maxY) * 0.5
                        minY, maxY = by - 2, by + 2
                        boxH = 4
                    end
                    local cx = (minX + maxX) * 0.5
                    drawn = drawn + 1
                    local st = markStates[drawn]
                    if not st then
                        local ok, created = pcall(buildMarkState)
                        if ok and created then
                            st = created
                            markStates[drawn] = st
                        end
                    end
                    if st then
                        st.shown = true
                        local cache = st.cache
                        st.box.Visible = true
                        setCached(st.box, cache.box, "Position", Vector2.new(minX, minY))
                        setCached(st.box, cache.box, "Size", Vector2.new(boxW, boxH))
                        st.label.Visible = true
                        setCached(st.label, cache.label, "Text", string.format("Звук %.1fs", age))
                        setCached(st.label, cache.label, "Position", Vector2.new(cx, minY - 10))
                        st.dist.Visible = true
                        setCached(st.dist, cache.dist, "Text", tostring(math.floor(dist + 0.5)) .. "m")
                        setCached(st.dist, cache.dist, "Position", Vector2.new(cx, maxY + 10))
                        st.tracer.Visible = true
                        setCached(st.tracer, cache.tracer, "From", Vector2.new(screenW * 0.5, screenH))
                        setCached(st.tracer, cache.tracer, "To", Vector2.new(cx, maxY))
                    end
                end
            end
        end
    end
    for i = drawn + 1, #markStates do
        hideMarkState(markStates[i])
    end
    return drawn
end

local GRENADE_GRAVITY = -23.83333396911621
local GRENADE_RESTITUTION = 0.4
local GRENADE_MAX_BOUNCES = 6
local GRENADE_MAX_TIME = 3.2
local GRENADE_SIM_DT = 0.05
local GRENADE_POINT_INTERVAL = 0.11
local GRENADE_MAX_SEGMENTS = 30
local GRENADE_SCAN_INTERVAL = 0.05
local GRENADE_PREDICT_INTERVAL = 0.08
local GRENADE_SAMPLE_KEEP = 0.3
local GRENADE_MIN_SAMPLE_DT = 0.04
local GRENADE_LIFETIME = 12

local grenades = {}
local grenadeByModel = setmetatable({}, { __mode = "k" })
local grenadeScanAccum = 0
local grenadeRayParams = RaycastParams.new()
grenadeRayParams.FilterType = Enum.RaycastFilterType.Exclude
grenadeRayParams.IgnoreWater = true
grenadeRayParams.RespectCanCollide = true

local function grenadeColor(name)
    local lower = string.lower(name or "")
    if string.find(lower, "molotov", 1, true) then
        return Color3.fromRGB(255, 150, 48)
    elseif string.find(lower, "flash", 1, true) then
        return Color3.fromRGB(255, 232, 96)
    elseif string.find(lower, "decoy", 1, true) then
        return Color3.fromRGB(190, 128, 255)
    elseif string.find(lower, "he", 1, true) then
        return Color3.fromRGB(255, 96, 64)
    end
    return Color3.fromRGB(96, 220, 255)
end

local function getGrenadePart(model)
    if model:IsA("BasePart") then
        return model
    end
    local primary = model.PrimaryPart
    if primary and primary:IsA("BasePart") then
        return primary
    end
    local ok, descendants = pcall(function() return model:GetDescendants() end)
    if ok then
        for i = 1, #descendants do
            local item = descendants[i]
            if item:IsA("BasePart") then
                return item
            end
        end
    end
    return nil
end

local function updateGrenadeVelocity(st, pos, now)
    local samples = st.samples
    samples[#samples + 1] = { pos = pos, t = now }
    local cutoff = now - GRENADE_SAMPLE_KEEP
    local write = 1
    for i = 1, #samples do
        if samples[i].t >= cutoff then
            if write ~= i then
                samples[write] = samples[i]
            end
            write = write + 1
        end
    end
    for i = write, #samples do
        samples[i] = nil
    end
    local count = #samples
    if count < 2 then
        return
    end
    local newest = samples[count]
    local oldest = samples[1]
    for i = 1, count - 1 do
        if newest.t - samples[i].t >= 0.08 then
            oldest = samples[i]
            break
        end
    end
    local span = newest.t - oldest.t
    if span < GRENADE_MIN_SAMPLE_DT then
        return
    end
    local vx = (newest.pos.X - oldest.pos.X) / span
    local vy = (newest.pos.Y - oldest.pos.Y) / span + 0.5 * GRENADE_GRAVITY * span
    local vz = (newest.pos.Z - oldest.pos.Z) / span
    local v = Vector3.new(vx, vy, vz)
    if v.Magnitude > 75 then
        v = v.Unit * 75
    end
    if st.vel then
        if (v - st.vel).Magnitude > 16 then
            st.vel = v
        else
            st.vel = st.vel:Lerp(v, 0.55)
        end
    else
        st.vel = v
    end
    st.haveVel = true
    st.velAt = newest.t
end

local function simulateGrenadePath(st, now)
    local startPos = st.pos
    local points = { startPos }
    st.totalTime = 0
    local vel = st.vel
    if not st.haveVel or not vel or not startPos then
        st.path = points
        return
    end
    local filter = {}
    filter[1] = st.model
    local debris = Workspace:FindFirstChild("Debris")
    if debris then
        filter[#filter + 1] = debris
    end
    local localChar = getPlayerCharacter(LocalPlayer)
    if localChar then
        filter[#filter + 1] = localChar
    end
    grenadeRayParams.FilterDescendantsInstances = filter

    local p = startPos
    local v = vel
    local t = 0
    local bounces = 0
    local nextPointAt = GRENADE_POINT_INTERVAL
    local maxSteps = math.floor(GRENADE_MAX_TIME / GRENADE_SIM_DT + 0.5)
    local step = GRENADE_SIM_DT
    for _ = 1, maxSteps do
        local nvy = v.Y + GRENADE_GRAVITY * step
        local np = Vector3.new(p.X + v.X * step, p.Y + nvy * step, p.Z + v.Z * step)
        local nv = Vector3.new(v.X, nvy, v.Z)
        local dir = np - p
        local hit = dir.Magnitude > 1e-4 and Workspace:Raycast(p, dir, grenadeRayParams) or nil
        t = t + step
        if hit and hit.Position then
            local normal = hit.Normal or Vector3.new(0, 1, 0)
            local hp = hit.Position
            if (hp - points[#points]).Magnitude > 0.12 then
                if #points < GRENADE_MAX_SEGMENTS + 1 then
                    points[#points + 1] = hp
                else
                    points[#points] = hp
                end
            end
            local dot = nv:Dot(normal)
            local bounce = (nv - normal * (dot * 2)) * GRENADE_RESTITUTION
            bounces = bounces + 1
            p = hp + normal * 0.05
            if bounce.Magnitude < 2 or bounces > GRENADE_MAX_BOUNCES then
                break
            end
            v = bounce
            nextPointAt = t + GRENADE_POINT_INTERVAL
        else
            p = np
            v = nv
            if t >= nextPointAt then
                if #points < GRENADE_MAX_SEGMENTS + 1 then
                    points[#points + 1] = p
                else
                    points[#points] = p
                end
                nextPointAt = t + GRENADE_POINT_INTERVAL
            end
            if p.Y < -500 then
                break
            end
        end
    end
    if (p - points[#points]).Magnitude > 0.12 then
        if #points < GRENADE_MAX_SEGMENTS + 1 then
            points[#points + 1] = p
        else
            points[#points] = p
        end
    end
    st.path = points
    st.totalTime = t
end

local function hideGrenadeDrawing(st)
    local draw = st.draw
    if not draw or not draw.shown then
        return
    end
    draw.shown = false
    for i = 1, #draw.lines do
        draw.lines[i].Visible = false
    end
    draw.marker.Visible = false
    draw.label.Visible = false
end

local function destroyGrenadeDrawing(st)
    local draw = st.draw
    if not draw then
        return
    end
    for i = 1, #draw.lines do
        pcall(function() draw.lines[i]:Remove() end)
    end
    pcall(function() draw.marker:Remove() end)
    pcall(function() draw.label:Remove() end)
    st.draw = nil
end

local function ensureGrenadeDrawing(st)
    if st.draw then
        return st.draw
    end
    local lines = {}
    for i = 1, GRENADE_MAX_SEGMENTS do
        local line = DrawingLib.new("Line")
        line.From = Vector2.new(0, 0)
        line.To = Vector2.new(0, 0)
        line.Thickness = 2
        line.Color = st.color
        line.Transparency = 0.2
        line.Visible = false
        line.ZIndex = 1
        lines[i] = line
    end
    local marker = DrawingLib.new("Circle")
    marker.Position = Vector2.new(0, 0)
    marker.Radius = 6
    marker.Thickness = 2
    marker.Filled = false
    marker.Color = st.color
    marker.Transparency = 0.15
    marker.Visible = false
    marker.ZIndex = 3

    local label = DrawingLib.new("Text")
    label.Text = ""
    label.Font = (DrawingLib.Fonts and DrawingLib.Fonts.UI) or 0
    label.Size = 12
    label.Position = Vector2.new(0, 0)
    label.Center = true
    label.Outline = true
    label.OutlineColor = Color3.fromRGB(0, 0, 0)
    label.Color = st.color
    label.Visible = false
    label.ZIndex = 4

    local draw = { lines = lines, marker = marker, label = label, shown = false }
    st.draw = draw
    return draw
end

local function updateGrenadeDrawing(st, cam, vp)
    local path = st.path
    if not path or #path < 2 then
        hideGrenadeDrawing(st)
        return
    end
    local draw = st.draw
    if not draw then
        local ok, created = pcall(ensureGrenadeDrawing, st)
        if not ok or not created then
            return
        end
        draw = created
    end
    draw.shown = true
    local proj = st.proj
    if not proj then
        proj = {}
        st.proj = proj
    end
    local n = #path
    if n > GRENADE_MAX_SEGMENTS + 1 then
        n = GRENADE_MAX_SEGMENTS + 1
    end
    for i = 1, n do
        local pt = cam:WorldToViewportPoint(path[i])
        local slot = proj[i]
        if not slot then
            slot = { 0, 0, 0 }
            proj[i] = slot
        end
        slot[1] = pt.X
        slot[2] = pt.Y
        slot[3] = pt.Z
    end
    local lines = draw.lines
    for i = 1, GRENADE_MAX_SEGMENTS do
        local line = lines[i]
        local a = proj[i]
        local b = (i < n) and proj[i + 1] or nil
        if a and b and a[3] > 0.05 and b[3] > 0.05 then
            line.Visible = true
            line.From = Vector2.new(a[1], a[2])
            line.To = Vector2.new(b[1], b[2])
        elseif line.Visible then
            line.Visible = false
        end
    end
    local ep = proj[n]
    local sx, sy = vp.X, vp.Y
    if ep and ep[3] > 0.05 and ep[1] > -80 and ep[1] < sx + 80 and ep[2] > -80 and ep[2] < sy + 80 then
        draw.marker.Visible = true
        draw.marker.Position = Vector2.new(ep[1], ep[2])
        draw.label.Visible = true
        draw.label.Text = string.format("%s · %.1fs", st.name or "Граната", st.totalTime or 0)
        draw.label.Position = Vector2.new(ep[1], ep[2] - 14)
    else
        draw.marker.Visible = false
        draw.label.Visible = false
    end
end

local function removeGrenadeAt(index)
    local st = grenades[index]
    if not st then
        return
    end
    grenadeByModel[st.model] = nil
    destroyGrenadeDrawing(st)
    local last = #grenades
    if index ~= last then
        grenades[index] = grenades[last]
    end
    grenades[last] = nil
end

local function clearGrenades()
    for i = #grenades, 1, -1 do
        removeGrenadeAt(i)
    end
    grenadeScanAccum = 0
end

local function refreshGrenades(now, dt)
    for i = #grenades, 1, -1 do
        local st = grenades[i]
        local model = st.model
        local finished = model.Parent == nil or (now - st.created > GRENADE_LIFETIME)
        if not finished then
            local okAttr, done = pcall(function() return model:GetAttribute("SimulationFinished") end)
            if okAttr and done == true then
                finished = true
            end
        end
        if finished then
            removeGrenadeAt(i)
        else
            local part = st.part
            if not part or part.Parent == nil then
                part = getGrenadePart(model)
                st.part = part
            end
            if part then
                local pos = part.Position
                if typeof(pos) == "Vector3" then
                    st.pos = pos
                    updateGrenadeVelocity(st, pos, now)
                end
            end
        end
    end

    grenadeScanAccum = grenadeScanAccum + dt
    if grenadeScanAccum < GRENADE_SCAN_INTERVAL then
        return
    end
    grenadeScanAccum = 0
    local debris = Workspace:FindFirstChild("Debris")
    if not debris then
        return
    end
    local children = debris:GetChildren()
    for i = 1, #children do
        local item = children[i]
        if not grenadeByModel[item] then
            local okAttr, grenadeName = pcall(function() return item:GetAttribute("GrenadeName") end)
            if okAttr and type(grenadeName) == "string" and grenadeName ~= ""
                and (item:IsA("Model") or item:IsA("BasePart")) then
                local part = getGrenadePart(item)
                if part then
                    local st = {
                        model = item,
                        part = part,
                        name = grenadeName,
                        color = grenadeColor(grenadeName),
                        samples = {},
                        created = now,
                        haveVel = false,
                        path = nil,
                        totalTime = 0,
                        predictAt = -1,
                    }
                    grenades[#grenades + 1] = st
                    grenadeByModel[item] = st
                    local pos = part.Position
                    if typeof(pos) == "Vector3" then
                        st.pos = pos
                        updateGrenadeVelocity(st, pos, now)
                    end
                end
            end
        end
    end
end

local function updateGrenadePaths(cam, vp, now, dt)
    refreshGrenades(now, dt)
    for i = 1, #grenades do
        local st = grenades[i]
        if not st.path or now - st.predictAt >= GRENADE_PREDICT_INTERVAL then
            st.predictAt = now
            simulateGrenadePath(st, now)
        end
        updateGrenadeDrawing(st, cam, vp)
    end
end

local SKY_PRESETS = {
    { name = "Выкл" },
    {
        name = "Ночь",
        clock = 0,
        brightness = 0.9,
        ambient = Color3.fromRGB(20, 24, 44),
        outdoor = Color3.fromRGB(30, 36, 70),
        fog = Color3.fromRGB(12, 16, 34),
        fogStart = 0,
        fogEnd = 800,
        stars = 3000,
        celestial = true,
        sun = 0,
        moon = 12,
        atmos = {
            density = 0.35,
            offset = 0,
            color = Color3.fromRGB(26, 34, 72),
            decay = Color3.fromRGB(18, 22, 44),
            glare = 0,
            haze = 0,
        },
    },
    {
        name = "Закат",
        clock = 17.9,
        brightness = 2.4,
        ambient = Color3.fromRGB(90, 55, 45),
        outdoor = Color3.fromRGB(140, 80, 55),
        fog = Color3.fromRGB(180, 100, 60),
        fogStart = 0,
        fogEnd = 1200,
        stars = 0,
        celestial = true,
        sun = 14,
        moon = 0,
        atmos = {
            density = 0.3,
            offset = 0,
            color = Color3.fromRGB(200, 110, 70),
            decay = Color3.fromRGB(120, 60, 40),
            glare = 0.3,
            haze = 1.5,
        },
    },
    {
        name = "Неон",
        clock = 0,
        brightness = 1.2,
        ambient = Color3.fromRGB(40, 10, 70),
        outdoor = Color3.fromRGB(70, 20, 110),
        fog = Color3.fromRGB(40, 0, 80),
        fogStart = 0,
        fogEnd = 500,
        stars = 800,
        celestial = false,
        sun = 0,
        moon = 10,
        atmos = {
            density = 0.4,
            offset = 0,
            color = Color3.fromRGB(120, 30, 180),
            decay = Color3.fromRGB(60, 10, 100),
            glare = 0.5,
            haze = 0,
        },
    },
    {
        name = "Космос",
        clock = 0,
        brightness = 0.15,
        ambient = Color3.fromRGB(5, 5, 12),
        outdoor = Color3.fromRGB(10, 10, 20),
        fog = Color3.fromRGB(0, 0, 0),
        fogStart = 0,
        fogEnd = 10000,
        stars = 6000,
        celestial = true,
        sun = 0,
        moon = 14,
        atmos = {
            density = 0.05,
            offset = 0,
            color = Color3.fromRGB(10, 10, 25),
            decay = Color3.fromRGB(5, 5, 10),
            glare = 0,
            haze = 0,
        },
    },
    {
        name = "Матрица",
        clock = 0,
        brightness = 0.8,
        ambient = Color3.fromRGB(0, 40, 10),
        outdoor = Color3.fromRGB(0, 70, 20),
        fog = Color3.fromRGB(0, 25, 8),
        fogStart = 0,
        fogEnd = 600,
        stars = 0,
        celestial = false,
        sun = 0,
        moon = 0,
        atmos = {
            density = 0.35,
            offset = 0,
            color = Color3.fromRGB(0, 90, 30),
            decay = Color3.fromRGB(0, 40, 12),
            glare = 0.2,
            haze = 0,
        },
    },
    {
        name = "Инферно",
        clock = 0,
        brightness = 1.1,
        ambient = Color3.fromRGB(60, 10, 5),
        outdoor = Color3.fromRGB(100, 20, 10),
        fog = Color3.fromRGB(70, 10, 5),
        fogStart = 0,
        fogEnd = 450,
        stars = 0,
        celestial = false,
        sun = 0,
        moon = 0,
        atmos = {
            density = 0.45,
            offset = 0,
            color = Color3.fromRGB(140, 30, 10),
            decay = Color3.fromRGB(80, 15, 5),
            glare = 0.3,
            haze = 1,
        },
    },
}

local SKY_PRESET_NAMES = {}
for i = 1, #SKY_PRESETS do
    SKY_PRESET_NAMES[i] = SKY_PRESETS[i].name
end

local lightingOriginal = nil
local skyObject = nil
local skyOriginal = nil
local skyCreated = false
local atmosphereObject = nil
local atmosphereOriginal = nil
local atmosphereCreated = false
local colorCorrection = nil

local function captureLightingOriginal()
    if lightingOriginal then
        return
    end
    lightingOriginal = {
        clock = Lighting.ClockTime,
        brightness = Lighting.Brightness,
        ambient = Lighting.Ambient,
        outdoor = Lighting.OutdoorAmbient,
        fogColor = Lighting.FogColor,
        fogStart = Lighting.FogStart,
        fogEnd = Lighting.FogEnd,
    }
    skyObject = Lighting:FindFirstChildOfClass("Sky")
    if skyObject then
        skyOriginal = {
            stars = skyObject.StarCount,
            celestial = skyObject.CelestialBodiesShown,
            sun = skyObject.SunAngularSize,
            moon = skyObject.MoonAngularSize,
        }
    end
    atmosphereObject = Lighting:FindFirstChildOfClass("Atmosphere")
    if atmosphereObject then
        atmosphereOriginal = {
            density = atmosphereObject.Density,
            offset = atmosphereObject.Offset,
            color = atmosphereObject.Color,
            decay = atmosphereObject.Decay,
            glare = atmosphereObject.Glare,
            haze = atmosphereObject.Haze,
        }
    end
end

local function ensureSky()
    if not skyObject or not skyObject.Parent then
        skyObject = Instance.new("Sky")
        skyObject.Name = "FLauncherRB_Sky"
        skyObject.Parent = Lighting
        skyCreated = true
    end
    return skyObject
end

local function ensureAtmosphere()
    if not atmosphereObject or not atmosphereObject.Parent then
        atmosphereObject = Instance.new("Atmosphere")
        atmosphereObject.Name = "FLauncherRB_Atmosphere"
        atmosphereObject.Parent = Lighting
        atmosphereCreated = true
    end
    return atmosphereObject
end

local function restoreSkyEnvironment()
    if not lightingOriginal then
        return
    end
    Lighting.ClockTime = lightingOriginal.clock
    Lighting.Brightness = lightingOriginal.brightness
    Lighting.Ambient = lightingOriginal.ambient
    Lighting.OutdoorAmbient = lightingOriginal.outdoor
    Lighting.FogColor = lightingOriginal.fogColor
    Lighting.FogStart = lightingOriginal.fogStart
    Lighting.FogEnd = lightingOriginal.fogEnd
    if skyObject then
        if skyOriginal then
            skyObject.StarCount = skyOriginal.stars
            skyObject.CelestialBodiesShown = skyOriginal.celestial
            skyObject.SunAngularSize = skyOriginal.sun
            skyObject.MoonAngularSize = skyOriginal.moon
        end
        if skyCreated then
            skyObject:Destroy()
            skyObject = nil
            skyOriginal = nil
            skyCreated = false
        end
    end
    if atmosphereObject then
        if atmosphereOriginal then
            atmosphereObject.Density = atmosphereOriginal.density
            atmosphereObject.Offset = atmosphereOriginal.offset
            atmosphereObject.Color = atmosphereOriginal.color
            atmosphereObject.Decay = atmosphereOriginal.decay
            atmosphereObject.Glare = atmosphereOriginal.glare
            atmosphereObject.Haze = atmosphereOriginal.haze
        end
        if atmosphereCreated then
            atmosphereObject:Destroy()
            atmosphereObject = nil
            atmosphereOriginal = nil
            atmosphereCreated = false
        end
    end
end

local function applySkyPreset(index)
    captureLightingOriginal()
    local preset = SKY_PRESETS[index]
    if not preset or index == 1 then
        restoreSkyEnvironment()
        if CONFIG.util_nofog then
            Lighting.FogStart = 0
            Lighting.FogEnd = 100000
            if atmosphereObject and atmosphereObject.Parent then
                atmosphereObject.Density = 0
            end
        end
        return
    end
    Lighting.ClockTime = preset.clock
    Lighting.Brightness = preset.brightness
    Lighting.Ambient = preset.ambient
    Lighting.OutdoorAmbient = preset.outdoor
    Lighting.FogColor = preset.fog
    Lighting.FogStart = preset.fogStart
    Lighting.FogEnd = preset.fogEnd

    local sky = ensureSky()
    sky.StarCount = preset.stars or 0
    sky.CelestialBodiesShown = preset.celestial ~= false
    if preset.sun ~= nil then
        sky.SunAngularSize = preset.sun
    end
    if preset.moon ~= nil then
        sky.MoonAngularSize = preset.moon
    end

    local atmos = ensureAtmosphere()
    local a = preset.atmos
    atmos.Density = a.density
    atmos.Offset = a.offset
    atmos.Color = a.color
    atmos.Decay = a.decay
    atmos.Glare = a.glare
    atmos.Haze = a.haze
    if CONFIG.util_nofog then
        Lighting.FogStart = 0
        Lighting.FogEnd = 100000
        atmos.Density = 0
    end
end

local function applyColorCorrection()
    if not colorCorrection or not colorCorrection.Parent then
        local existing = Lighting:FindFirstChild("FLauncherRB_CC")
        if existing and existing:IsA("ColorCorrectionEffect") then
            colorCorrection = existing
        else
            colorCorrection = Instance.new("ColorCorrectionEffect")
            colorCorrection.Name = "FLauncherRB_CC"
            colorCorrection.Parent = Lighting
        end
    end
    colorCorrection.Enabled = CONFIG.vis_cc == true
    if not CONFIG.vis_cc then
        return
    end
    local hue = (CONFIG.vis_tint_hue % 360) / 360
    local strength = math.clamp(CONFIG.vis_tint_strength / 100, 0, 1)
    local tint = Color3.fromHSV(hue, 1, 1)
    colorCorrection.TintColor = Color3.new(
        1 + (tint.R - 1) * strength,
        1 + (tint.G - 1) * strength,
        1 + (tint.B - 1) * strength
    )
    colorCorrection.Saturation = CONFIG.vis_sat / 100
    colorCorrection.Brightness = CONFIG.vis_bright / 100
    colorCorrection.Contrast = CONFIG.vis_contrast / 100
end

CONFIG._fx = (function()
local fxPgCached = nil

local function fxGetPlayerGui()
    if fxPgCached ~= nil and fxPgCached.Parent ~= nil then
        return fxPgCached
    end
    local ok, found = pcall(function()
        return LocalPlayer:FindFirstChild("PlayerGui")
    end)
    if ok and found then
        fxPgCached = found
        return found
    end
    local okDirect, direct = pcall(function()
        return LocalPlayer.PlayerGui
    end)
    if okDirect and direct then
        fxPgCached = direct
        return direct
    end
    return nil
end

local function fxIsFullscreen(obj)
    if obj == nil then
        return false
    end
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize
    if vp ~= nil and vp.X > 0 and vp.Y > 0 then
        local abs = obj.AbsoluteSize
        return abs.X >= vp.X * 0.85 and abs.Y >= vp.Y * 0.85
    end
    local sz = obj.Size
    if sz == nil then
        return false
    end
    local x, y = sz.X, sz.Y
    if typeof(x) == "UDim" and typeof(y) == "UDim" then
        return x.Scale >= 0.9 and y.Scale >= 0.9
    end
    return false
end

local function fxColorMatch(r, g, b, mode)
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
        return false
    end
    if mode == "flash" then
        return r >= 0.78 and g >= 0.78 and b >= 0.78
    end
    local maxc = math.max(r, g, b)
    local minc = math.min(r, g, b)
    return maxc - minc <= 0.14 and maxc >= 0.45
end

local function fxOverlayLooksLike(obj, mode)
    local cls = obj.ClassName
    if cls ~= "Frame" and cls ~= "CanvasGroup" and cls ~= "ImageLabel" then
        return false
    end
    -- ImageColor3 не используем: полноэкранные Pattern/Glow/Vignette/аватарки
    -- имеют белый или серый ImageColor3 при прозрачном фоне и не являются оверлеями.
    local bg = obj.BackgroundColor3
    local bt = obj.BackgroundTransparency
    if bg ~= nil and (type(bt) ~= "number" or bt <= 0.8) then
        if fxColorMatch(bg.R, bg.G, bg.B, mode) then
            return true
        end
    end
    return false
end

local function fxIsFlashName(name)
    if type(name) ~= "string" then
        return false
    end
    local lower = string.lower(name)
    if string.find(lower, "flashlight", 1, true) ~= nil then
        return false
    end
    return string.find(lower, "flash", 1, true) ~= nil
        or string.find(lower, "blind", 1, true) ~= nil
        or string.find(lower, "whiteout", 1, true) ~= nil
        or string.find(lower, "whitescreen", 1, true) ~= nil
        or string.find(lower, "white_screen", 1, true) ~= nil
        or string.find(lower, "whiteoverlay", 1, true) ~= nil
        or string.find(lower, "stun", 1, true) ~= nil
        or string.find(lower, "concussion", 1, true) ~= nil
        or string.find(lower, "dazzle", 1, true) ~= nil
        or string.find(lower, "screenshot", 1, true) ~= nil
end

local function fxWordIn(lower, word)
    local i = 1
    while true do
        local s = string.find(lower, word, i, true)
        if s == nil then
            return false
        end
        local before = s > 1 and string.sub(lower, s - 1, s - 1) or ""
        local after = string.sub(lower, s + #word, s + #word)
        local bAlpha = #before == 1 and string.match(before, "%a") ~= nil
        local aAlpha = #after == 1 and string.match(after, "%a") ~= nil
        if not bAlpha and not aAlpha then
            return true
        end
        i = s + #word
    end
end

local function fxIsSmokeName(name)
    if type(name) ~= "string" then
        return false
    end
    local lower = string.lower(name)
    return string.find(lower, "smoke", 1, true) ~= nil
        or string.find(lower, "fog", 1, true) ~= nil
        or string.find(lower, "haze", 1, true) ~= nil
        or fxWordIn(lower, "gas")
        or fxWordIn(lower, "gray")
        or fxWordIn(lower, "grey")
end

local function fxIsPostFxClass(cls)
    return cls == "ColorCorrectionEffect" or cls == "BloomEffect"
        or cls == "BlurEffect" or cls == "SunRaysEffect" or cls == "DepthOfFieldEffect"
end

local fxHiddenFlash = setmetatable({}, { __mode = "k" })
local fxHiddenSmoke = setmetatable({}, { __mode = "k" })

local function fxRestoreHidden(tbl)
    for obj, saved in pairs(tbl) do
        if saved.visible ~= nil then
            pcall(function()
                obj.Visible = saved.visible
            end)
        elseif saved.enabled ~= nil then
            pcall(function()
                obj.Enabled = saved.enabled
            end)
        elseif saved.transparency ~= nil then
            pcall(function()
                obj.Transparency = saved.transparency
            end)
        elseif saved.parent ~= nil and obj.Parent == nil then
            pcall(function()
                obj.Parent = saved.parent
            end)
        end
    end
    table.clear(tbl)
end

local function fxHideWith(obj, hidden)
    if obj == nil then
        return
    end
    local rec = hidden[obj]
    if rec == nil then
        rec = fxHiddenFlash[obj] or fxHiddenSmoke[obj]
    end
    if rec ~= nil then
        if rec.visible ~= nil then
            if obj.Visible ~= false then
                pcall(function()
                    obj.Visible = false
                end)
            end
        elseif rec.enabled ~= nil then
            if obj.Enabled ~= false then
                pcall(function()
                    obj.Enabled = false
                end)
            end
        elseif rec.parent ~= nil then
            if obj.Parent ~= nil then
                pcall(function()
                    obj.Parent = nil
                end)
            end
        elseif rec.transparency ~= nil then
            if obj.Transparency ~= 1 then
                pcall(function()
                    obj.Transparency = 1
                end)
            end
        end
        return
    end
    local cls = obj.ClassName
    if cls == "ScreenGui" or cls == "BillboardGui" or cls == "SurfaceGui"
        or fxIsPostFxClass(cls)
        or cls == "ParticleEmitter" or cls == "Smoke" or cls == "Fire"
        or cls == "Sparkles" or cls == "Trail" or cls == "Beam" then
        local ok, cur = pcall(function()
            return obj.Enabled
        end)
        if not ok or cur == nil then
            return
        end
        if cur ~= false then
            hidden[obj] = { enabled = cur }
            pcall(function()
                obj.Enabled = false
            end)
        end
    elseif cls == "Folder" or cls == "Model" or cls == "Configuration" then
        local parent = obj.Parent
        if parent == nil then
            return
        end
        hidden[obj] = { parent = parent }
        pcall(function()
            obj.Parent = nil
        end)
    elseif obj:IsA("BasePart") then
        local ok, cur = pcall(function()
            return obj.Transparency
        end)
        if not ok or cur == nil or cur >= 1 then
            return
        end
        hidden[obj] = { transparency = cur }
        pcall(function()
            obj.Transparency = 1
        end)
    else
        local ok, cur = pcall(function()
            return obj.Visible
        end)
        if not ok or cur == nil or cur == false then
            return
        end
        hidden[obj] = { visible = cur }
        pcall(function()
            obj.Visible = false
        end)
    end
end

local function fxGuiNameExcluded(lower)
    return string.find(lower, "icon", 1, true) ~= nil
        or string.find(lower, "avatar", 1, true) ~= nil
        or string.find(lower, "slot", 1, true) ~= nil
        or string.find(lower, "button", 1, true) ~= nil
        or string.find(lower, "label", 1, true) ~= nil
        or string.find(lower, "hud", 1, true) ~= nil
        or string.find(lower, "inventory", 1, true) ~= nil
        or string.find(lower, "grenade", 1, true) ~= nil
        or string.find(lower, "weapon", 1, true) ~= nil
        or string.find(lower, "killfeed", 1, true) ~= nil
        or string.find(lower, "leaderboard", 1, true) ~= nil
        or string.find(lower, "radar", 1, true) ~= nil
        or string.find(lower, "vignette", 1, true) ~= nil
        or string.find(lower, "pattern", 1, true) ~= nil
        or string.find(lower, "glow", 1, true) ~= nil
        or string.find(lower, "shadow", 1, true) ~= nil
        or string.find(lower, "selected", 1, true) ~= nil
        or string.find(lower, "progress", 1, true) ~= nil
        or string.find(lower, "shine", 1, true) ~= nil
        or string.find(lower, "rarity", 1, true) ~= nil
        or string.find(lower, "stroke", 1, true) ~= nil
        or string.find(lower, "outline", 1, true) ~= nil
        or string.find(lower, "divider", 1, true) ~= nil
        or string.find(lower, "background", 1, true) ~= nil
        or string.find(lower, "template", 1, true) ~= nil
        or string.find(lower, "slider", 1, true) ~= nil
        or string.find(lower, "toggle", 1, true) ~= nil
        or string.find(lower, "scroll", 1, true) ~= nil
        or string.find(lower, "header", 1, true) ~= nil
        or string.find(lower, "footer", 1, true) ~= nil
        or string.find(lower, "badge", 1, true) ~= nil
        or string.find(lower, "card", 1, true) ~= nil
        or string.find(lower, "profile", 1, true) ~= nil
        or string.find(lower, "menu", 1, true) ~= nil
        or string.find(lower, "chat", 1, true) ~= nil
        or string.find(lower, "crosshair", 1, true) ~= nil
        or string.find(lower, "scope", 1, true) ~= nil
        or string.find(lower, "endscreen", 1, true) ~= nil
        or string.find(lower, "voice", 1, true) ~= nil
        or string.find(lower, "mvp", 1, true) ~= nil
end

local function fxFlashGuiAllowed(obj, name)
    local lower = string.lower(name)
    if fxGuiNameExcluded(lower) then
        return false
    end
    if obj:IsA("LayerCollector") then
        return true
    end
    return fxIsFullscreen(obj)
end

local fxUiCandidates = setmetatable({}, { __mode = "k" })
local fxPostCandidates = setmetatable({}, { __mode = "k" })
local fxAtmoCandidates = setmetatable({}, { __mode = "k" })
local fxNamedCandidates = setmetatable({}, { __mode = "k" })
local fxButtonCache = setmetatable({}, { __mode = "k" })
local fxScanned = setmetatable({}, { __mode = "k" })
local fxConnections = {}
local fxBulkScan = false

local function fxInCameraViewModel(obj)
    local cam = Workspace.CurrentCamera
    if cam == nil or obj == nil then
        return false
    end
    local cur = obj
    local depth = 0
    while cur ~= nil and cur ~= cam and depth < 10 do
        local parent = cur.Parent
        if parent == cam then
            if cur.Name == "ViewmodelStash" then
                return true
            end
            if cur.ClassName ~= "Model" then
                return false
            end
            local ok, weapon = pcall(function()
                return cur:FindFirstChild("Weapon")
            end)
            return ok and weapon ~= nil
        end
        cur = parent
        depth = depth + 1
    end
    return false
end

local function fxClassify(obj)
    if obj == nil then
        return
    end
    local cls = obj.ClassName
    if cls == "TextButton" or cls == "ImageButton" or cls == "TextBox" or cls == "TextLabel" then
        local anc = obj.Parent
        while anc ~= nil do
            if fxButtonCache[anc] == false then
                fxButtonCache[anc] = nil
            end
            anc = anc.Parent
        end
    end
    if cls == "Atmosphere" then
        fxAtmoCandidates[obj] = true
    end
    if fxIsPostFxClass(cls) then
        fxPostCandidates[obj] = true
    end
    local nm = obj.Name
    if (fxIsFlashName(nm) or fxIsSmokeName(nm)) and not fxInCameraViewModel(obj) then
        fxNamedCandidates[obj] = true
    end
    if cls == "Frame" or cls == "CanvasGroup" or cls == "ImageLabel" then
        if not fxBulkScan then
            fxUiCandidates[obj] = true
        else
            local parent = obj.Parent
            local lowerNm = type(nm) == "string" and string.lower(nm) or ""
            if (fxIsFlashName(nm) or fxIsSmokeName(nm) or (parent ~= nil and parent:IsA("LayerCollector")))
                and fxIsFullscreen(obj) then
                fxUiCandidates[obj] = true
            elseif not fxGuiNameExcluded(lowerNm)
                and (fxOverlayLooksLike(obj, "flash") or fxOverlayLooksLike(obj, "smoke"))
                and fxIsFullscreen(obj) then
                fxUiCandidates[obj] = true
            end
        end
    end
end

local function fxScanContainer(container)
    if container == nil then
        return
    end
    local ok, list = pcall(function()
        return container:GetDescendants()
    end)
    if ok and list then
        fxBulkScan = true
        for i = 1, #list do
            fxClassify(list[i])
        end
        fxBulkScan = false
    end
    local okConn, conn = pcall(function()
        return container.DescendantAdded:Connect(function(obj)
            fxBulkScan = false
            fxClassify(obj)
        end)
    end)
    if okConn and conn then
        fxConnections[#fxConnections + 1] = conn
    end
end

local function fxEnsureDiscovery()
    local pg = fxGetPlayerGui()
    if pg ~= nil and fxScanned[pg] == nil then
        fxScanned[pg] = true
        fxScanContainer(pg)
    end
    if fxScanned[Lighting] == nil then
        fxScanned[Lighting] = true
        fxScanContainer(Lighting)
    end
    local cam = Workspace.CurrentCamera
    if cam ~= nil and fxScanned[cam] == nil then
        fxScanned[cam] = true
        fxScanContainer(cam)
    end
end

local function fxHasContent(obj)
    local cached = fxButtonCache[obj]
    if cached ~= nil then
        return cached
    end
    local has = false
    local ok, list = pcall(function()
        return obj:GetDescendants()
    end)
    if ok and list then
        for i = 1, #list do
            local item = list[i]
            local cls = item.ClassName
            if cls == "TextButton" or cls == "ImageButton" or cls == "TextBox" then
                has = true
                break
            elseif cls == "TextLabel" then
                local txt = item.Text
                if type(txt) == "string" and txt ~= "" and item.Visible ~= false then
                    has = true
                    break
                end
            end
        end
    end
    fxButtonCache[obj] = has
    return has
end

CONFIG._smoke = {
    folders = setmetatable({}, { __mode = "k" }),
    emitters = setmetatable({}, { __mode = "k" }),
    atmospheres = setmetatable({}, { __mode = "k" }),
    postFx = setmetatable({}, { __mode = "k" }),
    accum = 0,
    world = {
        debris = nil,
        conn = nil,
        smokeEmitters = setmetatable({}, { __mode = "k" }),
        flashEmitters = setmetatable({}, { __mode = "k" }),
    },
}

function CONFIG._smoke.isSmokeName(name)
    return fxIsSmokeName(name)
end

function CONFIG._smoke.isPostFxClass(cls)
    return fxIsPostFxClass(cls)
end

function CONFIG._smoke.disableEmitters(root)
    local ok, descendants = pcall(function()
        return root:GetDescendants()
    end)
    if not ok or not descendants then
        return
    end
    for i = 1, #descendants do
        local d = descendants[i]
        local cls = d.ClassName
        if cls == "ParticleEmitter" or cls == "Smoke" or cls == "Fire" or cls == "Sparkles" or cls == "Trail" or cls == "Beam" then
            local okE, cur = pcall(function()
                return d.Enabled
            end)
            if okE and cur ~= nil then
                if CONFIG._smoke.emitters[d] == nil then
                    CONFIG._smoke.emitters[d] = cur
                end
                if cur ~= false then
                    pcall(function()
                        d.Enabled = false
                    end)
                end
            end
        end
    end
end

function CONFIG._smoke.disableEnabled(obj)
    local s = CONFIG._smoke
    local ok, cur = pcall(function()
        return obj.Enabled
    end)
    if not ok or cur == nil then
        return
    end
    if s.emitters[obj] == nil then
        s.emitters[obj] = cur
    end
    if cur ~= false then
        pcall(function()
            obj.Enabled = false
        end)
    end
end

function CONFIG._smoke.handleAtmosphere(obj)
    local s = CONFIG._smoke
    if s.atmospheres[obj] == nil then
        s.atmospheres[obj] = {
            density = obj.Density,
            offset = obj.Offset,
            color = obj.Color,
            decay = obj.Decay,
            glare = obj.Glare,
            haze = obj.Haze,
        }
    end
    if obj.Density ~= 0 then
        pcall(function() obj.Density = 0 end)
    end
    if obj.Haze ~= 0 then
        pcall(function() obj.Haze = 0 end)
    end
    if obj.Glare ~= 0 then
        pcall(function() obj.Glare = 0 end)
    end
end

function CONFIG._smoke.disablePost(obj)
    local s = CONFIG._smoke
    if s.postFx[obj] == nil then
        local ok, enabled = pcall(function()
            return obj.Enabled
        end)
        if not ok then
            return
        end
        s.postFx[obj] = { enabled = enabled }
    end
    pcall(function()
        if obj.Enabled ~= false then
            obj.Enabled = false
        end
    end)
end

function CONFIG._smoke.smokeLikeCC(obj)
    if obj == colorCorrection then
        return false
    end
    if obj.Enabled ~= true then
        return false
    end
    local sat = obj.Saturation
    local bright = obj.Brightness
    local contrast = obj.Contrast
    if type(sat) ~= "number" then
        sat = 0
    end
    if type(bright) ~= "number" then
        bright = 0
    end
    if type(contrast) ~= "number" then
        contrast = 0
    end
    if sat <= -0.25 then
        return true
    end
    local tint = obj.TintColor
    if tint ~= nil then
        local maxc = math.max(tint.R, tint.G, tint.B)
        local minc = math.min(tint.R, tint.G, tint.B)
        if maxc - minc <= 0.16 and (bright <= -0.08 or contrast <= -0.12) then
            return true
        end
    end
    return false
end

function CONFIG._smoke.hide(item, parent)
    local s = CONFIG._smoke
    if item == nil then
        return
    end
    local target = parent or item.Parent
    if target == nil then
        return
    end
    if s.folders[item] ~= nil then
        if item.Parent ~= nil then
            s.folders[item] = target
            pcall(function()
                item.Parent = nil
            end)
        end
        return
    end
    s.folders[item] = target
    pcall(function()
        s.disableEmitters(item)
    end)
    local ok = pcall(function()
        item.Parent = nil
    end)
    if not ok then
        s.folders[item] = nil
    end
end

function CONFIG._smoke.restore()
    local s = CONFIG._smoke
    local folders = s.folders
    if next(folders) ~= nil then
        for item, parent in pairs(folders) do
            if parent ~= nil and item.Parent == nil then
                pcall(function()
                    item.Parent = parent
                end)
            end
        end
        table.clear(folders)
    end
    local emitters = s.emitters
    if next(emitters) ~= nil then
        for obj, enabled in pairs(emitters) do
            if enabled ~= nil then
                pcall(function()
                    obj.Enabled = enabled
                end)
            end
        end
        table.clear(emitters)
    end
    local atmospheres = s.atmospheres
    if next(atmospheres) ~= nil then
        for obj, saved in pairs(atmospheres) do
            pcall(function()
                obj.Density = saved.density
                obj.Offset = saved.offset
                obj.Color = saved.color
                obj.Decay = saved.decay
                obj.Glare = saved.glare
                obj.Haze = saved.haze
            end)
        end
        table.clear(atmospheres)
    end
    local postFx = s.postFx
    if next(postFx) ~= nil then
        for obj, saved in pairs(postFx) do
            if saved ~= nil then
                pcall(function()
                    obj.Enabled = saved.enabled
                end)
            end
        end
        table.clear(postFx)
    end
    s.accum = 0
end

function CONFIG._smoke.suppress()
    local s = CONFIG._smoke
    local debris = Workspace:FindFirstChild("Debris")
    if debris then
        local okD, children = pcall(function()
            return debris:GetChildren()
        end)
        if okD and children then
            for i = 1, #children do
                local item = children[i]
                if item:IsA("Folder") and string.sub(item.Name, 1, 11) == "VoxelSmoke_" then
                    s.hide(item, debris)
                elseif fxIsSmokeName(item.Name) and (item:IsA("BasePart") or item:IsA("Folder") or item:IsA("Model")) then
                    s.hide(item, debris)
                end
            end
        end
    end
    local okW, topChildren = pcall(function()
        return Workspace:GetChildren()
    end)
    if okW and topChildren then
        for i = 1, #topChildren do
            local item = topChildren[i]
            local nm = item.Name
            if type(nm) == "string" and (string.sub(nm, 1, 11) == "VoxelSmoke_" or string.sub(nm, 1, 10) == "VoxelSmoke") then
                s.hide(item, Workspace)
            end
        end
    end
end

function CONFIG._smoke.worldClassify(item, w)
    if item == nil or w == nil then
        return
    end
    local s = CONFIG._smoke
    local cls = item.ClassName
    local nm = item.Name
    if type(nm) ~= "string" then
        return
    end
    if cls == "ParticleEmitter" or cls == "Smoke" or cls == "Fire" or cls == "Sparkles" or cls == "Trail" or cls == "Beam" then
        local nofog = CONFIG.util_nofog
        local anti = CONFIG.util_antiflash
        if nofog and s.isSmokeName(nm) then
            w.smokeEmitters[item] = true
        end
        if anti then
            local lower = string.lower(nm)
            if string.find(lower, "flash", 1, true) ~= nil and string.find(lower, "flashlight", 1, true) == nil then
                w.flashEmitters[item] = true
            else
                local anc = item.Parent
                local depth = 0
                while anc ~= nil and depth < 6 do
                    local an = anc.Name
                    if type(an) == "string" then
                        local al = string.lower(an)
                        if string.find(al, "flashbang", 1, true) ~= nil or string.find(al, "grenadebursts_flash", 1, true) ~= nil then
                            w.flashEmitters[item] = true
                            break
                        end
                    end
                    anc = anc.Parent
                    depth = depth + 1
                end
            end
        end
        return
    end
    if w.debris ~= nil and item.Parent == w.debris then
        if cls == "Folder" or cls == "Model" or item:IsA("BasePart") then
            local lower = string.lower(nm)
            if CONFIG.util_nofog and (string.sub(lower, 1, 10) == "voxelsmoke" or s.isSmokeName(nm)) then
                s.hide(item, w.debris)
            end
        end
    end
end

function CONFIG._smoke.worldScan(debris, w)
    if debris == nil or w == nil then
        return
    end
    local s = CONFIG._smoke
    local ok, children = pcall(function()
        return debris:GetChildren()
    end)
    if not ok or not children then
        return
    end
    for i = 1, #children do
        local item = children[i]
        local nm = item.Name
        local cls = item.ClassName
        local lower = type(nm) == "string" and string.lower(nm) or ""
        s.worldClassify(item, w)
        if (cls == "Folder" or cls == "Model") and s.folders[item] == nil then
            local want = false
            if CONFIG.util_nofog and (string.find(lower, "smoke", 1, true) ~= nil
                or string.find(lower, "fog", 1, true) ~= nil
                or string.find(lower, "haze", 1, true) ~= nil
                or string.find(lower, "voxel", 1, true) ~= nil) then
                want = true
            elseif CONFIG.util_antiflash and (string.find(lower, "flash", 1, true) ~= nil
                or string.find(lower, "grenadeburst", 1, true) ~= nil) then
                want = true
            end
            if want then
                local okD, list = pcall(function()
                    return item:GetDescendants()
                end)
                if okD and list then
                    for j = 1, #list do
                        s.worldClassify(list[j], w)
                    end
                end
            end
        end
    end
end

function CONFIG._smoke.worldOnAdded(item)
    local s = CONFIG._smoke
    local w = s.world
    if item == nil or w == nil then
        return
    end
    local nofog = CONFIG.util_nofog
    local anti = CONFIG.util_antiflash
    if not nofog and not anti then
        return
    end
    s.worldClassify(item, w)
    if s.folders[item] ~= nil then
        return
    end
    local cls = item.ClassName
    if cls == "Folder" or cls == "Model" then
        local nm = item.Name
        if type(nm) == "string" then
            local lower = string.lower(nm)
            local want = false
            if nofog and (string.find(lower, "smoke", 1, true) ~= nil
                or string.find(lower, "fog", 1, true) ~= nil
                or string.find(lower, "haze", 1, true) ~= nil
                or string.find(lower, "voxel", 1, true) ~= nil) then
                want = true
            elseif anti and (string.find(lower, "flash", 1, true) ~= nil
                or string.find(lower, "grenadeburst", 1, true) ~= nil) then
                want = true
            end
            if want then
                local ok, list = pcall(function()
                    return item:GetDescendants()
                end)
                if ok and list then
                    for i = 1, #list do
                        s.worldClassify(list[i], w)
                    end
                end
            end
        end
    end
end

function CONFIG._smoke.forceDisabled(set)
    for obj in pairs(set) do
        if obj.Parent == nil then
            set[obj] = nil
        elseif obj.Enabled ~= false then
            obj.Enabled = false
        end
    end
end

function CONFIG._smoke.worldStep(nofog, anti)
    local s = CONFIG._smoke
    local w = s.world
    if w == nil then
        return
    end
    local debris = Workspace:FindFirstChild("Debris")
    if debris ~= w.debris then
        if w.conn ~= nil then
            pcall(function()
                w.conn:Disconnect()
            end)
            w.conn = nil
        end
        w.debris = debris
        if debris ~= nil then
            local ok, conn = pcall(function()
                return debris.DescendantAdded:Connect(s.worldOnAdded)
            end)
            if ok and conn then
                w.conn = conn
            end
            pcall(s.worldScan, debris, w)
        end
    end
    if nofog then
        for obj in pairs(w.smokeEmitters) do
            if obj.Parent == nil then
                w.smokeEmitters[obj] = nil
            else
                fxHideWith(obj, fxHiddenSmoke)
            end
        end
    end
    if anti then
        for obj in pairs(w.flashEmitters) do
            if obj.Parent == nil then
                w.flashEmitters[obj] = nil
            else
                fxHideWith(obj, fxHiddenFlash)
            end
        end
    end
end

function CONFIG._smoke.worldReset()
    local w = CONFIG._smoke.world
    if w == nil then
        return
    end
    if w.conn ~= nil then
        pcall(function()
            w.conn:Disconnect()
        end)
        w.conn = nil
    end
    w.debris = nil
    table.clear(w.smokeEmitters)
    table.clear(w.flashEmitters)
end

local fxHiddenInSmoke = setmetatable({}, { __mode = "k" })
local fxSmokePending = setmetatable({}, { __mode = "k" })
local fxSmokeAnchorCache = {
    anchor = nil,
    scannedAt = -math.huge,
    descendants = {},
}
local fxSmokeState = {
    inside = false,
    reason = "-",
    lastSeen = -math.huge,
    checkedAt = -math.huge,
    scanAt = -math.huge,
    baseline = setmetatable({}, { __mode = "k" }),
    regions = setmetatable({}, { __mode = "k" }),
    logged = setmetatable({}, { __mode = "k" }),
}

local FX_SMOKE_PAD = 8
local FX_SMOKE_SKIP = {
    "hud", "crosshair", "scope", "chat", "menu", "leaderboard", "scoreboard", "killfeed",
    "inventory", "weapon", "radar", "endscreen", "voice", "button", "template", "loading",
    "shop", "buy",
}

local function fxPath(obj)
    local ok, p = pcall(function()
        return obj:GetFullName()
    end)
    if ok and type(p) == "string" then
        return p
    end
    return tostring(obj)
end

local function fxFmtColor(c)
    if typeof(c) ~= "Color3" then
        return "?"
    end
    return string.format("(%.2f,%.2f,%.2f)", c.R, c.G, c.B)
end

local function fxSmokeLog(obj, why)
    if fxSmokeState.logged[obj] then
        return
    end
    fxSmokeState.logged[obj] = true
    print("[F Launcher RB][smoke] " .. why .. ": " .. fxPath(obj))
end

local function fxGrayish(c)
    if typeof(c) ~= "Color3" then
        return false
    end
    local mx = math.max(c.R, c.G, c.B)
    local mn = math.min(c.R, c.G, c.B)
    return mx - mn <= 0.22 and mx >= 0.12 and mx <= 0.93
end

local function fxSmokeNameSkip(lower)
    for i = 1, #FX_SMOKE_SKIP do
        if string.find(lower, FX_SMOKE_SKIP[i], 1, true) ~= nil then
            return true
        end
    end
    return false
end

local function fxOverlayInvisible(obj)
    local bt = obj.BackgroundTransparency
    if type(bt) == "number" and bt < 0.9 then
        return false
    end
    if obj.ClassName == "ImageLabel" then
        local it = obj.ImageTransparency
        if type(it) == "number" and it < 0.9 and obj.Image ~= "" then
            return false
        end
    end
    return true
end

-- границы спрятанной папки VoxelSmoke_ (вокселы остаются живыми, просто Parent = nil)
local function fxSmokeRegion(item, now)
    local reg = fxSmokeState.regions[item]
    if reg and now - reg.at < 0.5 then
        return reg
    end
    reg = reg or {}
    reg.at = now
    reg.valid = false
    local function absorb(part)
        local pos = part.Position
        local sz = part.Size
        local hx, hy, hz = sz.X * 0.5, sz.Y * 0.5, sz.Z * 0.5
        if not reg.valid then
            reg.valid = true
            reg.minX, reg.minY, reg.minZ = pos.X - hx, pos.Y - hy, pos.Z - hz
            reg.maxX, reg.maxY, reg.maxZ = pos.X + hx, pos.Y + hy, pos.Z + hz
        else
            if pos.X - hx < reg.minX then reg.minX = pos.X - hx end
            if pos.Y - hy < reg.minY then reg.minY = pos.Y - hy end
            if pos.Z - hz < reg.minZ then reg.minZ = pos.Z - hz end
            if pos.X + hx > reg.maxX then reg.maxX = pos.X + hx end
            if pos.Y + hy > reg.maxY then reg.maxY = pos.Y + hy end
            if pos.Z + hz > reg.maxZ then reg.maxZ = pos.Z + hz end
        end
    end
    if item:IsA("BasePart") then
        absorb(item)
    else
        local ok, children = pcall(item.GetChildren, item)
        if ok and children then
            for i = 1, #children do
                if children[i]:IsA("BasePart") then
                    absorb(children[i])
                end
            end
        end
        if not reg.valid then
            local okD, list = pcall(item.GetDescendants, item)
            if okD and list then
                for i = 1, #list do
                    if list[i]:IsA("BasePart") then
                        absorb(list[i])
                    end
                end
            end
        end
    end
    fxSmokeState.regions[item] = reg
    return reg
end

local function fxSmokeAttr()
    local holders = { LocalPlayer, getPlayerCharacter(LocalPlayer) }
    for i = 1, 2 do
        local h = holders[i]
        if h then
            local ok, attrs = pcall(h.GetAttributes, h)
            if ok and type(attrs) == "table" then
                for k, v in pairs(attrs) do
                    if type(k) == "string" and string.find(string.lower(k), "smoke", 1, true) ~= nil
                        and (v == true or (type(v) == "number" and v > 0)) then
                        return "attr:" .. k
                    end
                end
            end
        end
    end
    return nil
end

local function fxComputeInside(now)
    local cam = Workspace.CurrentCamera
    if cam then
        local cp = cam.CFrame.Position
        local smokeAnchor = cam:FindFirstChild("SmokeFogAnchor")
        if smokeAnchor ~= nil then
            return "camera:SmokeFogAnchor"
        end
        for item in pairs(CONFIG._smoke.folders) do
            local nm = item.Name
            if type(nm) == "string" and (string.sub(string.lower(nm), 1, 10) == "voxelsmoke" or fxIsSmokeName(nm)) then
                local reg = fxSmokeRegion(item, now)
                if reg.valid
                    and cp.X >= reg.minX - FX_SMOKE_PAD and cp.X <= reg.maxX + FX_SMOKE_PAD
                    and cp.Y >= reg.minY - FX_SMOKE_PAD and cp.Y <= reg.maxY + FX_SMOKE_PAD
                    and cp.Z >= reg.minZ - FX_SMOKE_PAD and cp.Z <= reg.maxZ + FX_SMOKE_PAD then
                    return "region:" .. nm
                end
            end
        end
    end
    return fxSmokeAttr()
end

-- полноэкранные серые плашки без кнопок/текста; работает ТОЛЬКО пока ты в дыму
local function fxSmokeScanOverlays()
    for obj in pairs(fxUiCandidates) do
        local cls = obj.ClassName
        if (cls == "Frame" or cls == "CanvasGroup" or cls == "ImageLabel")
            and obj.Parent ~= nil
            and obj.Visible == true
            and fxHiddenInSmoke[obj] == nil and fxHiddenFlash[obj] == nil and fxHiddenSmoke[obj] == nil
            and fxIsFullscreen(obj) then
            local lower = string.lower(obj.Name)
            if not fxSmokeNameSkip(lower) then
                local hit = false
                local bt = obj.BackgroundTransparency
                if type(bt) == "number" and bt < 0.9 and fxGrayish(obj.BackgroundColor3) then
                    hit = true
                end
                if not hit and cls == "ImageLabel" then
                    local it = obj.ImageTransparency
                    if type(it) == "number" and it < 0.9 and obj.Image ~= "" and fxGrayish(obj.ImageColor3) then
                        hit = true
                    end
                end
                if hit and not fxHasContent(obj) then
                    local sg = obj:FindFirstAncestorWhichIsA("ScreenGui")
                    if sg == nil or sg.Enabled then
                        fxSmokePending[obj] = nil
                        fxHideWith(obj, fxHiddenInSmoke)
                        fxSmokeLog(obj, "overlay")
                    end
                end
            end
        end
    end
end

local function fxSmokeLeave(now)
    for obj, rec in pairs(fxHiddenInSmoke) do
        if rec.visible ~= nil and obj.Parent ~= nil then
            fxSmokePending[obj] = { visible = rec.visible, deadline = now + 3 }
        end
    end
    table.clear(fxHiddenInSmoke)
end

local function fxSmokePendingStep(now)
    for obj, p in pairs(fxSmokePending) do
        if obj.Parent == nil then
            fxSmokePending[obj] = nil
        elseif fxOverlayInvisible(obj) then
            pcall(function()
                obj.Visible = p.visible
            end)
            fxSmokePending[obj] = nil
        elseif now > p.deadline then
            fxSmokePending[obj] = nil
        end
    end
end

local function fxSmokeReset()
    local st = fxSmokeState
    st.inside = false
    st.reason = "-"
    if next(fxHiddenInSmoke) ~= nil then
        fxRestoreHidden(fxHiddenInSmoke)
    end
    for obj, p in pairs(fxSmokePending) do
        if obj.Parent ~= nil and fxOverlayInvisible(obj) then
            pcall(function()
                obj.Visible = p.visible
            end)
        end
    end
    table.clear(fxSmokePending)
end

local FX_SMOKE_POST = {
    ColorCorrectionEffect = true,
    BlurEffect = true,
    DepthOfFieldEffect = true,
    BloomEffect = true,
}

local function fxSmokeStep(nofog, now)
    local st = fxSmokeState
    if not nofog then
        if st.inside or next(fxHiddenInSmoke) ~= nil or next(fxSmokePending) ~= nil then
            fxSmokeReset()
        end
        return
    end
    if next(fxSmokePending) ~= nil then
        fxSmokePendingStep(now)
    end
    if now - st.checkedAt >= 0.1 then
        st.checkedAt = now
        local reason = fxComputeInside(now)
        if reason then
            if not st.inside then
                st.inside = true
                table.clear(st.baseline)
                for obj in pairs(fxPostCandidates) do
                    if obj.Parent ~= nil and obj.Enabled == true then
                        st.baseline[obj] = true
                    end
                end
                print("[F Launcher RB][smoke] внутри дыма (" .. reason .. ")")
            end
            st.reason = reason
            st.lastSeen = now
        elseif st.inside and now - st.lastSeen > 0.6 then
            st.inside = false
            st.reason = "-"
            fxSmokeLeave(now)
            print("[F Launcher RB][smoke] вышел из дыма")
        end
    end
    if not st.inside then
        return
    end

    -- удерживаем уже спрятанное (игра может включать обратно каждый кадр)
    for obj in pairs(fxHiddenInSmoke) do
        if obj.Parent == nil then
            fxHiddenInSmoke[obj] = nil
        else
            fxHideWith(obj, fxHiddenInSmoke)
        end
    end

    -- пост-эффекты, которые включились УЖЕ в дыму (дымовой CC/blur игры)
    for obj in pairs(fxPostCandidates) do
        if obj.Parent ~= nil and obj ~= colorCorrection
            and FX_SMOKE_POST[obj.ClassName]
            and st.baseline[obj] == nil
            and fxHiddenInSmoke[obj] == nil
            and obj.Enabled == true then
            fxHideWith(obj, fxHiddenInSmoke)
            fxSmokeLog(obj, "post-fx")
        end
    end

    if now - st.scanAt >= 0.2 then
        st.scanAt = now
        local localChar = getPlayerCharacter(LocalPlayer)
        if localChar and not isPlayerDead(LocalPlayer, localChar) then
            fxSmokeScanOverlays()
        end
    end
end

local function fxSmokeCleanup()
    fxSmokeReset()
    table.clear(fxSmokeState.baseline)
    table.clear(fxSmokeState.regions)
    table.clear(fxSmokeState.logged)
    fxSmokeAnchorCache.anchor = nil
    fxSmokeAnchorCache.scannedAt = -math.huge
    table.clear(fxSmokeAnchorCache.descendants)
end

-- дамп состояния: кнопка в меню (вкладка ФИШКИ). Жми, КОГДА СТОИШЬ В ДЫМУ.
local function fxDump()
    local out = {}
    local function add(line)
        out[#out + 1] = line
    end
    local function safe(label, fn)
        local ok, err = pcall(fn)
        if not ok then
            add("!! " .. label .. ": " .. tostring(err))
        end
    end
    local cam = Workspace.CurrentCamera
    local st = fxSmokeState
    add("=== F Launcher RB smoke dump ===")
    add(string.format("nofog=%s antiflash=%s inSmoke=%s reason=%s",
        tostring(CONFIG.util_nofog), tostring(CONFIG.util_antiflash), tostring(st.inside), tostring(st.reason)))
    if cam then
        local p = cam.CFrame.Position
        add(string.format("camera pos=(%.1f, %.1f, %.1f) fov=%.1f", p.X, p.Y, p.Z, cam.FieldOfView))
    end

    safe("lighting", function()
        add(string.format("Lighting: fog %s..%s col=%s bright=%s exposure=%s ambient=%s outdoor=%s clock=%s",
            tostring(Lighting.FogStart), tostring(Lighting.FogEnd), fxFmtColor(Lighting.FogColor),
            tostring(Lighting.Brightness), tostring(Lighting.ExposureCompensation),
            fxFmtColor(Lighting.Ambient), fxFmtColor(Lighting.OutdoorAmbient), tostring(Lighting.ClockTime)))
    end)

    safe("post-fx", function()
        add("-- post-fx")
        for obj in pairs(fxPostCandidates) do
            if obj.Parent ~= nil then
                local cls = obj.ClassName
                local d = ""
                if cls == "ColorCorrectionEffect" then
                    d = string.format("sat=%.2f bri=%.2f con=%.2f tint=%s", obj.Saturation, obj.Brightness, obj.Contrast, fxFmtColor(obj.TintColor))
                elseif cls == "BlurEffect" then
                    d = "size=" .. tostring(obj.Size)
                elseif cls == "BloomEffect" or cls == "SunRaysEffect" then
                    d = "intensity=" .. tostring(obj.Intensity)
                elseif cls == "DepthOfFieldEffect" then
                    d = "far=" .. tostring(obj.FarIntensity)
                end
                local tag = ""
                if fxHiddenInSmoke[obj] ~= nil then
                    tag = " [hidden-in-smoke]"
                elseif st.baseline[obj] then
                    tag = " [baseline]"
                end
                add(string.format("%s enabled=%s %s%s  %s", cls, tostring(obj.Enabled), d, tag, fxPath(obj)))
            end
        end
    end)

    safe("atmosphere", function()
        add("-- atmosphere")
        for obj in pairs(fxAtmoCandidates) do
            if obj.Parent ~= nil then
                add(string.format("Atmosphere density=%.2f haze=%.2f glare=%.2f offset=%.2f col=%s  %s",
                    obj.Density, obj.Haze, obj.Glare, obj.Offset, fxFmtColor(obj.Color), fxPath(obj)))
            end
        end
    end)

    safe("hidden", function()
        add("-- hidden by nofog (folders)")
        for item in pairs(CONFIG._smoke.folders) do
            local reg = fxSmokeRegion(item, os.clock())
            if reg.valid then
                add(string.format("%s %s  box=(%.0f,%.0f,%.0f)-(%.0f,%.0f,%.0f)", item.ClassName, tostring(item.Name),
                    reg.minX, reg.minY, reg.minZ, reg.maxX, reg.maxY, reg.maxZ))
            else
                add(string.format("%s %s  (empty)", item.ClassName, tostring(item.Name)))
            end
        end
    end)

    safe("gui", function()
        add("-- gui: visible fullscreen-ish objects (>=60% screen)")
        local pg = fxGetPlayerGui()
        if pg then
            local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
            local list = pg:GetDescendants()
            local shown = 0
            for i = 1, #list do
                local obj = list[i]
                if obj:IsA("GuiObject") and obj.Visible then
                    local a = obj.AbsoluteSize
                    if a.X >= vp.X * 0.6 and a.Y >= vp.Y * 0.6 then
                        local extra = ""
                        if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
                            extra = string.format(" img=%s imgT=%.2f imgC=%s", tostring(obj.Image), obj.ImageTransparency, fxFmtColor(obj.ImageColor3))
                        end
                        local tag = fxHiddenInSmoke[obj] ~= nil and " [hidden-in-smoke]" or ""
                        add(string.format("%s bgT=%.2f bg=%s%s%s  %s", obj.ClassName, obj.BackgroundTransparency,
                            fxFmtColor(obj.BackgroundColor3), extra, tag, fxPath(obj)))
                        shown = shown + 1
                        if shown >= 60 then
                            break
                        end
                    end
                end
            end
            add("-- enabled ScreenGuis")
            local kids = pg:GetChildren()
            for i = 1, #kids do
                if kids[i]:IsA("ScreenGui") and kids[i].Enabled then
                    add("ScreenGui " .. tostring(kids[i].Name))
                end
            end
        end
    end)

    safe("camera", function()
        if not cam then
            return
        end
        add("-- camera children")
        local kids = cam:GetChildren()
        for i = 1, math.min(#kids, 30) do
            local child = kids[i]
            add(child.ClassName .. " " .. tostring(child.Name))
            if child.Name == "SmokeFogAnchor" then
                local hiddenTag = fxHiddenSmoke[child] ~= nil and " [hidden]" or ""
                if child:IsA("BasePart") then
                    add(string.format("  SmokeFogAnchor transparency=%.2f localTransparency=%.2f size=(%.1f,%.1f,%.1f) pos=(%.1f,%.1f,%.1f)%s",
                        child.Transparency, child.LocalTransparencyModifier,
                        child.Size.X, child.Size.Y, child.Size.Z,
                        child.Position.X, child.Position.Y, child.Position.Z, hiddenTag))
                else
                    add("  SmokeFogAnchor class=" .. child.ClassName .. hiddenTag)
                end
                local okDesc, desc = pcall(child.GetDescendants, child)
                if okDesc and desc then
                    for j = 1, math.min(#desc, 30) do
                        local effect = desc[j]
                        local detail = effect.ClassName .. " " .. fxPath(effect)
                        if effect:IsA("PostEffect") then
                            detail = detail .. " enabled=" .. tostring(effect.Enabled)
                        elseif effect:IsA("ParticleEmitter") or effect:IsA("Trail") or effect:IsA("Beam") then
                            detail = detail .. " enabled=" .. tostring(effect.Enabled)
                        elseif effect:IsA("BasePart") then
                            detail = detail .. string.format(" transparency=%.2f localTransparency=%.2f",
                                effect.Transparency, effect.LocalTransparencyModifier)
                        end
                        if fxHiddenSmoke[effect] ~= nil then
                            detail = detail .. " [hidden]"
                        end
                        add("  " .. detail)
                    end
                end
            end
        end
        add("-- non-collide visible parts within 12 studs of camera")
        local parts = Workspace:GetPartBoundsInRadius(cam.CFrame.Position, 12, OverlapParams.new())
        local n = 0
        for i = 1, #parts do
            local p = parts[i]
            if p.Transparency < 0.95 and not p.CanCollide then
                add(string.format("%s size=(%.1f,%.1f,%.1f) tr=%.2f col=%s  %s", p.ClassName,
                    p.Size.X, p.Size.Y, p.Size.Z, p.Transparency, fxFmtColor(p.Color), fxPath(p)))
                n = n + 1
                if n >= 30 then
                    break
                end
            end
        end
    end)

    safe("attributes", function()
        add("-- attributes containing 'smoke'")
        local holders = { LocalPlayer, getPlayerCharacter(LocalPlayer), Workspace }
        for i = 1, 3 do
            local h = holders[i]
            if h then
                for k, v in pairs(h:GetAttributes()) do
                    if type(k) == "string" and string.find(string.lower(k), "smoke", 1, true) ~= nil then
                        add(fxPath(h) .. "  " .. k .. " = " .. tostring(v))
                    end
                end
            end
        end
    end)

    local text = table.concat(out, "\n")
    for i = 1, #out do
        print(out[i])
    end
    pcall(function()
        if type(writefile) == "function" then
            writefile("FLauncherRB_smoke_dump.txt", text)
        end
    end)
    pcall(function()
        if type(setclipboard) == "function" then
            setclipboard(text)
        end
    end)
    return text
end

local function fxStep(now)
    fxEnsureDiscovery()
    local anti = CONFIG.util_antiflash
    local nofog = CONFIG.util_nofog
    if not anti and next(fxHiddenFlash) ~= nil then
        fxRestoreHidden(fxHiddenFlash)
    end
    if not nofog and next(fxHiddenSmoke) ~= nil then
        fxRestoreHidden(fxHiddenSmoke)
    end
    if not anti and not nofog then
        return
    end
    local u = CONFIG._u
    local s = CONFIG._smoke
    s.worldStep(nofog, anti)
    if anti and u then
        if u.flashMarked == nil then
            u.flashMarked = setmetatable({}, { __mode = "k" })
        end
        u.flashActive = true
    end
    local marked = u and u.flashMarked
    for obj in pairs(fxNamedCandidates) do
        if obj.Parent == nil then
            if s.folders[obj] == nil and fxHiddenFlash[obj] == nil and fxHiddenSmoke[obj] == nil then
                fxNamedCandidates[obj] = nil
            end
        else
            local nm = obj.Name
            if anti and fxIsFlashName(nm) then
                if obj:IsA("GuiObject") then
                    if fxFlashGuiAllowed(obj, nm) and not fxHasContent(obj) then
                        fxHideWith(obj, fxHiddenFlash)
                    end
                elseif obj:IsA("LayerCollector") then
                    if fxFlashGuiAllowed(obj, nm) and not fxHasContent(obj) then
                        fxHideWith(obj, fxHiddenFlash)
                    end
                else
                    fxHideWith(obj, fxHiddenFlash)
                end
            elseif nofog and fxIsSmokeName(nm) then
                local cls = obj.ClassName
                if fxIsPostFxClass(cls) then
                    s.disablePost(obj)
                elseif cls == "Atmosphere" then
                    s.handleAtmosphere(obj)
                elseif obj:IsA("GuiObject") or obj:IsA("LayerCollector") then
                    if not fxGuiNameExcluded(string.lower(nm))
                        and (obj:IsA("LayerCollector") or fxIsFullscreen(obj))
                        and not fxHasContent(obj) then
                        fxHideWith(obj, fxHiddenSmoke)
                    end
                elseif obj:IsA("BasePart") then
                    fxHideWith(obj, fxHiddenSmoke)
                else
                    s.disableEnabled(obj)
                end
            end
        end
    end
    if nofog then
        local cam = Workspace.CurrentCamera
        local anchor = cam and cam:FindFirstChild("SmokeFogAnchor")
        if anchor then
            local cache = fxSmokeAnchorCache
            if cache.anchor ~= anchor or now - cache.scannedAt >= 0.5 then
                cache.anchor = anchor
                cache.scannedAt = now
                table.clear(cache.descendants)
                local ok, descendants = pcall(anchor.GetDescendants, anchor)
                if ok and descendants then
                    for i = 1, #descendants do
                        cache.descendants[i] = descendants[i]
                    end
                end
            end
            fxHideWith(anchor, fxHiddenSmoke)
            for i = 1, #cache.descendants do
                local obj = cache.descendants[i]
                if obj.Parent ~= nil and (obj:IsA("LayerCollector") or obj:IsA("GuiObject")) then
                    fxHideWith(obj, fxHiddenSmoke)
                end
            end
        elseif fxSmokeAnchorCache.anchor ~= nil then
            fxSmokeAnchorCache.anchor = nil
            fxSmokeAnchorCache.scannedAt = -math.huge
            table.clear(fxSmokeAnchorCache.descendants)
        end
    end
    for obj in pairs(fxPostCandidates) do
        if obj.Parent == nil then
            fxPostCandidates[obj] = nil
        elseif obj ~= colorCorrection then
            local cls = obj.ClassName
            if anti and marked and cls == "ColorCorrectionEffect" then
                local bright = obj.Brightness
                if type(bright) ~= "number" then
                    bright = 0
                end
                local tint = obj.TintColor
                local white = tint ~= nil and tint.R >= 0.78 and tint.G >= 0.78 and tint.B >= 0.78
                local flashLike = bright >= 0.5 or (white and bright >= 0.12)
                local enabled = obj.Enabled == true
                local mark = marked[obj]
                if mark ~= nil then
                    if flashLike then
                        if enabled then
                            pcall(function()
                                obj.Enabled = false
                            end)
                        end
                    elseif not enabled then
                        marked[obj] = nil
                        pcall(function()
                            obj.Enabled = mark.enabled ~= false
                        end)
                    else
                        marked[obj] = nil
                    end
                elseif enabled and flashLike then
                    marked[obj] = { enabled = true }
                    pcall(function()
                        obj.Enabled = false
                    end)
                end
            end
            if nofog then
                if cls == "ColorCorrectionEffect" then
                    if s.smokeLikeCC(obj) then
                        s.disablePost(obj)
                    end
                elseif fxIsSmokeName(obj.Name) then
                    s.disablePost(obj)
                end
            end
        end
    end
    for obj in pairs(fxAtmoCandidates) do
        if obj.Parent == nil then
            fxAtmoCandidates[obj] = nil
        elseif nofog and (obj.Density ~= 0 or obj.Haze ~= 0 or obj.Glare ~= 0) then
            s.handleAtmosphere(obj)
        end
    end
    for obj in pairs(fxUiCandidates) do
        if obj.Parent == nil then
            fxUiCandidates[obj] = nil
        elseif obj.Visible == true and fxIsFullscreen(obj) and not fxHasContent(obj) then
            local nm = obj.Name
            if type(nm) ~= "string" or not fxGuiNameExcluded(string.lower(nm)) then
                if anti and fxOverlayLooksLike(obj, "flash") then
                    fxHideWith(obj, fxHiddenFlash)
                elseif nofog and fxOverlayLooksLike(obj, "smoke") then
                    fxHideWith(obj, fxHiddenSmoke)
                end
            end
        end
    end
end

local function fxCleanup()
    fxRestoreHidden(fxHiddenFlash)
    fxRestoreHidden(fxHiddenSmoke)
    fxPgCached = nil
    for i = 1, #fxConnections do
        pcall(function()
            fxConnections[i]:Disconnect()
        end)
    end
    table.clear(fxConnections)
    table.clear(fxScanned)
    table.clear(fxUiCandidates)
    table.clear(fxPostCandidates)
    table.clear(fxAtmoCandidates)
    table.clear(fxNamedCandidates)
    table.clear(fxButtonCache)
    if CONFIG._smoke and CONFIG._smoke.worldReset then
        pcall(CONFIG._smoke.worldReset)
    end
end

return {
    step = function(now)
        fxStep(now)
        fxSmokeStep(CONFIG.util_nofog, now)
    end,
    cleanup = function()
        fxCleanup()
        fxSmokeCleanup()
    end,
    dump = fxDump,
}
end)()

CONFIG._skin = (function()
    local GROUPS = {
        { id = "knives", title = "НОЖ" },
        { id = "pistols", title = "ПИСТОЛЕТ" },
        { id = "auto", title = "АВТОМАТ" },
    }
    local PRESETS = {
        { name = "Карамбит", folder = "Karambit", z = 1.5, kind = "knife", group = "knives" },
        { name = "Бабочка", folder = "Butterfly Knife", z = 1.5, kind = "knife", group = "knives" },
        { name = "Стилет", folder = "Stiletto Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "Скелет", folder = "Skeleton Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "Гат", folder = "Gut Knife", z = 0.5, kind = "knife", group = "knives" },
        { name = "Флип", folder = "Flip Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "Кукри", folder = "Kukri Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "Талон", folder = "Talon Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "Наваха", folder = "Navaja Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "Номад", folder = "Nomad Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "Выживание", folder = "Survival Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "M9", folder = "M9 Bayonet", z = 1.0, kind = "knife", group = "knives" },
        { name = "T Knife", folder = "T Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "CT Knife", folder = "CT Knife", z = 1.25, kind = "knife", group = "knives" },
        { name = "Glock-18", folder = "Glock-18", kind = "gun", group = "pistols" },
        { name = "USP-S", folder = "USP-S", kind = "gun", group = "pistols" },
        { name = "P250", folder = "P250", kind = "gun", group = "pistols" },
        { name = "Five-SeveN", folder = "Five-SeveN", kind = "gun", group = "pistols" },
        { name = "Tec-9", folder = "Tec-9", kind = "gun", group = "pistols" },
        { name = "Desert Eagle", folder = "Desert Eagle", kind = "gun", group = "pistols" },
        { name = "Dual Berettas", folder = "Dual Berettas", kind = "gun", group = "pistols" },
        { name = "R8 Revolver", folder = "R8 Revolver", kind = "gun", group = "pistols" },
        { name = "MAC-10", folder = "MAC-10", kind = "gun", group = "auto" },
        { name = "MP9", folder = "MP9", kind = "gun", group = "auto" },
        { name = "P90", folder = "P90", kind = "gun", group = "auto" },
        { name = "Negev", folder = "Negev", kind = "gun", group = "auto" },
        { name = "Zeus x27", folder = "Zeus x27", kind = "gun", group = "auto" },
        { name = "AK-47", folder = "AK-47", kind = "gun", group = "auto" },
        { name = "M4A4", folder = "M4A4", kind = "gun", group = "auto" },
        { name = "M4A1-S", folder = "M4A1-S", kind = "gun", group = "auto" },
        { name = "Galil AR", folder = "Galil AR", kind = "gun", group = "auto" },
        { name = "FAMAS", folder = "FAMAS", kind = "gun", group = "auto" },
        { name = "AUG", folder = "AUG", kind = "gun", group = "auto" },
        { name = "SG 553", folder = "SG 553", kind = "gun", group = "auto" },
        { name = "AWP", folder = "AWP", kind = "gun", group = "auto" },
        { name = "SSG 08", folder = "SSG 08", kind = "gun", group = "auto" },
        { name = "XM1014", folder = "XM1014", kind = "gun", group = "auto" },
        { name = "MAG-7", folder = "MAG-7", kind = "gun", group = "auto" },
        { name = "Nova", folder = "Nova", kind = "gun", group = "auto" },
        { name = "Sawed-Off", folder = "Sawed-Off", kind = "gun", group = "auto" },
    }
    local KNIFE_ORIGINS = {
        ["Knife"] = true, ["T Knife"] = true, ["CT Knife"] = true,
        ["Karambit"] = true, ["Butterfly Knife"] = true, ["Stiletto Knife"] = true,
        ["Skeleton Knife"] = true, ["Gut Knife"] = true, ["Flip Knife"] = true,
        ["Kukri Knife"] = true, ["Survival Knife"] = true, ["Navaja Knife"] = true,
        ["Talon Knife"] = true, ["Nomad Knife"] = true, ["M9 Bayonet"] = true,
    }
    local GUN_ORIGINS = {
        ["Glock-18"] = true, ["USP-S"] = true, ["P250"] = true, ["Five-SeveN"] = true,
        ["Tec-9"] = true, ["Desert Eagle"] = true, ["Dual Berettas"] = true, ["R8 Revolver"] = true,
        ["MAC-10"] = true, ["MP9"] = true, ["P90"] = true, ["Negev"] = true, ["Zeus x27"] = true,
        ["AK-47"] = true, ["M4A4"] = true, ["M4A1-S"] = true, ["Galil AR"] = true,
        ["FAMAS"] = true, ["AUG"] = true, ["SG 553"] = true,
        ["AWP"] = true, ["SSG 08"] = true,
        ["XM1014"] = true, ["MAG-7"] = true, ["Nova"] = true, ["Sawed-Off"] = true,
    }
    local GUN_GROUP = {
        ["Glock-18"] = "pistols", ["USP-S"] = "pistols", ["P250"] = "pistols", ["Five-SeveN"] = "pistols",
        ["Tec-9"] = "pistols", ["Desert Eagle"] = "pistols", ["Dual Berettas"] = "pistols", ["R8 Revolver"] = "pistols",
        ["MAC-10"] = "auto", ["MP9"] = "auto", ["P90"] = "auto", ["Negev"] = "auto", ["Zeus x27"] = "auto",
        ["AK-47"] = "auto", ["M4A4"] = "auto", ["M4A1-S"] = "auto", ["Galil AR"] = "auto",
        ["FAMAS"] = "auto", ["AUG"] = "auto", ["SG 553"] = "auto",
        ["AWP"] = "auto", ["SSG 08"] = "auto",
        ["XM1014"] = "auto", ["MAG-7"] = "auto", ["Nova"] = "auto", ["Sawed-Off"] = "auto",
    }
    local NOT_GUN = {
        ["Smoke Grenade"] = true, ["Molotov"] = true, ["Flashbang"] = true,
        ["Decoy Grenade"] = true, ["HE Grenade"] = true, ["Incendiary Grenade"] = true,
        ["C4"] = true, ["LightSaber"] = true, ["Snowball"] = true,
    }
    local names, groupsOut = {}, {}
    local groupById = {}
    for i = 1, #GROUPS do
        local g = { title = GROUPS[i].title, names = {}, indices = {} }
        groupById[GROUPS[i].id] = g
        groupsOut[i] = g
    end
    for i = 1, #PRESETS do
        local preset = PRESETS[i]
        names[i] = preset.name
        local g = groupById[preset.group]
        if g then
            g.names[#g.names + 1] = preset.name
            g.indices[#g.indices + 1] = i
        end
    end
    local S = {
        vm = nil, root = nil, orig = nil, target = nil, preset = nil, rootOffset = nil,
        animator = nil, origAnimator = nil, tracks = {}, idle = nil, seen = {},
        mirrorConn = nil, mirrorMode = false, mirrorById = {}, mirrorList = {},
        hidden = {}, hiddenSet = {}, hiddenN = 0, rescanAt = 0, hideOrigArms = false,
        syncMatched = false, inputConn = nil, lastAttack = 0,
        failAt = -math.huge, why = "ожидание", lastLog = nil,
        label = nil, labelAt = -math.huge,
        customParts = {}, customImages = {}, customContent = {}, customImageKey = nil,
        customTarget = nil, customKey = nil, customStatus = "", customFailAt = 0, customFailN = 0,
        customEntries = {}, customEntryMap = {}, customLostAt = 0, bakeJobId = nil, bakeCkey = nil,
        skinDiskBad = {}, skinMigrate = {},
    }
    local function norm(value)
        return string.lower(tostring(value)):gsub("[^%w]", "")
    end
    local function log(message)
        S.lastLog = message
    end
    local function currentPreset()
        local index = math.clamp(math.floor((tonumber(CONFIG.skin_preset) or 1) + 0.5), 1, #PRESETS)
        return PRESETS[index]
    end
    local function parseSelection()
        local raw = tostring(CONFIG.skin_presets or "")
        if raw == "none" then
            return {}, {}
        end
        local out, seen = {}, {}
        for token in string.gmatch(raw, "%d+") do
            local index = tonumber(token)
            if index and index >= 1 and index <= #PRESETS and not seen[index] then
                seen[index] = true
                out[#out + 1] = index
            end
        end
        if #out == 0 then
            local index = math.clamp(math.floor((tonumber(CONFIG.skin_preset) or 1) + 0.5), 1, #PRESETS)
            out[1] = index
            seen[index] = true
        end
        return out, seen
    end
    local function toggleSelection(index)
        index = math.floor(tonumber(index) or 0)
        if not PRESETS[index] then
            return false
        end
        local list = parseSelection()
        local out, removed = {}, false
        for i = 1, #list do
            if list[i] == index then
                removed = true
            else
                out[#out + 1] = list[i]
            end
        end
        if not removed then
            out[#out + 1] = index
            CONFIG.skin_preset = index
        elseif #out == 0 then
            CONFIG.skin_presets = "none"
            CONFIG.skin_preset = 1
            return true
        end
        local parts = {}
        for i = 1, #out do
            parts[i] = tostring(out[i])
        end
        CONFIG.skin_presets = table.concat(parts, ",")
        if removed and CONFIG.skin_preset == index then
            CONFIG.skin_preset = out[#out] or 1
        end
        return true
    end
    local function presetFor(orig, kind)
        local list = parseSelection()
        if #list == 0 then
            return nil, "ничего не выбрано"
        end
        for i = 1, #list do
            local preset = PRESETS[list[i]]
            if preset.kind == kind and preset.folder == orig.Name then
                return nil, "свой скин"
            end
        end
        local wanted = kind == "knife" and "knives" or (GUN_GROUP[orig.Name] or "auto")
        for i = #list, 1, -1 do
            local preset = PRESETS[list[i]]
            if preset.kind == kind and preset.group == wanted then
                return preset
            end
        end
        return nil, "нет скина для этой категории"
    end
    local function statsOf(model)
        local rot, def = Vector3.zero, Vector3.zero
        local stats = model and model:FindFirstChild("Stats")
        if stats then
            local r = stats:FindFirstChild("Rotation")
            if r and r:IsA("Vector3Value") then rot = r.Value end
            local d = stats:FindFirstChild("Default")
            if d and d:IsA("Vector3Value") then def = d.Value end
        end
        return rot, def
    end
    local function getAssets(folderName)
        local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
        local weapons = assets and assets:FindFirstChild("Weapons")
        local folder = weapons and weapons:FindFirstChild(folderName)
        if not folder then
            return nil, nil, "нет папки Assets/Weapons/" .. folderName
        end
        local template = folder:FindFirstChild("Camera") or folder:FindFirstChild("Model Camera")
        if not template then
            for _, child in ipairs(folder:GetChildren()) do
                if child:IsA("Model") and child:FindFirstChild("Weapon")
                    and child:FindFirstChild("ViewmodelLight", true) then
                    template = child
                    break
                end
            end
        end
        if not template then
            return nil, nil, "нет модели Camera в " .. folderName
        end
        local animRoot = assets:FindFirstChild("WeaponAnimations")
        local animSet = animRoot and animRoot:FindFirstChild(folderName)
        return template, animSet and (animSet:FindFirstChild("CameraAnimations") or animSet), nil
    end
    local function cleanPart(part)
        pcall(function()
            part.CanCollide = false
            part.CanTouch = false
            part.CanQuery = false
            part.CastShadow = false
            part.Massless = true
            part.Anchored = false
        end)
    end
    local function stripExternalJoints(root)
        local function inside(part)
            return part == nil or part == root or part:IsDescendantOf(root)
        end
        for _, joint in ipairs(root:GetDescendants()) do
            if joint:IsA("JointInstance") or joint:IsA("WeldConstraint") then
                if not (inside(joint.Part0) and inside(joint.Part1)) then
                    joint:Destroy()
                end
            end
        end
    end
    local function loadTracks(animator, animFolder)
        local tracks, idle = {}, nil
        if animFolder then
            for _, animation in ipairs(animFolder:GetChildren()) do
                if animation:IsA("Animation") then
                    local ok, track = pcall(animator.LoadAnimation, animator, animation)
                    if ok and track then
                        local entry = { name = animation.Name, norm = norm(animation.Name), track = track }
                        tracks[#tracks + 1] = entry
                        if entry.norm == "idle" then
                            idle = entry
                            track.Looped = true
                            track.Priority = Enum.AnimationPriority.Idle
                        else
                            track.Priority = Enum.AnimationPriority.Action
                        end
                    end
                end
            end
        end
        return tracks, idle
    end
    local function getAnimator(root)
        local animator = root:FindFirstChildWhichIsA("Animator", true)
        if animator then
            return animator
        end
        local controller = root:FindFirstChildWhichIsA("AnimationController", true)
        if not controller then
            controller = Instance.new("AnimationController")
            controller.Parent = root
        end
        animator = Instance.new("Animator")
        animator.Parent = controller
        return animator
    end
    local function buildAnimator(vm, animFolder)
        local animator = getAnimator(vm)
        local tracks, idle = loadTracks(animator, animFolder)
        return animator, tracks, idle
    end
    local function graftArms(orig, vm)
        local count = 0
        for _, side in ipairs({ "Left Arm", "Right Arm" }) do
            local oldArm = orig:FindFirstChild(side, true)
            local newArm = vm:FindFirstChild(side, true)
            if oldArm and newArm and oldArm:IsA("BasePart") and newArm:IsA("BasePart") then
                local sources = {}
                for _, child in ipairs(oldArm:GetChildren()) do
                    if child:IsA("BasePart") and child.Name ~= "ViewmodelLight" then
                        sources[#sources + 1] = child
                    end
                end
                if #sources > 0 then
                    for _, child in ipairs(newArm:GetChildren()) do
                        if child:IsA("BasePart") and (child.Name == "Glove" or child.Name == "Sleeve") then
                            child:Destroy()
                        end
                    end
                end
                for _, source in ipairs(sources) do
                    local ok = pcall(function()
                        local clone = source:Clone()
                        stripExternalJoints(clone)
                        cleanPart(clone)
                        for _, part in ipairs(clone:GetDescendants()) do
                            if part:IsA("BasePart") then
                                cleanPart(part)
                            end
                        end
                        local joint = Instance.new("Motor6D")
                        joint.Name = "FLSkinGraft"
                        joint.Part0 = newArm
                        joint.Part1 = clone
                        joint.C0 = oldArm.CFrame:Inverse() * source.CFrame
                        clone.Parent = newArm
                        joint.Parent = newArm
                    end)
                    if ok then
                        count = count + 1
                    end
                end
            end
        end
        return count
    end
    local function attachDefaultGloves(vm)
        local count = 0
        pcall(function()
            local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
            local weapons = assets and assets:FindFirstChild("Weapons")
            if not weapons then
                return
            end
            local char = getPlayerCharacter(LocalPlayer)
            local isT = char and char.Parent and char.Parent.Name == "Terrorists"
            local gloves = weapons:FindFirstChild(isT and "T Glove" or "CT Glove")
            local sleevesRoot = assets:FindFirstChild("Sleeves")
            local sleeves = not isT and sleevesRoot and sleevesRoot:FindFirstChild("IDF")
            for _, side in ipairs({ "Left Arm", "Right Arm" }) do
                local arm = vm:FindFirstChild(side, true)
                local function attach(src, name, offset)
                    local part = src and src:FindFirstChild(side)
                    if not (arm and arm:IsA("BasePart") and part and part:IsA("BasePart")) then
                        return
                    end
                    local clone = part:Clone()
                    cleanPart(clone)
                    clone.Name = name
                    clone.Parent = arm
                    local joint = Instance.new("Motor6D")
                    joint.Part0, joint.Part1 = arm, clone
                    joint.C0 = offset
                    joint.Parent = arm
                    count = count + 1
                end
                attach(sleeves, "Sleeve", CFrame.new(0, 0, 0.5))
                attach(gloves, "Glove", CFrame.new(0, 0, -1.5))
            end
        end)
        return count
    end
    local function collectHide(orig, hideArms)
        local leftArm = orig:FindFirstChild("Left Arm", true)
        local rightArm = orig:FindFirstChild("Right Arm", true)
        for _, item in ipairs(orig:GetDescendants()) do
            local belongsToArms = (leftArm and (item == leftArm or item:IsDescendantOf(leftArm)))
                or (rightArm and (item == rightArm or item:IsDescendantOf(rightArm)))
            if (hideArms or not belongsToArms) and not S.hiddenSet[item] then
                if item:IsA("BasePart") then
                    S.hiddenSet[item] = true
                    S.hiddenN = S.hiddenN + 1
                    S.hidden[S.hiddenN] = { inst = item, value = item.LocalTransparencyModifier, kind = "part" }
                    item.LocalTransparencyModifier = 1
                elseif item:IsA("Decal") or item:IsA("Texture") then
                    S.hiddenSet[item] = true
                    S.hiddenN = S.hiddenN + 1
                    S.hidden[S.hiddenN] = { inst = item, value = item.Transparency, kind = "decal" }
                    item.Transparency = 1
                elseif item:IsA("Highlight") then
                    S.hiddenSet[item] = true
                    S.hiddenN = S.hiddenN + 1
                    S.hidden[S.hiddenN] = { inst = item, value = item.Enabled, kind = "highlight" }
                    item.Enabled = false
                end
            end
        end
    end
    local function restoreHidden()
        for i = 1, S.hiddenN do
            local item = S.hidden[i]
            if item.inst.Parent then
                pcall(function()
                    if item.kind == "part" then
                        item.inst.LocalTransparencyModifier = item.value
                    elseif item.kind == "highlight" then
                        item.inst.Enabled = item.value
                    else
                        item.inst.Transparency = item.value
                    end
                end)
            end
        end
        S.hidden, S.hiddenSet, S.hiddenN = {}, {}, 0
    end
    local function findTrack(key)
        for _, entry in ipairs(S.tracks) do
            if entry.norm == key then
                return entry
            end
        end
    end
    local function stopActions()
        for _, entry in ipairs(S.tracks) do
            if entry ~= S.idle and entry.track.IsPlaying then
                pcall(entry.track.Stop, entry.track, 0.1)
            end
        end
    end
    local function trackLength(track)
        local ok, length = pcall(function() return track.Length end)
        length = ok and tonumber(length) or nil
        if length and length > 0 then
            return length
        end
        return 0
    end
    local function speedFit(entry, origTrack)
        local skinLen = trackLength(entry.track)
        local origLen = trackLength(origTrack)
        if skinLen <= 0 or origLen <= 0 or skinLen <= origLen then
            return nil
        end
        local origSpeed = tonumber(origTrack.Speed) or 1
        if origSpeed <= 0 then origSpeed = 1 end
        return (skinLen / origLen) * origSpeed
    end
    local function playAction(entry, origTrack)
        stopActions()
        local mode = tonumber(CONFIG.skin_anim_mode) or 2
        local speed = (origTrack and mode == 2) and speedFit(entry, origTrack) or nil
        pcall(function()
            if speed then
                entry.track:Play(0.1, 1, speed)
                local origTime = tonumber(origTrack.TimePosition) or 0
                local skinLen = trackLength(entry.track)
                local origLen = trackLength(origTrack)
                if origTime > 0 and skinLen > 0 and origLen > 0 then
                    entry.track.TimePosition = math.clamp(origTime * (skinLen / origLen), 0, skinLen)
                end
            else
                entry.track:Play(0.1)
            end
        end)
    end
    local function ensureMirror(origTrack)
        if not S.animator or not origTrack then return nil end
        local anim = origTrack.Animation
        if not anim then return nil end
        local id = anim.AnimationId
        local entry = S.mirrorById[id]
        if not entry then
            local ok, track = pcall(S.animator.LoadAnimation, S.animator, anim)
            if not ok or not track then return nil end
            entry = { track = track, name = anim.Name or "anim", id = id, src = nil }
            S.mirrorById[id] = entry
            S.mirrorList[#S.mirrorList + 1] = entry
        end
        pcall(function()
            entry.track.Looped = origTrack.Looped
            entry.track.Priority = origTrack.Priority
        end)
        entry.src = origTrack
        return entry
    end
    local function replayMirror(entry, origTrack)
        if not entry then return end
        pcall(function()
            local track = entry.track
            local speed = tonumber(origTrack.Speed) or 1
            if track.IsPlaying then track:Stop(0) end
            track:Play(0, 1, speed)
            if origTrack.TimePosition and origTrack.TimePosition > 0 then
                track.TimePosition = origTrack.TimePosition
            end
        end)
    end
    local function onOrigAnimation(origTrack)
        if not S.mirrorMode or not S.vm then return end
        local entry = ensureMirror(origTrack)
        if entry then
            replayMirror(entry, origTrack)
        end
    end
    local function startMirror()
        S.mirrorMode = true
        S.mirrorById, S.mirrorList = {}, {}
        if S.origAnimator then
            local ok, conn = pcall(function()
                return S.origAnimator.AnimationPlayed:Connect(onOrigAnimation)
            end)
            if ok and conn then S.mirrorConn = conn end
            local okPlaying, playing = pcall(S.origAnimator.GetPlayingAnimationTracks, S.origAnimator)
            if okPlaying and playing then
                for _, track in ipairs(playing) do
                    onOrigAnimation(track)
                end
            end
        end
    end
    local function stopMirror()
        if S.mirrorConn then
            pcall(function() S.mirrorConn:Disconnect() end)
            S.mirrorConn = nil
        end
        for _, entry in ipairs(S.mirrorList) do
            pcall(entry.track.Stop, entry.track, 0)
        end
        S.mirrorMode = false
        S.mirrorById, S.mirrorList = {}, {}
    end
    local function syncMirror()
        for _, entry in ipairs(S.mirrorList) do
            local src = entry.src
            if src then
                pcall(function()
                    local track = entry.track
                    local speed = tonumber(src.Speed) or 1
                    if src.IsPlaying then
                        track.Speed = speed
                        if not track.IsPlaying then
                            track:Play(0, 1, speed)
                        end
                        if math.abs(track.TimePosition - src.TimePosition) > 0.15 then
                            track.TimePosition = src.TimePosition
                        end
                    elseif track.IsPlaying then
                        track:Stop(0.05)
                    end
                end)
            end
        end
    end
    local function onInput(input, processed)
        if processed or not S.vm or S.mirrorMode or (S.origAnimator and S.syncMatched) then
            return
        end
        local behavior = UserInputService.MouseBehavior
        if behavior ~= Enum.MouseBehavior.LockCenter and behavior ~= Enum.MouseBehavior.LockCurrentPosition then
            return
        end
        local now = os.clock()
        if input.UserInputType == Enum.UserInputType.MouseButton1 and now - S.lastAttack >= 1 then
            local pool = {}
            for _, key in ipairs({ "heavyswing", "swing1", "swing2" }) do
                local entry = findTrack(key)
                if entry then pool[#pool + 1] = entry end
            end
            if #pool > 0 then
                S.lastAttack = now
                playAction(pool[math.random(1, #pool)])
            end
        elseif input.KeyCode == Enum.KeyCode.F then
            local entry = findTrack("inspect")
            if entry then playAction(entry) end
        end
    end
    local function syncAnimations()
        if S.mirrorMode then
            syncMirror()
            return
        end
        S.syncMatched = false
        if S.origAnimator and S.origAnimator.Parent then
            local ok, playing = pcall(S.origAnimator.GetPlayingAnimationTracks, S.origAnimator)
            if ok and playing then
                local want = {}
                for _, original in ipairs(playing) do
                    local key = norm(original.Name)
                    if key == "" or key == "animation" then
                        local okName, animationName = pcall(function()
                            return original.Animation.Name
                        end)
                        if okName then
                            key = norm(animationName)
                        end
                    end
                    if key ~= "" and key ~= "idle" then
                        local partial
                        for _, entry in ipairs(S.tracks) do
                            if entry ~= S.idle then
                                if entry.norm == key then
                                    partial = entry
                                    break
                                elseif not partial and (string.find(key, entry.norm, 1, true)
                                    or string.find(entry.norm, key, 1, true)) then
                                    partial = entry
                                end
                            end
                        end
                        if partial then want[partial] = original end
                    end
                end
                local mode = tonumber(CONFIG.skin_anim_mode) or 2
                for _, entry in ipairs(S.tracks) do
                    if entry ~= S.idle then
                        local source = want[entry]
                        if source then
                            S.syncMatched = true
                            local srcTime = tonumber(source.TimePosition) or 0
                            if S.seen[entry] ~= source then
                                S.seen[entry] = source
                                entry.srcTime = srcTime
                                playAction(entry, source)
                            elseif srcTime + 0.05 < (entry.srcTime or 0) then
                                entry.srcTime = srcTime
                                playAction(entry, source)
                            else
                                entry.srcTime = srcTime
                                if mode == 2 then
                                    local speed = speedFit(entry, source)
                                    if speed then
                                        pcall(function() entry.track.Speed = speed end)
                                    end
                                end
                            end
                        elseif S.seen[entry] then
                            S.seen[entry] = nil
                            entry.srcTime = nil
                            if mode ~= 1 and entry.track.IsPlaying then
                                pcall(entry.track.Stop, entry.track, 0.1)
                            end
                        end
                    end
                end
            end
        end
        if S.idle then
            local busy = false
            for _, entry in ipairs(S.tracks) do
                if entry ~= S.idle and entry.track.IsPlaying then
                    busy = true
                    break
                end
            end
            if not busy and not S.idle.track.IsPlaying then
                pcall(S.idle.track.Play, S.idle.track, 0.15)
            end
        end
    end
    local customRestoreParts, customDestroyImages
    local function destroyCustom()
        if customRestoreParts then
            customRestoreParts()
        end
        if customDestroyImages then
            customDestroyImages()
        end
        S.customTarget, S.customKey, S.customStatus, S.customFailAt, S.customFailN = nil, nil, "", 0, 0
        S.bakeFailedKey = nil
    end
    local function despawn()
        if S.inputConn then
            S.inputConn:Disconnect()
            S.inputConn = nil
        end
        stopMirror()
        for _, entry in ipairs(S.tracks) do
            pcall(entry.track.Stop, entry.track, 0)
        end
        if S.vm then
            S.vm:Destroy()
        end
        restoreHidden()
        S.vm, S.root, S.orig, S.target, S.preset, S.rootOffset = nil, nil, nil, nil, nil, nil
        S.animator, S.origAnimator, S.tracks, S.idle, S.seen = nil, nil, {}, nil, {}
        S.hideOrigArms = false
        S.syncMatched = false
    end
    local function statsCFrame(model)
        local rot, def = statsOf(model)
        return CFrame.Angles(rot.X, rot.Y, rot.Z) * CFrame.new(def.X, def.Y, def.Z)
    end
    local function place(cam)
        local preset = S.preset or currentPreset()
        if not S.root then return end
        local offset = S.rootOffset or CFrame.identity
        S.root.CFrame = cam.CFrame * statsCFrame(S.vm) * offset
            * CFrame.new(preset.ox or 0, preset.oy or 0, preset.oz or 0)
    end
    local function spawn(orig, preset, cam)
        local template, animFolder, err = getAssets(preset.folder)
        if not template then
            S.why = err
            return false
        end
        local vm = template:Clone()
        if not vm then
            S.why = "не удалось клонировать " .. preset.folder
            return false
        end
        vm.Name = preset.folder
        vm:SetAttribute("FLSkin", true)
        pcall(function() vm:ScaleTo(0.1) end)
        local okPivot, tplPivot = pcall(function() return vm:GetPivot() end)
        if not okPivot or typeof(tplPivot) ~= "CFrame" then
            tplPivot = nil
        end
        graftArms(orig, vm)
        local leftArm = vm:FindFirstChild("Left Arm", true)
        local rightArm = vm:FindFirstChild("Right Arm", true)
        local weapon = vm:FindFirstChild("Weapon")
        for _, item in ipairs(vm:GetDescendants()) do
            if item:IsA("BasePart") then
                cleanPart(item)
                if item.Name == "ViewmodelLight" then
                    item.Transparency = 1
                elseif (leftArm and (item == leftArm or item:IsDescendantOf(leftArm)))
                    or (rightArm and (item == rightArm or item:IsDescendantOf(rightArm))) then
                    item.LocalTransparencyModifier = 0
                elseif not weapon or not item:IsDescendantOf(weapon) then
                    if item.Transparency >= 1 or item.Name == "HumanoidRootPart" then
                        item.LocalTransparencyModifier = 1
                    end
                end
            elseif item:IsA("PointLight") or item:IsA("SpotLight") or item:IsA("SurfaceLight") then
                item.Enabled = false
            end
        end
        local root = vm:FindFirstChild("HumanoidRootPart", true) or vm.PrimaryPart
        if not root or not root:IsA("BasePart") then
            vm:Destroy()
            S.why = "в модели нет PrimaryPart/HumanoidRootPart"
            return false
        end
        local rootOffset = CFrame.identity
        if tplPivot then
            local okOffset, computed = pcall(function() return tplPivot:ToObjectSpace(root.CFrame) end)
            if okOffset and typeof(computed) == "CFrame" then
                rootOffset = computed
            end
        end
        vm.PrimaryPart = root
        root.Anchored = true
        vm.Parent = cam
        local animator, tracks, idle = buildAnimator(vm, animFolder)
        stopMirror()
        S.vm, S.root, S.orig, S.target, S.preset, S.rootOffset = vm, root, orig, preset.folder, preset, rootOffset
        S.animator, S.tracks, S.idle, S.seen = animator, tracks, idle, {}
        S.syncMatched = false
        S.origAnimator = orig:FindFirstChildWhichIsA("Animator", true)
        S.hideOrigArms = leftArm ~= nil and rightArm ~= nil
        collectHide(orig, S.hideOrigArms)
        S.rescanAt = os.clock() + 1
        local equip = findTrack("equip") or findTrack("draw") or findTrack("deploy")
        if equip then
            playAction(equip)
        elseif idle then
            pcall(idle.track.Play, idle.track, 0.1)
        end
        if #tracks == 0 then
            if S.origAnimator then
                startMirror()
            else
                log("не найдены анимации для " .. preset.folder)
            end
        end
        place(cam)
        S.inputConn = UserInputService.InputBegan:Connect(onInput)
        S.why = "ок"
        return true
    end
    local function weaponKindOf(child)
        if child == S.vm or not child:IsA("Model") then return nil end
        if child:GetAttribute("FLSkin") == true then return nil end
        if not child:FindFirstChild("Weapon") then return nil end
        if KNIFE_ORIGINS[child.Name] then return "knife" end
        if GUN_ORIGINS[child.Name] then return "gun" end
        if NOT_GUN[child.Name] then return nil end
        return "gun"
    end
    local function findActiveWeapon(cam)
        for _, child in ipairs(cam:GetChildren()) do
            local kind = weaponKindOf(child)
            if kind then
                return child, kind
            end
        end
    end
    local updateCustom = (function()
        local destroyImage
        local traceLines = {}
        local traceDirty = false
        local traceScheduled = false
        local function flushTrace()
            if not traceDirty then
                return
            end
            traceDirty = false
            if type(writefile) == "function" then
                pcall(writefile, "flskin_trace.txt", table.concat(traceLines, "\n"))
            end
        end
        local function trace(msg)
            local n = #traceLines + 1
            traceLines[n] = string.format("[%.2f] %s", os.clock(), msg)
            if n > 80 then
                table.remove(traceLines, 1)
            end
            traceDirty = true
            if task and task.spawn then
                if not traceScheduled then
                    traceScheduled = true
                    task.spawn(function()
                        if task.wait then
                            task.wait()
                        end
                        traceScheduled = false
                        flushTrace()
                    end)
                end
            else
                flushTrace()
            end
        end
        local function restoreRecord(rec)
            if rec.decals then
                for _, decal in ipairs(rec.decals) do
                    pcall(function()
                        decal:Destroy()
                    end)
                end
            end
            local sa = rec.sa
            if sa and sa.Parent then
                if rec.created then
                    pcall(function()
                        sa:Destroy()
                    end)
                else
                    if rec.hasOrigContent or rec.origContent ~= nil then
                        pcall(function()
                            sa.ColorMapContent = rec.origContent
                        end)
                    end
                    if rec.hasOrigMap or rec.origMap ~= nil then
                        pcall(function()
                            sa.ColorMap = rec.origMap
                        end)
                    end
                    if rec.hasOrigColor or rec.origColor ~= nil then
                        pcall(function()
                            sa.Color = rec.origColor
                        end)
                    end
                end
            end
        end
        local function restoreRecords(records)
            for _, rec in ipairs(records) do
                restoreRecord(rec)
            end
        end
        local function entryReleaseImages(entry)
            local imgs = entry.images
            if not imgs then
                return
            end
            for _, img in pairs(imgs) do
                destroyImage(img)
            end
            entry.images = {}
        end
        local function destroyImages()
            for _, img in ipairs(S.customImages) do
                pcall(function()
                    img:Destroy()
                end)
            end
            S.customImages, S.customContent, S.customImageKey = {}, {}, nil
        end
        local function restoreEntry(entry)
            local records = entry.records
            if records and #records > 0 then
                restoreRecords(records)
            end
            entry.records = {}
        end
        local function restoreAllEntries()
            S.bakeId = (S.bakeId or 0) + 1
            S.bakeBusy = false
            S.bakeJobId = nil
            S.bakeCkey = nil
            local entries = S.customEntries or {}
            local map = S.customEntryMap or {}
            for i = 1, #entries do
                local e = entries[i]
                restoreEntry(e)
                entryReleaseImages(e)
                map[e.model] = nil
            end
            S.customEntries = {}
            S.customEntryMap = {}
            S.customParts = {}
        end
        customRestoreParts = restoreAllEntries
        customDestroyImages = destroyImages
        local function collectParts(target)
            local weapon = target:FindFirstChild("Weapon") or target
            local list, maxVol = {}, 0
            for _, item in ipairs(weapon:GetDescendants()) do
                if item:IsA("MeshPart") and item.Name ~= "ViewmodelLight"
                    and item.Transparency < 1 and item.LocalTransparencyModifier < 1 then
                    local size = item.Size
                    local vol = size.X * size.Y * size.Z
                    if vol > 1e-7 then
                        list[#list + 1] = { part = item, vol = vol }
                        if vol > maxVol then
                            maxVol = vol
                        end
                    end
                end
            end
            table.sort(list, function(a, b)
                return a.vol > b.vol
            end)
            return list, maxVol
        end
        local TEXTURE_DIR = "FLauncherRB_textures"
        local TEXTURE_EXTS = { "", ".png", ".jpg", ".jpeg" }
        local function resolveTextureUrl(name)
            if type(makefolder) == "function" and type(isfolder) == "function" then
                pcall(function()
                    if not isfolder(TEXTURE_DIR) then
                        makefolder(TEXTURE_DIR)
                    end
                end)
            end
            if name == "" then
                return nil, "имя текстуры не задано"
            end
            local id = string.match(name, "^rbxassetid://(%d+)$") or string.match(name, "^(%d+)$")
            if id then
                return "rbxassetid://" .. id
            end
            if string.find(name, "[/\\]") or string.find(name, "%.%.") then
                return nil, "в имени файла нельзя / \\ и .."
            end
            if type(isfile) ~= "function" or type(getcustomasset) ~= "function" then
                return nil, "executor без isfile/getcustomasset"
            end
            for _, ext in ipairs(TEXTURE_EXTS) do
                local path = TEXTURE_DIR .. "/" .. name .. ext
                local okFile, exists = pcall(isfile, path)
                if okFile and exists then
                    local okAsset, url = pcall(getcustomasset, path)
                    if okAsset and type(url) == "string" and url ~= "" then
                        return url
                    end
                    return nil, "getcustomasset: " .. tostring(url)
                end
            end
            return nil, "файл не найден: " .. TEXTURE_DIR .. "/" .. name
        end
        local skinDisk = (function()
            local SKIN_DIR = "skins"
            local SKIN_VERSION = "FLSKIN1"
            local SKIN_VERSION2 = "FLSKIN2"
            local FLAG_CODES = { "uk", "ru", "by", "de", "pl", "fr", "it", "nl" }
            local WEAPON_SLUGS = {
                ["USP-S"] = "usp", ["Glock-18"] = "glock", ["P250"] = "p250",
                ["Five-SeveN"] = "fiveseven", ["Tec-9"] = "tec9", ["Desert Eagle"] = "deagle",
                ["Dual Berettas"] = "dualberettas", ["R8 Revolver"] = "r8",
                ["MAC-10"] = "mac10", ["MP9"] = "mp9", ["P90"] = "p90",
                ["Negev"] = "negev", ["Zeus x27"] = "zeus",
                ["AK-47"] = "ak", ["M4A4"] = "m4a4", ["M4A1-S"] = "m4a1",
                ["Galil AR"] = "galil", ["FAMAS"] = "famas", ["AUG"] = "aug",
                ["SG 553"] = "sg553", ["AWP"] = "awp", ["SSG 08"] = "ssg08",
                ["XM1014"] = "xm1014", ["MAG-7"] = "mag7", ["Nova"] = "nova",
                ["Sawed-Off"] = "sawedoff",
                ["Knife"] = "knife", ["T Knife"] = "tknife", ["CT Knife"] = "ctknife",
                ["Karambit"] = "karambit", ["Butterfly Knife"] = "butterfly",
                ["Stiletto Knife"] = "stiletto", ["Skeleton Knife"] = "skeleton",
                ["Gut Knife"] = "gut", ["Flip Knife"] = "flip", ["Kukri Knife"] = "kukri",
                ["Talon Knife"] = "talon", ["Navaja Knife"] = "navaja",
                ["Nomad Knife"] = "nomad", ["Survival Knife"] = "survival",
                ["M9 Bayonet"] = "m9",
            }
            local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
            local B64_BYTES = table.create(64)
            local DEC = table.create(256)
            for i = 1, 64 do
                local ch = string.byte(B64, i)
                B64_BYTES[i - 1] = ch
                DEC[ch] = i - 1
            end
            local band, rshift = bit32.band, bit32.rshift
            local readU8, readU32 = buffer.readu8, buffer.readu32
            local writeU8, writeU32 = buffer.writeu8, buffer.writeu32
            local bcopy = buffer.copy
            local sbyte = string.byte
            local function b64encode(src)
                local n = buffer.len(src)
                local out = buffer.create(((n + 2) // 3) * 4)
                local b64 = B64_BYTES
                local oi, i = 0, 0
                local full = n - (n % 3)
                while i < full do
                    local v = readU8(src, i) * 65536 + readU8(src, i + 1) * 256 + readU8(src, i + 2)
                    writeU8(out, oi, b64[band(rshift(v, 18), 63)])
                    writeU8(out, oi + 1, b64[band(rshift(v, 12), 63)])
                    writeU8(out, oi + 2, b64[band(rshift(v, 6), 63)])
                    writeU8(out, oi + 3, b64[band(v, 63)])
                    i += 3
                    oi += 4
                end
                local rem = n - full
                if rem == 1 then
                    local v = readU8(src, i) * 65536
                    writeU8(out, oi, b64[band(rshift(v, 18), 63)])
                    writeU8(out, oi + 1, b64[band(rshift(v, 12), 63)])
                    writeU8(out, oi + 2, 61)
                    writeU8(out, oi + 3, 61)
                elseif rem == 2 then
                    local v = readU8(src, i) * 65536 + readU8(src, i + 1) * 256
                    writeU8(out, oi, b64[band(rshift(v, 18), 63)])
                    writeU8(out, oi + 1, b64[band(rshift(v, 12), 63)])
                    writeU8(out, oi + 2, b64[band(rshift(v, 6), 63)])
                    writeU8(out, oi + 3, 61)
                end
                return buffer.tostring(out)
            end
            local function b64decode(s)
                local n = #s
                if n == 0 then
                    return buffer.create(0)
                end
                if n % 4 ~= 0 then
                    return nil, "длина base64"
                end
                local pad = 0
                if sbyte(s, n) == 61 then
                    pad += 1
                    if sbyte(s, n - 1) == 61 then
                        pad += 1
                    end
                end
                local outLen = (n // 4) * 3 - pad
                local out = buffer.create(outLen)
                local map = DEC
                local oi, i = 0, 1
                while i <= n do
                    local c1, c2, c3, c4 = sbyte(s, i), sbyte(s, i + 1), sbyte(s, i + 2), sbyte(s, i + 3)
                    local v1, v2, v3, v4 = map[c1], map[c2], map[c3], map[c4]
                    if not v1 or not v2 or v1 < 0 or v2 < 0 then
                        return nil, "символ base64"
                    end
                    if c3 == 61 then
                        if i + 4 <= n or c4 ~= 61 then
                            return nil, "паддинг base64"
                        end
                    elseif not v3 or v3 < 0 then
                        return nil, "символ base64"
                    end
                    if c4 ~= 61 and (not v4 or v4 < 0) then
                        return nil, "символ base64"
                    end
                    if not v3 or v3 < 0 then v3 = 0 end
                    if not v4 or v4 < 0 then v4 = 0 end
                    local v = v1 * 262144 + v2 * 4096 + v3 * 64 + v4
                    if oi < outLen then
                        writeU8(out, oi, band(rshift(v, 16), 255))
                        oi += 1
                    end
                    if oi < outLen then
                        writeU8(out, oi, band(rshift(v, 8), 255))
                        oi += 1
                    end
                    if oi < outLen then
                        writeU8(out, oi, band(v, 255))
                        oi += 1
                    end
                    i += 4
                end
                if oi ~= outLen then
                    return nil, "размер base64"
                end
                return out
            end
            local function rleEncode(src)
                local bytes = buffer.len(src)
                local pixels = bytes // 4
                local cap = bytes + (pixels + 127) // 128 + 8
                local out = buffer.create(cap)
                local oi = 0
                local function flush(startPixel, count)
                    writeU8(out, oi, count - 1)
                    oi += 1
                    bcopy(out, oi, src, startPixel * 4, count * 4)
                    oi += count * 4
                end
                local i = 0
                local litStart, litCount = 0, 0
                while i < pixels do
                    local v = readU32(src, i * 4)
                    local run = 1
                    while run < 128 and i + run < pixels and readU32(src, (i + run) * 4) == v do
                        run += 1
                    end
                    if run >= 3 then
                        if litCount > 0 then
                            flush(litStart, litCount)
                            litCount = 0
                        end
                        writeU8(out, oi, 127 + run)
                        writeU32(out, oi + 1, v)
                        oi += 5
                        i += run
                    else
                        if litCount == 0 then
                            litStart = i
                        end
                        if litCount + run > 128 then
                            flush(litStart, litCount)
                            litStart = i
                            litCount = run
                        else
                            litCount += run
                        end
                        i += run
                    end
                end
                if litCount > 0 then
                    flush(litStart, litCount)
                end
                if oi == cap then
                    return out
                end
                local trimmed = buffer.create(oi)
                bcopy(trimmed, 0, out, 0, oi)
                return trimmed
            end
            local function rleDecode(src, expected)
                local slen = buffer.len(src)
                local out = buffer.create(expected)
                local si, oi = 0, 0
                while si < slen do
                    local tag = readU8(src, si)
                    si += 1
                    if tag < 128 then
                        local count = (tag + 1) * 4
                        if si + count > slen or oi + count > expected then
                            return nil, "rle literal"
                        end
                        bcopy(out, oi, src, si, count)
                        si += count
                        oi += count
                    else
                        local count = tag - 127
                        if si + 4 > slen or oi + count * 4 > expected then
                            return nil, "rle repeat"
                        end
                        local v = readU32(src, si)
                        si += 4
                        for _ = 1, count do
                            writeU32(out, oi, v)
                            oi += 4
                        end
                    end
                end
                if oi ~= expected then
                    return nil, "rle size"
                end
                return out
            end
            local function ensure()
                if type(isfolder) ~= "function" or type(makefolder) ~= "function" then
                    return
                end
                local ok, exists = pcall(isfolder, SKIN_DIR)
                if not ok or not exists then
                    pcall(makefolder, SKIN_DIR)
                end
            end
            local function slug(weaponName)
                local known = WEAPON_SLUGS[weaponName]
                if known then
                    return known
                end
                local s = string.lower(tostring(weaponName or "")):gsub("[^%w]+", "_")
                s = string.gsub(s, "^_+", "")
                s = string.gsub(s, "_+$", "")
                if s == "" then
                    s = "weapon"
                end
                return s
            end
            local function flagCode(index)
                return FLAG_CODES[index] or ("f" .. tostring(index))
            end
            local function filePath(cid)
                return SKIN_DIR .. "/" .. cid .. ".txt"
            end
            local function exists(cid)
                if type(isfile) ~= "function" then
                    return false
                end
                local ok, yes = pcall(isfile, filePath(cid))
                return ok and yes == true
            end
            local function load(cid, weaponName, expectedFlag, neededMaps)
                if type(readfile) ~= "function" then
                    return nil, "readfile нет"
                end
                local okRead, text = pcall(readfile, filePath(cid))
                if not okRead or type(text) ~= "string" or text == "" then
                    return nil, "файл не прочитан"
                end
                local pos, len = 1, #text
                local function nextLine()
                    if pos > len then
                        return nil
                    end
                    local nl = string.find(text, "\n", pos, true)
                    local line
                    if nl then
                        line = string.sub(text, pos, nl - 1)
                        pos = nl + 1
                    else
                        line = string.sub(text, pos)
                        pos = len + 1
                    end
                    if string.sub(line, -1) == "\r" then
                        line = string.sub(line, 1, -2)
                    end
                    return line
                end
                local version = nextLine()
                local isOld = version == SKIN_VERSION
                if not isOld and version ~= SKIN_VERSION2 then
                    return nil, "не тот формат"
                end
                local gotWeapon, gotFlag
                local atlases = {}
                while true do
                    local line = nextLine()
                    if not line then
                        break
                    end
                    if string.sub(line, 1, 7) == "weapon=" then
                        gotWeapon = string.sub(line, 8)
                    elseif string.sub(line, 1, 5) == "flag=" then
                        gotFlag = string.sub(line, 6)
                    elseif string.sub(line, 1, 6) == "atlas=" then
                        local map = string.sub(line, 7)
                        local sizeLine = nextLine()
                        local w, h
                        if sizeLine and string.sub(sizeLine, 1, 5) == "size=" then
                            local ws, hs = string.match(sizeLine, "^size=(%d+)x(%d+)%s*$")
                            w, h = tonumber(ws), tonumber(hs)
                        end
                        if not w or not h or w < 1 or h < 1 or w > 4096 or h > 4096 then
                            return nil, "неверный размер атласа"
                        end
                        if isOld then
                            local dataLine = nextLine()
                            if not dataLine or string.sub(dataLine, 1, 5) ~= "data=" then
                                return nil, "битая запись атласа"
                            end
                            if not neededMaps or neededMaps[map] then
                                atlases[#atlases + 1] = {
                                    map = map, w = w, h = h, b64 = string.sub(dataLine, 6),
                                }
                            end
                        else
                            local packedLine = nextLine()
                            local packedN
                            if packedLine then
                                local ps = string.match(packedLine, "^packed=(%d+)%s*$")
                                packedN = tonumber(ps)
                            end
                            if not packedN or packedN < 0 or packedN > 64 * 1024 * 1024 then
                                return nil, "битая запись атласа"
                            end
                            if string.sub(text, pos, pos + 4) ~= "data=" then
                                return nil, "битая запись атласа"
                            end
                            local rawStart = pos + 5
                            if rawStart + packedN - 1 > len then
                                return nil, "обрезанный атлас"
                            end
                            if not neededMaps or neededMaps[map] then
                                atlases[#atlases + 1] = {
                                    map = map, w = w, h = h,
                                    rle = string.sub(text, rawStart, rawStart + packedN - 1),
                                }
                            end
                            pos = rawStart + packedN
                            if string.sub(text, pos, pos) == "\r" then
                                pos = pos + 1
                            end
                            if string.sub(text, pos, pos) == "\n" then
                                pos = pos + 1
                            end
                        end
                    end
                end
                if gotWeapon ~= weaponName or gotFlag ~= expectedFlag then
                    return nil, "скин для другого оружия/флага"
                end
                if #atlases == 0 then
                    return nil, "нет нужных атласов"
                end
                return { weapon = gotWeapon, flag = gotFlag, atlases = atlases, old = isOld }
            end
            local function decode(b64, w, h)
                local packed, err = b64decode(b64)
                if not packed then
                    return nil, err
                end
                local out, derr = rleDecode(packed, w * h * 4)
                if not out then
                    return nil, derr
                end
                return out, nil, packed
            end
            local function decodeRle(rle, w, h)
                if type(rle) ~= "string" or rle == "" then
                    return nil, "пустые данные"
                end
                return rleDecode(buffer.fromstring(rle), w * h * 4)
            end
            local function save(cid, weaponName, flag, atlases)
                if type(writefile) ~= "function" then
                    return false, "writefile нет"
                end
                ensure()
                local out = { SKIN_VERSION2, "weapon=" .. weaponName, "flag=" .. flag }
                local packedList = {}
                for i, a in ipairs(atlases) do
                    local packed = a.packed or rleEncode(a.data)
                    packedList[i] = packed
                    local raw = buffer.tostring(packed)
                    out[#out + 1] = "atlas=" .. a.map
                    out[#out + 1] = "size=" .. a.w .. "x" .. a.h
                    out[#out + 1] = "packed=" .. #raw
                    out[#out + 1] = "data=" .. raw
                end
                local content = table.concat(out, "\n") .. "\n"
                local ok, err = pcall(writefile, filePath(cid), content)
                if not ok then
                    return false, err
                end
                if type(readfile) == "function" then
                    local okBack, back = pcall(readfile, filePath(cid))
                    if okBack and back ~= content then
                        local alt = { SKIN_VERSION, "weapon=" .. weaponName, "flag=" .. flag }
                        for i, a in ipairs(atlases) do
                            alt[#alt + 1] = "atlas=" .. a.map
                            alt[#alt + 1] = "size=" .. a.w .. "x" .. a.h
                            alt[#alt + 1] = "data=" .. b64encode(packedList[i])
                        end
                        local okAlt, errAlt = pcall(writefile, filePath(cid), table.concat(alt, "\n") .. "\n")
                        if not okAlt then
                            return false, errAlt
                        end
                    end
                end
                return true
            end
            ensure()
            return {
                ensure = ensure,
                exists = exists,
                load = load,
                decode = decode,
                decodeRle = decodeRle,
                save = save,
                flagCode = flagCode,
                id = function(weaponName, flagIndex)
                    return slug(weaponName) .. "_" .. flagCode(flagIndex)
                end,
            }
        end)()
        local preloadedUrls = {}
        local function preloadAsset(url)
            if type(url) ~= "string" or url == "" or preloadedUrls[url] then
                return
            end
            preloadedUrls[url] = true
            task.spawn(function()
                pcall(function()
                    game:GetService("ContentProvider"):PreloadAsync({ url })
                end)
            end)
        end
        local function applyTexture(parts, maxVol, name, entry)
            local baseUrl, baseErr = resolveTextureUrl(name)
            if baseUrl then
                preloadAsset(baseUrl)
            end
            local threshold = maxVol * 0.2
            local primaryCount = 0
            local applied, perPart, lastErr, records = 0, 0, baseErr, {}
            local urlCache = {}
            for _, entry in ipairs(parts) do
                local part = entry.part
                local isPrimary = false
                if entry.vol >= threshold and primaryCount < 4 then
                    primaryCount = primaryCount + 1
                    isPrimary = true
                end
                local url = nil
                if name ~= "" then
                    local keys = { tostring(part.Name) }
                    local saOrig = part:FindFirstChildOfClass("SurfaceAppearance")
                    if saOrig then
                        local okMap, mapValue = pcall(function()
                            return saOrig.ColorMap
                        end)
                        local atlasId = okMap and string.match(tostring(mapValue), "(%d+)%s*$")
                        if atlasId then
                            keys[#keys + 1] = atlasId
                        end
                    end
                    for _, k in ipairs(keys) do
                        if urlCache[k] == nil then
                            urlCache[k] = resolveTextureUrl(name .. "_" .. k) or false
                        end
                        if urlCache[k] then
                            url = urlCache[k]
                            break
                        end
                    end
                    if url then
                        perPart = perPart + 1
                    end
                end
                if not url and isPrimary then
                    url = baseUrl
                end
                if url then
                    preloadAsset(url)
                    local cache = S.customContent
                    if not cache then
                        cache = {}
                        S.customContent = cache
                    end
                    local content = cache[url]
                    if content == nil then
                        local okContent, created = pcall(function()
                            return Content.fromUri(url)
                        end)
                        if okContent and created ~= nil then
                            content = created
                            cache[url] = content
                        end
                    end
                    local sa = part:FindFirstChildOfClass("SurfaceAppearance")
                    local created = false
                    if not sa then
                        local newOk, newSa = pcall(function()
                            local inst = Instance.new("SurfaceAppearance")
                            inst.Parent = part
                            return inst
                        end)
                        if newOk and newSa then
                            sa = newSa
                            created = true
                        end
                    end
                    if sa then
                        local rec = { part = part, sa = sa, created = created }
                        if not created then
                            local okMap, map = pcall(function()
                                return sa.ColorMap
                            end)
                            if okMap then
                                rec.origMap = map
                                rec.hasOrigMap = true
                            end
                            local okOld, old = pcall(function()
                                return sa.ColorMapContent
                            end)
                            if okOld then
                                rec.origContent = old
                                rec.hasOrigContent = true
                            end
                            local okColor, color = pcall(function()
                                return sa.Color
                            end)
                            if okColor then
                                rec.origColor = color
                                rec.hasOrigColor = true
                            end
                        end
                        local setOk, setErr = pcall(function()
                            sa.Color = Color3.new(1, 1, 1)
                            if content then
                                sa.ColorMapContent = content
                            else
                                sa.ColorMap = url
                            end
                        end)
                        if setOk then
                            if content then
                                rec.appliedContent = content
                                local okAM, am = pcall(function()
                                    return sa.ColorMap
                                end)
                                if okAM then
                                    rec.appliedMap = am
                                    rec.hasAppliedMap = true
                                end
                                recordContentSig(rec, sa)
                            else
                                rec.appliedUrl = url
                            end
                            records[#records + 1] = rec
                            applied = applied + 1
                        else
                            lastErr = setErr
                            if created then
                                pcall(function()
                                    sa:Destroy()
                                end)
                            else
                                pcall(function()
                                    if rec.hasOrigContent or rec.origContent ~= nil then
                                        sa.ColorMapContent = rec.origContent
                                    end
                                    if rec.hasOrigMap or rec.origMap ~= nil then
                                        sa.ColorMap = rec.origMap
                                    end
                                    if rec.hasOrigColor or rec.origColor ~= nil then
                                        sa.Color = rec.origColor
                                    end
                                end)
                            end
                        end
                    else
                        lastErr = lastErr or "нет SurfaceAppearance"
                    end
                end
            end
            if applied > 0 then
                entry.records = records
                entry.images = {}
                entry.done = true
                entry.verifyUntil = os.clock() + 0.3
                entry.pending = false
                S.customFailAt = 0
                S.customStatus = "image " .. applied .. "/" .. #parts .. " (по деталям: " .. perPart .. ") " .. name
                log("custom: " .. S.customStatus)
            else
                restoreRecords(records)
                entry.records = {}
                entry.done = false
                entry.pending = false
                local message = "ошибка: " .. tostring(lastErr or "ColorMap")
                if S.customStatus ~= message then
                    S.customStatus = message
                    log("custom: " .. message)
                end
            end
        end
        local BAKE_FLIP_V = false
        local BAKE_PAD = 1.5
        local BAKE_SLICE = 0.01
        local BAKE_CACHE_MAX = 8
        local BAKE_MESH_CACHE_MAX = 80
        local BAKE_FLAGS = {
            { vertical = false, { 0, 87, 183, 1 }, { 255, 215, 0, 1 } },
            { vertical = false, { 255, 255, 255, 1 }, { 0, 57, 166, 1 }, { 213, 43, 30, 1 } },
            { vertical = false, { 200, 49, 62, 2 }, { 0, 135, 62, 1 } },
            { vertical = false, { 20, 20, 20, 1 }, { 221, 0, 0, 1 }, { 255, 206, 0, 1 } },
            { vertical = false, { 255, 255, 255, 1 }, { 220, 20, 60, 1 } },
            { vertical = true, { 0, 85, 164, 1 }, { 255, 255, 255, 1 }, { 239, 65, 53, 1 } },
            { vertical = true, { 0, 146, 70, 1 }, { 255, 255, 255, 1 }, { 206, 43, 55, 1 } },
            { vertical = false, { 174, 28, 40, 1 }, { 255, 255, 255, 1 }, { 33, 70, 139, 1 } },
        }
        local function prepareFlag(flag)
            local n = #flag
            local total = 0
            for i = 1, n do
                total = total + (flag[i][4] or 1)
            end
            local w1 = flag[1][4] or 1
            local thr1 = w1 / total
            local thr2 = 1.0001
            local c3 = flag[2]
            if n >= 3 then
                thr2 = (w1 + (flag[2][4] or 1)) / total
                c3 = flag[3]
            end
            c3 = c3 or flag[2]
            local rshift = bit32.rshift
            local function palette(c)
                local cr, cg, cb = c[1], c[2], c[3]
                local out = table.create(256)
                for lum = 0, 255 do
                    local kf = 209 + rshift(lum * 47 + 128, 8)
                    local rr = rshift(cr * kf + 128, 8)
                    local gg = rshift(cg * kf + 128, 8)
                    local bb = rshift(cb * kf + 128, 8)
                    out[lum] = rr + gg * 256 + bb * 65536 + 4278190080
                end
                return out
            end
            return {
                vertical = flag.vertical,
                thr1 = thr1, thr2 = thr2,
                pal1 = palette(flag[1]),
                pal2 = palette(flag[2]),
                pal3 = palette(c3),
            }
        end
        local readU32, writeU32 = buffer.readu32, buffer.writeu32
        local bitBand, bitRshift = bit32.band, bit32.rshift
        local function rasterFlagTriangle(ax, ay, bx, by, cx, cy, width, height, pad,
            src, dst, s0, s1, s2, spec, shouldAbort)
            local denom = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            local absDenom = math.abs(denom)
            if absDenom < 1e-9 then
                return false
            end
            local a0, b0 = (by - cy) / denom, (cx - bx) / denom
            local c0 = -(a0 * cx + b0 * cy)
            local a1, b1 = (cy - ay) / denom, (ax - cx) / denom
            local c1 = -(a1 * cx + b1 * cy)
            local a2, b2, c2 = -a0 - a1, -b0 - b1, 1 - c0 - c1
            local e0 = math.sqrt((bx - cx) ^ 2 + (by - cy) ^ 2)
            local e1 = math.sqrt((cx - ax) ^ 2 + (cy - ay) ^ 2)
            local e2 = math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
            local eps0, eps1, eps2 = pad * e0 / absDenom, pad * e1 / absDenom, pad * e2 / absDenom
            local minX = math.max(0, math.floor(math.min(ax, bx, cx) - pad))
            local maxX = math.min(width - 1, math.ceil(math.max(ax, bx, cx) + pad))
            local minY = math.max(0, math.floor(math.min(ay, by, cy) - pad))
            local maxY = math.min(height - 1, math.ceil(math.max(ay, by, cy) + pad))
            local thr1, thr2 = spec.thr1, spec.thr2
            local pal1, pal2, pal3 = spec.pal1, spec.pal2, spec.pal3
            local ds0, ds1 = s0 - s2, s1 - s2
            local rowCount = 0
            for py = minY, maxY do
                local y = py + 0.5
                local p0, p1, p2 = b0 * y + c0, b1 * y + c1, b2 * y + c2
                local xlo, xhi = -math.huge, math.huge
                local empty = false
                if math.abs(a0) < 1e-12 then
                    if p0 < -eps0 then empty = true end
                else
                    local bound = (-eps0 - p0) / a0
                    if a0 > 0 then xlo = math.max(xlo, bound) else xhi = math.min(xhi, bound) end
                end
                if math.abs(a1) < 1e-12 then
                    if p1 < -eps1 then empty = true end
                else
                    local bound = (-eps1 - p1) / a1
                    if a1 > 0 then xlo = math.max(xlo, bound) else xhi = math.min(xhi, bound) end
                end
                if math.abs(a2) < 1e-12 then
                    if p2 < -eps2 then empty = true end
                else
                    local bound = (-eps2 - p2) / a2
                    if a2 > 0 then xlo = math.max(xlo, bound) else xhi = math.min(xhi, bound) end
                end
                if not empty then
                    local pxMin = math.max(minX, math.ceil(xlo - 0.5))
                    local pxMax = math.min(maxX, math.floor(xhi - 0.5))
                    if pxMin <= pxMax then
                        local x = pxMin + 0.5
                        local w0 = a0 * x + p0
                        local w1 = a1 * x + p1
                        local w2 = a2 * x + p2
                        local off = (py * width + pxMin) * 4
                        for _ = pxMin, pxMax do
                            local t
                            if w0 >= 0 and w1 >= 0 and w2 >= 0 then
                                t = s2 + ds0 * w0 + ds1 * w1
                            else
                                local cw0 = w0 > 0 and w0 or 0
                                local cw1 = w1 > 0 and w1 or 0
                                local cw2 = w2 > 0 and w2 or 0
                                local sum = cw0 + cw1 + cw2
                                if sum > 0 then
                                    t = (s0 * cw0 + s1 * cw1 + s2 * cw2) / sum
                                end
                            end
                            if t then
                                if t < 0 then
                                    t = 0
                                elseif t > 0.9999 then
                                    t = 0.9999
                                end
                                local orig = readU32(src, off)
                                local lum = bitRshift(bitBand(orig, 255) * 77
                                    + bitBand(bitRshift(orig, 8), 255) * 150
                                    + bitBand(bitRshift(orig, 16), 255) * 29, 8)
                                local pal
                                if t < thr1 then
                                    pal = pal1
                                elseif t < thr2 then
                                    pal = pal2
                                else
                                    pal = pal3
                                end
                                writeU32(dst, off, pal[lum])
                            end
                            w0 = w0 + a0
                            w1 = w1 + a1
                            w2 = w2 + a2
                            off = off + 4
                        end
                    end
                end
                rowCount = rowCount + 1
                if bitBand(rowCount, 31) == 0 and shouldAbort() then
                    return true
                end
            end
            return false
        end
        local function unpack3(a, b, c)
            if type(a) == "table" then
                return a[1], a[2], a[3]
            end
            return a, b, c
        end
        local function loadMeshData(service, meshUri, hook)
            local okMesh, mesh = pcall(function()
                return service:CreateEditableMeshAsync(Content.fromUri(meshUri))
            end)
            if not okMesh or not mesh then
                return nil, "EditableMesh: " .. tostring(mesh)
            end
            local function pick(names, ...)
                local args = table.pack(...)
                local lastErr = "нет метода"
                for _, name in ipairs(names) do
                    local ok, res = pcall(function()
                        return mesh[name](mesh, table.unpack(args, 1, args.n))
                    end)
                    if ok then
                        return name
                    end
                    lastErr = name .. ": " .. tostring(res)
                end
                error(lastErr, 0)
            end
            local okData, data = pcall(function()
                local trisName = pick({ "GetTriangles", "GetFaces" })
                local tris = mesh[trisName](mesh)
                if type(tris) ~= "table" or #tris == 0 then
                    error("в меше нет треугольников", 0)
                end
                local vName = pick({ "GetTriangleVertices", "GetFaceVertices" }, tris[1])
                local uName = pick({ "GetTriangleUVs", "GetFaceUVs" }, tris[1])
                local getV, getU, getPos, getUV = mesh[vName], mesh[uName], mesh.GetPosition, mesh.GetUV
                local posCache, uvCache, list = {}, {}, {}
                local function pos(id)
                    local p = posCache[id]
                    if not p then
                        local v = getPos(mesh, id)
                        p = { v.X, v.Y, v.Z }
                        posCache[id] = p
                    end
                    return p
                end
                local function uv(id)
                    local p = uvCache[id]
                    if not p then
                        local v = getUV(mesh, id)
                        p = { v.X, v.Y }
                        uvCache[id] = p
                    end
                    return p
                end
                for i, t in ipairs(tris) do
                    local v0, v1, v2 = unpack3(getV(mesh, t))
                    local u0, u1, u2 = unpack3(getU(mesh, t))
                    list[i] = { pos(v0), pos(v1), pos(v2), uv(u0), uv(u1), uv(u2) }
                    if hook and i % 256 == 0 then
                        hook()
                    end
                end
                local mn = { math.huge, math.huge, math.huge }
                local mx = { -math.huge, -math.huge, -math.huge }
                for _, p in pairs(posCache) do
                    for k = 1, 3 do
                        if p[k] < mn[k] then
                            mn[k] = p[k]
                        end
                        if p[k] > mx[k] then
                            mx[k] = p[k]
                        end
                    end
                end
                return { tris = list, min = mn, max = mx }
            end)
            pcall(function()
                mesh:Destroy()
            end)
            if not okData then
                return nil, tostring(data)
            end
            return data
        end
        local function toCameraSpace(part, data, camCF)
            local mn, mx = data.min, data.max
            local size = part.Size
            local ex, ey, ez = mx[1] - mn[1], mx[2] - mn[2], mx[3] - mn[3]
            local sx = ex > 1e-6 and size.X / ex or 1
            local sy = ey > 1e-6 and size.Y / ey or 1
            local sz = ez > 1e-6 and size.Z / ez or 1
            local cx, cy, cz = (mn[1] + mx[1]) / 2, (mn[2] + mx[2]) / 2, (mn[3] + mx[3]) / 2
            local partCF = part.CFrame
            local cache, out = {}, {}
            local function conv(p)
                local c = cache[p]
                if not c then
                    local world = partCF:PointToWorldSpace(Vector3.new((p[1] - cx) * sx, (p[2] - cy) * sy, (p[3] - cz) * sz))
                    local v = camCF:PointToObjectSpace(world)
                    c = { v.X, v.Y, v.Z }
                    cache[p] = c
                end
                return c
            end
            for i, t in ipairs(data.tris) do
                out[i] = { conv(t[1]), conv(t[2]), conv(t[3]), t[4], t[5], t[6] }
            end
            return out
        end
        function destroyImage(img)
            pcall(function()
                img:Destroy()
            end)
            local cc = S.customContent
            if cc then
                cc[img] = nil
            end
        end
        local function contentForImage(img)
            local cc = S.customContent
            if not cc then
                cc = {}
                S.customContent = cc
            end
            local content = cc[img]
            if content ~= nil then
                return content
            end
            local okC, created = pcall(function()
                return Content.fromObject(img)
            end)
            if not okC or created == nil then
                return nil
            end
            cc[img] = created
            return created
        end
        local function getContentObject(c)
            return c.Object
        end
        local function getContentUri(c)
            return c.Uri
        end
        local function recordContentSig(rec, sa)
            local okRead, cur = pcall(function()
                return sa.ColorMapContent
            end)
            if not okRead or cur == nil then
                return
            end
            local okO, o = pcall(getContentObject, cur)
            if okO and o ~= nil then
                rec.sigObj = o
            else
                local okU, u = pcall(getContentUri, cur)
                if okU and u ~= nil then
                    rec.sigUri = u
                end
            end
            rec.sigStr = tostring(cur)
        end
        local function contentMatches(rec, cur)
            if cur == nil then
                return false
            end
            if cur == rec.appliedContent then
                return true
            end
            if rec.sigObj ~= nil then
                local okO, o = pcall(getContentObject, cur)
                return okO and o == rec.sigObj
            end
            if rec.sigUri ~= nil then
                local okU, u = pcall(getContentUri, cur)
                if not okU or u ~= rec.sigUri then
                    return false
                end
                if rec.sigStr ~= nil then
                    return tostring(cur) == rec.sigStr
                end
                return true
            end
            if rec.sigStr ~= nil then
                return tostring(cur) == rec.sigStr
            end
            return true
        end
        local function bakeCacheTouch(ckey)
            local cache = S.bakeCache
            if not cache then
                return
            end
            local list = cache.list
            for i, k in ipairs(list) do
                if k == ckey then
                    table.remove(list, i)
                    list[#list + 1] = ckey
                    return
                end
            end
        end
        local function bakeCachePut(ckey, pixMap)
            local cache = S.bakeCache
            if not cache then
                cache = { list = {}, map = {} }
                S.bakeCache = cache
            end
            if cache.map[ckey] then
                for i, k in ipairs(cache.list) do
                    if k == ckey then
                        table.remove(cache.list, i)
                        break
                    end
                end
            end
            cache.map[ckey] = pixMap
            cache.list[#cache.list + 1] = ckey
            while #cache.list > BAKE_CACHE_MAX do
                local dropped = table.remove(cache.list, 1)
                cache.map[dropped] = nil
            end
        end
        local function createAtlasImages(pixMap, items, service)
            local imgMap, created, seen = {}, {}, {}
            for _, item in ipairs(items) do
                local map = item.map
                if not seen[map] and pixMap[map] ~= nil then
                    seen[map] = true
                    local pix = pixMap[map]
                    local okAll, errMsg = pcall(function()
                        if type(pix) ~= "table" or pix.data == nil or not pix.w or not pix.h then
                            error("битый кэш атласа", 0)
                        end
                        local imgOk, img = pcall(function()
                            return service:CreateEditableImage({ Size = Vector2.new(pix.w, pix.h) })
                        end)
                        if not imgOk or not img then
                            imgOk, img = pcall(function()
                                return service:CreateEditableImageAsync(Content.fromUri(map))
                            end)
                        end
                        if not imgOk or not img then
                            error("EditableImage: " .. tostring(img), 0)
                        end
                        created[#created + 1] = img
                        local isz = img.Size
                        if isz.X ~= pix.w or isz.Y ~= pix.h then
                            error("размер EditableImage " .. tostring(isz.X) .. "x" .. tostring(isz.Y), 0)
                        end
                        local okWrite, werr = pcall(function()
                            img:WritePixelsBuffer(Vector2.new(0, 0), isz, pix.data)
                        end)
                        if not okWrite then
                            error("WritePixelsBuffer: " .. tostring(werr), 0)
                        end
                        imgMap[map] = img
                    end)
                    if not okAll then
                        for _, img in ipairs(created) do
                            destroyImage(img)
                        end
                        return nil, errMsg
                    end
                end
            end
            return imgMap, nil
        end
        local function collectBakeItems(parts)
            local items = {}
            for _, entry in ipairs(parts) do
                local part = entry.part
                local sa = part:FindFirstChildOfClass("SurfaceAppearance")
                if sa then
                    local okMap, map = pcall(function()
                        return sa.ColorMap
                    end)
                    local okMesh, meshId = pcall(function()
                        return part.MeshId
                    end)
                    if okMap and okMesh and map ~= "" and meshId ~= "" then
                        items[#items + 1] = { part = part, sa = sa, map = map, meshId = meshId, vol = entry.vol }
                    end
                end
            end
            return items
        end
        local function applyOneItem(item, img, contents)
            local content = contents[item.map]
            if content == nil then
                content = contentForImage(img) or false
                contents[item.map] = content
            end
            if not content then
                return nil, false
            end
            local sa = item.sa
            local rec = { part = item.part, sa = sa, created = false, img = img }
            local okOrigMap, origMap = pcall(function()
                return sa.ColorMap
            end)
            if okOrigMap then
                rec.origMap = origMap
                rec.hasOrigMap = true
            end
            local okOrigContent, origContent = pcall(function()
                return sa.ColorMapContent
            end)
            if okOrigContent then
                rec.origContent = origContent
                rec.hasOrigContent = true
            end
            local okOrigColor, origColor = pcall(function()
                return sa.Color
            end)
            if okOrigColor then
                rec.origColor = origColor
                rec.hasOrigColor = true
            end
            local setOk = pcall(function()
                sa.Color = Color3.new(1, 1, 1)
                sa.ColorMapContent = content
            end)
            if not setOk then
                pcall(function()
                    if rec.hasOrigContent or rec.origContent ~= nil then
                        sa.ColorMapContent = rec.origContent
                    end
                    if rec.hasOrigMap or rec.origMap ~= nil then
                        sa.ColorMap = rec.origMap
                    end
                    if rec.hasOrigColor or rec.origColor ~= nil then
                        sa.Color = rec.origColor
                    end
                end)
                return nil, false
            end
            rec.appliedContent = content
            local okAM, am = pcall(function()
                return sa.ColorMap
            end)
            if okAM then
                rec.appliedMap = am
                rec.hasAppliedMap = true
            end
            recordContentSig(rec, sa)
            return rec, true
        end
        local function applyGroupImage(g, img)
            local records, applied, contents = {}, 0, {}
            for _, item in ipairs(g.items) do
                local rec, setOk = applyOneItem(item, img, contents)
                if rec then
                    records[#records + 1] = rec
                    if setOk then
                        applied = applied + 1
                    end
                end
            end
            return records, applied
        end
        local function applyBakedImages(items, imgMap)
            local records, applied, contents = {}, 0, {}
            for _, item in ipairs(items) do
                local img = imgMap[item.map]
                if img then
                    local rec, setOk = applyOneItem(item, img, contents)
                    if rec then
                        records[#records + 1] = rec
                        if setOk then
                            applied = applied + 1
                        end
                    end
                end
            end
            return records, applied
        end
        local function entrySetStatus(entry, target, text)
            if S.customTarget == target then
                S.customStatus = text
            end
        end
        local function bakeFlag(target, parts, maxVol, key, flagIndex, cam, entry)
            if entry.pending then
                return
            end
            local targetName = tostring(target.Name)
            local ckey = tostring(flagIndex) .. "|" .. targetName
            local items = collectBakeItems(parts)
            local cached = S.bakeCache and S.bakeCache.map[ckey]
            if cached and #items > 0 then
                if #entry.records > 0 then
                    restoreEntry(entry)
                end
                if entry.images and next(entry.images) ~= nil then
                    entryReleaseImages(entry)
                end
                local service = game:GetService("AssetService")
                local imgMap, imgErr = createAtlasImages(cached, items, service)
                if imgMap then
                    local records, applied = applyBakedImages(items, imgMap)
                    if applied > 0 then
                        entry.records = records
                        entry.images = imgMap
                        entry.done = true
                        entry.verifyUntil = os.clock() + 0.3
                        entry.pending = false
                        entry.lastSeen = os.clock()
                        S.customFailAt = 0
                        S.customFailN = 0
                        if S.customTarget == target then
                            S.customImageKey = key
                        end
                        bakeCacheTouch(ckey)
                        entrySetStatus(entry, target, "флаг: из кэша, деталей " .. applied)
                        log("custom: " .. S.customStatus .. " [" .. targetName .. "]")
                        trace("apply cache " .. targetName .. " det=" .. applied)
                        return
                    end
                    restoreRecords(records)
                    for _, img in pairs(imgMap) do
                        destroyImage(img)
                    end
                elseif imgErr then
                    trace("cache-fail " .. targetName .. " " .. tostring(imgErr))
                end
            end
            if #items == 0 then
                entrySetStatus(entry, target, "флаг: нет деталей с ColorMap")
                return
            end
            if #entry.records > 0 then
                restoreEntry(entry)
            end
            if entry.images and next(entry.images) ~= nil then
                entryReleaseImages(entry)
            end
            local groups, neededMaps = {}, {}
            for _, item in ipairs(items) do
                local g = groups[item.map]
                if not g then
                    g = { map = item.map, items = {} }
                    groups[item.map] = g
                    neededMaps[item.map] = true
                end
                g.items[#g.items + 1] = item
            end
            local now0 = os.clock()
            local flagCode = skinDisk.flagCode(flagIndex)
            local cid = skinDisk.id(targetName, flagIndex)
            local diskBad = S.skinDiskBad
            if not diskBad then
                diskBad = {}
                S.skinDiskBad = diskBad
            end
            local hasDisk = not diskBad[cid] and skinDisk.exists(cid)
            if S.bakeBusy and S.bakeCkey == ckey then
                entry.waiting = true
                entrySetStatus(entry, target, "флаг: ожидание")
                return
            end
            if not hasDisk then
                local starts = S.bakeStarts or {}
                local recent = {}
                for _, t in ipairs(starts) do
                    if now0 - t < 8 then
                        recent[#recent + 1] = t
                    end
                end
                S.bakeStarts = recent
                if #recent >= 3 then
                    S.customFailAt = now0 + 0.5
                    entrySetStatus(entry, target, "флаг: ожидание")
                    return
                end
                recent[#recent + 1] = now0
            end
            S.bakeId = (S.bakeId or 0) + 1
            local myId = S.bakeId
            entry.pending = true
            entry.waiting = false
            S.bakeBusy = true
            S.bakeJobId = myId
            S.bakeCkey = ckey
            entrySetStatus(entry, target,
                hasDisk and ("флаг: читаю skins/" .. cid .. ".txt") or "флаг: запекаю")
            trace("start " .. (hasDisk and "disk " or "bake ") .. targetName .. " items=" .. #items)
            task.spawn(function()
                local created = {}
                local allRecords = entry.records
                local imgMap, saveList, pixMap = {}, {}, {}
                local appliedTotal = 0
                local abortLogged = false
                local function stale()
                    return S.bakeId ~= myId or target.Parent == nil
                end
                local function cleanup()
                    for _, img in ipairs(created) do
                        destroyImage(img)
                    end
                    created = {}
                end
                local function logAbort()
                    if not abortLogged then
                        abortLogged = true
                        log("custom: флаг: прервано (смена оружия или настроек)")
                        trace("abort " .. targetName)
                    end
                end
                local function finishPending()
                    entry.pending = false
                    entry.waiting = false
                    if S.bakeJobId == myId then
                        S.bakeBusy = false
                        S.bakeJobId = nil
                        S.bakeCkey = nil
                    end
                end
                local function rollbackJob()
                    if S.customEntryMap[target] == entry then
                        restoreEntry(entry)
                    end
                    allRecords = entry.records
                    cleanup()
                    finishPending()
                end
                local lastYield = os.clock()
                local function pause()
                    if os.clock() - lastYield > BAKE_SLICE then
                        task.wait()
                        lastYield = os.clock()
                    end
                end
                local ok, err = pcall(function()
                    local service = game:GetService("AssetService")
                    if hasDisk then
                        local diskErr = nil
                        local diskApplied = 0
                        local diskImgMap, migList, cachePixMap = {}, {}, {}
                        local parsed, perr = skinDisk.load(cid, targetName, flagCode, neededMaps)
                        if parsed then
                            local atlases = parsed.atlases
                            for ai = 1, #atlases do
                                if stale() then
                                    rollbackJob()
                                    logAbort()
                                    return
                                end
                                local at = atlases[ai]
                                local g = groups[at.map]
                                if g then
                                    local decoded, derr, packed
                                    if at.rle then
                                        decoded, derr = skinDisk.decodeRle(at.rle, at.w, at.h)
                                    else
                                        decoded, derr, packed = skinDisk.decode(at.b64, at.w, at.h)
                                    end
                                    if not decoded then
                                        diskErr = derr
                                        break
                                    end
                                    pause()
                                    local imgOk, img = pcall(function()
                                        return service:CreateEditableImage({ Size = Vector2.new(at.w, at.h) })
                                    end)
                                    if not imgOk or not img then
                                        imgOk, img = pcall(function()
                                            return service:CreateEditableImageAsync(Content.fromUri(at.map))
                                        end)
                                    end
                                    local useOk = false
                                    if imgOk and img then
                                        local isz = img.Size
                                        if isz.X == at.w and isz.Y == at.h then
                                            useOk = pcall(function()
                                                img:WritePixelsBuffer(Vector2.new(0, 0), isz, decoded)
                                            end)
                                        end
                                    end
                                    if useOk then
                                        created[#created + 1] = img
                                        local recs, applied = applyGroupImage(g, img)
                                        for _, rec in ipairs(recs) do
                                            allRecords[#allRecords + 1] = rec
                                        end
                                        if applied > 0 then
                                            diskApplied = diskApplied + applied
                                            diskImgMap[at.map] = img
                                            cachePixMap[at.map] = { w = at.w, h = at.h, data = decoded }
                                            if parsed.old then
                                                migList[#migList + 1] = {
                                                    map = at.map, w = at.w, h = at.h,
                                                    data = decoded, packed = packed,
                                                }
                                            end
                                            entrySetStatus(entry, target, "флаг: skins/" .. cid
                                                .. ".txt, " .. diskApplied .. " деталей")
                                        else
                                            diskErr = "ColorMapContent не применился"
                                            break
                                        end
                                    else
                                        if img then
                                            destroyImage(img)
                                        end
                                        diskErr = "EditableImage " .. at.w .. "x" .. at.h
                                        break
                                    end
                                end
                                pause()
                            end
                        else
                            diskErr = perr or "не прочитан"
                        end
                        if stale() then
                            rollbackJob()
                            logAbort()
                            return
                        end
                        if not diskErr and diskApplied > 0 then
                            created = {}
                            finishPending()
                            entry.records = allRecords
                            entry.images = diskImgMap
                            entry.done = true
                            entry.verifyUntil = os.clock() + 0.3
                            entry.lastSeen = os.clock()
                            S.customFailAt = 0
                            S.customFailN = 0
                            S.bakeFailedKey = nil
                            diskBad[cid] = nil
                            if S.customTarget == target then
                                S.customImageKey = key
                            end
                            bakeCachePut(ckey, cachePixMap)
                            entrySetStatus(entry, target, "флаг: из skins/" .. cid
                                .. ".txt, деталей " .. diskApplied)
                            log(string.format("custom: %s за %.1f с [%s]", S.customStatus,
                                os.clock() - now0, targetName))
                            trace("apply disk " .. targetName .. " det=" .. diskApplied
                                .. " old=" .. tostring(parsed.old))
                            if parsed.old and #migList > 0 then
                                local migrate = S.skinMigrate
                                if not migrate then
                                    migrate = {}
                                    S.skinMigrate = migrate
                                end
                                if not migrate[cid] then
                                    migrate[cid] = true
                                    task.spawn(function()
                                        task.wait()
                                        local okCall, saved = pcall(skinDisk.save, cid, targetName, flagCode, migList)
                                        if not (okCall and saved) then
                                            migrate[cid] = nil
                                        else
                                            log("custom: skins/" .. cid .. ".txt переписан в быстрый формат")
                                        end
                                    end)
                                end
                            end
                            return
                        end
                        restoreRecords(allRecords)
                        entry.records = {}
                        allRecords = entry.records
                        cleanup()
                        diskBad[cid] = true
                        log("custom: флаг: skins/" .. cid .. ".txt не подошёл ("
                            .. tostring(diskErr or "0 деталей") .. "), запекаю заново")
                        trace("disk-fail " .. cid .. " " .. tostring(diskErr))
                        entrySetStatus(entry, target, "флаг: запекаю")
                    end
                    local flag = BAKE_FLAGS[flagIndex] or BAKE_FLAGS[1]
                    local spec = prepareFlag(flag)
                    local camCF = cam.CFrame
                    if #items == 0 then
                        error("нет деталей с ColorMap", 0)
                    end
                    local meshCache = S.meshCache
                    if not meshCache then
                        meshCache = { n = 0 }
                        S.meshCache = meshCache
                    end
                    local failedMeshes, firstErr, loaded = {}, nil, 0
                    for _, item in ipairs(items) do
                        local data = meshCache[item.meshId]
                        if data == nil and failedMeshes[item.meshId] == nil then
                            local d, e = loadMeshData(service, item.meshId, pause)
                            if d then
                                if meshCache.n >= BAKE_MESH_CACHE_MAX then
                                    meshCache = { n = 0 }
                                    S.meshCache = meshCache
                                end
                                meshCache[item.meshId] = d
                                meshCache.n = meshCache.n + 1
                                data = d
                            else
                                failedMeshes[item.meshId] = true
                                firstErr = firstErr or e
                            end
                        end
                        if data then
                            item.tris = toCameraSpace(item.part, data, camCF)
                            loaded = loaded + 1
                        end
                        pause()
                        if stale() then
                            logAbort()
                            return
                        end
                    end
                    if loaded == 0 then
                        error(firstErr or "меши не загрузились", 0)
                    end
                    log(string.format("custom: флаг: меши %d/%d за %.1f с", loaded, #items, os.clock() - now0))
                    local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
                    for _, item in ipairs(items) do
                        if item.tris and item.vol >= maxVol * 0.01 then
                            for _, t in ipairs(item.tris) do
                                for k = 1, 3 do
                                    local c = t[k]
                                    minX, maxX = math.min(minX, c[1]), math.max(maxX, c[1])
                                    minY, maxY = math.min(minY, c[2]), math.max(maxY, c[2])
                                end
                            end
                        end
                    end
                    if minX == math.huge then
                        error("нет геометрии", 0)
                    end
                    local spanX, spanY = math.max(maxX - minX, 1e-4), math.max(maxY - minY, 1e-4)
                    local order = {}
                    groups = {}
                    for _, item in ipairs(items) do
                        if item.tris then
                            local g = groups[item.map]
                            if not g then
                                g = { map = item.map, items = {} }
                                groups[item.map] = g
                                order[#order + 1] = g
                            end
                            g.items[#g.items + 1] = item
                        end
                    end
                    local minV = spec.vertical and minX or minY
                    local invSpan = 1 / (spec.vertical and spanX or spanY)
                    local aborted = false
                    local imgErr = nil
                    local groupsDone = 0
                    local failedGroups = 0
                    local function shouldAbort()
                        pause()
                        return stale()
                    end
                    for _, g in ipairs(order) do
                        if stale() then
                            aborted = true
                            break
                        end
                        local okImg, img = pcall(function()
                            return service:CreateEditableImageAsync(Content.fromUri(g.map))
                        end)
                        if not okImg or not img then
                            failedGroups = failedGroups + 1
                            imgErr = imgErr or ("EditableImage: " .. tostring(img))
                        else
                            local createdIdx = #created + 1
                            created[createdIdx] = img
                            local size = img.Size
                            local W, H = size.X, size.Y
                            local src = img:ReadPixelsBuffer(Vector2.new(0, 0), size)
                            local dst = buffer.create(buffer.len(src))
                            buffer.copy(dst, 0, src)
                            for _, item in ipairs(g.items) do
                                for _, t in ipairs(item.tris) do
                                    local t0, t1, t2 = t[1], t[2], t[3]
                                    local u0, u1, u2 = t[4], t[5], t[6]
                                    local ax, ay = u0[1] * W, (BAKE_FLIP_V and (1 - u0[2]) or u0[2]) * H
                                    local bx, by = u1[1] * W, (BAKE_FLIP_V and (1 - u1[2]) or u1[2]) * H
                                    local cx, cy = u2[1] * W, (BAKE_FLIP_V and (1 - u2[2]) or u2[2]) * H
                                    local s0, s1, s2
                                    if spec.vertical then
                                        s0 = (t0[1] - minV) * invSpan
                                        s1 = (t1[1] - minV) * invSpan
                                        s2 = (t2[1] - minV) * invSpan
                                    else
                                        s0 = 1 - (t0[2] - minV) * invSpan
                                        s1 = 1 - (t1[2] - minV) * invSpan
                                        s2 = 1 - (t2[2] - minV) * invSpan
                                    end
                                    if rasterFlagTriangle(ax, ay, bx, by, cx, cy, W, H, BAKE_PAD,
                                        src, dst, s0, s1, s2, spec, shouldAbort) or stale() then
                                        aborted = true
                                        break
                                    end
                                end
                                if aborted then
                                    break
                                end
                                pause()
                                if stale() then
                                    aborted = true
                                    break
                                end
                            end
                            if aborted then
                                break
                            end
                            img:WritePixelsBuffer(Vector2.new(0, 0), size, dst)
                            if stale() then
                                aborted = true
                                break
                            end
                            local records, applied = applyGroupImage(g, img)
                            for _, rec in ipairs(records) do
                                allRecords[#allRecords + 1] = rec
                            end
                            if applied > 0 then
                                appliedTotal = appliedTotal + applied
                                imgMap[g.map] = img
                                pixMap[g.map] = { w = W, h = H, data = dst }
                                saveList[#saveList + 1] = { map = g.map, w = W, h = H, data = dst }
                                groupsDone = groupsDone + 1
                                entrySetStatus(entry, target, "флаг: " .. groupsDone .. "/" .. #order
                                    .. " атласов, " .. appliedTotal .. " деталей")
                                log("custom: флаг: атлас " .. tostring(g.map) .. " готов ("
                                    .. applied .. " дет.)")
                            else
                                failedGroups = failedGroups + 1
                                destroyImage(img)
                                created[createdIdx] = nil
                                imgErr = imgErr or "ColorMapContent не применился"
                            end
                            pause()
                        end
                    end
                    if aborted or stale() then
                        rollbackJob()
                        logAbort()
                        return
                    end
                    if appliedTotal == 0 then
                        rollbackJob()
                        local fails = (S.customFailN or 0) + 1
                        S.customFailN = fails
                        S.customFailAt = os.clock() + math.min(0.5 * 2 ^ (fails - 1), 5)
                        entrySetStatus(entry, target, "ошибка: " .. tostring(imgErr or "ColorMapContent не применился"))
                        log("custom: флаг " .. S.customStatus)
                        trace("bake-fail " .. targetName .. " " .. tostring(imgErr))
                        return
                    end
                    created = {}
                    finishPending()
                    entry.records = allRecords
                    entry.images = imgMap
                    entry.done = true
                    entry.verifyUntil = os.clock() + 0.3
                    entry.lastSeen = os.clock()
                    bakeCachePut(ckey, pixMap)
                    S.customFailAt = 0
                    S.customFailN = 0
                    S.bakeFailedKey = nil
                    diskBad[cid] = nil
                    if S.customTarget == target then
                        S.customImageKey = key
                    end
                    local doneGroups = 0
                    for _ in pairs(imgMap) do
                        doneGroups = doneGroups + 1
                    end
                    local extra = failedGroups > 0 and (" (не вышло: " .. failedGroups .. ")") or ""
                    entrySetStatus(entry, target, "флаг: " .. doneGroups .. " атлас(ов), " .. appliedTotal
                        .. " деталей" .. extra)
                    log(string.format("custom: %s за %.1f с [%s]", S.customStatus,
                        os.clock() - now0, targetName))
                    trace("apply bake " .. targetName .. " det=" .. appliedTotal
                        .. " atl=" .. doneGroups .. " t=" .. string.format("%.1f", os.clock() - now0))
                    if #saveList > 0 then
                        local toSave = saveList
                        task.spawn(function()
                            task.wait()
                            local okCall, saved, serr = pcall(skinDisk.save, cid, targetName, flagCode, toSave)
                            if okCall and saved then
                                log("custom: skins/" .. cid .. ".txt сохранён (" .. #toSave .. " атл.)")
                            else
                                log("custom: skins/" .. cid .. ".txt не сохранён: "
                                    .. tostring(okCall and serr or saved))
                            end
                        end)
                    end
                end)
                if not ok then
                    rollbackJob()
                    if stale() then
                        logAbort()
                    else
                        local fails = (S.customFailN or 0) + 1
                        S.customFailN = fails
                        S.customFailAt = os.clock() + math.min(0.5 * 2 ^ (fails - 1), 5)
                        entrySetStatus(entry, target, "ошибка: " .. tostring(err))
                        log("custom: флаг " .. S.customStatus)
                        trace("bake-error " .. targetName .. " " .. tostring(err))
                    end
                end
            end)
        end
        local function applyCustom(target, key, kind, flagIndex, texName, cam, entry)
            local parts, maxVol = collectParts(target)
            if #parts == 0 then
                entrySetStatus(entry, target, "нет частей")
                return
            end
            if kind == 2 then
                applyTexture(parts, maxVol, texName, entry)
                return
            end
            bakeFlag(target, parts, maxVol, key, flagIndex, cam or Workspace.CurrentCamera, entry)
        end
        local WHITE_COLOR = Color3.new(1, 1, 1)
        local function enforceEntry(entry, checkContent)
            local list = entry.records
            local fixed = 0
            for i = 1, #list do
                local rec = list[i]
                local part, sa = rec.part, rec.sa
                if part == nil or part.Parent == nil or sa == nil or sa.Parent == nil then
                    return false
                end
                local needFix = false
                if rec.appliedContent ~= nil then
                    if sa.Color ~= WHITE_COLOR then
                        needFix = true
                    elseif rec.hasAppliedMap and sa.ColorMap ~= rec.appliedMap then
                        needFix = true
                    elseif checkContent then
                        local okCur, cur = pcall(function()
                            return sa.ColorMapContent
                        end)
                        if not okCur or cur == nil or not contentMatches(rec, cur) then
                            needFix = true
                        end
                    end
                elseif rec.appliedUrl ~= nil then
                    if sa.Color ~= WHITE_COLOR or sa.ColorMap ~= rec.appliedUrl then
                        needFix = true
                    end
                end
                if needFix then
                    local okSet = pcall(function()
                        if rec.appliedContent ~= nil then
                            sa.Color = WHITE_COLOR
                            sa.ColorMapContent = rec.appliedContent
                        else
                            sa.Color = WHITE_COLOR
                            sa.ColorMap = rec.appliedUrl
                        end
                    end)
                    if not okSet then
                        return false
                    end
                    fixed = fixed + 1
                    if rec.appliedContent ~= nil and rec.hasAppliedMap then
                        local okM, m = pcall(function()
                            return sa.ColorMap
                        end)
                        if okM then
                            rec.appliedMap = m
                        end
                    end
                end
            end
            if fixed > 0 then
                local now = os.clock()
                if now - (entry.lastFixTrace or 0) > 0.5 then
                    entry.lastFixTrace = now
                    trace("fix " .. tostring(entry.model and entry.model.Name) .. " n=" .. fixed
                        .. (checkContent and " force" or ""))
                end
            end
            return true
        end
        local function pruneCustomEntries(now)
            local entries = S.customEntries
            local map = S.customEntryMap
            local i = 1
            while i <= #entries do
                local e = entries[i]
                local model = e.model
                local drop = false
                if model ~= nil and model.Parent ~= nil then
                    e.lostAt = nil
                    if model ~= S.customTarget and not e.pending and e.lastSeen ~= nil
                        and now - e.lastSeen > 20 then
                        drop = true
                    end
                else
                    if e.lostAt == nil then
                        e.lostAt = now
                    end
                    if model == nil or now - e.lostAt >= 0.3 then
                        drop = true
                    end
                end
                if drop then
                    if map[model] == e then
                        map[model] = nil
                    end
                    if S.customParts == e.records then
                        S.customParts = {}
                    end
                    if S.customTarget == model then
                        S.customTarget = nil
                    end
                    restoreEntry(e)
                    entryReleaseImages(e)
                    for j = #entries, 1, -1 do
                        if entries[j] == e then
                            table.remove(entries, j)
                            break
                        end
                    end
                    trace("prune " .. tostring(model and model.Name))
                else
                    i = i + 1
                end
            end
        end
        local function releaseDeadEntries(activeTarget)
            local entries = S.customEntries
            for i = 1, #entries do
                local e = entries[i]
                local m = e.model
                if m ~= nil and m ~= activeTarget and m.Parent == nil then
                    if #e.records > 0 then
                        restoreEntry(e)
                    end
                    if e.images and next(e.images) ~= nil then
                        entryReleaseImages(e)
                    end
                    if e.done then
                        e.done = false
                    end
                    if S.customParts == e.records then
                        S.customParts = {}
                    end
                end
            end
        end
        local function getEntry(target, key)
            local map = S.customEntryMap
            local entry = map[target]
            if entry and entry.key == key then
                if entry.records and #entry.records > 0 and not entry.done and not entry.pending then
                    restoreEntry(entry)
                end
                return entry
            end
            if entry then
                restoreEntry(entry)
                entryReleaseImages(entry)
                local list = S.customEntries
                for i = #list, 1, -1 do
                    if list[i] == entry then
                        table.remove(list, i)
                        break
                    end
                end
            end
            entry = {
                model = target, key = key, records = {}, images = {},
                done = false, pending = false, waiting = false, lostAt = nil, lastSeen = os.clock(),
            }
            map[target] = entry
            S.customEntries[#S.customEntries + 1] = entry
            return entry
        end
        local function updateCustomRun(cam)
            local now = os.clock()
            pruneCustomEntries(now)
            if not CONFIG.skin_custom_enabled then
                if S.customKey ~= nil or #S.customEntries > 0 or #S.customParts > 0
                    or S.customImageKey ~= nil or S.customStatus ~= "" then
                    destroyCustom()
                end
                return
            end
            local kind = math.clamp(math.floor((tonumber(CONFIG.skin_custom_kind) or 1) + 0.5), 1, 2)
            local flagIndex = math.clamp(math.floor((tonumber(CONFIG.skin_custom_flag) or 1) + 0.5), 1, #BAKE_FLAGS)
            local texName = tostring(CONFIG.skin_custom_texture or "")
            local key = tostring(kind) .. "|" .. (kind == 1 and tostring(flagIndex) or texName)
            if S.customKey ~= key then
                destroyCustom()
                S.customKey = key
            end
            local target = S.vm
            if not target or target.Parent == nil then
                target = findActiveWeapon(cam)
            end
            if not target then
                if S.customTarget ~= nil then
                    S.customTarget = nil
                    S.customParts = {}
                    S.customLostAt = now
                end
                releaseDeadEntries(nil)
                return
            end
            releaseDeadEntries(target)
            local isNewTarget = S.customTarget ~= target
            if isNewTarget then
                S.customTarget = target
                S.customLostAt = 0
                S.customFailN = 0
                S.customFailAt = 0
            end
            local entry = S.customEntryMap[target]
            if not entry or entry.key ~= key then
                entry = getEntry(target, key)
            end
            entry.lastSeen = now
            S.customParts = entry.records
            local force = isNewTarget
            if entry.done then
                local verify = force
                if not verify then
                    local vu = entry.verifyUntil
                    if vu ~= nil then
                        if now <= vu then
                            verify = true
                        else
                            entry.verifyUntil = nil
                        end
                    end
                    if not verify and now >= (entry.nextVerify or 0) then
                        verify = true
                    end
                end
                if enforceEntry(entry, verify) then
                    if verify then
                        entry.nextVerify = now + 0.25
                    end
                    if force then
                        trace("done-force " .. tostring(target.Name) .. " recs=" .. #entry.records)
                    end
                    return
                end
                trace("enforce-fail " .. tostring(target.Name))
                restoreEntry(entry)
                entryReleaseImages(entry)
                entry.records = {}
                entry.images = {}
                entry.done = false
                entry.pending = false
                entry.verifyUntil = nil
                entry.nextVerify = nil
                S.customParts = entry.records
                isNewTarget = true
                S.customFailN = 0
                S.customFailAt = 0
            end
            if entry.pending then
                enforceEntry(entry, false)
                return
            end
            if entry.waiting then
                if S.bakeBusy then
                    return
                end
                entry.waiting = false
            end
            local needApply = false
            if isNewTarget then
                if kind == 2 then
                    needApply = true
                else
                    local ck = tostring(flagIndex) .. "|" .. tostring(target.Name)
                    local cached = S.bakeCache and S.bakeCache.map[ck]
                    local cid = skinDisk.id(target.Name, flagIndex)
                    local diskBad = S.skinDiskBad
                    local hasDisk = diskBad and not diskBad[cid] and skinDisk.exists(cid)
                    if cached or hasDisk then
                        needApply = true
                    else
                        S.customFailAt = now + 0.12
                    end
                end
            elseif now >= (S.customFailAt or 0) then
                needApply = true
            end
            if needApply then
                applyCustom(target, key, kind, flagIndex, texName, cam, entry)
                S.customParts = entry.records
                if entry.done then
                    S.customFailN = 0
                    S.customFailAt = 0
                    trace("applied " .. tostring(target.Name) .. " recs=" .. #entry.records)
                elseif not entry.pending then
                    local fails = (S.customFailN or 0) + 1
                    S.customFailN = fails
                    S.customFailAt = now + math.min(0.4 * 2 ^ (fails - 1), 4)
                end
            end
        end
        local function updateCustomImpl(cam)
            if S.customBusy then
                return
            end
            S.customBusy = true
            local ok, err = pcall(updateCustomRun, cam)
            S.customBusy = false
            if not ok then
                trace("update-err " .. tostring(err))
            end
        end
        return updateCustomImpl
    end)()
    local function enforceHidden(now)
        for i = 1, S.hiddenN do
            local saved = S.hidden[i]
            local item = saved.inst
            if item.Parent then
                if saved.kind == "part" then
                    if item.LocalTransparencyModifier ~= 1 then item.LocalTransparencyModifier = 1 end
                elseif saved.kind == "highlight" then
                    if item.Enabled then item.Enabled = false end
                elseif item.Transparency ~= 1 then
                    item.Transparency = 1
                end
            end
        end
        if S.orig and now >= S.rescanAt then
            S.rescanAt = now + 1
            collectHide(S.orig, S.hideOrigArms)
        end
    end
    local function trackCount()
        return #S.tracks + #S.mirrorList
    end
    local function statusText()
        if not CONFIG.skin_enabled then return "Выключено." end
        local preset = S.preset or currentPreset()
        if S.vm then
            if trackCount() == 0 then
                return string.format("[%s] без анимаций · руки модели", preset.name)
            end
            return string.format("[%s] ок · анимаций %d · руки модели",
                preset.name, trackCount())
        end
        if S.why == "ожидание оружия" then
            return "Оружие не в руках"
        end
        return "Не применено: " .. tostring(S.why)
    end
    local function stepImpl(now)
        local cam = Workspace.CurrentCamera
        if not CONFIG.skin_enabled then
            if S.vm or S.hiddenN > 0 then despawn() end
            if cam then updateCustom(cam) end
            return
        end
        if not cam then return end
        local orig, kind = findActiveWeapon(cam)
        local preset, why = nil, nil
        if orig then
            preset, why = presetFor(orig, kind)
        end
        if S.vm and (S.vm.Parent == nil or S.orig ~= orig or not S.orig or S.orig.Parent == nil
            or S.preset ~= preset) then
            despawn()
        end
        if preset and not S.vm and now - S.failAt >= 1 then
            local ok, result = pcall(spawn, orig, preset, cam)
            if not ok or not result then
                S.why = not ok and ("ошибка: " .. tostring(result)) or S.why
                despawn()
                S.failAt = now
                log(S.why)
            end
        elseif not preset and S.vm then
            despawn()
        end
        if not S.vm then
            if orig then
                S.why = why or "нет скина для этого оружия"
            else
                S.why = "ожидание оружия"
            end
        end
        if S.vm then
            enforceHidden(now)
            syncAnimations()
            place(cam)
        end
        updateCustom(cam)
        if S.label and now - S.labelAt >= 0.4 then
            S.labelAt = now
            local text = statusText()
            if S.label.Text ~= text then S.label.Text = text end
        end
    end
    local function sync()
        if not CONFIG.skin_enabled then
            if S.vm or S.hiddenN > 0 then despawn() end
            local cam = Workspace.CurrentCamera
            if cam then
                local ok, err = pcall(updateCustom, cam)
                if not ok then log("custom: " .. tostring(err)) end
            end
        else
            S.failAt = -math.huge
            stepImpl(os.clock())
        end
    end
    local function info()
        local list = parseSelection()
        local selectedFolders = {}
        for i = 1, #list do
            selectedFolders[i] = PRESETS[list[i]].folder
        end
        local lines = {
            "mode=" .. (S.mirrorMode and "viewmodel-rig-mirror" or "viewmodel-rig")
                .. " target=" .. (S.preset or currentPreset()).folder
                .. " selected=" .. table.concat(selectedFolders, "|")
                .. " enabled=" .. tostring(CONFIG.skin_enabled)
                .. " anim=" .. tostring(CONFIG.skin_anim_mode)
                .. " custom=" .. tostring(CONFIG.skin_custom_enabled) .. ":" .. tostring(CONFIG.skin_custom_kind),
            "spawned=" .. tostring(S.vm ~= nil) .. " why=" .. tostring(S.why)
                .. " tracks=" .. tostring(trackCount()) .. " sync=" .. tostring(S.syncMatched)
                .. " customTex=" .. tostring(S.customStatus) .. " parts=" .. tostring(#S.customParts)
        }
        local trackNames = {}
        for _, entry in ipairs(S.tracks) do trackNames[#trackNames + 1] = entry.name end
        for _, entry in ipairs(S.mirrorList) do trackNames[#trackNames + 1] = "~" .. entry.name end
        lines[#lines + 1] = "tracks: " .. table.concat(trackNames, ", ")
        return table.concat(lines, "\n")
    end
    return {
        names = names,
        groups = groupsOut,
        list = parseSelection,
        toggle = toggleSelection,
        sync = sync,
        restore = despawn,
        info = info,
        setLabel = function(label) S.label = label end,
        step = function(now)
            local ok, err = pcall(stepImpl, now)
            if not ok then
                S.why = "ошибка: " .. tostring(err)
                log(S.why)
                pcall(despawn)
                S.failAt = now
            end
        end,
    }
end)()

local function applyVisuals()
    applyColorCorrection()
    local index = math.clamp(math.floor((tonumber(CONFIG.vis_sky) or 1) + 0.5), 1, #SKY_PRESETS)
    applySkyPreset(index)
    if CONFIG.util_nofog then
        CONFIG._smoke.suppress()
    else
        CONFIG._smoke.restore()
    end
    CONFIG._skin.sync()
end

local function destroyVisuals()
    if colorCorrection then
        pcall(function()
            colorCorrection:Destroy()
        end)
        colorCorrection = nil
    end
    restoreSkyEnvironment()
    CONFIG._smoke.restore()
    CONFIG._skin.restore()
    if CONFIG._u and CONFIG._u.clearFlashEffects then
        CONFIG._u.clearFlashEffects()
    end
    CONFIG._fx.cleanup()
end

applyVisuals()

local activeSlider = nil
local captureKeybind = false
local bindRefreshers = {}
local function refreshBind()
    for i = 1, #bindRefreshers do
        pcall(bindRefreshers[i])
    end
end
local draggingWindow = nil

local function resolveGuiParent()
    if type(gethui) == "function" then
        local ok, container = pcall(gethui)
        if ok and typeof(container) == "Instance" then
            return container
        end
    end
    local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
    if okCore and typeof(coreGui) == "Instance" then
        return coreGui
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local gui = Instance.new("ScreenGui")
gui.Name = "FLauncherRB"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local guiParent = resolveGuiParent()
local parentOk = pcall(function() gui.Parent = guiParent end)
if not parentOk then
    gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

local MENU_W, MENU_H = 360, 508

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(MENU_W, MENU_H)
main.Position = UDim2.new(0.5, -MENU_W / 2, 0.5, -MENU_H / 2)
main.BackgroundColor3 = COLOR_BG
main.BorderSizePixel = 0
main.Parent = gui
local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 14)
mainCorner.Parent = main
local mainStroke = Instance.new("UIStroke")
mainStroke.Color = COLOR_LINE
mainStroke.Thickness = 1
mainStroke.Transparency = 0.2
mainStroke.Parent = main

local function addCorner(obj, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius)
    corner.Parent = obj
end

local function addStroke(obj, color, thickness, transparency)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Thickness = thickness or 1
    stroke.Transparency = transparency or 0
    stroke.Parent = obj
    return stroke
end

local function makeLabel(parent, text, x, y, w, h, textSize, color, font, align)
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromOffset(x, y)
    label.Size = UDim2.fromOffset(w, h)
    label.Font = font or FONT
    label.Text = text
    label.TextSize = textSize
    label.TextColor3 = color or COLOR_TEXT
    label.TextXAlignment = align or Enum.TextXAlignment.Left
    label.TextYAlignment = Enum.TextYAlignment.Center
    label.Parent = parent
    return label
end

local header = Instance.new("TextButton")
header.BackgroundTransparency = 1
header.Text = ""
header.AutoButtonColor = false
header.Position = UDim2.fromOffset(0, 0)
header.Size = UDim2.fromOffset(MENU_W, 46)
header.Parent = main

local logo = Instance.new("Frame")
logo.Size = UDim2.fromOffset(28, 28)
logo.Position = UDim2.fromOffset(14, 9)
logo.BackgroundColor3 = COLOR_ACCENT
logo.BorderSizePixel = 0
logo.Parent = header
addCorner(logo, 8)
makeLabel(logo, "F", 0, 0, 28, 28, 15, COLOR_TEXT, FONT_BOLD, Enum.TextXAlignment.Center)

makeLabel(header, "F LAUNCHER · RB", 50, 7, 210, 18, 14, COLOR_TEXT, FONT_BOLD)
makeLabel(header, "RightShift — меню · aimbot · esp · bodycam", 50, 24, 240, 14, 10, COLOR_DIM, FONT)

local hideBtn = Instance.new("TextButton")
hideBtn.BackgroundTransparency = 1
hideBtn.Text = "×"
hideBtn.Font = FONT_BOLD
hideBtn.TextSize = 18
hideBtn.TextColor3 = COLOR_DIM
hideBtn.AutoButtonColor = false
hideBtn.Position = UDim2.fromOffset(MENU_W - 38, 8)
hideBtn.Size = UDim2.fromOffset(28, 28)
hideBtn.Parent = header

local miniBtn = Instance.new("TextButton")
miniBtn.Size = UDim2.fromOffset(92, 30)
miniBtn.Position = UDim2.fromOffset(12, 72)
miniBtn.BackgroundColor3 = COLOR_BG
miniBtn.BorderSizePixel = 0
miniBtn.Text = "F · RB"
miniBtn.Font = FONT_BOLD
miniBtn.TextSize = 12
miniBtn.TextColor3 = COLOR_TEXT
miniBtn.AutoButtonColor = false
miniBtn.Visible = false
miniBtn.Parent = gui
addCorner(miniBtn, 9)
addStroke(miniBtn, COLOR_ACCENT, 1, 0.25)

local function setMenuVisible(visible)
    main.Visible = visible
    miniBtn.Visible = not visible
end
hideBtn.MouseButton1Click:Connect(function() setMenuVisible(false) end)
miniBtn.MouseButton1Click:Connect(function() setMenuVisible(true) end)

local TABS = { "АИМ", "ESP", "КАМЕРА", "ВИЗУАЛ", "ФИШКИ", "ТРИГГЕР", "СКИН", "КАСТОМ", "КОНФИГИ" }
local CONTENT_Y = 124
local CONTENT_W = MENU_W - 24
local CONTENT_H = 336
local tabButtons = {}
local pages = {}
local selectTab

do
    local gap = 4
    local columns = 5
    local tabW = (CONTENT_W - gap * (columns - 1)) / columns
    for i, title in ipairs(TABS) do
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.fromOffset(tabW, 30)
        local row = math.floor((i - 1) / columns)
        local column = (i - 1) % columns
        btn.Position = UDim2.fromOffset(12 + column * (tabW + gap), 52 + row * 34)
        btn.BackgroundColor3 = COLOR_PANEL
        btn.BorderSizePixel = 0
        btn.Text = title
        btn.Font = FONT_MED
        btn.TextSize = 9
        btn.TextColor3 = COLOR_DIM
        btn.AutoButtonColor = false
        btn.Parent = main
        addCorner(btn, 8)
        tabButtons[i] = btn

        local page = Instance.new("Frame")
        page.BackgroundTransparency = 1
        page.Position = UDim2.fromOffset(12, CONTENT_Y)
        page.Size = UDim2.fromOffset(CONTENT_W, CONTENT_H)
        page.Visible = false
        page.Parent = main
        pages[i] = page
    end

    selectTab = function(index)
        for i = 1, #TABS do
            local active = (i == index)
            tabButtons[i].BackgroundColor3 = active and COLOR_ACCENT or COLOR_PANEL
            tabButtons[i].TextColor3 = active and COLOR_TEXT or COLOR_DIM
            pages[i].Visible = active
        end
    end

    for i = 1, #TABS do
        tabButtons[i].MouseButton1Click:Connect(function() selectTab(i) end)
    end
end

local uiRefreshers = {}

local function makeToggle(parent, x, y, w, labelText, key, onChange)
    local btn = Instance.new("TextButton")
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.Position = UDim2.fromOffset(x, y)
    btn.Size = UDim2.fromOffset(w, 28)
    btn.Parent = parent

    local box = Instance.new("Frame")
    box.Size = UDim2.fromOffset(16, 16)
    box.Position = UDim2.new(0, 0, 0.5, -8)
    box.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
    box.BorderSizePixel = 0
    box.Parent = btn
    addCorner(box, 4)
    local stroke = addStroke(box, Color3.fromRGB(70, 70, 90), 1, 0)

    local check = Instance.new("TextLabel")
    check.BackgroundTransparency = 1
    check.Size = UDim2.fromScale(1, 1)
    check.Font = FONT_BOLD
    check.Text = "✓"
    check.TextSize = 12
    check.TextColor3 = COLOR_TEXT
    check.Parent = box
    makeLabel(btn, labelText, 24, 0, w - 24, 28, 12, COLOR_TEXT, FONT)

    local function refresh()
        local on = CONFIG[key] == true
        box.BackgroundColor3 = on and COLOR_ACCENT or Color3.fromRGB(32, 32, 42)
        stroke.Color = on and COLOR_ACCENT or Color3.fromRGB(70, 70, 90)
        check.Visible = on
    end
    uiRefreshers[#uiRefreshers + 1] = refresh

    btn.MouseButton1Click:Connect(function()
        CONFIG[key] = not CONFIG[key]
        refresh()
        saveConfig()
        if onChange then
            onChange()
        end
    end)
    refresh()
end

local function makeSlider(parent, x, y, w, labelText, key, minVal, maxVal, step, fmt, onChange)
    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.Position = UDim2.fromOffset(x, y)
    holder.Size = UDim2.fromOffset(w, 38)
    holder.Parent = parent

    makeLabel(holder, labelText, 0, 0, w - 76, 16, 12, COLOR_DIM, FONT)
    local valueLabel = makeLabel(holder, "", w - 80, 0, 80, 16, 12, COLOR_TEXT, FONT_MED, Enum.TextXAlignment.Right)

    local area = Instance.new("Frame")
    area.BackgroundTransparency = 1
    area.Position = UDim2.fromOffset(0, 22)
    area.Size = UDim2.fromOffset(w, 14)
    area.Parent = holder

    local bgBar = Instance.new("Frame")
    bgBar.BackgroundColor3 = Color3.fromRGB(44, 44, 58)
    bgBar.BorderSizePixel = 0
    bgBar.Position = UDim2.fromOffset(0, 5)
    bgBar.Size = UDim2.fromOffset(w, 4)
    bgBar.Parent = area
    addCorner(bgBar, 2)

    local fillBar = Instance.new("Frame")
    fillBar.BackgroundColor3 = COLOR_ACCENT
    fillBar.BorderSizePixel = 0
    fillBar.Position = UDim2.fromOffset(0, 5)
    fillBar.Size = UDim2.fromOffset(0, 4)
    fillBar.Parent = area
    addCorner(fillBar, 2)

    local knob = Instance.new("Frame")
    knob.BackgroundColor3 = COLOR_TEXT
    knob.BorderSizePixel = 0
    knob.Size = UDim2.fromOffset(12, 12)
    knob.Position = UDim2.fromOffset(0, 1)
    knob.Parent = area
    addCorner(knob, 6)

    local hit = Instance.new("TextButton")
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.AutoButtonColor = false
    hit.Size = UDim2.fromScale(1, 1)
    hit.Parent = area

    local function setValue(value)
        value = math.clamp(value, minVal, maxVal)
        CONFIG[key] = value
        local pct = (maxVal > minVal) and ((value - minVal) / (maxVal - minVal)) or 0
        fillBar.Size = UDim2.fromOffset(math.max(0, pct * w), 4)
        knob.Position = UDim2.fromOffset(math.clamp(pct * w - 6, -4, w - 8), 1)
        valueLabel.Text = string.format(fmt, value)
        if onChange then
            onChange(value)
        end
    end

    local function updateFromMouse(mouseX)
        local rel = math.clamp((mouseX - hit.AbsolutePosition.X) / math.max(hit.AbsoluteSize.X, 1), 0, 1)
        local raw = minVal + rel * (maxVal - minVal)
        local value = minVal + math.floor((raw - minVal) / step + 0.5) * step
        if step >= 1 then
            value = math.floor(value + 0.5)
        else
            value = math.floor(value * 100 + 0.5) / 100
        end
        setValue(value)
    end

    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            activeSlider = { update = updateFromMouse }
            updateFromMouse(UserInputService:GetMouseLocation().X)
        end
    end)

    setValue(CONFIG[key])
    uiRefreshers[#uiRefreshers + 1] = function()
        setValue(CONFIG[key] or minVal)
    end
end

local function makeChoice(parent, x, y, w, labelText, key, options, onChange)
    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.Position = UDim2.fromOffset(x, y)
    holder.Size = UDim2.fromOffset(w, 30)
    holder.Parent = parent

    makeLabel(holder, labelText, 0, 0, 110, 30, 12, COLOR_DIM, FONT)

    local btn = Instance.new("TextButton")
    btn.Position = UDim2.fromOffset(116, 0)
    btn.Size = UDim2.fromOffset(w - 116, 30)
    btn.BackgroundColor3 = Color3.fromRGB(36, 36, 47)
    btn.BorderSizePixel = 0
    btn.Font = FONT_MED
    btn.TextSize = 12
    btn.TextColor3 = COLOR_TEXT
    btn.AutoButtonColor = false
    btn.Parent = holder
    addCorner(btn, 6)
    addStroke(btn, Color3.fromRGB(58, 58, 76), 1, 0)

    local function refresh()
        local index = math.clamp(math.floor((tonumber(CONFIG[key]) or 1) + 0.5), 1, #options)
        CONFIG[key] = index
        btn.Text = options[index]
    end
    uiRefreshers[#uiRefreshers + 1] = refresh

    btn.MouseButton1Click:Connect(function()
        local index = math.clamp(math.floor((tonumber(CONFIG[key]) or 1) + 0.5), 1, #options)
        index = (index % #options) + 1
        CONFIG[key] = index
        refresh()
        saveConfig()
        if onChange then
            onChange(index)
        end
    end)
    refresh()
    return holder
end

local function bindText(bind)
    local kind, name = tostring(bind):match("^(%a+):(.+)$")
    if kind == "mouse" then
        if name == "MouseButton1" then return "ЛКМ" end
        if name == "MouseButton2" then return "ПКМ" end
        if name == "MouseButton3" then return "СКМ" end
        return name or tostring(bind)
    end
    return name or tostring(bind)
end

local function makeKeybind(parent, x, y, w, labelText, key)
    makeLabel(parent, labelText, x, y, 160, 26, 12, COLOR_DIM, FONT)
    local btn = Instance.new("TextButton")
    btn.Position = UDim2.fromOffset(x + 166, y)
    btn.Size = UDim2.fromOffset(w - 166, 26)
    btn.BackgroundColor3 = Color3.fromRGB(36, 36, 47)
    btn.BorderSizePixel = 0
    btn.Font = FONT_MED
    btn.TextSize = 12
    btn.TextColor3 = COLOR_TEXT
    btn.AutoButtonColor = false
    btn.Parent = parent
    addCorner(btn, 6)
    addStroke(btn, Color3.fromRGB(58, 58, 76), 1, 0)

    local function refresh()
        if captureKeybind == key then
            btn.Text = "Нажмите клавишу..."
            btn.TextColor3 = COLOR_ACCENT
        else
            btn.Text = bindText(CONFIG[key])
            btn.TextColor3 = COLOR_TEXT
        end
    end
    bindRefreshers[#bindRefreshers + 1] = refresh

    btn.MouseButton1Click:Connect(function()
        captureKeybind = key
        refreshBind()
    end)
    refresh()
end

do
    local page = pages[1]
    local colW = 150
    makeToggle(page, 0, 0, colW, "Аимбот", "aim_enabled")
    makeToggle(page, 156, 0, colW, "В голову", "aim_head")
    makeToggle(page, 0, 28, colW, "Проверка стен", "aim_walls")
    makeToggle(page, 156, 28, colW, "Только враги", "aim_team")
    makeToggle(page, 0, 56, colW, "Круг FOV", "aim_fovcircle")
    makeToggle(page, 156, 56, colW, "Всегда включён", "aim_always")
    makeSlider(page, 0, 92, CONTENT_W, "FOV", "aim_fov", 20, 600, 5, "%d px")
    makeSlider(page, 0, 130, CONTENT_W, "Плавность", "aim_smooth", 1, 20, 1, "%d")
    makeKeybind(page, 0, 176, CONTENT_W, "Клавиша удержания", "aim_bind")
    local hint = makeLabel(page, "Цель — ближайший к прицелу игрок внутри круга FOV.", 0, 206, CONTENT_W, 18, 10, COLOR_DIM, FONT)
    hint.TextTruncate = Enum.TextTruncate.AtEnd
end

do
    local page = pages[2]
    local colW = 150
    makeToggle(page, 0, 0, colW, "ESP", "esp_enabled")
    makeToggle(page, 156, 0, colW, "Имена", "esp_names")
    makeToggle(page, 0, 28, colW, "Дистанция", "esp_dist")
    makeToggle(page, 156, 28, colW, "HP-бар", "esp_hp")
    makeToggle(page, 0, 56, colW, "Трейсеры", "esp_tracer")
    makeToggle(page, 156, 56, colW, "Круг головы", "esp_head")
    makeToggle(page, 0, 84, colW, "Скелет", "esp_bones")
    makeToggle(page, 156, 84, colW, "Chams (враги)", "esp_chams")
    makeToggle(page, 0, 112, colW, "Цвета команд", "esp_team_colors")
    makeToggle(page, 156, 112, colW, "Цвет видимости", "esp_vis_colors")
    makeSlider(page, 0, 144, CONTENT_W, "Макс. дистанция", "esp_maxdist", 50, 3000, 50, "%d м")
    makeToggle(page, 0, 188, CONTENT_W, "Линии гранат", "esp_grenade_path")
    local note = makeLabel(page, "Скелет — линии между частями тела. Chams — подсветка врагов сквозь стены. Цвета: враг — красный, союзник — зелёный; вне прямой видимости — оранжевый/голубой.", 0, 220, CONTENT_W, 70, 10, COLOR_DIM, FONT)
    note.TextWrapped = true
    note.TextYAlignment = Enum.TextYAlignment.Top
end

do
    local page = pages[3]
    makeToggle(page, 0, 0, CONTENT_W, "Камера на груди (bodycam)", "cam_enabled")
    makeSlider(page, 0, 34, CONTENT_W, "FOV камеры", "cam_fov", 50, 110, 1, "%d°")
    makeSlider(page, 0, 72, CONTENT_W, "Смещение вперёд", "cam_offset", -0.5, 2.0, 0.05, "%.2f")
    local note = makeLabel(page, "Камера закреплена на уровне груди и смотрит туда же, куда обычная камера. Свой персонаж скрывается, чтобы не мешал обзору.", 0, 110, CONTENT_W, 42, 10, COLOR_DIM, FONT)
    note.TextWrapped = true
    note.TextYAlignment = Enum.TextYAlignment.Top
end

;(function()
    local page = pages[7]
    makeToggle(page, 0, 0, CONTENT_W, "Включить скинченджер", "skin_enabled", CONFIG._skin.sync)
    makeChoice(page, 0, 30, CONTENT_W, "Анимация скина", "skin_anim_mode",
        { "ВЫКЛ", "УСКОРЯТЬ", "ОБРЕЗАТЬ" })

    local selectedCard = Instance.new("Frame")
    selectedCard.Position = UDim2.fromOffset(0, 64)
    selectedCard.Size = UDim2.fromOffset(CONTENT_W, 48)
    selectedCard.BackgroundColor3 = Color3.fromRGB(35, 31, 52)
    selectedCard.BorderSizePixel = 0
    selectedCard.Parent = page
    addCorner(selectedCard, 8)
    addStroke(selectedCard, COLOR_ACCENT, 1, 0.35)
    makeLabel(selectedCard, "ВЫБРАННЫЕ МОДЕЛИ", 12, 4, CONTENT_W - 24, 12, 8, COLOR_DIM, FONT_MED)
    local selectedName = makeLabel(selectedCard, "", 12, 17, CONTENT_W - 24, 26, 11, COLOR_TEXT, FONT_BOLD)
    selectedName.TextTruncate = Enum.TextTruncate.AtEnd

    local groups = CONFIG._skin.groups
    local initialSelected = math.clamp(math.floor((tonumber(CONFIG.skin_preset) or 1) + 0.5),
        1, #CONFIG._skin.names)
    local activeGroup = 1
    for gi, group in ipairs(groups) do
        for _, idx in ipairs(group.indices) do
            if idx == initialSelected then
                activeGroup = gi
                break
            end
        end
    end
    local groupTabs = {}
    local cards = {}
    local columns = 4
    local gapX, gapY = 6, 4
    local cardW = (CONTENT_W - gapX * (columns - 1)) / columns
    local cardH = 28
    local gridY = 146
    local function refreshSkinSelection()
        local list, seen = CONFIG._skin.list()
        local labels = {}
        for i = 1, #list do
            labels[i] = CONFIG._skin.names[list[i]]
        end
        if #labels > 0 then
            selectedName.Text = string.format("%s (%d)", table.concat(labels, ", "), #labels)
        else
            selectedName.Text = "Ничего не выбрано"
        end
        local groupCounts = {}
        for gi, group in ipairs(groups) do
            local count = 0
            for _, idx in ipairs(group.indices) do
                if seen[idx] then
                    count = count + 1
                end
            end
            groupCounts[gi] = count
        end
        for i, tab in ipairs(groupTabs) do
            local active = i == activeGroup
            tab.Button.BackgroundColor3 = active and Color3.fromRGB(48, 37, 72) or Color3.fromRGB(30, 30, 40)
            tab.Button.TextColor3 = active and COLOR_TEXT or COLOR_DIM
            tab.Stroke.Color = active and COLOR_ACCENT or Color3.fromRGB(58, 58, 76)
            local count = groupCounts[i] or 0
            if count > 0 then
                tab.Button.Text = groups[i].title .. " " .. tostring(count)
            else
                tab.Button.Text = groups[i].title
            end
        end
        for presetIndex, card in pairs(cards) do
            card.Button.Visible = card.GroupIndex == activeGroup
            local active = seen[presetIndex] == true
            card.Button.BackgroundColor3 = active and Color3.fromRGB(48, 37, 72) or Color3.fromRGB(30, 30, 40)
            card.Name.TextColor3 = active and COLOR_TEXT or COLOR_DIM
            card.Stroke.Color = active and COLOR_ACCENT or Color3.fromRGB(58, 58, 76)
            card.Stroke.Transparency = active and 0.15 or 0
            card.Mark.Visible = active
        end
    end
    local tabGap = 6
    local tabColumns = #groups
    local tabW = (CONTENT_W - tabGap * (tabColumns - 1)) / tabColumns
    for gi, group in ipairs(groups) do
        local groupIndex = gi
        local row = math.floor((gi - 1) / tabColumns)
        local column = (gi - 1) % tabColumns
        local tab = Instance.new("TextButton")
        tab.Position = UDim2.fromOffset(column * (tabW + tabGap), 116 + row * 26)
        tab.Size = UDim2.fromOffset(tabW, 24)
        tab.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
        tab.BorderSizePixel = 0
        tab.Text = group.title
        tab.Font = FONT_MED
        tab.TextSize = 9
        tab.TextColor3 = COLOR_DIM
        tab.AutoButtonColor = false
        tab.Parent = page
        addCorner(tab, 6)
        local stroke = addStroke(tab, Color3.fromRGB(58, 58, 76), 1, 0)
        groupTabs[gi] = { Button = tab, Stroke = stroke }
        tab.MouseButton1Click:Connect(function()
            activeGroup = groupIndex
            refreshSkinSelection()
        end)
        for slot, presetIndex in ipairs(group.indices) do
            local index = presetIndex
            local cardRow = math.floor((slot - 1) / columns)
            local cardColumn = (slot - 1) % columns
            local card = Instance.new("TextButton")
            card.Position = UDim2.fromOffset(cardColumn * (cardW + gapX), gridY + cardRow * (cardH + gapY))
            card.Size = UDim2.fromOffset(cardW, cardH)
            card.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
            card.BorderSizePixel = 0
            card.Text = ""
            card.AutoButtonColor = false
            card.Parent = page
            addCorner(card, 7)
            local cardStroke = addStroke(card, Color3.fromRGB(58, 58, 76), 1, 0)
            local title = makeLabel(card, CONFIG._skin.names[index], 7, 0, cardW - 22, cardH, 9, COLOR_DIM, FONT_MED)
            title.TextTruncate = Enum.TextTruncate.AtEnd
            local mark = makeLabel(card, "✓", cardW - 17, 0, 14, cardH, 10, COLOR_ACCENT, FONT_BOLD, Enum.TextXAlignment.Center)
            mark.Visible = false
            cards[index] = { Button = card, Name = title, Stroke = cardStroke, Mark = mark, GroupIndex = groupIndex }
            card.MouseButton1Click:Connect(function()
                CONFIG._skin.toggle(index)
                refreshSkinSelection()
                saveConfig()
                CONFIG._skin.sync()
            end)
        end
    end
    uiRefreshers[#uiRefreshers + 1] = refreshSkinSelection
    refreshSkinSelection()
    local skinNote = makeLabel(page, "Вкладки: нож, пистолет, автомат — в каждой последний выбранный (своё оружие не подменяется). Анимация скина: УСКОРЯТЬ — длинная ускоряется под оружие, ОБРЕЗАТЬ — обрывается с ним.", 0, 304, CONTENT_W, 32, 8, COLOR_DIM, FONT)
    skinNote.TextWrapped = true
    skinNote.TextTruncate = Enum.TextTruncate.AtEnd
end)()

do
    local page = pages[8]
    makeToggle(page, 0, 0, CONTENT_W, "Текстура на оружии", "skin_custom_enabled", CONFIG._skin.sync)
    local updateCustomFields = function() end
    makeChoice(page, 0, 30, CONTENT_W, "Вид", "skin_custom_kind", { "ФЛАГ", "КАРТИНКА" }, function()
        updateCustomFields()
        CONFIG._skin.sync()
    end)
    local flagRow = makeChoice(page, 0, 66, CONTENT_W, "Флаг", "skin_custom_flag",
        { "УКРАИНА", "РОССИЯ", "БЕЛАРУСЬ", "ГЕРМАНИЯ", "ПОЛЬША", "ФРАНЦИЯ", "ИТАЛИЯ", "НИДЕРЛАНДЫ" }, CONFIG._skin.sync)
    local imageLabel = makeLabel(page, "Картинка", 0, 66, 110, 30, 12, COLOR_DIM, FONT)
    local textureBox = Instance.new("TextBox")
    textureBox.Position = UDim2.fromOffset(116, 66)
    textureBox.Size = UDim2.fromOffset(CONTENT_W - 116, 30)
    textureBox.BackgroundColor3 = Color3.fromRGB(36, 36, 47)
    textureBox.BorderSizePixel = 0
    textureBox.Font = FONT_MED
    textureBox.TextSize = 12
    textureBox.TextColor3 = COLOR_TEXT
    textureBox.Text = tostring(CONFIG.skin_custom_texture or "")
    textureBox.PlaceholderText = "файл из FLauncherRB_textures или ID"
    textureBox.ClearTextOnFocus = false
    textureBox.Parent = page
    addCorner(textureBox, 6)
    addStroke(textureBox, Color3.fromRGB(58, 58, 76), 1, 0)
    textureBox.FocusLost:Connect(function()
        local raw = string.gsub(tostring(textureBox.Text or ""), "[%c]", "")
        raw = string.match(raw, "^%s*(.-)%s*$") or ""
        if #raw > 96 then
            raw = string.sub(raw, 1, 96)
        end
        textureBox.Text = raw
        if CONFIG.skin_custom_texture ~= raw then
            CONFIG.skin_custom_texture = raw
            saveConfig()
            CONFIG._skin.sync()
        end
    end)

    updateCustomFields = function()
        local imageMode = math.floor((tonumber(CONFIG.skin_custom_kind) or 1) + 0.5) == 2
        flagRow.Visible = not imageMode
        imageLabel.Visible = imageMode
        textureBox.Visible = imageMode
    end
    uiRefreshers[#uiRefreshers + 1] = function()
        updateCustomFields()
        if UserInputService:GetFocusedTextBox() ~= textureBox then
            local value = tostring(CONFIG.skin_custom_texture or "")
            if textureBox.Text ~= value then
                textureBox.Text = value
            end
        end
    end
    updateCustomFields()
    local customNote = makeLabel(page, "ФЛАГ: цвета красятся прямо в текстуры оружия по его форме, как его видит камера (атласы применяются по мере готовности, повторно — из кэша). КАРТИНКА: положи .png/.jpg в workspace/FLauncherRB_textures и впиши имя без расширения или числовой ID ассета. Файл <имя>_<ID атласа>.png ляжет на все детали с этим атласом (ID виден в ColorMap детали), <имя>_<ИмяДетали>.png на одну деталь, а общий <имя>.png на четыре самые крупные детали.", 0, 108, CONTENT_W, 90, 9, COLOR_DIM, FONT)
    customNote.TextWrapped = true
    customNote.TextYAlignment = Enum.TextYAlignment.Top
end

do
    local page = pages[4]
    local colW = 108
    makeToggle(page, 0, 0, colW, "Цветокор", "vis_cc", applyVisuals)
    makeToggle(page, 114, 0, colW, "Свой FOV", "vis_fov_enabled")
    makeToggle(page, 228, 0, colW, "Фикс. FOV", "vis_fov_lock")
    makeChoice(page, 0, 28, CONTENT_W, "Небо", "vis_sky", SKY_PRESET_NAMES, applyVisuals)
    makeSlider(page, 0, 62, CONTENT_W, "FOV камеры", "vis_fov", 40, 120, 1, "%d°")
    makeSlider(page, 0, 100, CONTENT_W, "Тон экрана", "vis_tint_hue", 0, 360, 1, "%d°", applyColorCorrection)
    makeSlider(page, 0, 138, CONTENT_W, "Сила тона", "vis_tint_strength", 0, 100, 1, "%d%%", applyColorCorrection)
    makeSlider(page, 0, 176, CONTENT_W, "Насыщенность", "vis_sat", -100, 100, 1, "%+d", applyColorCorrection)
    makeSlider(page, 0, 214, CONTENT_W, "Яркость", "vis_bright", -100, 100, 1, "%+d", applyColorCorrection)
    makeSlider(page, 0, 252, CONTENT_W, "Контраст", "vis_contrast", -100, 100, 1, "%+d", applyColorCorrection)
end

do
    local page = pages[5]
    local colW = 150
    makeToggle(page, 0, 0, colW, "Анти-флеш", "util_antiflash")
    makeToggle(page, 156, 0, colW, "Без тумана", "util_nofog", applyVisuals)
    makeToggle(page, 0, 28, colW, "Прицел", "util_crosshair")
    makeToggle(page, 156, 28, colW, "FPS / пинг", "util_fps")
    makeToggle(page, 0, 56, colW, "Гранаты: сигнал", "util_grenade_warn")
    makeToggle(page, 156, 56, colW, "Авто-перезарядка", "util_autoreload")
    makeToggle(page, 0, 84, colW, "Радар", "util_radar")
    makeSlider(page, 0, 120, CONTENT_W, "Радар: дальность", "util_radar_range", 50, 400, 5, "%d m")
    makeSlider(page, 0, 158, CONTENT_W, "Прицел: длина", "util_crosshair_size", 3, 24, 1, "%d px")
    makeSlider(page, 0, 196, CONTENT_W, "Прицел: зазор", "util_crosshair_gap", 0, 16, 1, "%d px")
    local note = makeLabel(page, "Анти-флеш убирает засветку и скриншот вспышки. Сигнал гранат показывает ближайшие гранаты и тип. Авто-перезарядка перезаряжает пустой магазин. Радар показывает врагов рядом. Триггербот — на вкладке «Триггер».", 0, 240, CONTENT_W, 58, 10, COLOR_DIM, FONT)
    note.TextWrapped = true
    note.TextYAlignment = Enum.TextYAlignment.Top
end

do
    local page = pages[6]
    local colW = 150
    makeToggle(page, 0, 0, colW, "Триггербот", "trig_enabled")
    makeToggle(page, 156, 0, colW, "Всегда стрелять", "trig_always")
    makeToggle(page, 0, 28, colW, "Только враги", "trig_team")
    makeToggle(page, 156, 28, colW, "Только голова", "trig_head")
    makeSlider(page, 0, 64, CONTENT_W, "Задержка перед выстрелом", "trig_delay", 0, 300, 5, "%d мс")
    makeSlider(page, 0, 102, CONTENT_W, "Интервал между выстрелами", "trig_interval", 30, 500, 10, "%d мс")
    makeKeybind(page, 0, 148, CONTENT_W, "Клавиша удержания", "trig_bind")
    local note = makeLabel(page, "Стреляет сам, когда перекрестие наведено на врага. Луч идёт из центра экрана: сквозь стены не стреляет, части с CanCollide=false пропускает. Режим «Только голова» засчитывает попадание только по части с именем Head. Пока курсор над меню, триггер не стреляет.", 0, 182, CONTENT_W, 76, 10, COLOR_DIM, FONT)
    note.TextWrapped = true
    note.TextYAlignment = Enum.TextYAlignment.Top
end

local refreshConfigUI = function() end
local switchProfile, createProfile, deleteProfile, resetActiveProfile, applyPreset

local function refreshAllUI()
    for i = 1, #uiRefreshers do
        pcall(uiRefreshers[i])
    end
    refreshBind()
    applyVisuals()
    refreshConfigUI()
end

;(function()
    local page = pages[9]
    local activeLabel = makeLabel(page, "", 0, 0, CONTENT_W, 18, 12, COLOR_TEXT, FONT_MED)
    activeLabel.TextTruncate = Enum.TextTruncate.AtEnd

    local function panelButton(x, y, w, h, text, bg, color, strokeColor)
        local btn = Instance.new("TextButton")
        btn.Position = UDim2.fromOffset(x, y)
        btn.Size = UDim2.fromOffset(w, h)
        btn.BackgroundColor3 = bg or Color3.fromRGB(36, 36, 47)
        btn.BorderSizePixel = 0
        btn.Font = FONT_MED
        btn.TextSize = 11
        btn.TextColor3 = color or COLOR_TEXT
        btn.Text = text
        btn.AutoButtonColor = false
        btn.Parent = page
        addCorner(btn, 6)
        addStroke(btn, strokeColor or Color3.fromRGB(58, 58, 76), 1, 0)
        return btn
    end

    local configStatus = makeLabel(page, "Профили: " .. CONFIG_FILE, 0, 280, CONTENT_W, 18, 10, COLOR_DIM, FONT)
    configStatus.TextTruncate = Enum.TextTruncate.AtEnd

    local saveBtn = panelButton(0, 24, 98, 28, "Сохранить")
    local resetBtn = panelButton(104, 24, 98, 28, "Сброс")
    local deleteBtn = panelButton(208, 24, 98, 28, "Удалить", Color3.fromRGB(46, 26, 32), COLOR_DANGER, COLOR_DANGER)

    local nameBox = Instance.new("TextBox")
    nameBox.Position = UDim2.fromOffset(0, 58)
    nameBox.Size = UDim2.fromOffset(198, 28)
    nameBox.BackgroundColor3 = Color3.fromRGB(36, 36, 47)
    nameBox.BorderSizePixel = 0
    nameBox.Font = FONT_MED
    nameBox.TextSize = 12
    nameBox.TextColor3 = COLOR_TEXT
    nameBox.PlaceholderText = "Имя нового конфига"
    nameBox.PlaceholderColor3 = COLOR_DIM
    nameBox.Text = ""
    nameBox.ClearTextOnFocus = false
    nameBox.Parent = page
    addCorner(nameBox, 6)
    addStroke(nameBox, Color3.fromRGB(58, 58, 76), 1, 0)

    local createBtn = panelButton(204, 58, 102, 28, "Создать")

    local rowButtons = {}
    local rowNames = {}
    for i = 1, 4 do
        local row = panelButton(0, 94 + (i - 1) * 30, CONTENT_W, 26, "", Color3.fromRGB(30, 30, 40), COLOR_DIM)
        row.TextXAlignment = Enum.TextXAlignment.Left
        rowButtons[i] = row
        row.MouseButton1Click:Connect(function()
            local name = rowNames[i]
            if name then
                local _, msg = switchProfile(name)
                configStatus.Text = msg
            end
        end)
    end

    local prevBtn = panelButton(0, 216, 44, 24, "◀")
    local pageLabel = makeLabel(page, "1 / 1", 50, 216, 206, 24, 11, COLOR_DIM, FONT, Enum.TextXAlignment.Center)
    local nextBtn = panelButton(262, 216, 44, 24, "▶")

    local presetLegit = panelButton(0, 248, 98, 28, "Legit", Color3.fromRGB(30, 44, 36), Color3.fromRGB(150, 230, 170), Color3.fromRGB(50, 90, 62))
    local presetRage = panelButton(104, 248, 98, 28, "Rage", Color3.fromRGB(50, 24, 28), Color3.fromRGB(255, 130, 120), Color3.fromRGB(120, 44, 50))
    local presetCinema = panelButton(208, 248, 98, 28, "Кино", Color3.fromRGB(30, 34, 58), Color3.fromRGB(150, 180, 255), Color3.fromRGB(54, 68, 124))

    local profilePage = 1
    refreshConfigUI = function()
        local names = {}
        for name in pairs(configProfiles) do
            names[#names + 1] = name
        end
        table.sort(names)
        local total = #names
        local maxPage = math.max(1, math.ceil(total / 4))
        profilePage = math.clamp(profilePage, 1, maxPage)
        activeLabel.Text = "Активный конфиг: " .. activeProfile
        pageLabel.Text = string.format("%d / %d", profilePage, maxPage)
        prevBtn.Visible = maxPage > 1
        nextBtn.Visible = maxPage > 1
        for i = 1, 4 do
            local btn = rowButtons[i]
            local name = names[(profilePage - 1) * 4 + i]
            if name then
                rowNames[i] = name
                btn.Visible = true
                local active = (name == activeProfile)
                btn.Text = (active and "● " or "○ ") .. name
                btn.TextColor3 = active and COLOR_TEXT or COLOR_DIM
                btn.BackgroundColor3 = active and Color3.fromRGB(44, 34, 74) or Color3.fromRGB(30, 30, 40)
            else
                rowNames[i] = nil
                btn.Visible = false
            end
        end
    end

    prevBtn.MouseButton1Click:Connect(function()
        profilePage = math.max(1, profilePage - 1)
        refreshConfigUI()
    end)
    nextBtn.MouseButton1Click:Connect(function()
        profilePage = profilePage + 1
        refreshConfigUI()
    end)

    saveBtn.MouseButton1Click:Connect(function()
        saveConfig()
        configStatus.Text = "Сохранено: " .. activeProfile
    end)
    resetBtn.MouseButton1Click:Connect(function()
        local _, msg = resetActiveProfile()
        configStatus.Text = msg
    end)
    deleteBtn.MouseButton1Click:Connect(function()
        local _, msg = deleteProfile(activeProfile)
        configStatus.Text = msg
    end)
    createBtn.MouseButton1Click:Connect(function()
        local ok, msg = createProfile(nameBox.Text)
        if ok then
            nameBox.Text = ""
        end
        configStatus.Text = msg
    end)
    presetLegit.MouseButton1Click:Connect(function()
        local _, msg = applyPreset("Legit")
        configStatus.Text = msg
    end)
    presetRage.MouseButton1Click:Connect(function()
        local _, msg = applyPreset("Rage")
        configStatus.Text = msg
    end)
    presetCinema.MouseButton1Click:Connect(function()
        local _, msg = applyPreset("Кино")
        configStatus.Text = msg
    end)

    refreshConfigUI()
end)()

switchProfile = function(name)
    if type(name) ~= "string" or configProfiles[name] == nil then
        return false, "Конфиг не найден"
    end
    activeProfile = name
    applyConfigValues(configProfiles[name])
    clampConfig()
    refreshAllUI()
    saveConfig()
    return true, "Загружен: " .. name
end

createProfile = function(rawName)
    local name = normalizeProfileName(rawName)
    if not name then
        return false, "Введите имя конфига"
    end
    if #name > 20 then
        return false, "Имя до 20 символов"
    end
    configProfiles[name] = copyConfigValues(CONFIG)
    activeProfile = name
    saveConfig()
    refreshConfigUI()
    return true, "Создан: " .. name
end

deleteProfile = function(name)
    name = name or activeProfile
    if name == "default" then
        return false, "default удалить нельзя"
    end
    if configProfiles[name] == nil then
        return false, "Конфиг не найден"
    end
    configProfiles[name] = nil
    if activeProfile == name then
        local fallback = nil
        if configProfiles["default"] ~= nil then
            fallback = "default"
        else
            fallback = next(configProfiles)
        end
        if not fallback then
            configProfiles["default"] = copyConfigValues(nil)
            fallback = "default"
        end
        activeProfile = fallback
        applyConfigValues(configProfiles[activeProfile])
        clampConfig()
    end
    saveConfig()
    refreshAllUI()
    return true, "Удалён: " .. name
end

resetActiveProfile = function()
    applyConfigValues(nil)
    clampConfig()
    configProfiles[activeProfile] = copyConfigValues(CONFIG)
    refreshAllUI()
    saveConfig()
    return true, "Сброшено: " .. activeProfile
end

applyPreset = function(presetName)
    local presetValues = CONFIG_PRESETS[presetName]
    if not presetValues then
        return false, "Пресет не найден"
    end
    if configProfiles[presetName] == nil then
        configProfiles[presetName] = copyConfigValues(presetValues)
    end
    return switchProfile(presetName)
end

refreshAllUI()

do
    local sep = Instance.new("Frame")
    sep.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
    sep.BorderSizePixel = 0
    sep.Position = UDim2.fromOffset(12, 462)
    sep.Size = UDim2.fromOffset(CONTENT_W, 1)
    sep.Parent = main
end

local statusLabel = makeLabel(main, "ESP: 0  ·  Цель: —", 14, 468, 204, 30, 11, COLOR_DIM, FONT)
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd

local unloadBtn = Instance.new("TextButton")
unloadBtn.Position = UDim2.fromOffset(MENU_W - 100, 468)
unloadBtn.Size = UDim2.fromOffset(86, 30)
unloadBtn.BackgroundColor3 = Color3.fromRGB(46, 26, 32)
unloadBtn.BorderSizePixel = 0
unloadBtn.Font = FONT_MED
unloadBtn.Text = "Выгрузить"
unloadBtn.TextSize = 12
unloadBtn.TextColor3 = COLOR_DANGER
unloadBtn.AutoButtonColor = false
unloadBtn.Parent = main
addCorner(unloadBtn, 8)
addStroke(unloadBtn, COLOR_DANGER, 1, 0.55)

selectTab(1)

CONFIG._fovCircle = nil
;(function()
    if DrawingLib then
        local ok, circle = pcall(function() return DrawingLib.new("Circle") end)
        if ok and circle then
            CONFIG._fovCircle = circle
            CONFIG._fovCircle.Thickness = 1
            CONFIG._fovCircle.Filled = false
            CONFIG._fovCircle.Transparency = 0.75
            CONFIG._fovCircle.Color = Color3.fromRGB(255, 255, 255)
            CONFIG._fovCircle.Visible = false
            CONFIG._fovCircle.ZIndex = 1
        end
    end
end)()

;(function()
CONFIG._u = {
    crosshair = nil,
    crossWhite = Color3.fromRGB(245, 245, 250),
    hud = nil,
    warnLabels = nil,
    warnAccum = 0,
    fpsAccum = 0,
    fpsFrames = 0,
    fpsValue = 60,
    stats = nil,
    trig = {
        since = nil,
        lastShot = -math.huge,
        targetName = nil,
        resolved = false,
        mode = nil,
        press = nil,
        release = nil,
        down = false,
        params = nil,
        map = nil,
        mapAt = -math.huge,
        bindCache = {},
    },
    auto = {
        lastAt = 0,
        weapon = nil,
    },
    radar = nil,
    inventoryModule = nil,
    inventoryCheckedAt = 0,
    players = nil,
}
if DrawingLib then
    local okCross, cross = pcall(function()
        local out = {}
        local uiFont = (DrawingLib.Fonts and DrawingLib.Fonts.System) or 0
        for i = 1, 4 do
            local line = DrawingLib.new("Line")
            line.From = Vector2.new(0, 0)
            line.To = Vector2.new(0, 0)
            line.Thickness = 2
            line.Color = Color3.fromRGB(245, 245, 250)
            line.Transparency = 0.15
            line.Visible = false
            line.ZIndex = 5
            out[i] = line
        end
        local dot = DrawingLib.new("Circle")
        dot.Position = Vector2.new(0, 0)
        dot.Radius = 1.5
        dot.Thickness = 1
        dot.Filled = true
        dot.Color = Color3.fromRGB(245, 245, 250)
        dot.Transparency = 0.1
        dot.Visible = false
        dot.ZIndex = 5
        out[5] = dot
        return out
    end)
    if okCross and cross then
        CONFIG._u.crosshair = cross
    end
    local okHud, htext = pcall(function() return DrawingLib.new("Text") end)
    if okHud and htext then
        CONFIG._u.hud = htext
        CONFIG._u.hud.Font = (DrawingLib.Fonts and DrawingLib.Fonts.System) or 0
        CONFIG._u.hud.Size = 14
        CONFIG._u.hud.Position = Vector2.new(10, 10)
        CONFIG._u.hud.Text = ""
        CONFIG._u.hud.Color = Color3.fromRGB(235, 235, 245)
        CONFIG._u.hud.Outline = true
        CONFIG._u.hud.OutlineColor = Color3.fromRGB(0, 0, 0)
        CONFIG._u.hud.Visible = false
        CONFIG._u.hud.ZIndex = 6
    end
    local okWarn, labels = pcall(function()
        local out = {}
        for i = 1, 3 do
            local txt = DrawingLib.new("Text")
            txt.Font = (DrawingLib.Fonts and DrawingLib.Fonts.System) or 0
            txt.Size = 15
            txt.Position = Vector2.new(0, 0)
            txt.Text = ""
            txt.Center = true
            txt.Color = Color3.fromRGB(255, 180, 60)
            txt.Outline = true
            txt.OutlineColor = Color3.fromRGB(0, 0, 0)
            txt.Transparency = 0.05
            txt.Visible = false
            txt.ZIndex = 6
            out[i] = txt
        end
        return out
    end)
    if okWarn and labels then
        CONFIG._u.warnLabels = labels
    end
end
do
    local okStats, stats = pcall(function() return game:GetService("Stats") end)
    if okStats then
        CONFIG._u.stats = stats
    end
end

local destroyed = false
local savedFov = nil
local bodycamWasOn = false
local savedVisFov = nil
local visFovWasOn = false
local aimPoint, aimTargetName = nil, nil
local espCount = 0
local statusAccum = 0
local visibleRoots = {}
local visibleRootCount = 0

local hiddenLocalParts = {}
local hiddenLocalChar = nil
local hiddenLocalScanAt = 0

local function hideLocalCharParts(char)
    for _, item in ipairs(char:GetDescendants()) do
        if item:IsA("BasePart") and hiddenLocalParts[item] == nil then
            hiddenLocalParts[item] = item.LocalTransparencyModifier or 0
            item.LocalTransparencyModifier = 1
        end
    end
end

local function setLocalCharHidden(char, hidden)
    if hidden then
        if not char then
            return
        end
        local now = os.clock()
        if hiddenLocalChar ~= char then
            hiddenLocalChar = char
            hiddenLocalScanAt = now
            hideLocalCharParts(char)
        elseif now - hiddenLocalScanAt >= 0.5 then
            hiddenLocalScanAt = now
            hideLocalCharParts(char)
        end
    else
        hiddenLocalChar = nil
        hiddenLocalScanAt = 0
        for item, original in pairs(hiddenLocalParts) do
            if item.Parent then
                item.LocalTransparencyModifier = original
            end
        end
        table.clear(hiddenLocalParts)
    end
end

local AIM_LOST_GRACE = 0.25
local aimState = {
    active = false,
    dir = nil,
    lostAt = nil,
    mouseChecked = false,
    mouseFn = false,
    gainX = -0.0016,
    gainY = -0.0016,
    pendingX = 0,
    pendingY = 0,
    sentX = 0,
    sentY = 0,
    prevYaw = nil,
    prevPitch = nil,
}

local function resetAimState()
    aimState.active = false
    aimState.dir = nil
    aimState.lostAt = nil
    aimState.pendingX = 0
    aimState.pendingY = 0
    aimState.sentX = 0
    aimState.sentY = 0
    aimState.prevYaw = nil
    aimState.prevPitch = nil
end

do
    local function wrapAngle(a)
        while a > math.pi do
            a = a - 2 * math.pi
        end
        while a < -math.pi do
            a = a + 2 * math.pi
        end
        return a
    end

    local function lookToAngles(look)
        local yaw = math.atan2(-look.X, -look.Z)
        local pitch = math.asin(math.clamp(look.Y, -1, 1))
        return yaw, pitch
    end

    local function resolveMouseMover()
        local fn = nil
        local ok, direct = pcall(function()
            return mousemoverel
        end)
        if ok and type(direct) == "function" then
            fn = direct
        end
        if not fn then
            local env = getExecutorEnv()
            if env and type(env.mousemoverel) == "function" then
                fn = env.mousemoverel
            end
        end
        if not fn and type(_G) == "table" and type(_G.mousemoverel) == "function" then
            fn = _G.mousemoverel
        end
        if not fn then
            local okLib, lib = pcall(function()
                return Input
            end)
            if okLib and type(lib) == "table" and type(lib.MoveMouse) == "function" then
                fn = function(x, y)
                    lib.MoveMouse(x, y)
                end
            end
        end
        return fn
    end

    function CONFIG._u.getMouseMover()
        if not aimState.mouseChecked then
            aimState.mouseChecked = true
            aimState.mouseFn = resolveMouseMover() or false
        end
        if aimState.mouseFn then
            return aimState.mouseFn
        end
        return nil
    end

    function CONFIG._u.stepMouseAim(cam, aimPoint, dt)
        local mouseFn = CONFIG._u.getMouseMover()
        if not mouseFn then
            return nil
        end
        local mb = UserInputService.MouseBehavior
        local locked = mb == nil or mb == Enum.MouseBehavior.LockCenter or mb == Enum.MouseBehavior.LockCurrentPosition
        local curCF = cam.CFrame
        local curYaw, curPitch = lookToAngles(curCF.LookVector)
        if locked and aimState.prevYaw ~= nil then
            local sentX, sentY = aimState.sentX, aimState.sentY
            if math.abs(sentX) >= 2 then
                local dyaw = wrapAngle(curYaw - aimState.prevYaw)
                local ratio = dyaw / sentX
                if ratio < -0.00002 and ratio > -0.05 then
                    local target = math.clamp(ratio, -0.02, -0.0002)
                    aimState.gainX = aimState.gainX * 0.65 + target * 0.35
                end
            end
            if math.abs(sentY) >= 2 then
                local dpitch = curPitch - aimState.prevPitch
                local ratio = dpitch / sentY
                if ratio < -0.00002 and ratio > -0.05 then
                    local target = math.clamp(ratio, -0.02, -0.0002)
                    aimState.gainY = aimState.gainY * 0.65 + target * 0.35
                end
            end
        end
        aimState.prevYaw = curYaw
        aimState.prevPitch = curPitch
        aimState.sentX = 0
        aimState.sentY = 0
        if not locked then
            aimState.active = false
            aimState.pendingX = 0
            aimState.pendingY = 0
            return false
        end
        local from = curCF.Position
        local wantVec = aimPoint - from
        if wantVec.Magnitude <= 0.05 then
            resetAimState()
            aimState.prevYaw = curYaw
            aimState.prevPitch = curPitch
            return false
        end
        local wantYaw, wantPitch = lookToAngles(wantVec.Unit)
        local errYaw = wrapAngle(wantYaw - curYaw)
        local errPitch = wantPitch - curPitch
        aimState.active = true
        aimState.lostAt = nil
        local alpha = 1 - math.exp(-dt * 26 / math.max(CONFIG.aim_smooth, 1))
        local stepYaw = errYaw * alpha
        local stepPitch = errPitch * alpha
        if math.abs(stepYaw) > 0.0005 or math.abs(stepPitch) > 0.0005 then
            local px = stepYaw / aimState.gainX + aimState.pendingX
            local py = stepPitch / aimState.gainY + aimState.pendingY
            local maxStep = 300
            if px > maxStep then
                px = maxStep
            elseif px < -maxStep then
                px = -maxStep
            end
            if py > maxStep then
                py = maxStep
            elseif py < -maxStep then
                py = -maxStep
            end
            local sendX = px >= 0 and math.floor(px) or math.ceil(px)
            local sendY = py >= 0 and math.floor(py) or math.ceil(py)
            aimState.pendingX = px - sendX
            aimState.pendingY = py - sendY
            if sendX ~= 0 or sendY ~= 0 then
                local ok = pcall(mouseFn, sendX, sendY)
                if ok then
                    aimState.sentX = sendX
                    aimState.sentY = sendY
                end
            end
        end
        return true
    end


    function CONFIG._u.clearFlashEffects()
        local u = CONFIG._u
        local marked = u.flashMarked
        if marked ~= nil then
            for obj, saved in pairs(marked) do
                if saved ~= nil then
                    pcall(function()
                        obj.Enabled = saved.enabled
                    end)
                end
            end
            table.clear(marked)
        end
        u.flashActive = false
    end

    function CONFIG._u.readPing()
        local stats = CONFIG._u.stats
        if not stats then
            return nil
        end
        local ok, value = pcall(function()
            local item = stats.Network.ServerStatsItem["Data Ping"]
            return item:GetValue()
        end)
        if ok and type(value) == "number" then
            return value
        end
        return nil
    end

    function CONFIG._u.updateCrosshair(vp, onTarget)
        local crosshair = CONFIG._u.crosshair
        if not crosshair then
            return
        end
        if not CONFIG.util_crosshair then
            for i = 1, 5 do
                local d = crosshair[i]
                if d.Visible then
                    d.Visible = false
                end
            end
            return
        end
        local cx, cy = vp.X * 0.5, vp.Y * 0.5
        local gap = CONFIG.util_crosshair_gap
        local len = CONFIG.util_crosshair_size
        local u = CONFIG._u
        local color = onTarget and COLOR_ACCENT or u.crossWhite
        if u.crossCx == cx and u.crossCy == cy and u.crossGap == gap and u.crossLen == len
            and u.crossColor == color and crosshair[1].Visible then
            return
        end
        u.crossCx, u.crossCy, u.crossGap, u.crossLen, u.crossColor = cx, cy, gap, len, color
        local up = crosshair[1]
        up.From = Vector2.new(cx, cy - gap - len)
        up.To = Vector2.new(cx, cy - gap)
        local down = crosshair[2]
        down.From = Vector2.new(cx, cy + gap)
        down.To = Vector2.new(cx, cy + gap + len)
        local left = crosshair[3]
        left.From = Vector2.new(cx - gap - len, cy)
        left.To = Vector2.new(cx - gap, cy)
        local right = crosshair[4]
        right.From = Vector2.new(cx + gap, cy)
        right.To = Vector2.new(cx + gap + len, cy)
        local dot = crosshair[5]
        dot.Position = Vector2.new(cx, cy)
        dot.Radius = 1.5
        for i = 1, 5 do
            local d = crosshair[i]
            if d.Color ~= color then
                d.Color = color
            end
            if not d.Visible then
                d.Visible = true
            end
        end
    end

    function CONFIG._u.normalizeFov(value)
        if type(value) ~= "number" or value ~= value then
            return 70
        end
        return math.clamp(value, 1, 120)
    end

    function CONFIG._u.getInventoryModule()
        local cached = CONFIG._u.inventoryModule
        if cached then
            return cached
        end
        if cached == false then
            if os.clock() - (CONFIG._u.inventoryCheckedAt or 0) < 2 then
                return nil
            end
        end
        CONFIG._u.inventoryCheckedAt = os.clock()
        local ok, mod = pcall(function()
            local rs = game:GetService("ReplicatedStorage")
            local controllers = rs:FindFirstChild("Controllers")
            if not controllers then
                return nil
            end
            local inv = controllers:FindFirstChild("InventoryController")
            if not inv then
                return nil
            end
            return require(inv)
        end)
        if ok and type(mod) == "table" then
            CONFIG._u.inventoryModule = mod
            return mod
        end
        CONFIG._u.inventoryModule = false
        return nil
    end

    function CONFIG._u.getEquippedWeapon()
        local inv = CONFIG._u.getInventoryModule()
        if not inv or type(inv.getCurrentEquipped) ~= "function" then
            return nil
        end
        local ok, weapon = pcall(inv.getCurrentEquipped)
        if ok and weapon ~= nil then
            return weapon
        end
        return nil
    end

    function CONFIG._u.bindDown(bind)
        if type(bind) ~= "string" then
            return false
        end
        local cache = CONFIG._u.trig.bindCache
        local entry = cache[bind]
        if entry == nil then
            entry = false
            local kind, name = bind:match("^(%a+):(.+)$")
            local ok, value = pcall(function()
                if kind == "key" then
                    return Enum.KeyCode[name]
                elseif kind == "mouse" then
                    return Enum.UserInputType[name]
                end
                return nil
            end)
            if ok and value then
                entry = { kind = kind, value = value }
            end
            cache[bind] = entry
        end
        if not entry then
            return false
        end
        if entry.kind == "key" then
            return UserInputService:IsKeyDown(entry.value)
        end
        return UserInputService:IsMouseButtonPressed(entry.value)
    end

    function CONFIG._u.trigResolve()
        local t = CONFIG._u.trig
        if t.resolved then
            return t.mode
        end
        t.resolved = true
        local press, release, click
        pcall(function() press = mouse1press end)
        pcall(function() release = mouse1release end)
        pcall(function() click = mouse1click end)
        local env = getExecutorEnv()
        if env then
            if type(press) ~= "function" and type(env.mouse1press) == "function" then
                press = env.mouse1press
            end
            if type(release) ~= "function" and type(env.mouse1release) == "function" then
                release = env.mouse1release
            end
            if type(click) ~= "function" and type(env.mouse1click) == "function" then
                click = env.mouse1click
            end
        end
        if type(press) == "function" and type(release) == "function" then
            t.press = function() press() end
            t.release = function() release() end
            t.mode = "press"
            return t.mode
        end
        if type(click) == "function" then
            t.press = function() click() end
            t.release = function() end
            t.mode = "click"
            return t.mode
        end
        local okVim, vim = pcall(function()
            return game:GetService("VirtualInputManager")
        end)
        if okVim and vim and type(vim.SendMouseButtonEvent) == "function" then
            t.press = function()
                local m = UserInputService:GetMouseLocation()
                vim:SendMouseButtonEvent(m.X, m.Y, 0, true, game, 0)
            end
            t.release = function()
                local m = UserInputService:GetMouseLocation()
                vim:SendMouseButtonEvent(m.X, m.Y, 0, false, game, 0)
            end
            t.mode = "vim"
            return t.mode
        end
        t.mode = "none"
        return t.mode
    end

    function CONFIG._u.trigClick()
        local t = CONFIG._u.trig
        if CONFIG._u.trigResolve() == "none" then
            return false
        end
        if t.down then
            return true
        end
        local ok = pcall(t.press)
        if not ok then
            return false
        end
        t.down = true
        task.delay(0.03, function()
            if t.down then
                t.down = false
                pcall(t.release)
            end
        end)
        return true
    end

    function CONFIG._u.trigRelease()
        local t = CONFIG._u.trig
        if t.down then
            t.down = false
            if t.release then
                pcall(t.release)
            end
        end
        t.since = nil
        t.targetName = nil
    end

    function CONFIG._u.trigTarget(cam, localChar, now)
        local t = CONFIG._u.trig
        local map = t.map
        if not map or now - t.mapAt > 0.25 then
            map = {}
            local players = CONFIG._u.players or Players:GetPlayers()
            for i = 1, #players do
                local plr = players[i]
                if plr ~= LocalPlayer then
                    local char = getPlayerCharacter(plr)
                    if char and char ~= localChar then
                        map[char] = plr
                    end
                end
            end
            for i = 1, #botList do
                local desc = botList[i]
                local char = desc.Character
                if char and char ~= localChar then
                    map[char] = desc
                end
            end
            t.map = map
            t.mapAt = now
        end

        local params = t.params
        if not params then
            params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.IgnoreWater = true
            t.params = params
        end

        local filter = { cam }
        if localChar then
            filter[2] = localChar
        end
        local origin = cam.CFrame.Position
        local dir = cam.CFrame.LookVector * 1500

        for _ = 1, 8 do
            params.FilterDescendantsInstances = filter
            local hit = Workspace:Raycast(origin, dir, params)
            if not hit or not hit.Instance then
                return nil
            end
            local inst = hit.Instance

            local owner, ownerChar = nil, nil
            local node = inst
            while node and node ~= Workspace do
                local o = map[node]
                if o then
                    owner = o
                    ownerChar = node
                    break
                end
                node = node.Parent
            end

            if owner then
                if isPlayerDead(owner, ownerChar) or isCharPresentationHidden(ownerChar) then
                    filter[#filter + 1] = ownerChar
                else
                    if CONFIG.trig_team and isTeammate(owner) then
                        return nil
                    end
                    local rig = getAimRig(owner, ownerChar, now)
                    local hp = getHealth(owner, ownerChar, rig)
                    if hp <= 0 then
                        filter[#filter + 1] = ownerChar
                    else
                        if CONFIG.trig_head and inst.Name ~= "Head" then
                            return nil
                        end
                        return getAimTargetName(owner)
                    end
                end
            else
                local canCollide = true
                local okC, cc = pcall(function()
                    return inst.CanCollide
                end)
                if okC and cc == false then
                    canCollide = false
                end
                if canCollide then
                    return nil
                end
                filter[#filter + 1] = inst
            end
        end
        return nil
    end

    function CONFIG._u.stepTrigger(cam, localChar, now)
        local t = CONFIG._u.trig
        local active = CONFIG.trig_enabled == true
            and localChar ~= nil
            and not isPlayerDead(LocalPlayer, localChar)
            and isWindowActive()
            and UserInputService:GetFocusedTextBox() == nil
            and (CONFIG.trig_always or CONFIG._u.bindDown(CONFIG.trig_bind))
        if active and main.Visible then
            local m = UserInputService:GetMouseLocation()
            local ap, sz = main.AbsolutePosition, main.AbsoluteSize
            if m.X >= ap.X and m.X <= ap.X + sz.X and m.Y >= ap.Y and m.Y <= ap.Y + sz.Y then
                active = false
            end
        end
        if not active then
            t.since = nil
            t.targetName = nil
            return false
        end
        local name = CONFIG._u.trigTarget(cam, localChar, now)
        if not name then
            t.since = nil
            t.targetName = nil
            return false
        end
        t.targetName = name
        if not t.since then
            t.since = now
        end
        if (now - t.since) * 1000 < CONFIG.trig_delay then
            return true
        end
        if (now - t.lastShot) * 1000 < CONFIG.trig_interval then
            return true
        end
        if CONFIG._u.trigClick() then
            t.lastShot = now
        end
        return true
    end

    function CONFIG._u.stepAutoReload(localChar, now)
        if destroyed or not CONFIG.util_autoreload then
            return
        end
        if not isWindowActive() or not localChar or isPlayerDead(LocalPlayer, localChar) then
            return
        end
        local okChat, focused = pcall(function()
            return UserInputService:GetFocusedTextBox()
        end)
        if okChat and focused ~= nil then
            return
        end
        local weapon = CONFIG._u.getEquippedWeapon()
        if not weapon then
            return
        end
        local props = weapon.Properties
        if type(props) ~= "table" or props.Class ~= "Weapon" then
            return
        end
        local rounds = weapon.Rounds
        local st = CONFIG._u.auto
        if type(rounds) ~= "number" or rounds > 0 then
            st.weapon = nil
            return
        end
        if type(props.Rounds) ~= "number" or props.Rounds <= 0 then
            return
        end
        if type(weapon.Capacity) == "number" and weapon.Capacity <= 0 then
            return
        end
        if weapon.IsReloading == true or weapon.IsShooting == true or weapon.IsAdjustingSuppressor == true then
            return
        end
        local key = weapon.Identifier or weapon
        if st.weapon == key and now - st.lastAt < 0.35 then
            return
        end
        st.weapon = key
        st.lastAt = now
        pcall(function()
            weapon:reload()
        end)
    end

    function CONFIG._u.ensureRadar()
        if CONFIG._u.radar then
            return CONFIG._u.radar
        end
        if not DrawingLib then
            return nil
        end
        local ok, radar = pcall(function()
            local r = { dots = {}, dotCount = 0 }
            r.bg = DrawingLib.new("Square")
            r.bg.Filled = true
            r.bg.Color = Color3.fromRGB(12, 12, 18)
            r.bg.Transparency = 0.45
            r.bg.Visible = false
            r.bg.ZIndex = 1
            r.border = DrawingLib.new("Square")
            r.border.Filled = false
            r.border.Color = Color3.fromRGB(124, 92, 255)
            r.border.Thickness = 1
            r.border.Transparency = 0.25
            r.border.Visible = false
            r.border.ZIndex = 1
            r.center = DrawingLib.new("Circle")
            r.center.Filled = true
            r.center.Color = Color3.fromRGB(245, 245, 250)
            r.center.Transparency = 0.1
            r.center.Radius = 2
            r.center.Visible = false
            r.center.ZIndex = 2
            return r
        end)
        if ok and radar then
            CONFIG._u.radar = radar
            return radar
        end
        return nil
    end

    function CONFIG._u.stepRadar(cam, localChar, now)
        local radar = CONFIG._u.radar
        if not CONFIG.util_radar then
            if radar then
                if radar.bg.Visible then
                    radar.bg.Visible = false
                end
                if radar.border.Visible then
                    radar.border.Visible = false
                end
                if radar.center.Visible then
                    radar.center.Visible = false
                end
                for i = 1, radar.dotCount do
                    local d = radar.dots[i]
                    if d and d.Visible then
                        d.Visible = false
                    end
                end
            end
            return
        end
        if not DrawingLib then
            return
        end
        radar = radar or CONFIG._u.ensureRadar()
        if not radar then
            return
        end
        local vp = cam.ViewportSize
        local size = 140
        local x = vp.X - size - 16
        local y = vp.Y - size - 16
        if x < 0 then
            x = 0
        end
        if y < 0 then
            y = 0
        end
        local cx, cy = x + size * 0.5, y + size * 0.5
        local bg = radar.bg
        local border = radar.border
        local center = radar.center
        local pos = Vector2.new(x, y)
        local dim = Vector2.new(size, size)
        if bg.Position ~= pos then
            bg.Position = pos
            border.Position = pos
        end
        if bg.Size ~= dim then
            bg.Size = dim
            border.Size = dim
        end
        local cpos = Vector2.new(cx, cy)
        if center.Position ~= cpos then
            center.Position = cpos
        end
        if not bg.Visible then
            bg.Visible = true
        end
        if not border.Visible then
            border.Visible = true
        end
        if not center.Visible then
            center.Visible = true
        end
        local range = CONFIG.util_radar_range
        if type(range) ~= "number" or range < 1 then
            range = 150
        end
        local radiusPx = size * 0.5 - 6
        local dots = radar.dots
        local count = 0
        local root = localChar and getRootPart(localChar)
        local origin = root and root.Position or nil
        if origin then
            local look = cam.CFrame.LookVector
            local flatForward = Vector3.new(look.X, 0, look.Z)
            if flatForward.Magnitude < 0.0001 then
                flatForward = Vector3.new(0, 0, -1)
            else
                flatForward = flatForward.Unit
            end
            local flatRight = Vector3.new(-flatForward.Z, 0, flatForward.X)
            local function addPoint(plr, char, color)
                if count >= 32 then
                    return
                end
                if not char or char == localChar then
                    return
                end
                if isPlayerDead(plr, char) or isCharPresentationHidden(char) then
                    return
                end
                if isTeammate(plr) then
                    return
                end
                local rig = getAimRig(plr, char, now)
                if getHealth(plr, char, rig) <= 0 then
                    return
                end
                local anchor = rig.root or rig.torso
                if not anchor or not anchor.Position then
                    return
                end
                local rel = anchor.Position - origin
                local fwd = rel:Dot(flatForward)
                local side = rel:Dot(flatRight)
                if fwd * fwd + side * side > range * range then
                    return
                end
                count = count + 1
                local dot = dots[count]
                if not dot then
                    local created = DrawingLib.new("Circle")
                    created.Filled = true
                    created.Radius = 3
                    created.Thickness = 1
                    created.ZIndex = 2
                    created.Visible = false
                    dot = created
                    dots[count] = dot
                end
                local p = Vector2.new(cx + side / range * radiusPx, cy - fwd / range * radiusPx)
                if dot.Position ~= p then
                    dot.Position = p
                end
                if dot.Color ~= color then
                    dot.Color = color
                end
                dot.Visible = true
            end
            local players = CONFIG._u.players or Players:GetPlayers()
            for i = 1, #players do
                local plr = players[i]
                if plr ~= LocalPlayer then
                    addPoint(plr, getPlayerCharacter(plr), Color3.fromRGB(255, 76, 76))
                end
            end
            for i = 1, #botList do
                local desc = botList[i]
                addPoint(desc, desc.Character, Color3.fromRGB(255, 176, 64))
            end
        end
        if count > radar.dotCount then
            radar.dotCount = count
        end
        for i = count + 1, radar.dotCount do
            local d = dots[i]
            if d and d.Visible then
                d.Visible = false
            end
        end
    end

    function CONFIG._u.refreshGrenadeWarnings(cam, now)
        local warnLabels = CONFIG._u.warnLabels
        if not warnLabels then
            return
        end
        if not CONFIG.util_grenade_warn then
            for i = 1, #warnLabels do
                local txt = warnLabels[i]
                if txt.Visible then
                    txt.Visible = false
                    txt.Text = ""
                end
            end
            return
        end
        local refPos = cam.CFrame.Position
        local char = getPlayerCharacter(LocalPlayer)
        if char then
            local rig = getAimRig(LocalPlayer, char, now)
            local root = rig and rig.root
            if root then
                refPos = root.Position
            end
        end
        local list = {}
        local debris = Workspace:FindFirstChild("Debris")
        if debris then
            local ok, children = pcall(function() return debris:GetChildren() end)
            if ok and children then
                for i = 1, #children do
                    local item = children[i]
                    local gname = item:GetAttribute("GrenadeName")
                    if type(gname) == "string" and gname ~= "" then
                        local part = getGrenadePart(item)
                        if part and part.Position then
                            local dist = (part.Position - refPos).Magnitude
                            if dist <= 150 then
                                list[#list + 1] = { name = gname, dist = dist }
                            end
                        end
                    end
                end
            end
        end
        table.sort(list, function(a, b)
            return a.dist < b.dist
        end)
        local vp = cam.ViewportSize
        local shown = math.min(#list, #warnLabels)
        for i = 1, #warnLabels do
            local txt = warnLabels[i]
            if i <= shown then
                local g = list[i]
                local lower = string.lower(g.name)
                local tag = "ГРАНАТА"
                if string.find(lower, "flash", 1, true) then
                    tag = "ФЛЕШКА"
                elseif string.find(lower, "molotov", 1, true) then
                    tag = "МОЛОТОВ"
                elseif string.find(lower, "decoy", 1, true) then
                    tag = "ДЕКОЙ"
                end
                txt.Text = string.format("%s: %s  ·  %d м", tag, g.name, math.floor(g.dist + 0.5))
                txt.Color = grenadeColor(g.name)
                txt.Position = Vector2.new(vp.X * 0.5, 84 + (i - 1) * 20)
                txt.Visible = true
            elseif txt.Visible then
                txt.Visible = false
                txt.Text = ""
            end
        end
    end
end

local function onFrame(dt)
    if destroyed then
        return
    end
    local cam = Workspace.CurrentCamera
    if not cam then
        return
    end
    dt = dt or (1 / 60)
    local now = os.clock()
    CONFIG._u.players = Players:GetPlayers()
    if refreshBotCharacters then
        refreshBotCharacters(now)
    end
    local localChar = getPlayerCharacter(LocalPlayer)
    local vp = cam.ViewportSize
    CONFIG._u.stepAutoReload(localChar, now)
    CONFIG._u.stepRadar(cam, localChar, now)
    CONFIG._fx.step(now)
    CONFIG._skin.step(now)
    if not CONFIG.util_antiflash and CONFIG._u.flashActive then
        CONFIG._u.clearFlashEffects()
    end
    if CONFIG.util_nofog then
        if Lighting.FogStart ~= 0 then
            Lighting.FogStart = 0
        end
        if Lighting.FogEnd ~= 100000 then
            Lighting.FogEnd = 100000
        end
        CONFIG._smoke.accum = CONFIG._smoke.accum + dt
        if CONFIG._smoke.accum >= 0.1 then
            CONFIG._smoke.accum = 0
            CONFIG._smoke.suppress()
        end
    elseif next(CONFIG._smoke.folders) ~= nil
        or next(CONFIG._smoke.emitters) ~= nil
        or next(CONFIG._smoke.atmospheres) ~= nil
        or next(CONFIG._smoke.postFx) ~= nil then
        CONFIG._smoke.accum = 0
        CONFIG._smoke.restore()
    end

    local rot = cam.CFrame.Rotation
    local chestPos, charLook = nil, nil
    if CONFIG.cam_enabled and localChar and not isPlayerDead(LocalPlayer, localChar) then
        chestPos, charLook = getChestAnchor(localChar, now)
    end
    if chestPos then
        CONFIG._u.fovLock = nil
        if not bodycamWasOn then
            savedFov = CONFIG._u.normalizeFov(cam.FieldOfView)
        end
        bodycamWasOn = true
        local pos = chestPos + charLook * CONFIG.cam_offset
        cam.CFrame = CFrame.new(pos) * rot
        setLocalCharHidden(localChar, true)
        if cam.FieldOfView ~= CONFIG.cam_fov then
            cam.FieldOfView = CONFIG.cam_fov
        end
    elseif bodycamWasOn then
        bodycamWasOn = false
        setLocalCharHidden(nil, false)
        if savedFov then
            cam.FieldOfView = CONFIG._u.normalizeFov(savedFov)
        end
    end

    if not chestPos then
        local lockFov = nil
        if CONFIG.vis_fov_enabled then
            lockFov = CONFIG.vis_fov
        elseif CONFIG.vis_fov_lock then
            lockFov = 70
        end
        CONFIG._u.fovLock = lockFov
        if lockFov then
            if not visFovWasOn then
                savedVisFov = CONFIG._u.normalizeFov(cam.FieldOfView)
                visFovWasOn = true
            end
            if cam.FieldOfView ~= lockFov then
                cam.FieldOfView = lockFov
            end
            if CONFIG._u.fovCam ~= cam then
                if CONFIG._u.fovConn then
                    pcall(function() CONFIG._u.fovConn:Disconnect() end)
                    CONFIG._u.fovConn = nil
                end
                CONFIG._u.fovCam = cam
                local okConn, conn = pcall(function()
                    return cam:GetPropertyChangedSignal("FieldOfView"):Connect(function()
                        local want = CONFIG._u.fovLock
                        if want ~= nil and CONFIG._u.fovCam == cam and cam.Parent ~= nil then
                            if cam.FieldOfView ~= want then
                                pcall(function() cam.FieldOfView = want end)
                            end
                        end
                    end)
                end)
                if okConn then
                    CONFIG._u.fovConn = conn
                end
            end
        elseif visFovWasOn then
            visFovWasOn = false
            if savedVisFov then
                cam.FieldOfView = CONFIG._u.normalizeFov(savedVisFov)
            end
        end
    end

    local aimHeld = CONFIG.aim_enabled
        and isWindowActive()
        and UserInputService:GetFocusedTextBox() == nil
        and (CONFIG.aim_always or isBindDown())
    if aimHeld then
        aimPoint, aimTargetName = findAimTarget(cam, localChar, now)
    else
        aimPoint, aimTargetName = nil, nil
    end

    local aimActive = false
    if aimHeld and aimPoint then
        local mouseResult = CONFIG._u.stepMouseAim(cam, aimPoint, dt)
        if mouseResult == nil then
            local curCF = cam.CFrame
            local from = curCF.Position
            local wantVec = aimPoint - from
            if wantVec.Magnitude > 0.05 then
                local wantDir = wantVec.Unit
                if not aimState.active or not aimState.dir then
                    aimState.active = true
                    aimState.dir = curCF.LookVector
                else
                    local alpha = 1 - math.exp(-dt * 26 / math.max(CONFIG.aim_smooth, 1))
                    local nextDir = aimState.dir:Lerp(wantDir, math.clamp(alpha, 0, 1))
                    if nextDir.Magnitude > 1e-4 then
                        aimState.dir = nextDir.Unit
                    else
                        aimState.dir = wantDir
                    end
                end
                aimState.lostAt = nil
                aimActive = true
                cam.CFrame = CFrame.lookAt(from, from + aimState.dir)
            else
                resetAimState()
            end
        else
            aimActive = mouseResult
        end
    elseif aimHeld and not aimPoint then
        if CONFIG._u.getMouseMover() then
            aimState.sentX = 0
            aimState.sentY = 0
            aimState.prevYaw = nil
            aimState.prevPitch = nil
            aimState.pendingX = 0
            aimState.pendingY = 0
            if aimState.active then
                if not aimState.lostAt then
                    aimState.lostAt = now
                elseif now - aimState.lostAt > AIM_LOST_GRACE then
                    resetAimState()
                end
            end
        elseif aimState.active and aimState.dir then
            if not aimState.lostAt then
                aimState.lostAt = now
            elseif now - aimState.lostAt > AIM_LOST_GRACE then
                resetAimState()
            end
        end
    else
        resetAimState()
    end

    local trigOn = CONFIG._u.stepTrigger(cam, localChar, now)

    if CONFIG._fovCircle then
        if CONFIG.aim_enabled and CONFIG.aim_fovcircle then
            CONFIG._fovCircle.Visible = true
            CONFIG._fovCircle.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
            CONFIG._fovCircle.Radius = CONFIG.aim_fov
            CONFIG._fovCircle.Color = aimActive and COLOR_ACCENT or Color3.fromRGB(255, 255, 255)
        elseif CONFIG._fovCircle.Visible then
            CONFIG._fovCircle.Visible = false
        end
    end
    CONFIG._u.updateCrosshair(vp, aimActive or trigOn)

    espCount = 0
    visibleRootCount = 0
    if DrawingLib then
        local players = CONFIG._u.players or Players:GetPlayers()
        for i = 1, #players do
            local plr = players[i]
            if plr ~= LocalPlayer then
                local st = espStates[plr]
                if not st then
                    local ok, created = pcall(buildEspState)
                    if ok and created then
                        st = created
                        espStates[plr] = st
                    end
                end
                if st then
                    if CONFIG.esp_enabled then
                        if updateEspPlayer(plr, st, cam, vp, now) then
                            espCount = espCount + 1
                            if st.shownPos then
                                visibleRootCount = visibleRootCount + 1
                                visibleRoots[visibleRootCount] = st.shownPos
                            end
                        end
                    else
                        hideEspState(st)
                    end
                end
            end
        end

        for i = 1, #botList do
            local desc = botList[i]
            local st = espStates[desc]
            if not st then
                local ok, created = pcall(buildEspState)
                if ok and created then
                    st = created
                    espStates[desc] = st
                end
            end
            if st then
                if CONFIG.esp_enabled then
                    if updateEspPlayer(desc, st, cam, vp, now) then
                        espCount = espCount + 1
                        if st.shownPos then
                            visibleRootCount = visibleRootCount + 1
                            visibleRoots[visibleRootCount] = st.shownPos
                        end
                    end
                else
                    hideEspState(st)
                end
            end
        end

        if CONFIG.esp_enabled then
            soundPollAccum = soundPollAccum + dt
            if soundPollAccum >= SOUND_POLL_INTERVAL then
                soundPollAccum = 0
                pollSoundMarks(now)
            end
            local localRootPos = nil
            if localChar then
                local lrig = getAimRig(LocalPlayer, localChar, now)
                local lroot = lrig and lrig.root
                if lroot then
                    localRootPos = lroot.Position
                end
            end
            updateSoundMarks(cam, vp, now, visibleRoots, visibleRootCount, localRootPos)
            if CONFIG.esp_grenade_path then
                updateGrenadePaths(cam, vp, now, dt)
            else
                clearGrenades()
            end
        else
            for i = 1, #markStates do
                hideMarkState(markStates[i])
            end
            clearGrenades()
        end
    end

    if not CONFIG.util_grenade_warn then
        CONFIG._u.warnAccum = 0
        CONFIG._u.refreshGrenadeWarnings(cam, now)
    else
        CONFIG._u.warnAccum = CONFIG._u.warnAccum + dt
        if CONFIG._u.warnAccum >= 0.1 then
            CONFIG._u.warnAccum = 0
            CONFIG._u.refreshGrenadeWarnings(cam, now)
        end
    end
    local hud = CONFIG._u.hud
    if hud then
        CONFIG._u.fpsAccum = CONFIG._u.fpsAccum + dt
        CONFIG._u.fpsFrames = CONFIG._u.fpsFrames + 1
        if CONFIG._u.fpsAccum >= 0.25 then
            CONFIG._u.fpsValue = CONFIG._u.fpsFrames / CONFIG._u.fpsAccum
            CONFIG._u.fpsAccum = 0
            CONFIG._u.fpsFrames = 0
            if CONFIG.util_fps then
                local ping = CONFIG._u.readPing()
                local pingText = ping and string.format("  |  PING %d ms", math.floor(ping + 0.5)) or ""
                hud.Text = string.format("FPS %d%s  |  ESP %d", math.floor(CONFIG._u.fpsValue + 0.5), pingText, espCount)
                hud.Position = Vector2.new(10, 10)
                hud.Visible = true
            else
                hud.Visible = false
            end
        elseif not CONFIG.util_fps and hud.Visible then
            hud.Visible = false
        end
    end


    statusAccum = statusAccum + dt
    if statusAccum >= 0.15 and statusLabel then
        statusAccum = 0
        if not DrawingLib then
            statusLabel.Text = "Drawing API недоступен"
        else
            local trigText = ""
            local tg = CONFIG._u.trig
            if CONFIG.trig_enabled and tg.since and tg.targetName then
                trigText = "  ·  Триггер: " .. tg.targetName
            end
            statusLabel.Text = string.format("ESP: %d  ·  Цель: %s%s", espCount, aimTargetName or "—", trigText)
        end
    end
end

local connections = {}
local function track(conn)
    connections[#connections + 1] = conn
    return conn
end

track(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if captureKeybind then
        local target = captureKeybind
        local function finish(value)
            if value then
                CONFIG[target] = value
                saveConfig()
            end
            captureKeybind = false
            refreshBindCache()
            refreshBind()
        end
        if input.UserInputType == Enum.UserInputType.Keyboard then
            if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.RightShift then
                finish(nil)
            elseif input.KeyCode ~= Enum.KeyCode.Unknown then
                finish("key:" .. input.KeyCode.Name)
            end
        elseif input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.MouseButton2
            or input.UserInputType == Enum.UserInputType.MouseButton3 then
            finish("mouse:" .. input.UserInputType.Name)
        end
        return
    end
    if gameProcessed then
        return
    end
    if input.KeyCode == Enum.KeyCode.RightShift then
        setMenuVisible(not main.Visible)
    end
end))

track(UserInputService.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement then
        local mouse = UserInputService:GetMouseLocation()
        if activeSlider then
            activeSlider.update(mouse.X)
        end
        if draggingWindow then
            local cam = Workspace.CurrentCamera
            local vp = (cam and cam.ViewportSize) or Vector2.new(1920, 1080)
            local nx = math.clamp(mouse.X - draggingWindow.offset.X, 0, math.max(0, vp.X - MENU_W))
            local ny = math.clamp(mouse.Y - draggingWindow.offset.Y, 0, math.max(0, vp.Y - MENU_H))
            main.Position = UDim2.fromOffset(nx, ny)
        end
    end
end))

track(UserInputService.InputEnded:Connect(function(input, gameProcessed)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        if activeSlider then
            activeSlider = nil
            saveConfig()
        end
        draggingWindow = nil
    end
end))

track(header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        local mouse = UserInputService:GetMouseLocation()
        local absPos = main.AbsolutePosition
        draggingWindow = { offset = Vector2.new(mouse.X - absPos.X, mouse.Y - absPos.Y) }
    end
end))

track(Players.PlayerRemoving:Connect(function(plr)
    local st = espStates[plr]
    if st then
        destroyEspState(st)
        espStates[plr] = nil
    end
end))

local api
local function destroy()
    if destroyed then
        return
    end
    destroyed = true
    pcall(CONFIG._u.trigRelease)
    saveConfig()
    pcall(function() RunService:UnbindFromRenderStep(RENDER_STEP_NAME) end)
    for _, conn in ipairs(connections) do
        pcall(function() conn:Disconnect() end)
    end
    for plr, st in pairs(espStates) do
        destroyEspState(st)
        espStates[plr] = nil
    end
    for i = 1, #markStates do
        destroyMarkState(markStates[i])
        markStates[i] = nil
    end
    table.clear(soundMarks)
    table.clear(fireMarkByFolder)
    clearGrenades()
    table.clear(botDescriptors)
    table.clear(botList)
    botScanAt = -math.huge
    if CONFIG._fovCircle then
        pcall(function() CONFIG._fovCircle:Remove() end)
        CONFIG._fovCircle = nil
    end
    if CONFIG._u.crosshair then
        for i = 1, #CONFIG._u.crosshair do
            pcall(function() CONFIG._u.crosshair[i]:Remove() end)
        end
        CONFIG._u.crosshair = nil
    end
    if CONFIG._u.hud then
        pcall(function() CONFIG._u.hud:Remove() end)
        CONFIG._u.hud = nil
    end
    if CONFIG._u.warnLabels then
        for i = 1, #CONFIG._u.warnLabels do
            pcall(function() CONFIG._u.warnLabels[i]:Remove() end)
        end
        CONFIG._u.warnLabels = nil
    end
    local radar = CONFIG._u.radar
    if radar then
        CONFIG._u.radar = nil
        pcall(function() radar.bg:Remove() end)
        pcall(function() radar.border:Remove() end)
        pcall(function() radar.center:Remove() end)
        for i = 1, #radar.dots do
            pcall(function() radar.dots[i]:Remove() end)
        end
    end
    setLocalCharHidden(nil, false)
    resetAimState()
    CONFIG._u.fovLock = nil
    if CONFIG._u.fovConn then
        pcall(function() CONFIG._u.fovConn:Disconnect() end)
        CONFIG._u.fovConn = nil
    end
    CONFIG._u.fovCam = nil
    if bodycamWasOn and savedFov then
        local cam = Workspace.CurrentCamera
        if cam then
            pcall(function() cam.FieldOfView = CONFIG._u.normalizeFov(savedFov) end)
        end
        bodycamWasOn = false
    end
    if visFovWasOn and savedVisFov then
        local cam = Workspace.CurrentCamera
        if cam then
            pcall(function() cam.FieldOfView = CONFIG._u.normalizeFov(savedVisFov) end)
        end
        visFovWasOn = false
    end
    destroyVisuals()
    pcall(function() gui:Destroy() end)
    local env = getExecutorEnv()
    if env and env.FLauncherRB == api then
        env.FLauncherRB = nil
    end
    print("[F Launcher RB] выгружен")
end

api = { destroy = destroy }
if execEnv then
    execEnv.FLauncherRB = api
end
unloadBtn.MouseButton1Click:Connect(destroy)

RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Last.Value, onFrame)

local execName = "executor"
if type(identifyexecutor) == "function" then
    local ok, name = pcall(identifyexecutor)
    if ok and type(name) == "string" then
        execName = name
    end
end
if not DrawingLib then
    warn("[F Launcher RB] Drawing API не найден — ESP и круг FOV отключены")
end
-- 67 я люблю дипсик
end)()
