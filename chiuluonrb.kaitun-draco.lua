--[[
HRB - CHIU LUON RB | KAITUN DRACO
Build: 2.1.0 - exact image aspect + fresh PNG cache + safe movement integration

ASSET REQUIREMENTS (GitHub repository root):
  getkey.png
  confirm.png
  mainmenu.png
Raw base:
  https://raw.githubusercontent.com/Chiuluonrb/kaitun-draco/main/

IMPORTANT HONEST STATUS:
- Includes executor capability detection, request/HttpGet image download fallback, image cache, clipboard fallback,
  the approved image-based UI flow, player-data inspection, local Smart Gather,
  smooth Humanoid:MoveTo approach, and a non-teleport hover controller.
- Does NOT claim to automate unverified server-controlled Dojo/Leviathan/
  Prehistoric Island/Dragon Egg/Draco V1-V4 quests. Those need verified game
  state/remotes and are left as explicit checkpoints.
- Key verification is disabled until a real verification endpoint is configured.
- UI displays the three approved PNGs at their original aspect ratios; button hitboxes
  remain approximate and should be tested in the target Executor.
- No anti-cheat bypass, fake quest completion, NPC teleport, or player trade automation.
]]

if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local CONFIG = {
    Title = "HRB - Chiu Luon RB",
    Subtitle = "KAITUN DRACO",
    KeyURL = "https://Chiuluonrb.pythonanywhere.com",
    ImageBase = "https://raw.githubusercontent.com/Chiuluonrb/kaitun-draco/main/",
    Images = { GetKey = "getkey.png", Confirm = "confirm.png", MainMenu = "mainmenu.png" },
    AssetVersion = "20261224b", -- Đổi version để tránh dùng lại PNG cũ trong cache.
    KeyVerifyURL = "", -- Configure a real HTTPS verifier before expecting Key acceptance.
    ScanInterval = 0.65,
    TargetRefreshInterval = 0.8,
    MaxTargetDistance = 55,
    MaxClusterRadius = 22,
    MinTargetsToCluster = 2,
    FarmZoneRadius = 85,
    HoverHeight = 7,
    HoverTolerance = 3.5,
    MoveRefresh = 0.35,
    AttackInterval = 0.45,
    GearDefault = nil, -- Both Gear switches start OFF as approved.
}

local State = {
    Destroyed = false, KeyAccepted = false, DragonTalonConfirmed = false,
    AutoEnabled = false, Gear = CONFIG.GearDefault,
    Enabled = false, Running = false, CurrentTask = "Đang chờ bật Kaitun",
    TargetName = "Chưa có", TargetCount = 0, LastError = "",
    LastAttack = 0, LastTargetRefresh = 0, LastMove = 0,
    FarmOrigin = nil, SelectedCluster = {}, ClusterCenter = nil,
    Character = nil, Humanoid = nil, Root = nil, Gui = nil,
    StatusLabel = nil, FlightVelocity = nil, PlayerNoticeShown = false,
}

local showPlayerNotice

-- Executor compatibility: detect common request/clipboard/custom-asset variants.
local function firstFunction(...)
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        if type(value) == "function" then return value end
    end
    return nil
end

local function getRequestFunction()
    local synTable = (type(syn) == "table") and syn or nil
    local httpTable = (type(http) == "table") and http or nil
    local executorRequest = firstFunction(
        synTable and synTable.request,
        httpTable and httpTable.request,
        http_request, request
    )
    if executorRequest then return executorRequest end

    -- Fallback for clients that expose Roblox HttpGet but no request wrapper.
    -- This can download the PNG bytes, but still requires writefile + custom asset API.
    return function(options)
        local url = type(options) == "table" and (options.Url or options.URL)
        if type(url) ~= "string" or url == "" then
            error("HRB: URL tải ảnh không hợp lệ")
        end
        local body = game:HttpGet(url)
        return { StatusCode = 200, Status = 200, Body = body, Success = true }
    end
