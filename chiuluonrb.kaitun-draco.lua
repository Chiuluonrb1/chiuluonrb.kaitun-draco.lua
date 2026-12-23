    -- ============================================================================
    -- HRB | KAITUN DRACO - SAFE FOUNDATION
    -- Build: 1.1 HRB UI + key gate + smooth force-based flight
    -- File: chiuluonrb.kaitun-draco.txt
    --
    -- IMPORTANT:
    -- This is a conservative foundation, not a fully verified one-click Blox Fruits
    -- progression bot. Blox Fruits quest flags, race upgrades, event remotes and
    -- enemy server ownership are server-controlled and cannot be inferred reliably
    -- from arbitrary client-side folders. Unknown steps are shown as checkpoints.
    --
    -- Included:
    --   * Simple on-screen control panel
    --   * Local player/data inspection (best-effort; unknown values stay unknown)
    --   * Distance-limited target selection
    --   * Safe mob grouping by approaching a nearby cluster (no forced mob teleport)
    --   * Hover positioning above the selected cluster
    --   * Tool activation with cooldown
    --   * Pause/stop controls and respawn handling
    --
    -- Not included:
    --   * Bypassing game anti-cheat / server checks
    --   * Faking quest completion, belts, items, mastery, or race upgrades
    --   * Forcing server-owned NPCs to teleport
    --   * Automatic player trades or other actions requiring another player
    -- ============================================================================

    if not game:IsLoaded() then
        game.Loaded:Wait()
    end

    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local Workspace = game:GetService("Workspace")

    local LocalPlayer = Players.LocalPlayer
    if not LocalPlayer then
        LocalPlayer = Players.PlayerAdded:Wait()
    end

    local CONFIG = {
        Title = "HRB - CHỊU LUÔN RB  |  KAITUN DRACO",
        ScanInterval = 0.65,

        -- Smart mob gather: only select NPCs in a local area.
        MaxTargetDistance = 55,
        MaxClusterRadius = 22,
        MinTargetsToCluster = 2,

        -- Hover position above the center of the chosen group.
        HoverHeight = 7,
        HoverAdjustSpeed = 0.18, -- retained for non-teleport steering reference
        HoverStopDistance = 4,

        -- Do not chase targets that are too far away or outside the local farm zone.
        MaxChaseDistance = 55,
        FarmZoneRadius = 85,

        AttackInterval = 0.72, -- moderate cadence; not a ban-prevention guarantee
        TargetRefreshInterval = 0.8,
    }

    local State = {
        Enabled = false,
        Running = false,
        CurrentTask = "Đang chờ bật Kaitun",
        TargetName = "Chưa có",
        TargetCount = 0,
        LastError = "",
        LastAttack = 0,
        LastTargetRefresh = 0,
        FarmOrigin = nil,
        SelectedTarget = nil,
        SelectedCluster = {},
        Character = nil,
        Humanoid = nil,
        Root = nil,
        Gui = nil,
    }

    local function safeFind(parent, name)
        if not parent then return nil end
        local ok, result = pcall(function()
            return parent:FindFirstChild(name)
        end)
        if ok then return result end
        return nil
    end

    local function getCharacter()
        local char = LocalPlayer.Character
        if not char then return nil end
        local hum = safeFind(char, "Humanoid")
        local root = safeFind(char, "HumanoidRootPart")
        if hum and root and hum.Health > 0 then
            State.Character = char
            State.Humanoid = hum
            State.Root = root
            return char, hum, root
        end
        return nil
    end

    local function getDataValue(valueName)
        local data = safeFind(LocalPlayer, "Data")
        local value = safeFind(data, valueName)
        if value and value:IsA("ValueBase") then
            return value.Value
        end
        return nil
    end

    local function inspectPlayerData()
        local result = {
            Level = getDataValue("Level"),
            Beli = getDataValue("Beli"),
            Fragments = getDataValue("Fragments"),
            Race = getDataValue("Race"),
            RaceVersion = getDataValue("RaceVersion"),
            -- Unknown means unknown. Never assume a missing flag means completion.
            DracoTier = nil,
            BeltCount = nil,
            HasVolcanicMagnet = nil,
        }

        local attrs = {
            DracoTier = LocalPlayer:GetAttribute("DracoRaceTier"),
            BeltCount = LocalPlayer:GetAttribute("DojoBeltCount"),
            HasVolcanicMagnet = LocalPlayer:GetAttribute("HasVolcanicMagnet"),
        }

        for key, value in pairs(attrs) do
            if value ~= nil then
                result[key] = value
            end
        end

        return result
    end

    local function getEnemiesFolder()
        return safeFind(Workspace, "Enemies")
    end

    local function getMobInfo(model)
        if not model or not model:IsA("Model") then return nil end
        local hum = safeFind(model, "Humanoid")
        local root = safeFind(model, "HumanoidRootPart")
        if not hum or not root or hum.Health <= 0 then return nil end
        return {
            Model = model,
            Humanoid = hum,
            Root = root,
            Position = root.Position,
            Health = hum.Health,
            Name = model.Name,
        }
    end

    local function distance(a, b)
        return (a - b).Magnitude
    end

    local function getNearbyMobs(origin, maxDistance)
        local folder = getEnemiesFolder()
        if not folder then return {} end

        local found = {}
        for _, model in ipairs(folder:GetChildren()) do
            local info = getMobInfo(model)
            if info then
                local d = distance(origin, info.Position)
                if d <= maxDistance then
                    info.Distance = d
                    table.insert(found, info)
                end
            end
        end

        table.sort(found, function(a, b)
            return a.Distance < b.Distance
        end)
        return found
    end

    -- Build a local cluster around the nearest suitable mob.
    -- This intentionally does not move/teleport NPC root parts.
    local function chooseCluster(origin)
        local nearby = getNearbyMobs(origin, CONFIG.MaxTargetDistance)
        if #nearby == 0 then
            return {}, nil
        end

        local bestCluster = {}
        local bestCenter = nil
        local bestScore = -math.huge

        for _, seed in ipairs(nearby) do
            local cluster = {}
            local sum = Vector3.zero

            for _, candidate in ipairs(nearby) do
                if distance(seed.Position, candidate.Position) <= CONFIG.MaxClusterRadius then
                    table.insert(cluster, candidate)
                    sum += candidate.Position
                end
            end

            if #cluster > 0 then
                local center = sum / #cluster
                local score = (#cluster * 100) - distance(origin, center)
                if score > bestScore then
                    bestScore = score
                    bestCluster = cluster
                    bestCenter = center
                end
            end
        end

        if #bestCluster < CONFIG.MinTargetsToCluster then
            return { nearby[1] }, nearby[1].Position
        end

        return bestCluster, bestCenter
    end

    local function getEquippedTool()
        local char = State.Character
        if not char then return nil end
        for _, item in ipairs(char:GetChildren()) do
            if item:IsA("Tool") then
                return item
            end
        end
        return nil
    end

    local function activateEquippedTool()
        local tool = getEquippedTool()
        if not tool then
            State.CurrentTask = "Chưa trang bị vũ khí"
            return false
        end

        local now = os.clock()
        if now - State.LastAttack < CONFIG.AttackInterval then
            return false
        end

        State.LastAttack = now
        local ok = pcall(function()
            tool:Activate()
        end)
        return ok
    end

    local function setTask(message)
        State.CurrentTask = tostring(message or "")
    end

    local function stopAutomation(reason)
        State.Enabled = false
        State.Running = false
        State.SelectedTarget = nil
        State.SelectedCluster = {}
        local _, _, root = getCharacter()
        if root then
            local v = root:FindFirstChild("HRB_FlightVelocity")
            local g = root:FindFirstChild("HRB_FlightGyro")
            if v then v:Destroy() end
            if g then g:Destroy() end
        end
        setTask(reason or "Đã dừng")
    end

    local function withinFarmZone(root)
        if not State.FarmOrigin then
            State.FarmOrigin = root.Position
            return true
        end
        return distance(root.Position, State.FarmOrigin) <= CONFIG.FarmZoneRadius
    end

    local function stepAutomation()
        if not State.Enabled then return end

        local _, hum, root = getCharacter()
        if not root or not hum then
            setTask("Đang chờ nhân vật hồi sinh")
            return
        end

        if not withinFarmZone(root) then
            stopAutomation("Đã ra khỏi vùng farm an toàn — tự dừng để tránh reset")
            return
        end

        local now = os.clock()
        if now - State.LastTargetRefresh >= CONFIG.TargetRefreshInterval then
            State.LastTargetRefresh = now
            local cluster, center = chooseCluster(root.Position)
            State.SelectedCluster = cluster
            State.SelectedTarget = cluster[1]
            State.TargetCount = #cluster
            State.TargetName = cluster[1] and cluster[1].Name or "Không tìm thấy"
            State.ClusterCenter = center
        end

        local center = State.ClusterCenter
        if not center or #State.SelectedCluster == 0 then
            setTask("Đang tìm quái ở gần — không kéo quái quá xa")
            return
        end

        -- Smooth flight using velocity/gyro forces. Never set CFrame or teleport.
        local targetPosition = center + Vector3.new(0, CONFIG.HoverHeight, 0)
        local offset = targetPosition - root.Position
        local gap = offset.Magnitude

        local flight = root:FindFirstChild("HRB_FlightVelocity")
        if not flight then
            flight = Instance.new("BodyVelocity")
            flight.Name = "HRB_FlightVelocity"
            flight.MaxForce = Vector3.new(65000, 65000, 65000)
            flight.P = 1800
            flight.Parent = root
        end
        local gyro = root:FindFirstChild("HRB_FlightGyro")
        if not gyro then
            gyro = Instance.new("BodyGyro")
            gyro.Name = "HRB_FlightGyro"
            gyro.MaxTorque = Vector3.new(50000, 50000, 50000)
            gyro.P = 1800
            gyro.D = 120
            gyro.Parent = root
        end

        if gap > CONFIG.HoverStopDistance then
            local direction = offset.Unit
            flight.Velocity = direction * math.clamp(gap * 1.15, 12, 34)
            gyro.CFrame = CFrame.lookAt(root.Position, targetPosition)
            setTask("Đang bay đến nhóm quái")
        else
            flight.Velocity = Vector3.zero
            gyro.CFrame = CFrame.lookAt(root.Position, center)
            setTask("Đang giữ vị trí bay và tấn công")
            activateEquippedTool()
        end
    end

    -- ---------------------------------------------------------------------------
    -- UI
    -- ---------------------------------------------------------------------------

    local function make(className, properties, parent)
        local object = Instance.new(className)
        for key, value in pairs(properties or {}) do
            object[key] = value
        end
        object.Parent = parent
        return object
    end

    local function buildGui()
        local playerGui = LocalPlayer:WaitForChild("PlayerGui")
        local old = playerGui:FindFirstChild("HRB_KaitunDraco_UI")
        if old then old:Destroy() end

        local gui = make("ScreenGui", {
            Name = "HRB_KaitunDraco_UI",
            ResetOnSpawn = false,
            DisplayOrder = 500,
        }, playerGui)
        State.Gui = gui

        local frame = make("Frame", {
            Size = UDim2.new(0, 310, 0, 250),
            Position = UDim2.new(0.5, -155, 0.5, -125),
            BackgroundColor3 = Color3.fromRGB(3, 2, 6),
            BorderSizePixel = 0,
        }, gui)
        make("UICorner", { CornerRadius = UDim.new(0, 12) }, frame)

        make("TextLabel", {
            Size = UDim2.new(1, -20, 0, 34),
            Position = UDim2.new(0, 10, 0, 8),
            BackgroundTransparency = 1,
            Font = Enum.Font.GothamBold,
            TextSize = 16,
            TextColor3 = Color3.fromRGB(91, 35, 145),
            Text = CONFIG.Title,
        }, frame)

        local status = make("TextLabel", {
            Name = "Status",
            Size = UDim2.new(1, -24, 0, 92),
            Position = UDim2.new(0, 12, 0, 48),
            BackgroundColor3 = Color3.fromRGB(12, 7, 19),
            BorderSizePixel = 0,
            Font = Enum.Font.Gotham,
            TextSize = 12,
            TextColor3 = Color3.fromRGB(240, 240, 240),
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            Text = "Đang đọc dữ liệu...",
        }, frame)
        make("UICorner", { CornerRadius = UDim.new(0, 8) }, status)

        local function button(text, x, callback, color)
            local b = make("TextButton", {
                Size = UDim2.new(0, 132, 0, 38),
                Position = UDim2.new(0, x, 0, 154),
                BackgroundColor3 = color,
                BorderSizePixel = 0,
                Font = Enum.Font.GothamBold,
                TextSize = 13,
                TextColor3 = Color3.new(1, 1, 1),
                Text = text,
            }, frame)
            make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
            b.MouseButton1Click:Connect(callback)
            return b
        end

        button("BẬT FARM", 14, function()
            local _, _, root = getCharacter()
            if not root then
                setTask("Chưa có nhân vật hợp lệ")
                return
            end
            State.FarmOrigin = root.Position
            State.Enabled = true
            State.Running = true
            setTask("Đã bật — đang tìm nhóm quái gần")
        end, Color3.fromRGB(69, 24, 112))

        button("DỪNG", 164, function()
            stopAutomation("Đã dừng theo yêu cầu")
        end, Color3.fromRGB(38, 16, 52))

        local refresh = make("TextButton", {
            Size = UDim2.new(1, -28, 0, 30),
            Position = UDim2.new(0, 14, 0, 200),
            BackgroundColor3 = Color3.fromRGB(48, 20, 75),
            BorderSizePixel = 0,
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            TextColor3 = Color3.new(1, 1, 1),
            Text = "LÀM MỚI DỮ LIỆU",
        }, frame)
        make("UICorner", { CornerRadius = UDim.new(0, 8) }, refresh)

        refresh.MouseButton1Click:Connect(function()
            local data = inspectPlayerData()
            setTask(string.format(
                "Level: %s | Beli: %s | Fragments: %s | Race: %s",
                tostring(data.Level or "?"),
                tostring(data.Beli or "?"),
                tostring(data.Fragments or "?"),
                tostring(data.Race or "?")
            ))
        end)

        local dragging, dragStart, startPosition
        frame.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPosition = frame.Position
            end
        end)

        UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - dragStart
                frame.Position = UDim2.new(
                    startPosition.X.Scale, startPosition.X.Offset + delta.X,
                    startPosition.Y.Scale, startPosition.Y.Offset + delta.Y
                )
            end
        end)

        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)

        return status
    end


    -- ---------------------------------------------------------------------------
    -- HRB KEY GATE
    -- Current accepted key: permanent owner key. Client-side check is NOT secure;
    -- production 24h keys require a server-side validation endpoint.
    -- ---------------------------------------------------------------------------
    local statusLabel = nil
    local OWNER_KEY = "HRB-YEUEMPREMIUM"
    local KEY_URL = "https://Chiuluonrb.pythonanywhere.com"
    local KEY_ACCEPTED = false
    local KEY_EXPIRES_AT = nil -- future timed keys must be issued/validated server-side

    local function showKeyGate()
        local playerGui = LocalPlayer:WaitForChild("PlayerGui")
        local old = playerGui:FindFirstChild("HRB_KaitunDraco_UI")
        if old then old:Destroy() end

        local gui = make("ScreenGui", {
            Name = "HRB_KaitunDraco_UI", ResetOnSpawn = false, DisplayOrder = 900
        }, playerGui)
        State.Gui = gui

        local frame = make("Frame", {
            Size = UDim2.new(0, 290, 0, 178),
            Position = UDim2.new(0.5, -145, 0.5, -89),
            BackgroundColor3 = Color3.fromRGB(2, 2, 4),
            BorderSizePixel = 0
        }, gui)
        make("UICorner", {CornerRadius = UDim.new(0, 9)}, frame)
        make("UIStroke", {Color = Color3.fromRGB(75, 25, 115), Thickness = 1}, frame)

        make("TextLabel", {
            Size = UDim2.new(1, -20, 0, 35), Position = UDim2.new(0, 10, 0, 9),
            BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 17,
            TextColor3 = Color3.fromRGB(105, 45, 160),
            Text = "HRB - CHỊU LUÔN RB"
        }, frame)

        local input = make("TextBox", {
            Size = UDim2.new(1, -28, 0, 37), Position = UDim2.new(0, 14, 0, 52),
            BackgroundColor3 = Color3.fromRGB(12, 8, 17), BorderSizePixel = 0,
            Font = Enum.Font.Gotham, TextSize = 13,
            TextColor3 = Color3.fromRGB(205, 185, 225),
            PlaceholderColor3 = Color3.fromRGB(95, 80, 110),
            PlaceholderText = "Nhập key (không có khoảng trắng)",
            ClearTextOnFocus = false, Text = ""
        }, frame)
        make("UICorner", {CornerRadius = UDim.new(0, 6)}, input)

        local function gateButton(label, y, callback)
            local b = make("TextButton", {
                Size = UDim2.new(1, -28, 0, 32), Position = UDim2.new(0, 14, 0, y),
                BackgroundColor3 = Color3.fromRGB(53, 19, 82), BorderSizePixel = 0,
                Font = Enum.Font.GothamBold, TextSize = 12,
                TextColor3 = Color3.fromRGB(190, 155, 220), Text = label
            }, frame)
            make("UICorner", {CornerRadius = UDim.new(0, 6)}, b)
            b.MouseButton1Click:Connect(callback)
            return b
        end

        -- Exactly two vertically stacked controls: Get Key, then Xác nhận.
        gateButton("Get Key", 98, function()
            if setclipboard then
                pcall(setclipboard, KEY_URL)
            end
            pcall(function()
                if syn and syn.request then
                    syn.request({Url = KEY_URL, Method = "GET"})
                end
            end)
            pcall(function()
                if not (syn and syn.request) then
                    game:GetService("GuiService"):OpenBrowserWindow(KEY_URL)
                end
            end)
        end)

        gateButton("Xác nhận", 137, function()
            local entered = tostring(input.Text or ""):gsub("%s+", "")
            if entered == OWNER_KEY then
                KEY_ACCEPTED = true
                KEY_EXPIRES_AT = nil -- permanent owner key
                gui:Destroy()
                State.Gui = nil
                statusLabel = buildGui()
            else
                input.Text = ""
                input.PlaceholderText = "Key không hợp lệ"
            end
        end)
    end

    showKeyGate()

    -- ---------------------------------------------------------------------------
    -- Main loop
    -- ---------------------------------------------------------------------------

    LocalPlayer.CharacterAdded:Connect(function()
        State.FarmOrigin = nil
        State.SelectedTarget = nil
        State.SelectedCluster = {}
        setTask("Nhân vật vừa hồi sinh — kiểm tra lại trước khi farm")
    end)

    local dataTimer = 0
    RunService.Heartbeat:Connect(function(dt)
        if KEY_ACCEPTED and KEY_EXPIRES_AT and os.time() >= KEY_EXPIRES_AT then
            KEY_ACCEPTED = false
            stopAutomation("Key đã hết hạn")
            showKeyGate()
        end

        if KEY_ACCEPTED and State.Enabled then
            local ok, err = pcall(stepAutomation)
            if not ok then
                State.LastError = tostring(err)
                stopAutomation("Lỗi an toàn: " .. State.LastError)
            end
        end

        dataTimer += dt
        if dataTimer >= 0.4 then
            dataTimer = 0
            if KEY_ACCEPTED and statusLabel and statusLabel.Parent then
                local data = inspectPlayerData()
                statusLabel.Text = string.format(
                    "Trạng thái: %s\nNhiệm vụ: %s\nMục tiêu: %s (%d)\nLevel: %s | Beli: %s\nDraco: %s | Đai Dojo: %s",
                    State.Enabled and "ĐANG CHẠY" or "ĐANG DỪNG",
                    State.CurrentTask,
                    State.TargetName,
                    State.TargetCount,
                    tostring(data.Level or "?"),
                    tostring(data.Beli or "?"),
                    tostring(data.DracoTier or "Chưa đọc được"),
                    tostring(data.BeltCount or "Chưa đọc được")
                )
            end
        end
    end)

    print("[HRB] Kaitun Draco loaded. Current owner key is permanent.")
    print("[HRB] Timed keys are not active until a server validation API is connected.")
    print("[HRB] Client-side key checks can be extracted; do not treat this as secure licensing.")
