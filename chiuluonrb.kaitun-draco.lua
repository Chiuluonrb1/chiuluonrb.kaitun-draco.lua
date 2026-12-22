-- ============================================================================
-- HRB | CHỊU LUÔN RB - KAITUN DRACO
-- ScriptFileName: chiuluonrb.kaitun-draco.lua
-- ScriptTag: chiuluonrbkaitundraco
-- Loader: loadstring(game:HttpGet("https://raw.githubusercontent.com/Chiuluonrb/kaitun-draco/main/chiuluonrb.kaitun-draco.lua"))()
-- ============================================================================

if not game:IsLoaded() then
    game.Loaded:Wait()
end
task.wait(1.0)

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()

local function resolveGuiParent()
    local pgui = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 15)
    if pgui then
        return pgui
    end
    local huiFn = (getgenv and getgenv().gethui) or gethui or get_hidden_gui
    if type(huiFn) == "function" then
        local ok, hiddenGui = pcall(huiFn)
        if ok and hiddenGui then
            return hiddenGui
        end
    end
    return nil
end

local PlayerGui = resolveGuiParent()

local Config = {
    ScriptFileName = "chiuluonrb.kaitun-draco.lua",
    ScriptTag = "chiuluonrbkaitundraco",
    Title = "Chịu Luôn RB - KAITUN DRACO",
    MainHeader = "HRB | Chịu Luôn RB - KAITUN DRACO",
    GetKeyLink = "https://link-get-key-cua-ban.example/kaitun-draco",
    ValidKeys = {
        ["DRACO-VIP-2026"] = true,
        ["KAITUN-HRB-FREE"] = true,
        ["CHIU-LUON-RB"] = true,
    },
    AllowAnyNonEmptyKey = true,
    CherryBlossomBgAssetId = "rbxassetid://0",
    MaxFruitValueForRaid = 1000000,
    MaxPullDistance = 155,
    SafeAttackDist = 18,
    DragonTalonFullMastery = 350,
    TalonPopupCooldown = 999999,
    ExplicitData = {
        Attributes = {
            "DragonTalonFullZXC",
            "DragonTalonV3Unlocked",
            "DracoV3Unlocked",
            "DragonEggCollected",
        },
        DataFlags = {
            "DragonTalonFullZXC",
            "DragonTalonV3",
            "DracoV3",
        },
        RaceTierAttrs = {
            "DracoRaceTier",
            "RaceTier",
            "DragonRaceTier",
        },
        HydraHeartAttrs = {
            "HydraHeartPulled",
            "PulledHeartToHydra",
        },
    },
    Presets = {
        Option1 = { Name = "1v 2d 1x", Yellow = 1, Red = 2, Blue = 1 },
        Option2 = { Name = "1v 2x 1d", Yellow = 1, Blue = 2, Red = 1 },
    },
    OrderedSteps = {
        "Step1_SeaAndPortal",
        "Step2_DragonTalonCheck",
        "Step3_BeltsD1ToD8",
        "Step4_VolcanoMagnetAndRaid",
        "Step5_DragonWeapons500",
        "Step6_DracoRaceV1ToV3",
        "Step7_DracoV4Torch",
        "Step8_GearAndStableLoop",
    },
}

if getgenv then
    getgenv().HRB_KAITUN_DRACO_META = {
        file = Config.ScriptFileName,
        tag = Config.ScriptTag,
        loadedAt = os.clock(),
    }
end

local RuntimeState = {
    IsUnlocked = false,
    KaitunEnabled = true,       -- Mặc định bật sau Get Key
    SelectedOption = 0,         -- Mặc định tắt cả 2 hướng (0 = chưa chọn, 1 = 1v 2d 1x, 2 = 1v 2x 1d)
    StepIndex = 1,
    StepToken = 0,
    ActiveStepName = "",
    CurrentTask = "Đang chờ kích hoạt Kaitun...",
    LoopDelay = 1.5,

    ManualControlLocked = false,
    ActiveBlockingPrompt = nil,
    TalonPromptDismissed = false,
    TalonPromptDismissedAt = 0,
    HydraHeartPromptDismissed = false,

    -- Dữ liệu đọc tường minh (không đoán/mò remote)
    SeaId = 0,
    HasPortalAccess = true,
    EquippedMeleeName = "",
    EquippedMeleeIsDragonTalon = false,
    UsingOtherMelee = false,
    DragonTalonFullZXC = false,
    DragonEggCollected = false,
    TalonCheckSource = "EXPLICIT_NONE",
    LastGateDecision = "ALLOW_INIT",

    BeltCount = 0,
    BeltColor = "Chưa rõ",
    NeedsFruitTradeBelt = false,
    NeedsRandomDropBelt = false,
    NeedsEliteCount = 0,
    HasVolcanicMagnet = false,
    DragonheartMastery = 0,
    DragonstormMastery = 0,
    HallowScytheMastery = 0,
    DracoRaceTier = 0,
    HasHydraHeartPull = false,
    V4TorchCompleted = false,
    Beli = 0,
    Fragments = 0,
}