end

local function getClipboardFunction()
    return firstFunction(setclipboard, toclipboard, set_clipboard, writeclipboard)
end

local function getAssetFunction()
    return firstFunction(getcustomasset, getsynasset)
end

local function getExecutorName()
    local ok, name = pcall(function()
        if type(identifyexecutor) == "function" then return identifyexecutor() end
        if type(getexecutorname) == "function" then return getexecutorname() end
        return "Executor không công bố tên"
    end)
    return ok and tostring(name) or "Không xác định"
end

local function notify(message, duration)
    message = tostring(message or "")
    pcall(function()
        if type(rconsoleprint) == "function" then rconsoleprint("[HRB] " .. message .. "\n") end
    end)
    if State.Gui and State.Gui.Parent then
        local old = State.Gui:FindFirstChild("HRB_Notice")
        if old then old:Destroy() end
        local label = Instance.new("TextLabel")
        label.Name = "HRB_Notice"
        label.AnchorPoint = Vector2.new(0.5, 0)
        label.Position = UDim2.fromScale(0.5, 0.04)
        label.Size = UDim2.fromScale(0.62, 0.075)
        label.BackgroundColor3 = Color3.fromRGB(12, 7, 18)
        label.BackgroundTransparency = 0.08
        label.BorderSizePixel = 0
        label.TextColor3 = Color3.fromRGB(210, 150, 255)
        label.TextWrapped = true
        label.Font = Enum.Font.GothamBold
        label.TextSize = 14
        label.Text = message
        label.ZIndex = 50
        label.Parent = State.Gui
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 8)
        corner.Parent = label
        task.delay(duration or 4, function()
            if label and label.Parent then label:Destroy() end
        end)
    end
end

local function safeCall(fn, ...)
    if type(fn) ~= "function" then return false, "API không hỗ trợ" end
    local args = table.pack(...)
    local ok, result = pcall(function() return fn(table.unpack(args, 1, args.n)) end)
    return ok, result
end

local function fetchImageAsset(fileName)
    local req, assetFn = getRequestFunction(), getAssetFunction()
    if not req or not assetFn or type(writefile) ~= "function" then
        return nil, "Executor thiếu request/writefile/getcustomasset"
    end
    local folder = "HRB_KaitunDraco"
    if type(isfolder) == "function" then
        local ok, exists = pcall(isfolder, folder)
        if not ok or not exists then pcall(makefolder, folder) end
    elseif type(makefolder) == "function" then
        pcall(makefolder, folder)
    end
    local stem, ext = fileName:match("^(.*)%.([^%.]+)$")
    local versionedName = (stem or fileName) .. "_" .. tostring(CONFIG.AssetVersion) .. "." .. (ext or "png")
    local path = folder .. "/" .. versionedName
    local cached = false
    if type(isfile) == "function" then
        local existsOk, exists = pcall(isfile, path)
        cached = existsOk and exists == true
    end

    -- Luôn thử tải PNG mới trước; chỉ dùng cache cùng phiên bản nếu mạng lỗi.
    local ok, response = pcall(req, { Url = CONFIG.ImageBase .. fileName, Method = "GET" })
    if ok and type(response) == "table" then
        local status = tonumber(response.StatusCode or response.Status or response.ResponseCode or 0) or 0
        local body = response.Body or response.body
        local successFlag = response.Success
        local pngHeader = type(body) == "string" and body:sub(1, 8) == "\137PNG\r\n\026\n"
        if (status == 0 or (status >= 200 and status < 300))
            and successFlag ~= false and pngHeader and #body > 100 then
            local wrote, writeErr = pcall(writefile, path, body)
            if wrote then
                local assetOk, asset = pcall(assetFn, path)
                if assetOk then return asset end
            elseif cached then
                warn("[HRB] Không cập nhật được cache PNG: " .. tostring(writeErr))
            end
        end
    end

    if cached then
        local assetOk, asset = pcall(assetFn, path)
        if assetOk then return asset end
    end
    return nil, "Không tải/tạo được PNG mới: " .. fileName
end

local Assets = {}
for key, fileName in pairs(CONFIG.Images) do
    local asset, err = fetchImageAsset(fileName)
    Assets[key] = asset
    if not asset then warn("[HRB] " .. tostring(err)) end
end

local function getCharacter()
    local char = LocalPlayer.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    if hum and root and hum.Health > 0 then
        State.Character, State.Humanoid, State.Root = char, hum, root
        return char, hum, root
    end
    return nil
end

local function getDataValue(name)
    local data = LocalPlayer:FindFirstChild("Data")
    local value = data and data:FindFirstChild(name)
    if value and value:IsA("ValueBase") then return value.Value end
    return nil
end

local function inspectPlayerData()
    return {
        Level = getDataValue("Level"), Beli = getDataValue("Beli"),
        Fragments = getDataValue("Fragments"), Race = getDataValue("Race"),
        RaceVersion = getDataValue("RaceVersion"),
        DracoTier = LocalPlayer:GetAttribute("DracoRaceTier"),
        BeltCount = LocalPlayer:GetAttribute("DojoBeltCount"),
        HasVolcanicMagnet = LocalPlayer:GetAttribute("HasVolcanicMagnet"),
    }
end

local function distance(a, b) return (a - b).Magnitude end
local function getNearbyMobs(origin, maxDistance)
    local folder = Workspace:FindFirstChild("Enemies")
    if not folder then return {} end
    local found = {}
    for _, model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") then
            local hum = model:FindFirstChildOfClass("Humanoid")
            local root = model:FindFirstChild("HumanoidRootPart")
            if hum and root and hum.Health > 0 then
                local d = distance(origin, root.Position)
                if d <= maxDistance then
                    table.insert(found, { Model = model, Humanoid = hum, Root = root,
                        Position = root.Position, Distance = d, Name = model.Name })
                end
            end
        end
    end
    table.sort(found, function(a, b) return a.Distance < b.Distance end)
    return found
end

local function chooseCluster(origin)
    local nearby = getNearbyMobs(origin, CONFIG.MaxTargetDistance)
    if #nearby == 0 then return {}, nil end
    local best, bestCenter, bestScore = {}, nil, -math.huge
    for _, seed in ipairs(nearby) do
        local cluster, sum = {}, Vector3.zero
        for _, candidate in ipairs(nearby) do
            if distance(seed.Position, candidate.Position) <= CONFIG.MaxClusterRadius then
                table.insert(cluster, candidate)
                sum += candidate.Position
            end
        end
        local center = sum / #cluster
        local score = #cluster * 100 - distance(origin, center)
        if score > bestScore then best, bestCenter, bestScore = cluster, center, score end
    end
    if #best < CONFIG.MinTargetsToCluster then return { nearby[1] }, nearby[1].Position end
    return best, bestCenter
end

local function stopAutomation(reason)
    State.Enabled, State.Running = false, false
    State.SelectedCluster, State.ClusterCenter = {}, nil
    if State.Humanoid then pcall(function() State.Humanoid:Move(Vector3.zero, false) end) end
    if State.FlightVelocity then pcall(function() State.FlightVelocity:Destroy() end); State.FlightVelocity = nil end
    State.CurrentTask = reason or "Đã dừng"
end

local function ensureHoverController(root)
    if State.FlightVelocity and State.FlightVelocity.Parent == root then return State.FlightVelocity end
    if State.FlightVelocity then pcall(function() State.FlightVelocity:Destroy() end) end
    -- BodyVelocity controls velocity only; it never sets CFrame or teleports the character.
    local velocity = Instance.new("BodyVelocity")
    velocity.Name = "HRB_SmoothHover"
    velocity.MaxForce = Vector3.new(0, math.huge, 0)
    velocity.P = 1800
    velocity.Velocity = Vector3.zero
    velocity.Parent = root
    State.FlightVelocity = velocity
    return velocity