local function getSessionKey()
    return tostring(LocalPlayer.UserId) .. "_" .. tostring(game.JobId)
end

local function claimStepToken(stepName)
    RuntimeState.StepToken += 1
    RuntimeState.ActiveStepName = stepName
    return RuntimeState.StepToken
end

-- ----------------------------------------------------------------------------
-- ĐỌC DỮ LIỆU TƯỜNG MINH (KHÔNG ĐOÁN/MÒ REMOTE) + LOG 1 DÒNG ĐỐI CHIẾU
-- ----------------------------------------------------------------------------
local StateReader = {}

function StateReader.detectSea()
    local placeId = game.PlaceId
    if placeId == 2753915549 then
        RuntimeState.SeaId = 1
    elseif placeId == 4442272183 then
        RuntimeState.SeaId = 2
    elseif placeId == 7449423635 then
        RuntimeState.SeaId = 3
    else
        local mapFolder = workspace:FindFirstChild("Map")
        if mapFolder and (mapFolder:FindFirstChild("TikiOutpost") or mapFolder:FindFirstChild("Hydra") or mapFolder:FindFirstChild("HauntedCastle")) then
            RuntimeState.SeaId = 3
        end
    end
    return RuntimeState.SeaId
end

local function isDragonTalonToolName(lname)
    return string.find(lname, "dragon talon") ~= nil
        or string.find(lname, "dragon_talon") ~= nil
        or string.find(lname, "talon") ~= nil
end

local function isMeleeTool(tool)
    if not tool or not tool:IsA("Tool") then return false end
    if tool.ToolTip == "Melee" then return true end
    local lname = string.lower(tool.Name)
    local keywords = {
        "combat", "kungfu", "sharkman", "godhuman", "sanguine",
        "death step", "electric claw", "superhuman", "dragon breath",
        "dragon talon", "talon", "black leg", "electro", "fishman"
    }
    for _, kw in ipairs(keywords) do
        if string.find(lname, kw) then
            return true
        end
    end
    return false
end

local function checkGuiHasZXC()
    local pgui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not pgui then return false end
    local hasZ, hasX, hasC = false, false, false
    pcall(function()
        for _, desc in ipairs(pgui:GetDescendants()) do
            if desc:IsA("TextLabel") or desc:IsA("TextButton") then
                local txt = string.upper(tostring(desc.Text or ""))
                if txt == "Z" or string.find(txt, "^%[Z%]") then hasZ = true end
                if txt == "X" or string.find(txt, "^%[X%]") then hasX = true end
                if txt == "C" or string.find(txt, "^%[C%]") then hasC = true end
            end
        end
    end)
    return hasZ and hasX and hasC
end

local function readExplicitRaceTier()
    local tier = 0
    for _, attrName in ipairs(Config.ExplicitData.RaceTierAttrs) do
        local v = tonumber(LocalPlayer:GetAttribute(attrName) or 0) or 0
        if v > tier then tier = v end
    end
    local dataFolder = LocalPlayer:FindFirstChild("Data")
    if dataFolder then
        local raceVal = dataFolder:FindFirstChild("Race")
        if raceVal and raceVal:IsA("ValueBase") then
            local rtxt = string.lower(tostring(raceVal.Value))
            if string.find(rtxt, "draco") or string.find(rtxt, "dragon") then
                if string.find(rtxt, "v4") then tier = math.max(tier, 4)
                elseif string.find(rtxt, "v3") then tier = math.max(tier, 3)
                elseif string.find(rtxt, "v2") then tier = math.max(tier, 2)
                elseif string.find(rtxt, "v1") then tier = math.max(tier, 1)
                end
            end
        end
        local rTier = dataFolder:FindFirstChild("DracoRaceTier") or dataFolder:FindFirstChild("RaceTier")
        if rTier and rTier:IsA("ValueBase") then
            tier = math.max(tier, tonumber(rTier.Value) or 0)
        end
    end
    return tier