end

local function getEquippedTool()
    local char = State.Character
    if not char then return nil end
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") then return item end
    end
    return nil
end

local function activateEquippedTool()
    local tool = getEquippedTool()
    if not tool then State.CurrentTask = "Chưa trang bị vũ khí"; return end
    if os.clock() - State.LastAttack < CONFIG.AttackInterval then return end
    State.LastAttack = os.clock()
    pcall(function() tool:Activate() end)
end

local function stepAutomation()
    if not State.Enabled then return end
    local _, hum, root = getCharacter()
    if not root or not hum then State.CurrentTask = "Đang chờ nhân vật hồi sinh"; return end
    -- Pause while another player is close; this avoids farming through a trade or
    -- an interaction that needs the user. The notice stays until manually dismissed.
    local nearbyPlayer = nil
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            local otherRoot = player.Character:FindFirstChild("HumanoidRootPart")
            local otherHum = player.Character:FindFirstChildOfClass("Humanoid")
            if otherRoot and otherHum and otherHum.Health > 0 and distance(root.Position, otherRoot.Position) <= 18 then
                nearbyPlayer = player
                break
            end
        end
    end
    if nearbyPlayer then
        if State.FlightVelocity then State.FlightVelocity.Velocity = Vector3.zero end
        pcall(function() hum:Move(Vector3.zero, false) end)
        State.CurrentTask = "Tạm dừng: có người chơi gần — kiểm tra Trade/tương tác"
        if not State.PlayerNoticeShown and showPlayerNotice then
            State.PlayerNoticeShown = true
            showPlayerNotice(nearbyPlayer.Name)
        end
        return
    end
    if not State.FarmOrigin then State.FarmOrigin = root.Position end
    if distance(root.Position, State.FarmOrigin) > CONFIG.FarmZoneRadius then
        stopAutomation("Ra khỏi vùng farm an toàn — tự dừng"); notify(State.CurrentTask); return
    end
    if os.clock() - State.LastTargetRefresh >= CONFIG.TargetRefreshInterval then
        State.LastTargetRefresh = os.clock()
        local cluster, center = chooseCluster(root.Position)
        State.SelectedCluster, State.ClusterCenter = cluster, center
        State.TargetCount = #cluster
        State.TargetName = cluster[1] and cluster[1].Name or "Không tìm thấy"
    end
    local center = State.ClusterCenter
    if not center or #State.SelectedCluster == 0 then
        State.CurrentTask = "Đang tìm quái gần — bỏ qua quái xa/khu vực khác"
        if State.FlightVelocity then State.FlightVelocity.Velocity = Vector3.zero end
        return
    end
    -- Re-check the selected mobs every tick; discard dead/missing/out-of-zone targets.
    local valid, sum = {}, Vector3.zero
    for _, mob in ipairs(State.SelectedCluster) do
        if mob.Model and mob.Model.Parent and mob.Humanoid.Health > 0 and mob.Root.Parent
            and distance(root.Position, mob.Root.Position) <= CONFIG.MaxTargetDistance then
            table.insert(valid, mob); sum += mob.Root.Position
        end
    end
    State.SelectedCluster = valid
    if #valid == 0 then State.ClusterCenter = nil; State.CurrentTask = "Nhóm quái đã biến mất, đang quét lại"; return end
    center = sum / #valid
    State.ClusterCenter = center
    local hoverPoint = center + Vector3.new(0, CONFIG.HoverHeight, 0)
    local horizontal = Vector3.new(center.X - root.Position.X, 0, center.Z - root.Position.Z)
    if horizontal.Magnitude > CONFIG.HoverTolerance then
        hum:MoveTo(Vector3.new(center.X, root.Position.Y, center.Z))
        State.CurrentTask = "Đang di chuyển tự nhiên tới nhóm quái"
    else
        State.CurrentTask = "Đang giữ độ cao và tấn công nhóm quái"
        activateEquippedTool()
    end
    local mover = ensureHoverController(root)
    local verticalError = hoverPoint.Y - root.Position.Y
    mover.Velocity = Vector3.new(0, math.clamp(verticalError * 3, -18, 18), 0)
end

-- GUI primitives
local function make(className, props, parent)
    local object = Instance.new(className)
    for key, value in pairs(props or {}) do object[key] = value end
    object.Parent = parent
    return object
end

local function createGui()
    local old = PlayerGui:FindFirstChild("HRB_KaitunDraco_UI")
    if old then old:Destroy() end
    local gui = make("ScreenGui", { Name = "HRB_KaitunDraco_UI", ResetOnSpawn = false,
        DisplayOrder = 500, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, PlayerGui)
    State.Gui = gui
    local root = make("Frame", { Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(900, 450),
        BackgroundColor3 = Color3.fromRGB(5, 3, 9), BorderSizePixel = 0, ClipsDescendants = true }, gui)
    make("UICorner", { CornerRadius = UDim.new(0, 12) }, root)
    make("UIStroke", { Color = Color3.fromRGB(125, 40, 190), Thickness = 1.5 }, root)
    local scale = make("UIScale", { Scale = 1 }, root)
    local currentAspect = 2
    local function updateScale()
        local camera = Workspace.CurrentCamera
        if camera then
            local v = camera.ViewportSize
            local maxW, maxH = v.X * 0.94, v.Y * 0.84
            local width = math.min(maxW, maxH * currentAspect)
            local height = width / currentAspect
            root.Size = UDim2.fromOffset(width, height)
            scale.Scale = 1
        end
    end
    updateScale()
    if Workspace.CurrentCamera then Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale) end

    showPlayerNotice = function(playerName)
        if not gui or not gui.Parent then return end
        local oldNotice = gui:FindFirstChild("HRB_PlayerNotice")
        if oldNotice then oldNotice:Destroy() end
        local panel = make("Frame", { Name = "HRB_PlayerNotice", AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.88), Size = UDim2.fromScale(0.62, 0.12),
            BackgroundColor3 = Color3.fromRGB(12, 5, 18), BorderSizePixel = 0, ZIndex = 40 }, gui)
        make("UIStroke", { Color = Color3.fromRGB(150, 55, 220), Thickness = 1.5 }, panel)
        make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromScale(0.02, 0.05),
            Size = UDim2.fromScale(0.76, 0.9), Text = "Có người chơi gần: " .. tostring(playerName) ..
            "\nKaitun đang tạm dừng. Kiểm tra Trade/tương tác rồi bấm Đóng.",
            TextColor3 = Color3.fromRGB(225, 190, 255), TextWrapped = true,
            Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 41 }, panel)
        local dismiss = make("TextButton", { Position = UDim2.fromScale(0.80, 0.2),
            Size = UDim2.fromScale(0.18, 0.6), Text = "Đóng", TextColor3 = Color3.new(1,1,1),
            BackgroundColor3 = Color3.fromRGB(105, 35, 155), Font = Enum.Font.GothamBold,
            TextSize = 13, ZIndex = 42 }, panel)
        dismiss.Activated:Connect(function() panel:Destroy() end)
    end

    local function clear()
        for _, child in ipairs(root:GetChildren()) do if child ~= scale then child:Destroy() end end
    end
    local function showImage(asset, fallback, aspect)
        currentAspect = aspect or 2
        updateScale()
        clear()
        local image = make("ImageLabel", { Name = "ApprovedDesign", BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0, 0),
            ScaleType = Enum.ScaleType.Stretch, Image = asset or "" }, root)
        if not asset then
            make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(0.9, 0.3),
                Position = UDim2.fromScale(0.05, 0.35), Text = fallback .. "\nKhông tải được PNG. Kiểm tra tên file/GitHub/Executor.",
                TextColor3 = Color3.fromRGB(200, 130, 255), TextWrapped = true,
                Font = Enum.Font.GothamBold, TextScaled = true }, root)
        end
        return image
    end
    local function hitbox(name, pos, size, callback)
        local b = make("TextButton", { Name = name, Position = pos, Size = size,
            BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 10 }, root)
        b.Activated:Connect(callback)
        return b
    end
    local function textbox(name, pos, size, placeholder)
        return make("TextBox", { Name = name, Position = pos, Size = size,
            BackgroundTransparency = 1, Text = "", PlaceholderText = placeholder,
            PlaceholderColor3 = Color3.fromRGB(145, 120, 165), TextColor3 = Color3.fromRGB(245, 225, 255),
            Font = Enum.Font.Gotham, TextSize = 18, ClearTextOnFocus = false, ZIndex = 12 }, root)
    end

    local showConfirm, showMainMenu
    local function showGetKey()
        showImage(Assets.GetKey, "GET KEY", 1536 / 768)
        textbox("KeyInput", UDim2.fromScale(0.275, 0.425), UDim2.fromScale(0.68, 0.15), "Nhập Key tại đây...")
        hitbox("GetKeyButton", UDim2.fromScale(0.275, 0.615), UDim2.fromScale(0.68, 0.155), function()
            local clipboard = getClipboardFunction()
            if not clipboard then notify("Executor không hỗ trợ clipboard: " .. CONFIG.KeyURL); return end
            local ok = safeCall(clipboard, CONFIG.KeyURL)
            notify(ok and "Đã sao chép link Get Key!" or "Không sao chép được link.")
        end)
        hitbox("ConfirmKeyButton", UDim2.fromScale(0.275, 0.805), UDim2.fromScale(0.68, 0.15), function()
            local box = root:FindFirstChild("KeyInput")
            local entered = box and box.Text or ""
            if entered == "" then notify("Vui lòng nhập Key."); return end
            if CONFIG.KeyVerifyURL == "" then notify("Chưa cấu hình máy chủ xác minh Key."); return end
            local req = getRequestFunction()
            if not req then notify("Executor không hỗ trợ kiểm tra Key."); return end
            local ok, response = pcall(req, { Url = CONFIG.KeyVerifyURL, Method = "POST",
                Headers = { ["Content-Type"] = "application/json" },
                Body = HttpService:JSONEncode({ key = entered }) })
            if not ok or type(response) ~= "table" or tonumber(response.StatusCode or 0) ~= 200 then
                notify("Không xác minh được Key."); return
            end
            local decoded, data = pcall(function() return HttpService:JSONDecode(response.Body) end)
            if not decoded or type(data) ~= "table" or data.valid ~= true then notify("Key không hợp lệ."); return end
            State.KeyAccepted = true; showConfirm()
        end)
    end

    showConfirm = function()
        showImage(Assets.Confirm, "CONFIRM ACCOUNT", 1536 / 728)
        hitbox("AlreadyUpgraded", UDim2.fromScale(0.31, 0.72), UDim2.fromScale(0.31, 0.20), function()
            State.DragonTalonConfirmed = true
            notify("Đã xác nhận! Menu sẽ hiện sau 5 giây.", 5)
            task.delay(5, function() if not State.Destroyed then showMainMenu() end end)
        end)
        hitbox("NotUpgraded", UDim2.fromScale(0.65, 0.72), UDim2.fromScale(0.31, 0.20), function()
            State.DragonTalonConfirmed = false
            notify("Bạn phải tự nâng full chiêu võ rồng, admin làm biếng viết code cày!", 5)
        end)
    end

    local function setAutoEnabled(enabled)
        State.AutoEnabled = enabled
        if enabled then
            local _, _, rootPart = getCharacter()
            if not rootPart then State.AutoEnabled = false; notify("Chưa có nhân vật hợp lệ."); return end
            State.FarmOrigin = rootPart.Position
            State.Enabled, State.Running = true, true
            notify("Đã bật Kaitun.")
        else
            stopAutomation("Đã tắt Kaitun.")
            notify("Đã tắt Kaitun.")
        end
    end
    local function setGear(gear)
        if State.Gear == gear then State.Gear = nil else State.Gear = gear end
        notify(State.Gear and ("Đã chọn Gear " .. State.Gear) or "Đã tắt lựa chọn Gear.")
    end

    showMainMenu = function()
        showImage(Assets.MainMenu, "MAIN MENU", 1536 / 864)
        -- Transparent hitboxes on the approved background artwork.
        hitbox("AutoToggle", UDim2.fromScale(0.86, 0.285), UDim2.fromScale(0.105, 0.10), function()
            setAutoEnabled(not State.AutoEnabled)
        end)
        hitbox("GearOneToggle", UDim2.fromScale(0.35, 0.57), UDim2.fromScale(0.09, 0.09), function()
            setGear("1v 2đ 1x")
        end)
        hitbox("GearTwoToggle", UDim2.fromScale(0.35, 0.72), UDim2.fromScale(0.09, 0.09), function()
            setGear("1v 2x 1đ")
        end)
        hitbox("CloseButton", UDim2.fromScale(0.91, 0.015), UDim2.fromScale(0.075, 0.12), function()
            State.Destroyed = true
            stopAutomation("Đã đóng giao diện")
            gui:Destroy()
        end)
        local info = make("TextLabel", { Name = "RuntimeInfo", BackgroundTransparency = 1,
            Position = UDim2.fromScale(0.43, 0.82), Size = UDim2.fromScale(0.48, 0.12),
            TextColor3 = Color3.fromRGB(190, 145, 225), TextWrapped = true,
            Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
            Text = "Executor: " .. getExecutorName() .. "\nGear: OFF | Auto: OFF" }, root)
        State.StatusLabel = info
    end

    showGetKey()
    return gui