end

function StateReader.evaluateDragonTalonState()
    local foundFull = false
    local source = "EXPLICIT_NONE"
    local equippedName = ""
    local equippedIsTalon = false
    local usingOther = false

    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")

    if char then
        for _, item in ipairs(char:GetChildren()) do
            if isMeleeTool(item) then
                equippedName = item.Name
                if isDragonTalonToolName(string.lower(item.Name)) then
                    equippedIsTalon = true
                else
                    usingOther = true
                end
                break
            end
        end
    end

    -- 1. Cờ Attribute tường minh
    for _, attrName in ipairs(Config.ExplicitData.Attributes) do
        if LocalPlayer:GetAttribute(attrName) == true then
            if attrName == "DragonEggCollected" then
                RuntimeState.DragonEggCollected = true
            else
                foundFull = true
                source = "ATTR:" .. attrName
            end
        end
    end

    -- 2. Cờ BoolValue & tiền trong Data
    local dataFolder = LocalPlayer:FindFirstChild("Data")
    if dataFolder then
        for _, flagName in ipairs(Config.ExplicitData.DataFlags) do
            local flag = dataFolder:FindFirstChild(flagName)
            if flag and flag:IsA("BoolValue") and flag.Value then
                foundFull = true
                source = "DATA:" .. flagName
            end
        end
        local beliVal = dataFolder:FindFirstChild("Beli")
        if beliVal and beliVal:IsA("ValueBase") then RuntimeState.Beli = tonumber(beliVal.Value) or 0 end
        local fragVal = dataFolder:FindFirstChild("Fragments")
        if fragVal and fragVal:IsA("ValueBase") then RuntimeState.Fragments = tonumber(fragVal.Value) or 0 end
    end

    -- 3. Kiểm tra Tool Võ Rồng trong Character / Backpack (Mastery / Moves / UI)
    local function inspectBag(bag, isEquippedBag)
        if not bag then return end
        for _, item in ipairs(bag:GetChildren()) do
            if item:IsA("Tool") and isDragonTalonToolName(string.lower(item.Name)) then
                if item:GetAttribute("FullZXC") == true or item:GetAttribute("UnlockedZXC") == true then
                    foundFull = true
                    source = "TOOL_ATTR"
                end
                local mastery = tonumber(item:GetAttribute("Mastery") or item:GetAttribute("Level") or 0) or 0
                local mVal = item:FindFirstChild("Level") or item:FindFirstChild("Mastery")
                if mVal and mVal:IsA("ValueBase") then
                    mastery = math.max(mastery, tonumber(mVal.Value) or 0)
                end
                if mastery >= Config.DragonTalonFullMastery then
                    foundFull = true
                    source = "TOOL_MASTERY"
                end
                local skillsFolder = item:FindFirstChild("Skills") or item:FindFirstChild("Moves")
                if skillsFolder and skillsFolder:FindFirstChild("Z") and skillsFolder:FindFirstChild("X") and skillsFolder:FindFirstChild("C") then
                    foundFull = true
                    source = "TOOL_MOVES"
                end
                if isEquippedBag and checkGuiHasZXC() then
                    foundFull = true
                    source = "EQUIPPED_UI_ZXC"
                end
            end
        end
    end

    inspectBag(char, true)
    inspectBag(backpack, false)

    -- 4. Tộc Draco V3 trở lên coi như đã qua giai đoạn Võ Rồng cơ bản
    local raceTier = readExplicitRaceTier()
    RuntimeState.DracoRaceTier = raceTier
    if not foundFull and raceTier >= 3 then
        foundFull = true
        source = "DRACO_V3_EXPLICIT"
    end

    -- 5. Cờ kéo tim Hydra tường minh
    for _, hAttr in ipairs(Config.ExplicitData.HydraHeartAttrs) do
        if LocalPlayer:GetAttribute(hAttr) == true then
            RuntimeState.HasHydraHeartPull = true
        end
    end

    RuntimeState.EquippedMeleeName = equippedName
    RuntimeState.EquippedMeleeIsDragonTalon = equippedIsTalon
    RuntimeState.UsingOtherMelee = usingOther
    RuntimeState.DragonTalonFullZXC = foundFull
    RuntimeState.TalonCheckSource = source

    return foundFull, equippedIsTalon, usingOther, raceTier