end

createGui()

LocalPlayer.CharacterAdded:Connect(function()
    State.FarmOrigin = nil
    State.SelectedCluster, State.ClusterCenter = {}, nil
    if State.Enabled then State.CurrentTask = "Nhân vật hồi sinh — kiểm tra lại vùng farm" end
end)

local dataTimer = 0
RunService.Heartbeat:Connect(function(dt)
    if State.Destroyed then return end
    if State.Enabled then
        local ok, err = pcall(stepAutomation)
        if not ok then
            State.LastError = tostring(err)
            stopAutomation("Tự dừng do lỗi: " .. State.LastError)
            warn("[HRB] " .. State.LastError)
        end
    end
    dataTimer += dt
    if dataTimer >= 0.5 then
        dataTimer = 0
        if State.StatusLabel and State.StatusLabel.Parent then
            local data = inspectPlayerData()
            State.StatusLabel.Text = string.format(
                "Executor: %s\nAuto: %s | Gear: %s\nNhiệm vụ: %s\nMục tiêu: %s (%d)\nLevel: %s | Beli: %s | Fragments: %s\nRace: %s | Draco: %s | Đai Dojo: %s",
                getExecutorName(), State.AutoEnabled and "ON" or "OFF", State.Gear or "OFF",
                State.CurrentTask, State.TargetName, State.TargetCount,
                tostring(data.Level or "?"), tostring(data.Beli or "?"), tostring(data.Fragments or "?"),
                tostring(data.Race or "?"), tostring(data.DracoTier or "Chưa đọc được"), tostring(data.BeltCount or "Chưa đọc được")
            )
        end
    end
end)

print("[HRB] Kaitun Draco 2.0 loaded | Executor: " .. getExecutorName())
notify("HRB đã khởi động. Kiểm tra ảnh và Key server trước khi dùng.", 6)