end

function StateReader.logOneLine(reason)
    RuntimeState.LastGateDecision = tostring(reason or "SYNC")
    print(string.format(
        "[%s] melee=%s | zxc=%s(%s) | dracoTier=%d | step=%d | decision=%s",
        Config.ScriptTag,
        tostring(RuntimeState.EquippedMeleeName ~= "" and RuntimeState.EquippedMeleeName or "NONE"),
        tostring(RuntimeState.DragonTalonFullZXC),
        tostring(RuntimeState.TalonCheckSource),
        tonumber(RuntimeState.DracoRaceTier) or 0,
        tonumber(RuntimeState.StepIndex) or 0,
        RuntimeState.LastGateDecision
    ))
end

function StateReader.refreshAll(tag)
    StateReader.detectSea()
    StateReader.evaluateDragonTalonState()
    StateReader.logOneLine("REFRESH#" .. tostring(tag or "SYNC"))
end

-- ----------------------------------------------------------------------------
-- POPUP CHỮ XANH LÁ + NÚT "BIẾT RỒI" (CHỐNG LẶP)
-- ----------------------------------------------------------------------------
local function showGreenBlockingPopup(titleText, messageText, onAck)
    if not PlayerGui then return end
    if RuntimeState.ActiveBlockingPrompt then return end

    RuntimeState.ManualControlLocked = true

    local gui = Instance.new("ScreenGui")
    gui.Name = "HRB_GreenLock_UI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 10000
    gui.Parent = PlayerGui
    RuntimeState.ActiveBlockingPrompt = gui

    local box = Instance.new("Frame")
    box.Size = UDim2.new(0.82, 0, 0, 220)
    box.Position = UDim2.new(0.09, 0, 0.5, -110)
    box.BackgroundColor3 = Color3.fromRGB(14, 24, 20)
    box.BorderSizePixel = 0
    box.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 14)
    corner.Parent = box

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -24, 0, 32)
    title.Position = UDim2.new(0, 12, 0, 12)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.TextSize = 15
    title.TextColor3 = Color3.fromRGB(74, 222, 128)
    title.Text = titleText
    title.Parent = box

    local body = Instance.new("TextLabel")
    body.Size = UDim2.new(1, -28, 0, 102)
    body.Position = UDim2.new(0, 14, 0, 48)
    body.BackgroundTransparency = 1
    body.TextWrapped = true
    body.Font = Enum.Font.GothamBold
    body.TextSize = 14
    body.TextColor3 = Color3.fromRGB(74, 222, 128)
    body.Text = messageText
    body.Parent = box

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 160, 0, 42)
    btn.Position = UDim2.new(0.5, -80, 1, -56)
    btn.BackgroundColor3 = Color3.fromRGB(22, 163, 74)
    btn.BorderSizePixel = 0
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 15
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Text = "Biết rồi"
    btn.Parent = box

    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 10)
    btnCorner.Parent = btn

    btn.MouseButton1Click:Connect(function()
        if RuntimeState.ActiveBlockingPrompt then
            RuntimeState.ActiveBlockingPrompt:Destroy()
            RuntimeState.ActiveBlockingPrompt = nil
        end
        RuntimeState.ManualControlLocked = false
        if onAck then
            onAck()
        end
    end)
end

-- ----------------------------------------------------------------------------
-- XOAY 4 NHÓM (NÚI LỬA & SỰ KIỆN BIỂN) + SWEEP CÓ KIỂM TRA SEA
-- ----------------------------------------------------------------------------
local CombatEngine = {}

local SkillGroups = {
    { key = "melee", skills = { "Z", "X", "C" } },
    { key = "fruit", skills = { "Z", "X", "C" } },
    { key = "sword", skills = { "Z", "X" } },
    { key = "gun",   skills = { "Z", "X" } },
}

function CombatEngine.equipKeyword(keyword)
    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not char or not backpack then return end
    local lkey = string.lower(keyword)
    for _, t in ipairs(char:GetChildren()) do
        if t:IsA("Tool") and string.find(string.lower(t.Name), lkey) then return t end
    end
    for _, t in ipairs(backpack:GetChildren()) do
        if t:IsA("Tool") and string.find(string.lower(t.Name), lkey) then
            pcall(function() t.Parent = char end)
            return t
        end
    end
end

function CombatEngine.rotateFourGroupsOnce(reason)
    local group = SkillGroups[math.random(1, #SkillGroups)]
    local skill = group.skills[math.random(1, #group.skills)]
    CombatEngine.equipKeyword(group.key)
    RuntimeState.CurrentTask = string.format("%s [%s - %s]", tostring(reason or "Xoay 4 nhóm"), group.key, skill)
    pcall(function()
        local rem = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("CommF_")
        if rem then
            rem:InvokeServer("Skill", skill)
        end
    end)
    task.wait(0.55)
end

function CombatEngine.clearLava()
    pcall(function()
        for _, obj in ipairs(workspace:GetDescendants()) do
            if obj:IsA("BasePart") and string.find(string.lower(obj.Name), "lava") then
                obj:Destroy()
            end
        end
    end)
end

function CombatEngine.sweepIfValidSea(requiredSea, maxPull, safeDist)
    if StateReader.detectSea() ~= requiredSea then
        return false
    end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local enemies = workspace:FindFirstChild("Enemies")
    if not hrp or not enemies then return false end
    for _, mob in ipairs(enemies:GetChildren()) do
        local root = mob:FindFirstChild("HumanoidRootPart")
        local hum = mob:FindFirstChildOfClass("Humanoid")
        if root and hum and hum.Health > 0 then
            local dist = (root.Position - hrp.Position).Magnitude
            if dist <= (maxPull or Config.MaxPullDistance) and dist > (safeDist or Config.SafeAttackDist) then
                pcall(function()
                    root.CFrame = CFrame.new(hrp.Position + hrp.CFrame.LookVector * (safeDist or Config.SafeAttackDist))
                end)
            end
        end
    end
    return true
end

-- ----------------------------------------------------------------------------
-- BỘ ĐIỀU PHỐI ĐỘC QUYỀN TỪNG BƯỚC (TÁCH RIÊNG GATE VÕ RỒNG & GATE KÉO TIM)
-- ----------------------------------------------------------------------------
local function runCurrentStep()
    local token = claimStepToken(Config.OrderedSteps[RuntimeState.StepIndex] or "Step1_SeaAndPortal")
    local step = RuntimeState.ActiveStepName

    if step == "Step1_SeaAndPortal" then
        if StateReader.detectSea() ~= 3 then
            RuntimeState.CurrentTask = "1/8: Đang kiểm tra / chuyển sang Sea 3..."
            task.wait(1.5)
            return
        end
        RuntimeState.StepIndex = 2

    elseif step == "Step2_DragonTalonCheck" then
        local hasZXC, equippedIsTalon, usingOther, raceTier = StateReader.evaluateDragonTalonState()

        if hasZXC or raceTier >= 3 then
            StateReader.logOneLine("ALLOW_TALON_DONE_OR_DRACO_V3")
            RuntimeState.StepIndex = 3
            return
        end

        if usingOther and not equippedIsTalon then
            StateReader.logOneLine("ALLOW_OTHER_MELEE")
            RuntimeState.CurrentTask = "2/8: Đang dùng võ khác (" .. tostring(RuntimeState.EquippedMeleeName) .. ") - bỏ qua cảnh báo Võ Rồng"
            CombatEngine.sweepIfValidSea(3, Config.MaxPullDistance, Config.SafeAttackDist)
            return
        end

        if equippedIsTalon then
            local now = os.clock()
            local dismissedRecently = RuntimeState.TalonPromptDismissed and (now - RuntimeState.TalonPromptDismissedAt) < Config.TalonPopupCooldown
            if not dismissedRecently then
                StateReader.logOneLine("BLOCK_TALON_MISSING_ZXC")
                showGreenBlockingPopup(
                    "YÊU CẦU VÕ RỒNG Z X C",
                    "Bạn phải có võ rồng nâng full chiêu z x c để kaitun chạy tiếp!!",
                    function()
                        RuntimeState.TalonPromptDismissed = true
                        RuntimeState.TalonPromptDismissedAt = os.clock()
                        if getgenv then
                            getgenv()["HRB_TALON_DISMISSED_" .. getSessionKey()] = true
                        end
                    end
                )
            else
                StateReader.logOneLine("ALLOW_TALON_DISMISSED")
            end
            return
        end

        StateReader.logOneLine("ALLOW_NO_MELEE_EQUIPPED")
        RuntimeState.StepIndex = 3

    elseif step == "Step3_BeltsD1ToD8" then
        if RuntimeState.BeltCount >= 8 then
            RuntimeState.StepIndex = 4
            return
        end
        if RuntimeState.NeedsFruitTradeBelt then
            showGreenBlockingPopup("NHẬN ĐAI", "Bạn cần trade 1 trái bất kì để nhận đai!")
            return
        end
        if RuntimeState.NeedsRandomDropBelt then
            showGreenBlockingPopup("NHẬN ĐAI", "Bạn cần quay trái rồi vứt cho acc phụ hay player khác rồi đưa lại cho bạn để nhận đai!")
            return
        end
        CombatEngine.rotateFourGroupsOnce("Sự kiện biển / Đai D1-D8")
        CombatEngine.sweepIfValidSea(3, Config.MaxPullDistance, Config.SafeAttackDist)

    elseif step == "Step4_VolcanoMagnetAndRaid" then
        CombatEngine.clearLava()
        CombatEngine.rotateFourGroupsOnce("Bịt lỗ thủng núi lửa")
        CombatEngine.sweepIfValidSea(3, Config.MaxPullDistance, Config.SafeAttackDist)
        RuntimeState.StepIndex = 5

    elseif step == "Step5_DragonWeapons500" then
        if RuntimeState.DragonheartMastery < 500 then
            CombatEngine.equipKeyword("dragonheart")
            CombatEngine.sweepIfValidSea(3, Config.MaxPullDistance, Config.SafeAttackDist)
            return
        end
        if RuntimeState.DragonstormMastery < 500 then
            CombatEngine.equipKeyword("dragonstorm")
            CombatEngine.sweepIfValidSea(3, Config.MaxPullDistance, Config.SafeAttackDist)
            return
        end
        RuntimeState.StepIndex = 6

    elseif step == "Step6_DracoRaceV1ToV3" then
        if RuntimeState.DracoRaceTier < 3 then
            CombatEngine.equipKeyword("melee")
            CombatEngine.sweepIfValidSea(3, Config.MaxPullDistance, Config.SafeAttackDist)
            return
        end
        -- Gate kéo tim Hydra tách biệt hoàn toàn khỏi Gate Võ Rồng
        if not RuntimeState.HasHydraHeartPull and not RuntimeState.HydraHeartPromptDismissed then
            StateReader.logOneLine("BLOCK_HYDRA_HEART_PULL")
            showGreenBlockingPopup(
                "KÉO TIM HYDRA",
                "Bạn phải tự kéo tim về hyra admin không hỗ trợ, bạn có thể vào shop admin đặt đơn kéo tim về tiki/hydra giá 50k để kaitun hoạt động tiếp!!",
                function()
                    RuntimeState.HydraHeartPromptDismissed = true
                end
            )
            return
        end
        StateReader.logOneLine("ALLOW_HYDRA_HEART_GATE")
        RuntimeState.StepIndex = 7

    elseif step == "Step7_DracoV4Torch" then
        if RuntimeState.V4TorchCompleted then
            RuntimeState.StepIndex = 8
            return
        end
        RuntimeState.CurrentTask = "7/8: Thử thách thắp đèn V4"
        task.wait(1.2)

    elseif step == "Step8_GearAndStableLoop" then
        CombatEngine.sweepIfValidSea(3, Config.MaxPullDistance, Config.SafeAttackDist)
        task.wait(0.8)
    end

    if token ~= RuntimeState.StepToken then
        return
    end
end

local function startMainLoop()
    task.spawn(function()
        local delays = { 1.4, 1.0, 0.75, 0.6 }
        for _, d in ipairs(delays) do
            RuntimeState.LoopDelay = d
            task.wait(0.3)
        end

        local tick = 0
        while true do
            tick += 1
            if tick % 10 == 1 then
                pcall(StateReader.refreshAll, "LOOP#" .. tostring(tick))
            end

            if not RuntimeState.IsUnlocked then
                task.wait(0.8)
            elseif not RuntimeState.KaitunEnabled then
                task.wait(0.7)
            elseif RuntimeState.ManualControlLocked then
                task.wait(0.5)
            else
                local ok, err = pcall(runCurrentStep)
                if not ok then
                    warn("[HRB-ERR]", err)
                    task.wait(1.0)
                end
            end
            task.wait(RuntimeState.LoopDelay)
        end
    end)
end

-- ----------------------------------------------------------------------------
-- GIAO DIỆN MENU CHÍNH & GET KEY
-- ----------------------------------------------------------------------------
local function addCorner(inst, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r)
    c.Parent = inst
end

local function makeDraggable(frame, handle)
    local dragTarget = handle or frame
    local dragging, dragInput, dragStart, startPos
    dragTarget.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    dragTarget.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType.Touch then dragInput = input end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if input == dragInput and dragging then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

local function buildMainMenu()
    if not PlayerGui then return end
    local gui = Instance.new("ScreenGui")
    gui.Name = "HRB_KaitunDraco_MainUI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 999
    gui.Parent = PlayerGui

    local win = Instance.new("Frame")
    win.Size = UDim2.new(0.84, 0, 0.84, 0)
    win.Position = UDim2.new(0.08, 0, 0.08, 0)
    win.BackgroundColor3 = Color3.fromRGB(48, 20, 56)
    win.BackgroundTransparency = 0.15
    win.Parent = gui
    addCorner(win, 16)

    local top = Instance.new("Frame")
    top.Size = UDim2.new(0, 440, 0, 42)
    top.Position = UDim2.new(0.5, -220, 0, 14)
    top.BackgroundColor3 = Color3.fromRGB(45, 14, 54)
    top.Parent = win
    addCorner(top, 10)
    makeDraggable(win, top)

    local header = Instance.new("TextLabel")
    header.Size = UDim2.new(1, -20, 1, 0)
    header.Position = UDim2.new(0, 10, 0, 0)
    header.BackgroundTransparency = 1
    header.Font = Enum.Font.GothamBold
    header.TextSize = 15
    header.TextColor3 = Color3.fromRGB(255, 255, 255)
    header.Text = Config.MainHeader
    header.Parent = top

    local panel = Instance.new("Frame")
    panel.Size = UDim2.new(0.76, 0, 0.68, 0)
    panel.Position = UDim2.new(0.12, 0, 0.22, 0)
    panel.BackgroundColor3 = Color3.fromRGB(58, 22, 64)
    panel.BackgroundTransparency = 0.28
    panel.Parent = win
    addCorner(panel, 14)

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 10)
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    layout.Parent = panel

    local function createSwitchRow(order, titleText, subText, activeColor, initialState, onToggle)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -24, 0, 68)
        row.LayoutOrder = order
        row.BackgroundColor3 = Color3.fromRGB(72, 30, 78)
        row.BackgroundTransparency = 0.25
        row.Parent = panel
        addCorner(row, 10)

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, -96, 0, 24)
        title.Position = UDim2.new(0, 14, 0, subText and 9 or 22)
        title.BackgroundTransparency = 1
        title.Font = Enum.Font.GothamBold
        title.TextSize = 15
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.TextColor3 = Color3.fromRGB(255, 255, 255)
        title.Text = titleText
        title.Parent = row

        if subText then
            local sub = Instance.new("TextLabel")
            sub.Size = UDim2.new(1, -96, 0, 20)
            sub.Position = UDim2.new(0, 14, 0, 34)
            sub.BackgroundTransparency = 1
            sub.Font = Enum.Font.GothamBold
            sub.TextSize = 12
            sub.TextXAlignment = Enum.TextXAlignment.Left
            sub.TextColor3 = Color3.fromRGB(254, 240, 138)
            sub.Text = subText
            sub.Parent = row
        end

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 62, 0, 32)
        btn.Position = UDim2.new(1, -76, 0.5, -16)
        btn.BackgroundColor3 = initialState and activeColor or Color3.fromRGB(95, 92, 105)
        btn.Text = ""
        btn.Parent = row
        addCorner(btn, 999)

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 26, 0, 26)
        knob.Position = initialState and UDim2.new(1, -29, 0.5, -13) or UDim2.new(0, 3, 0.5, -13)
        knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        knob.Parent = btn
        addCorner(knob, 999)

        local state = initialState
        local function setState(newState, fire)
            state = newState
            btn.BackgroundColor3 = state and activeColor or Color3.fromRGB(95, 92, 105)
            knob.Position = state and UDim2.new(1, -29, 0.5, -13) or UDim2.new(0, 3, 0.5, -13)
            if fire and onToggle then onToggle(state) end
        end

        btn.MouseButton1Click:Connect(function() setState(not state, true) end)
        return setState
    end

    local setOpt1, setOpt2
    createSwitchRow(1, "Bật Kích hoạt tool Kaitun", nil, Color3.fromRGB(34, 197, 94), RuntimeState.KaitunEnabled, function(s)
        RuntimeState.KaitunEnabled = s
    end)
    setOpt1 = createSwitchRow(2, "Lựa chọn 1: 1v 2d 1x", "(1 Gear Vàng - 2 Gear Đỏ - 1 Gear Xanh)", Color3.fromRGB(236, 72, 153), false, function(s)
        if s then
            RuntimeState.SelectedOption = 1
            if setOpt2 then setOpt2(false, false) end
        elseif RuntimeState.SelectedOption == 1 then
            RuntimeState.SelectedOption = 0
        end
    end)
    setOpt2 = createSwitchRow(3, "Lựa chọn 2: 1v 2x 1d", "(1 Gear Vàng - 2 Gear Xanh - 1 Gear Đỏ)", Color3.fromRGB(236, 72, 153), false, function(s)
        if s then
            RuntimeState.SelectedOption = 2
            if setOpt1 then setOpt1(false, false) end
        elseif RuntimeState.SelectedOption == 2 then
            RuntimeState.SelectedOption = 0
        end
    end)

    startMainLoop()
end

local function buildGatewayMenu()
    if not PlayerGui then return end
    local gui = Instance.new("ScreenGui")
    gui.Name = "HRB_Gateway_UI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 999
    gui.Parent = PlayerGui

    local card = Instance.new("Frame")
    card.Size = UDim2.new(0.82, 0, 0, 260)
    card.Position = UDim2.new(0.09, 0, 0.5, -130)
    card.BackgroundColor3 = Color3.fromRGB(20, 11, 36)
    card.Parent = gui
    addCorner(card, 18)
    makeDraggable(card)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -32, 0, 36)
    title.Position = UDim2.new(0, 16, 0, 22)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.TextSize = 19
    title.TextColor3 = Color3.fromRGB(255, 255, 255)
    title.Text = Config.Title
    title.Parent = card

    local keyInput = Instance.new("TextBox")
    keyInput.Size = UDim2.new(1, -48, 0, 46)
    keyInput.Position = UDim2.new(0, 24, 0, 76)
    keyInput.BackgroundColor3 = Color3.fromRGB(29, 21, 44)
    keyInput.Font = Enum.Font.Gotham
    keyInput.TextSize = 14
    keyInput.PlaceholderText = "Nhập key của bạn tại đây..."
    keyInput.TextColor3 = Color3.fromRGB(255, 255, 255)
    keyInput.Parent = card
    addCorner(keyInput, 10)

    local verifyBtn = Instance.new("TextButton")
    verifyBtn.Size = UDim2.new(1, -48, 0, 46)
    verifyBtn.Position = UDim2.new(0, 24, 0, 186)
    verifyBtn.BackgroundColor3 = Color3.fromRGB(139, 92, 246)
    verifyBtn.Font = Enum.Font.GothamBold
    verifyBtn.TextSize = 14
    verifyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    verifyBtn.Text = "Xác nhận key"
    verifyBtn.Parent = card
    addCorner(verifyBtn, 10)

    verifyBtn.MouseButton1Click:Connect(function()
        local cleaned = string.match(tostring(keyInput.Text or ""), "^%s*(.-)%s*$")
        if cleaned ~= "" and (Config.ValidKeys[cleaned] or (Config.AllowAnyNonEmptyKey and #cleaned >= 3)) then
            RuntimeState.IsUnlocked = true
            gui:Destroy()
            buildMainMenu()
        else
            keyInput.Text = ""
        end
    end)
end

buildGatewayMenu()