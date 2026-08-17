-- Substitua todo o seu script por este:

local function safeCall(func, ...)
    return pcall(func, ...)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local espEnabled, espMurdererEnabled, espSheriffEnabled, espInnocentEnabled, espNicksEnabled, espDistanceEnabled, espGunEnabled, xrayEnabled = false, false, false, false, false, false, false, false
local tpEnabled, autoShootEnabled, hitboxExpanderEnabled, hitboxSize, hitboxTransparency = false, false, false, 50, 0.7
local toggleKey, autoShootKey, xrayKey = Enum.KeyCode.Insert, Enum.KeyCode.Q, Enum.KeyCode.X
local savedPosition, panelLoaded = nil, false
local espObjects, glowObjects, playerRoles, staticSheriffMarkers, playersWithGun = {}, {}, {}, {}, {}
local originalHitboxProps, xrayCache, xrayConn = {}, {}, nil
local SelectedTargets, PlayerCheckboxes, FlingActive = {}, {}, false
getgenv().OldPos, getgenv().FPDH = nil, workspace.FallenPartsDestroyHeight

local autoFarmEnabled, stealthModeEnabled, autoResetEnabled, disableRenderEnabled, antiAFKEnabled, tweenSpeed = false, false, false, false, false, 17
local bag_full, resetting, farming, stealthActive, stealthDepth = false, false, false, false, -2.5
local antiFlingEnabled, antiFlingLoopConn = false, nil

-- ========== ANONIMATO ==========
local anonymityEnabled = false
local minimizePressCount = 0

local ScreenGui, MainFrame, MinimizedFrame, KeyMenu, ChangeKeyButton, CurrentKeyButton, CurrentAutoShootKeyButton, ChangeAutoShootKeyButton, AutoShootKeyMenu
local FlingStatusLabel, FlingPlayerScrollFrame

local OPTION_BUTTON_COLOR, OPTION_BUTTON_TRANSPARENCY = Color3.fromRGB(0,0,0), 0.3 -- Preto

local GREEN_COLOR, PURPLE_COLOR = Color3.fromRGB(0,200,0), Color3.fromRGB(128,0,128)

local GUN_PATTERNS = {"gun","pistol","revolver","arma","sheriff","handgun","rifle","shotgun","blaster","laser","pistola","revólver","espingarda"}
local KNIFE_PATTERNS = {"knife","faca","adaga","dagger","murder","murderer","killer","blade","stab","cut","assassin","sharp","punhal"}

local function getFontSize(d)
    local c = math.clamp(d, 5, 150)
    return math.max(8, math.min(16, 16 - (c - 5) * (8/145)))
end

local function hasTool(player, patterns)
    for _, container in ipairs({player.Character, player:FindFirstChild("Backpack")}) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") then
                    local n = item.Name:lower()
                    for _, p in ipairs(patterns) do if n:find(p) then return item end end
                end
            end
        end
    end
end

-- ========== NOVAS FUNÇÕES PARA AUTO SHOOT ==========
local function getPing()
    local Stats = game:GetService("Stats")
    local ServerStats = Stats.Network.ServerStatsItem
    return ServerStats["Data Ping"]:GetValue()
end

local function findMurderer()
    local GetData = ReplicatedStorage:FindFirstChild("GetPlayerData", true)
    if not GetData then return nil end

    local success, data = pcall(function()
        return GetData:InvokeServer()
    end)

    if not success or not data then return nil end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player:GetAttribute("Alive") == true then
            local pData = data[player.Name]
            if pData and pData.Role == "Murderer" then
                return player
            end
        end
    end
    return nil
end
-- ====================================================

local function getPlayerRole(player)
    if player == LocalPlayer then return nil end
    local role = player:GetAttribute("Role") or player:GetAttribute("role") or player:GetAttribute("PlayerRole")
    if role then
        local v = tostring(role):lower()
        if v:find("murder") then return "Murderer" elseif v:find("sheriff") then return "Sheriff" elseif v:find("innocent") then return "Innocent" end
    end
    local rv = player:FindFirstChild("Role") or player:FindFirstChild("role") or player:FindFirstChild("PlayerRole")
    if rv and rv:IsA("StringValue") then
        local v = rv.Value:lower()
        if v:find("murder") then return "Murderer" elseif v:find("sheriff") then return "Sheriff" elseif v:find("innocent") then return "Innocent" end
    end
    if player:FindFirstChild("IsMurderer") and player.IsMurderer.Value then return "Murderer" end
    if player:FindFirstChild("IsSheriff") and player.IsSheriff.Value then return "Sheriff" end
    if player:FindFirstChild("IsInnocent") and player.IsInnocent.Value then return "Innocent" end
    local char = player.Character
    if char then
        local crv = char:FindFirstChild("Role") or char:FindFirstChild("role") or char:FindFirstChild("PlayerRole")
        if crv and crv:IsA("StringValue") then
            local v = crv.Value:lower()
            if v:find("murder") then return "Murderer" elseif v:find("sheriff") then return "Sheriff" elseif v:find("innocent") then return "Innocent" end
        end
        if char:FindFirstChild("IsMurderer") and char.IsMurderer.Value then return "Murderer" end
        if char:FindFirstChild("IsSheriff") and char.IsSheriff.Value then return "Sheriff" end
        if char:FindFirstChild("IsInnocent") and char.IsInnocent.Value then return "Innocent" end
    end
    if player.Team then
        local teamName = player.Team.Name:lower()
        if teamName:find("murder") then return "Murderer" elseif teamName:find("sheriff") then return "Sheriff" elseif teamName:find("innocent") or teamName:find("crewmate") then return "Innocent" end
    end
    if hasTool(player, KNIFE_PATTERNS) then return "Murderer"
    elseif hasTool(player, GUN_PATTERNS) then return "Sheriff" else return "Innocent" end
end

local function getTeamColor(player)
    local role = playerRoles[player] or getPlayerRole(player)
    if role == "Murderer" then return Color3.fromRGB(255,0,0)
    elseif role == "Sheriff" then return Color3.fromRGB(0,120,255)
    elseif playersWithGun[player] then return Color3.fromRGB(255,255,0)
    elseif role == "Innocent" then return Color3.fromRGB(0,200,0) end
    return Color3.fromRGB(255,255,255)
end

local function isRoleEnabled(role)
    if not espEnabled then return false end
    return (role == "Murderer" and espMurdererEnabled) or (role == "Sheriff" and espSheriffEnabled) or (role == "Innocent" and espInnocentEnabled)
end

-- ========== HITBOX ==========
local function applyHitboxToPlayer(player)
    if not hitboxExpanderEnabled or player == LocalPlayer then return end
    local char = player.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return end
    local hrp = char.HumanoidRootPart
    if not originalHitboxProps[player] then
        originalHitboxProps[player] = {Size=hrp.Size, Transparency=hrp.Transparency, BrickColor=hrp.BrickColor, Material=hrp.Material, CanCollide=hrp.CanCollide}
    end
    hrp.Size = Vector3.new(hitboxSize, hitboxSize, hitboxSize)
    hrp.Transparency = hitboxTransparency
    hrp.BrickColor = BrickColor.new("Really blue")
    hrp.Material = Enum.Material.Neon
    hrp.CanCollide = false
end

local function restoreHitboxForPlayer(player)
    if originalHitboxProps[player] then
        local props = originalHitboxProps[player]
        local char = player.Character
        if char and char:FindFirstChild("HumanoidRootPart") then
            local hrp = char.HumanoidRootPart
            pcall(function()
                hrp.Size = props.Size; hrp.Transparency = props.Transparency; hrp.BrickColor = props.BrickColor; hrp.Material = props.Material; hrp.CanCollide = props.CanCollide
            end)
        end
        originalHitboxProps[player] = nil
    end
end

local function applyHitboxToAll()
    for _, plr in ipairs(Players:GetPlayers()) do if plr ~= LocalPlayer then pcall(applyHitboxToPlayer, plr) end end
end

function setHitboxExpanderEnabled(enabled)
    hitboxExpanderEnabled = enabled
    if enabled then applyHitboxToAll() else for plr in pairs(originalHitboxProps) do restoreHitboxForPlayer(plr) end end
end

function updateHitboxSize() if hitboxExpanderEnabled then applyHitboxToAll() end end
function updateHitboxTransparency() if hitboxExpanderEnabled then applyHitboxToAll() end end

-- ========== XRAY ==========
local function IsPlayerPart(part)
    for _, p in ipairs(Players:GetPlayers()) do if p.Character and part:IsDescendantOf(p.Character) then return true end end
    return false
end

local function ApplyXrayToPart(part)
    if not part:IsA("BasePart") or IsPlayerPart(part) then return end
    if xrayCache[part] == nil then xrayCache[part] = part.LocalTransparencyModifier or 0 end
    part.LocalTransparencyModifier = 0.65
end

local function EnableXray()
    for _, v in ipairs(Workspace:GetDescendants()) do ApplyXrayToPart(v) end
    if xrayConn then xrayConn:Disconnect() end
    xrayConn = Workspace.DescendantAdded:Connect(ApplyXrayToPart)
end

local function DisableXray()
    if xrayConn then xrayConn:Disconnect(); xrayConn = nil end
    for part, old in pairs(xrayCache) do 
        if part and part.Parent then 
            pcall(function() part.LocalTransparencyModifier = old end)
        end 
    end
    xrayCache = {}
end

-- ========== GUN MARKERS ==========
local function createGunMarker(tool, position)
    local markerPart = Instance.new("Part")
    markerPart.Name = "GunMarker_"..tool.Name
    markerPart.Anchored = true; markerPart.CanCollide = false; markerPart.Transparency = 1
    markerPart.Size = Vector3.new(1,1,1); markerPart.CFrame = CFrame.new(position); markerPart.Parent = Workspace
    local billboard = Instance.new("BillboardGui", markerPart)
    billboard.Size = UDim2.new(4,0,1,0); billboard.AlwaysOnTop = true; billboard.StudsOffset = Vector3.new(0,2,0)
    local textLabel = Instance.new("TextLabel", billboard)
    textLabel.Size = UDim2.new(1,0,1,0); textLabel.BackgroundTransparency = 1; textLabel.Text = "GUN"
    textLabel.TextColor3 = Color3.fromRGB(255,255,0); textLabel.Font = Enum.Font.GothamBlack; textLabel.TextSize = 24; textLabel.TextStrokeTransparency = 0.5
    local markerData = {part=markerPart, tool=tool, connection=nil, removed=false}
    local function removeMarker()
        if markerData.removed then return end
        markerData.removed = true
        if markerData.connection then markerData.connection:Disconnect() end
        pcall(function() markerPart:Destroy() end)
        staticSheriffMarkers[markerData] = nil
    end
    markerData.connection = tool.AncestryChanged:Connect(function()
        if markerData.removed then return end
        local newParent = tool.Parent
        if newParent then
            if newParent:IsA("Backpack") then
                local owner = newParent.Parent
                if owner and owner:IsA("Player") then playersWithGun[owner]=true; removeMarker() end
            elseif newParent:IsA("Model") then
                local owner = Players:GetPlayerFromCharacter(newParent)
                if owner then playersWithGun[owner]=true; removeMarker() end
            end
        end
    end)
    staticSheriffMarkers[markerData] = markerData
end

local function clearStaticSheriffMarkers()
    for markerData in pairs(staticSheriffMarkers) do
        if markerData.connection then markerData.connection:Disconnect() end
        pcall(function() markerData.part:Destroy() end)
        staticSheriffMarkers[markerData] = nil
    end
end

-- ========== ESP TEXT ==========
local function createESP(player)
    if player == LocalPlayer or espObjects[player] then return end
    espObjects[player] = {}
    pcall(function()
        local nameTag = Drawing.new("Text")
        nameTag.Visible=false; nameTag.Center=true; nameTag.Outline=false; nameTag.Font=2; nameTag.Size=14; nameTag.Color=getTeamColor(player)
        espObjects[player].nameTag = nameTag
    end)
    pcall(function()
        local distanceText = Drawing.new("Text")
        distanceText.Visible=false; distanceText.Center=true; distanceText.Outline=false; distanceText.Font=2; distanceText.Size=12; distanceText.Color=Color3.fromRGB(255,255,255)
        espObjects[player].distanceText = distanceText
    end)
end

local function removeESP(player)
    if espObjects[player] then
        if espObjects[player].nameTag then pcall(function() espObjects[player].nameTag:Remove() end) end
        if espObjects[player].distanceText then pcall(function() espObjects[player].distanceText:Remove() end) end
        espObjects[player] = nil
    end
end

local function clearAllESP() for plr in pairs(espObjects) do removeESP(plr) end end

-- ========== GLOW ESP (sistema extraído) ==========
local function updateGlowForPlayer(player)
    if glowObjects[player] then for _, obj in pairs(glowObjects[player]) do pcall(function() obj:Destroy() end) end; glowObjects[player]=nil end
    if not espEnabled then return end
    local role = playerRoles[player] or getPlayerRole(player)
    if not isRoleEnabled(role) or player == LocalPlayer then return end
    local character = player.Character
    if not character then return end
    local highlight = Instance.new("Highlight")
    highlight.FillColor = getTeamColor(player); highlight.OutlineColor = getTeamColor(player)
    highlight.FillTransparency = 0.4; highlight.OutlineTransparency = 0.1
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; highlight.Adornee = character; highlight.Parent = game.CoreGui
    glowObjects[player] = {highlight}
end

local function clearAllGlow()
    for _, data in pairs(glowObjects) do for _, obj in pairs(data) do pcall(function() obj:Destroy() end) end end
    glowObjects = {}
    clearStaticSheriffMarkers()
end

local function updateAllGlows()
    clearAllGlow()
    if espEnabled then for _, plr in ipairs(Players:GetPlayers()) do if plr ~= LocalPlayer then updateGlowForPlayer(plr) end end end
end

-- ========== GUN DROP ESP ==========
local function CreateGunESP(part)
    if not espGunEnabled then return end
    if part:FindFirstChild("GunESP") then return end

    local highlight = Instance.new("Highlight")
    highlight.Name = "GunESP"
    highlight.FillColor = Color3.fromRGB(170,120,255)
    highlight.FillTransparency = 0.7
    highlight.OutlineTransparency = 0.2
    highlight.Parent = part

    local billboard = Instance.new("BillboardGui", part)
    billboard.Name = "GunESP"
    billboard.Size = UDim2.new(0,120,0,20)
    billboard.StudsOffset = Vector3.new(0,2,0)
    billboard.AlwaysOnTop = true

    local text = Instance.new("TextLabel", billboard)
    text.Size = UDim2.new(1,0,1,0)
    text.BackgroundTransparency = 1
    text.Text = "Gun Dropped"
    text.TextColor3 = Color3.fromRGB(210,190,255)
    text.Font = Enum.Font.GothamBold
    text.TextScaled = true
    text.TextStrokeTransparency = 0
end

local function RemoveGunESP()
    for _, v in ipairs(Workspace:GetDescendants()) do
        if v.Name == "GunESP" then
            v:Destroy()
        end
    end
end

Workspace.DescendantAdded:Connect(function(obj)
    if obj.Name == "GunDrop" and obj:IsA("BasePart") and espGunEnabled then
        CreateGunESP(obj)
    end
end)

-- ========== ESP UPDATE ==========
local function updateAllESP()
    if not espEnabled then
        for _, data in pairs(espObjects) do if data.nameTag then data.nameTag.Visible=false end; if data.distanceText then data.distanceText.Visible=false end end
        return
    end
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end
        local role = playerRoles[player] or getPlayerRole(player); playerRoles[player] = role
        if not espObjects[player] then createESP(player) end
        local esp = espObjects[player]
        if esp then
            local char = player.Character
            if char and char:FindFirstChild("Head") and isRoleEnabled(role) then
                local head = char.Head
                local headPos, onScreen = Camera:WorldToViewportPoint(head.Position)
                if onScreen then
                    local distance = (Camera.CFrame.Position - head.Position).Magnitude
                    local color = getTeamColor(player)
                    if esp.nameTag then
                        esp.nameTag.Color = color
                        if espNicksEnabled then esp.nameTag.Position = Vector2.new(headPos.X, headPos.Y-35); esp.nameTag.Text = player.Name; esp.nameTag.Size = getFontSize(distance); esp.nameTag.Visible = true else esp.nameTag.Visible = false end
                    end
                    if esp.distanceText then
                        if espDistanceEnabled then esp.distanceText.Position = Vector2.new(headPos.X, headPos.Y-20); esp.distanceText.Text = math.floor(distance).."m"; esp.distanceText.Size = math.max(8, getFontSize(distance)-2); esp.distanceText.Visible = true else esp.distanceText.Visible = false end
                    end
                else
                    if esp.nameTag then esp.nameTag.Visible=false end; if esp.distanceText then esp.distanceText.Visible=false end
                end
            else
                if esp.nameTag then esp.nameTag.Visible=false end; if esp.distanceText then esp.distanceText.Visible=false end
            end
        end
    end
end

local function recreateAllESP()
    clearAllESP(); clearAllGlow()
    for _, plr in ipairs(Players:GetPlayers()) do if plr ~= LocalPlayer then createESP(plr); updateGlowForPlayer(plr) end end
end

-- ========== AUTO SHOOT (NOVA VERSÃO - SEM CÂMERA) ==========
local function autoShoot()
    if not autoShootEnabled then return end
    if not LocalPlayer.Character then return end
    local char = LocalPlayer.Character
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health <= 0 then return end

    local gun = char:FindFirstChild("Gun")
    if not gun then
        gun = LocalPlayer.Backpack:FindFirstChild("Gun")
        if gun then
            gun.Parent = char
        else
            return
        end
    end

    local murderer = findMurderer()
    if not murderer then return end

    local mChar = murderer.Character
    if not mChar or not mChar:FindFirstChild("HumanoidRootPart") then return end

    local mHRP = mChar.HumanoidRootPart
    local mTorso = mChar:FindFirstChild("Torso") or mChar:FindFirstChild("UpperTorso")
    local mHumanoid = mChar:FindFirstChild("Humanoid")
    if not mTorso or not mHumanoid then return end

    local myHRP = char:FindFirstChild("HumanoidRootPart")
    if not myHRP then return end

    local ping = getPing()
    local delayTime = (ping / 1000) * 1.25
    local velocity = mHRP.Velocity
    local speed = velocity.Magnitude

    local targetPos
    if speed < 1 then
        targetPos = mTorso.Position
    else
        targetPos = mTorso.Position + (velocity * delayTime)
    end

    local originCFrame = CFrame.new(myHRP.Position, targetPos)
    local destCFrame = CFrame.new(targetPos)

    local remote = gun:FindFirstChild("ShootEvent") or gun:FindFirstChild("Shoot")
    if remote then
        remote:FireServer(originCFrame, destCFrame)

        -- Devolver a arma para a mochila em 0.1 segundos
        if gun and gun.Parent == char then
            task.delay(0.1, function()
                if gun and gun.Parent == char and LocalPlayer.Backpack then
                    gun.Parent = LocalPlayer.Backpack
                end
            end)
        end
    end
end

-- ========== AUTO FARM ==========
local function getCharacter() return LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait() end
local function getHRP() return getCharacter():WaitForChild("HumanoidRootPart") end
local function getHumanoid() return getCharacter():WaitForChild("Humanoid") end

local function get_nearest_coin()
    local hrp = getHRP(); local closest, dist = nil, math.huge
    for _, m in ipairs(Workspace:GetChildren()) do
        if m:FindFirstChild("CoinContainer") then
            for _, coin in ipairs(m.CoinContainer:GetChildren()) do
                if coin:IsA("BasePart") and coin:FindFirstChild("TouchInterest") then
                    local d = (hrp.Position - coin.Position).Magnitude
                    if d < dist and d <= 100 then closest, dist = coin, d end
                end
            end
        end
    end
    return closest, dist
end

-- ========== FLING ==========
local function RefreshPlayerList()
    if not FlingPlayerScrollFrame then return end
    for _, child in ipairs(FlingPlayerScrollFrame:GetChildren()) do child:Destroy() end
    PlayerCheckboxes = {}
    local PlayerList = Players:GetPlayers(); table.sort(PlayerList, function(a,b) return a.Name:lower() < b.Name:lower() end)
    local y = 5
    for _, player in ipairs(PlayerList) do
        if player ~= LocalPlayer then
            local PlayerEntry = Instance.new("Frame")
            PlayerEntry.Size = UDim2.new(1,-10,0,30); PlayerEntry.Position = UDim2.new(0,5,0,y); PlayerEntry.BackgroundColor3 = Color3.fromRGB(0,0,0); PlayerEntry.BackgroundTransparency = 0.3; PlayerEntry.BorderSizePixel = 0
            Instance.new("UICorner", PlayerEntry).CornerRadius = UDim.new(0,6); PlayerEntry.Parent = FlingPlayerScrollFrame
            local Checkbox = Instance.new("TextButton")
            Checkbox.Size = UDim2.new(0,24,0,24); Checkbox.Position = UDim2.new(0,3,0.5,-12); Checkbox.BackgroundColor3 = Color3.fromRGB(0,0,0); Checkbox.BackgroundTransparency = 0.3; Checkbox.BorderSizePixel=0; Checkbox.Text=""
            Instance.new("UICorner", Checkbox).CornerRadius = UDim.new(0,6); Checkbox.Parent = PlayerEntry
            local Checkmark = Instance.new("TextLabel")
            Checkmark.Size = UDim2.new(1,0,1,0); Checkmark.BackgroundTransparency=1; Checkmark.Text="✓"; Checkmark.TextColor3=Color3.fromRGB(0,255,0); Checkmark.TextSize=18; Checkmark.Font=Enum.Font.GothamBlack; Checkmark.Visible = SelectedTargets[player.Name] ~= nil; Checkmark.Parent = Checkbox
            local NameLabel = Instance.new("TextLabel")
            NameLabel.Size = UDim2.new(1,-35,1,0); NameLabel.Position = UDim2.new(0,30,0,0); NameLabel.BackgroundTransparency=1; NameLabel.Text=player.Name; NameLabel.TextColor3=Color3.fromRGB(255,255,255); NameLabel.TextSize=14; NameLabel.Font=Enum.Font.GothamBlack; NameLabel.TextXAlignment=Enum.TextXAlignment.Left; NameLabel.Parent=PlayerEntry
            local ClickArea = Instance.new("TextButton")
            ClickArea.Size=UDim2.new(1,0,1,0); ClickArea.BackgroundTransparency=1; ClickArea.Text=""; ClickArea.ZIndex=2; ClickArea.Parent=PlayerEntry
            ClickArea.MouseButton1Click:Connect(function()
                if SelectedTargets[player.Name] then SelectedTargets[player.Name]=nil; Checkmark.Visible=false else SelectedTargets[player.Name]=player; Checkmark.Visible=true end
                UpdateFlingStatus()
            end)
            PlayerCheckboxes[player.Name] = {Entry=PlayerEntry, Checkmark=Checkmark}
            y = y + 35
        end
    end
    FlingPlayerScrollFrame.CanvasSize = UDim2.new(0,0,0,y+5)
end

local function CountSelectedTargets()
    local c=0; for _ in pairs(SelectedTargets) do c=c+1 end; return c
end

local function UpdateFlingStatus()
    if not FlingStatusLabel then return end
    local count = CountSelectedTargets()
    if FlingActive then FlingStatusLabel.Text = "Flinging "..count.." target(s)"; FlingStatusLabel.TextColor3=Color3.fromRGB(255,80,80)
    else FlingStatusLabel.Text = count.." target(s) selected"; FlingStatusLabel.TextColor3=Color3.fromRGB(255,255,255) end
end

local function ToggleAllPlayers(select)
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local cb = PlayerCheckboxes[player.Name]
            if cb then if select then SelectedTargets[player.Name]=player; cb.Checkmark.Visible=true else SelectedTargets[player.Name]=nil; cb.Checkmark.Visible=false end end
        end
    end
    UpdateFlingStatus()
end

local function Message(title, text, time)
    game:GetService("StarterGui"):SetCore("SendNotification", {Title=title, Text=text, Duration=time or 5})
end

local function SkidFling(TargetPlayer)
    local Character = LocalPlayer.Character
    local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
    local RootPart = Humanoid and Humanoid.RootPart
    local TCharacter = TargetPlayer.Character
    if not TCharacter then return end
    local THumanoid = TCharacter:FindFirstChildOfClass("Humanoid")
    local TRootPart = THumanoid and THumanoid.RootPart
    local THead = TCharacter:FindFirstChild("Head")
    local Accessory = TCharacter:FindFirstChildOfClass("Accessory")
    local Handle = Accessory and Accessory:FindFirstChild("Handle")
    if not Character or not Humanoid or not RootPart then return Message("Error","Your character is not ready",2) end
    if RootPart.Velocity.Magnitude < 50 then getgenv().OldPos = RootPart.CFrame end
    if THumanoid and THumanoid.Sit then return Message("Error", TargetPlayer.Name.." is sitting",2) end
    if THead then workspace.CurrentCamera.CameraSubject = THead elseif Handle then workspace.CurrentCamera.CameraSubject = Handle elseif THumanoid and TRootPart then workspace.CurrentCamera.CameraSubject = THumanoid end
    if not TCharacter:FindFirstChildWhichIsA("BasePart") then return end
    local FPos = function(BasePart, Pos, Ang)
        RootPart.CFrame = CFrame.new(BasePart.Position) * Pos * Ang
        Character:SetPrimaryPartCFrame(CFrame.new(BasePart.Position) * Pos * Ang)
        RootPart.Velocity = Vector3.new(9e7, 9e7*10, 9e7)
        RootPart.RotVelocity = Vector3.new(9e8,9e8,9e8)
    end
    local SFBasePart = function(BasePart)
        local TimeToWait = 3; local Time = tick(); local Angle = 0
        repeat
            if RootPart and THumanoid then
                if BasePart.Velocity.Magnitude < 50 then
                    Angle = Angle + 100
                    FPos(BasePart, CFrame.new(0,1.5,0)+THumanoid.MoveDirection*BasePart.Velocity.Magnitude/1.25, CFrame.Angles(math.rad(Angle),0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,-1.5,0)+THumanoid.MoveDirection*BasePart.Velocity.Magnitude/1.25, CFrame.Angles(math.rad(Angle),0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,1.5,0)+THumanoid.MoveDirection*BasePart.Velocity.Magnitude/1.25, CFrame.Angles(math.rad(Angle),0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,-1.5,0)+THumanoid.MoveDirection*BasePart.Velocity.Magnitude/1.25, CFrame.Angles(math.rad(Angle),0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,1.5,0)+THumanoid.MoveDirection, CFrame.Angles(math.rad(Angle),0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,-1.5,0)+THumanoid.MoveDirection, CFrame.Angles(math.rad(Angle),0,0)); task.wait()
                else
                    FPos(BasePart, CFrame.new(0,1.5,THumanoid.WalkSpeed), CFrame.Angles(math.rad(90),0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,-1.5,-THumanoid.WalkSpeed), CFrame.Angles(0,0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,1.5,THumanoid.WalkSpeed), CFrame.Angles(math.rad(90),0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,-1.5,0), CFrame.Angles(math.rad(90),0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,-1.5,0), CFrame.Angles(0,0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,-1.5,0), CFrame.Angles(math.rad(90),0,0)); task.wait()
                    FPos(BasePart, CFrame.new(0,-1.5,0), CFrame.Angles(0,0,0)); task.wait()
                end
            end
        until Time + TimeToWait < tick() or not FlingActive
    end
    workspace.FallenPartsDestroyHeight = 0/0
    local BV = Instance.new("BodyVelocity")
    BV.Parent = RootPart; BV.Velocity = Vector3.new(0,0,0); BV.MaxForce = Vector3.new(9e9,9e9,9e9)
    Humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
    if TRootPart then SFBasePart(TRootPart) elseif THead then SFBasePart(THead) elseif Handle then SFBasePart(Handle) else return Message("Error", TargetPlayer.Name.." has no valid parts",2) end
    BV:Destroy(); Humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, true); workspace.CurrentCamera.CameraSubject = Humanoid
    if getgenv().OldPos then
        repeat
            RootPart.CFrame = getgenv().OldPos * CFrame.new(0,.5,0)
            Character:SetPrimaryPartCFrame(getgenv().OldPos * CFrame.new(0,.5,0))
            Humanoid:ChangeState("GettingUp")
            for _, part in ipairs(Character:GetChildren()) do if part:IsA("BasePart") then part.Velocity, part.RotVelocity = Vector3.new(), Vector3.new() end end
            task.wait()
        until (RootPart.Position - getgenv().OldPos.p).Magnitude < 25
        workspace.FallenPartsDestroyHeight = getgenv().FPDH
    end
end

local function StartFling()
    if FlingActive then return end
    local count = CountSelectedTargets()
    if count == 0 then if FlingStatusLabel then FlingStatusLabel.Text="No targets selected!"; task.wait(1); FlingStatusLabel.Text="Select targets to fling" end return end
    FlingActive = true; UpdateFlingStatus(); Message("Started","Flinging "..count.." targets",2)
    task.spawn(function()
        while FlingActive do
            local validTargets = {}
            for name, player in pairs(SelectedTargets) do
                if player and player.Parent then validTargets[name]=player else SelectedTargets[name]=nil; local cb=PlayerCheckboxes[name]; if cb then cb.Checkmark.Visible=false end end
            end
            for _, player in pairs(validTargets) do if FlingActive then SkidFling(player); task.wait(0.1) else break end end
            UpdateFlingStatus(); task.wait(0.5)
        end
    end)
end

local function StopFling()
    if not FlingActive then return end
    FlingActive=false; UpdateFlingStatus(); Message("Stopped","Fling has been stopped",2)
end

local function teleportToMouse()
    local mouse = LocalPlayer:GetMouse(); if not mouse then return end
    local position = mouse.Hit.p
    if position and LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
        LocalPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(position.X, position.Y+3, position.Z)
    end
end

-- ========== ANTI FLING ==========
local function applyAntiFlingToPlayer(player)
    if player == LocalPlayer then return end
    local char = player.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if hrp then
        hrp.Velocity = Vector3.new(0,0,0)
        hrp.RotVelocity = Vector3.new(0,0,0)
        hrp.CanCollide = false
    end
end

local function startAntiFling()
    if antiFlingLoopConn then return end
    antiFlingLoopConn = RunService.Heartbeat:Connect(function()
        if not antiFlingEnabled then return end
        if tick() - (antiFlingLoopConn.lastCheck or 0) >= 1.0 then
            antiFlingLoopConn.lastCheck = tick()
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer then
                    applyAntiFlingToPlayer(plr)
                end
            end
        end
    end)
end

local function stopAntiFling()
    if antiFlingLoopConn then antiFlingLoopConn:Disconnect(); antiFlingLoopConn=nil end
end

-- ========== ANTI AFK ==========
local function simulateActivity()
    if not antiAFKEnabled then return end
    if VirtualUser then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    elseif VirtualInputManager then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.W, false, game)
            task.wait(0.1)
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.W, false, game)
        end)
    end
end

-- ========== GUI ==========
local minimized = false
local function toggleMinimize()
    if not MainFrame or not MinimizedFrame then return end
    minimized = not minimized
    if minimized then savedPosition = MainFrame.Position; MainFrame.Visible = false; MinimizedFrame.Visible = true; MinimizedFrame.Position = savedPosition; if KeyMenu then KeyMenu.Visible=false end; if AutoShootKeyMenu then AutoShootKeyMenu.Visible=false end
    else MainFrame.Visible = true; MinimizedFrame.Visible = false; if savedPosition then MainFrame.Position = savedPosition end end
end

local COLORS = {PRIMARY=Color3.fromRGB(0,0,0), SECONDARY=Color3.fromRGB(35,35,35), ENABLED=Color3.fromRGB(0,200,0), DISABLED=Color3.fromRGB(200,0,0), TEXT=Color3.fromRGB(255,255,255)}

ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "AngelProject"; ScreenGui.ResetOnSpawn=false; ScreenGui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling; ScreenGui.IgnoreGuiInset=true
safeCall(function() if syn and syn.protect_gui then syn.protect_gui(ScreenGui) end; ScreenGui.Parent=game.CoreGui end)
if not ScreenGui.Parent then ScreenGui.Parent = LocalPlayer.PlayerGui end

MainFrame = Instance.new("Frame", ScreenGui)
MainFrame.Size=UDim2.new(0,540,0,500); MainFrame.Position=UDim2.new(0.5,-270,0.5,-250); MainFrame.BackgroundColor3=COLORS.PRIMARY; MainFrame.BackgroundTransparency=0.75; MainFrame.BorderSizePixel=0; MainFrame.Active=true; MainFrame.Visible=true
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0,12)

local TitleBar = Instance.new("Frame", MainFrame)
-- ========== BARRA DE TÍTULO AUMENTADA ==========
TitleBar.Size=UDim2.new(1,0,0,80); TitleBar.BackgroundColor3=Color3.fromRGB(0,0,0); TitleBar.BackgroundTransparency=0.5; TitleBar.BorderSizePixel=0; TitleBar.Active=true
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0,12)

-- TÍTULO E CRÉDITOS SUBIDOS MAIS PARA CIMA (Y = -15) E FONTES MAIORES
local Title = Instance.new("TextLabel", TitleBar)
Title.Size = UDim2.new(0, 180, 1, 0)
Title.Position = UDim2.new(0, 15, 0, -15)
Title.BackgroundTransparency = 1
Title.Text = "Angel Project"
Title.TextColor3 = PURPLE_COLOR
Title.Font = Enum.Font.GothamBlack
Title.TextSize = 22
Title.TextXAlignment = Enum.TextXAlignment.Left

local Credits = Instance.new("TextLabel", TitleBar)
Credits.Size = UDim2.new(0, 180, 1, 0)
Credits.Position = UDim2.new(0, 200, 0, -15)
Credits.BackgroundTransparency = 1
Credits.Text = "by: machadones"
Credits.TextColor3 = PURPLE_COLOR
Credits.Font = Enum.Font.Gotham
Credits.TextSize = 18
Credits.TextXAlignment = Enum.TextXAlignment.Left

-- ABAS BEM MAIS PARA BAIXO (Y = 50, para dar um espaço grande)
local TabContainer = Instance.new("Frame", TitleBar)
TabContainer.Size=UDim2.new(0, 480, 0, 30); TabContainer.Position=UDim2.new(1, -510, 0, 50); TabContainer.BackgroundTransparency=1; TabContainer.BorderSizePixel=0
local TabList = Instance.new("UIListLayout", TabContainer)
TabList.FillDirection=Enum.FillDirection.Horizontal; TabList.HorizontalAlignment=Enum.HorizontalAlignment.Center; TabList.VerticalAlignment=Enum.VerticalAlignment.Center; TabList.SortOrder=Enum.SortOrder.LayoutOrder; TabList.Padding=UDim.new(0,4)

local function createTabButton(parent, text, onClick)
    local btn = Instance.new("TextButton", parent)
    btn.Size=UDim2.new(0,60,0,28); btn.BackgroundColor3=Color3.fromRGB(0,0,0); btn.BackgroundTransparency=0.3; btn.BorderSizePixel=0; btn.Text=text; btn.TextColor3=Color3.fromRGB(255,255,255); btn.Font=Enum.Font.GothamBlack; btn.TextSize=13
    Instance.new("UICorner", btn).CornerRadius=UDim.new(0,6)
    btn.MouseButton1Click:Connect(onClick)
    return btn
end

local ESPButton = createTabButton(TabContainer,"ESP",function() setActiveTab("ESP") end)
local HitboxButton = createTabButton(TabContainer,"Hitbox",function() setActiveTab("Hitbox") end)
local FlingButton = createTabButton(TabContainer,"Fling",function() setActiveTab("Fling") end)
local TrollButton = createTabButton(TabContainer,"Troll",function() setActiveTab("Troll") end)
local AutoFarmButton = createTabButton(TabContainer,"Farm",function() setActiveTab("AutoFarm") end)

-- ========== BOTÃO DE ANONIMATO NA BARRA SUPERIOR ==========
local AnonimatoBtn = Instance.new("TextButton", TabContainer)
AnonimatoBtn.Size = UDim2.new(0, 80, 0, 28)
AnonimatoBtn.BackgroundColor3 = Color3.fromRGB(0,0,0)
AnonimatoBtn.BackgroundTransparency = 0.3
AnonimatoBtn.BorderSizePixel = 0
AnonimatoBtn.Text = "🕵️OFF"
AnonimatoBtn.TextColor3 = Color3.fromRGB(255,255,255)
AnonimatoBtn.Font = Enum.Font.GothamBlack
AnonimatoBtn.TextSize = 13
Instance.new("UICorner", AnonimatoBtn).CornerRadius = UDim.new(0, 6)
AnonimatoBtn.MouseButton1Click:Connect(function()
    anonymityEnabled = not anonymityEnabled
    AnonimatoBtn.Text = anonymityEnabled and "🕵️ON" or "🕵️OFF"
    AnonimatoBtn.BackgroundColor3 = anonymityEnabled and Color3.fromRGB(0, 200, 0) or Color3.fromRGB(0, 0, 0)
end)

local MinimizeButton = Instance.new("TextButton", TitleBar)
MinimizeButton.Size=UDim2.new(0,30,0,30); MinimizeButton.Position=UDim2.new(1,-40,0.5,-15); MinimizeButton.BackgroundColor3=Color3.fromRGB(0,0,0); MinimizeButton.BorderSizePixel=0; MinimizeButton.Text=""
Instance.new("UICorner", MinimizeButton).CornerRadius=UDim.new(0,6)
local MinimizeIcon = Instance.new("TextLabel", MinimizeButton)
MinimizeIcon.Text="+"; MinimizeIcon.Size=UDim2.new(1,0,1,0); MinimizeIcon.BackgroundTransparency=1; MinimizeIcon.TextColor3=Color3.fromRGB(255,255,255); MinimizeIcon.Font=Enum.Font.GothamBlack; MinimizeIcon.TextSize=24; MinimizeIcon.TextScaled=true
MinimizeButton.MouseButton1Click:Connect(toggleMinimize)

local draggingPanel=false; local dragStartPos, panelStartPos
TitleBar.InputBegan:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 then draggingPanel=true; dragStartPos=input.Position; panelStartPos=MainFrame.Position end end)
UserInputService.InputChanged:Connect(function(input)
    if draggingPanel and input.UserInputType==Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStartPos
        MainFrame.Position = UDim2.new(panelStartPos.X.Scale, panelStartPos.X.Offset+delta.X, panelStartPos.Y.Scale, panelStartPos.Y.Offset+delta.Y)
        savedPosition = MainFrame.Position
        if KeyMenu and KeyMenu.Visible and ChangeKeyButton then KeyMenu.Position=UDim2.new(0,ChangeKeyButton.AbsolutePosition.X-150,0,ChangeKeyButton.AbsolutePosition.Y+35) end
        if AutoShootKeyMenu and AutoShootKeyMenu.Visible and ChangeAutoShootKeyButton then AutoShootKeyMenu.Position=UDim2.new(0,ChangeAutoShootKeyButton.AbsolutePosition.X-150,0,ChangeAutoShootKeyButton.AbsolutePosition.Y+35) end
    end
end)
UserInputService.InputEnded:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 then draggingPanel=false end end)

MinimizedFrame = Instance.new("TextButton", ScreenGui)
MinimizedFrame.Size=UDim2.new(0,50,0,50); MinimizedFrame.Position=UDim2.new(0.5,-25,0.5,-25); MinimizedFrame.BackgroundColor3=Color3.fromRGB(0,0,0); MinimizedFrame.BorderSizePixel=0; MinimizedFrame.Visible=false; MinimizedFrame.Active=true; MinimizedFrame.Draggable=true; MinimizedFrame.Text="🔪"; MinimizedFrame.TextColor3=Color3.fromRGB(255,255,255); MinimizedFrame.Font=Enum.Font.GothamBlack; MinimizedFrame.TextSize=30; MinimizedFrame.TextScaled=true
Instance.new("UICorner", MinimizedFrame).CornerRadius=UDim.new(0,25)
MinimizedFrame.MouseButton1Click:Connect(toggleMinimize)

local draggingMinimized=false; local dragStartMinimizedPos, minimizedStartPos
MinimizedFrame.InputBegan:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 then draggingMinimized=true; dragStartMinimizedPos=input.Position; minimizedStartPos=MinimizedFrame.Position end end)
UserInputService.InputChanged:Connect(function(input) if draggingMinimized and input.UserInputType==Enum.UserInputType.MouseMovement then local delta=input.Position-dragStartMinimizedPos; MinimizedFrame.Position=UDim2.new(minimizedStartPos.X.Scale, minimizedStartPos.X.Offset+delta.X, minimizedStartPos.Y.Scale, minimizedStartPos.Y.Offset+delta.Y); savedPosition=MinimizedFrame.Position end end)
UserInputService.InputEnded:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 then draggingMinimized=false end end)

local ContentContainer = Instance.new("Frame", MainFrame)
-- CONTEÚDO DESLOCADO PARA BAIXO PARA ACOMPANHAR A BARRA MAIS ALTA
ContentContainer.Size=UDim2.new(1,-20,1,-175); ContentContainer.Position=UDim2.new(0,10,0,80); ContentContainer.BackgroundTransparency=1; ContentContainer.BorderSizePixel=0

local KeyPanel = Instance.new("Frame", MainFrame)
KeyPanel.Size=UDim2.new(1,-20,0,45); KeyPanel.Position=UDim2.new(0,10,1,-110); KeyPanel.BackgroundColor3=OPTION_BUTTON_COLOR; KeyPanel.BackgroundTransparency=OPTION_BUTTON_TRANSPARENCY; KeyPanel.BorderSizePixel=0
Instance.new("UICorner", KeyPanel).CornerRadius=UDim.new(0,10)
local KeyLabel = Instance.new("TextLabel", KeyPanel)
KeyLabel.Text="Tecla minimizar:"; KeyLabel.Size=UDim2.new(0,150,1,0); KeyLabel.Position=UDim2.new(0,10,0,0); KeyLabel.BackgroundTransparency=1; KeyLabel.TextColor3=Color3.fromRGB(255,255,255); KeyLabel.Font=Enum.Font.GothamBlack; KeyLabel.TextSize=11; KeyLabel.TextXAlignment=Enum.TextXAlignment.Left
CurrentKeyButton = Instance.new("TextButton", KeyPanel)
CurrentKeyButton.Size=UDim2.new(0,80,0,28); CurrentKeyButton.Position=UDim2.new(0,165,0.5,-14); CurrentKeyButton.BackgroundColor3=Color3.fromRGB(0,0,0); CurrentKeyButton.BorderSizePixel=0; CurrentKeyButton.Text="Insert"; CurrentKeyButton.TextColor3=Color3.fromRGB(255,255,255); CurrentKeyButton.Font=Enum.Font.GothamBlack; CurrentKeyButton.TextSize=11
Instance.new("UICorner", CurrentKeyButton).CornerRadius=UDim.new(0,6)
ChangeKeyButton = Instance.new("TextButton", KeyPanel)
ChangeKeyButton.Size=UDim2.new(0,60,0,28); ChangeKeyButton.Position=UDim2.new(0,255,0.5,-14); ChangeKeyButton.BackgroundColor3=Color3.fromRGB(0,0,0); ChangeKeyButton.BorderSizePixel=0; ChangeKeyButton.Text="Mudar"; ChangeKeyButton.TextColor3=Color3.fromRGB(255,255,255); ChangeKeyButton.Font=Enum.Font.GothamBlack; ChangeKeyButton.TextSize=11
Instance.new("UICorner", ChangeKeyButton).CornerRadius=UDim.new(0,6)

KeyMenu = Instance.new("Frame", ScreenGui)
KeyMenu.Size=UDim2.new(0,250,0,120); KeyMenu.BackgroundColor3=COLORS.SECONDARY; KeyMenu.BorderSizePixel=0; KeyMenu.BackgroundTransparency=0.15; KeyMenu.Visible=false; KeyMenu.ZIndex=50
Instance.new("UICorner", KeyMenu).CornerRadius=UDim.new(0,8)
local KeyMenuTitle = Instance.new("TextLabel", KeyMenu)
KeyMenuTitle.Text="Pressione uma tecla..."; KeyMenuTitle.Size=UDim2.new(1,0,0,40); KeyMenuTitle.BackgroundColor3=Color3.fromRGB(0,0,0); KeyMenuTitle.TextColor3=Color3.new(1,1,1); KeyMenuTitle.Font=Enum.Font.GothamBlack; KeyMenuTitle.TextSize=14; KeyMenuTitle.TextXAlignment=Enum.TextXAlignment.Center
Instance.new("UICorner", KeyMenuTitle).CornerRadius=UDim.new(0,8)
local KeyMenuSub = Instance.new("TextLabel", KeyMenu)
KeyMenuSub.Text="Aguardando tecla..."; KeyMenuSub.Size=UDim2.new(1,0,0,30); KeyMenuSub.Position=UDim2.new(0,0,0,50); KeyMenuSub.BackgroundTransparency=1; KeyMenuSub.TextColor3=COLORS.TEXT; KeyMenuSub.Font=Enum.Font.GothamBlack; KeyMenuSub.TextSize=12; KeyMenuSub.TextXAlignment=Enum.TextXAlignment.Center

local waitingForKey=false; local keyConnection=nil
local function closeKeyMenu() KeyMenu.Visible=false; if keyConnection then keyConnection:Disconnect(); keyConnection=nil end; waitingForKey=false end
ChangeKeyButton.MouseButton1Click:Connect(function()
    if KeyMenu.Visible then closeKeyMenu() else
        KeyMenu.Visible=true; if keyConnection then keyConnection:Disconnect() end; waitingForKey=true; KeyMenuTitle.Text="Pressione uma tecla..."; KeyMenuTitle.BackgroundColor3=Color3.fromRGB(0,0,0)
        keyConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
            if gameProcessed then return end
            if waitingForKey then local key=input.KeyCode
                if key ~= Enum.KeyCode.Unknown then toggleKey=key; CurrentKeyButton.Text=tostring(key):gsub("Enum.KeyCode.",""); KeyMenuTitle.Text="Tecla selecionada!"; KeyMenuTitle.BackgroundColor3=Color3.fromRGB(0,0,0); waitingForKey=false; task.wait(0.5); closeKeyMenu() end
            end
        end)
    end
end)

local AutoShootKeyPanel = Instance.new("Frame", MainFrame)
AutoShootKeyPanel.Size=UDim2.new(1,-20,0,45); AutoShootKeyPanel.Position=UDim2.new(0,10,1,-55); AutoShootKeyPanel.BackgroundColor3=OPTION_BUTTON_COLOR; AutoShootKeyPanel.BackgroundTransparency=OPTION_BUTTON_TRANSPARENCY; AutoShootKeyPanel.BorderSizePixel=0
Instance.new("UICorner", AutoShootKeyPanel).CornerRadius=UDim.new(0,10)
local AutoShootKeyLabel = Instance.new("TextLabel", AutoShootKeyPanel)
AutoShootKeyLabel.Text="Tecla Auto Shoot:"; AutoShootKeyLabel.Size=UDim2.new(0,150,1,0); AutoShootKeyLabel.Position=UDim2.new(0,10,0,0); AutoShootKeyLabel.BackgroundTransparency=1; AutoShootKeyLabel.TextColor3=Color3.fromRGB(255,255,255); AutoShootKeyLabel.Font=Enum.Font.GothamBlack; AutoShootKeyLabel.TextSize=11; AutoShootKeyLabel.TextXAlignment=Enum.TextXAlignment.Left
CurrentAutoShootKeyButton = Instance.new("TextButton", AutoShootKeyPanel)
CurrentAutoShootKeyButton.Size=UDim2.new(0,80,0,28); CurrentAutoShootKeyButton.Position=UDim2.new(0,165,0.5,-14); CurrentAutoShootKeyButton.BackgroundColor3=Color3.fromRGB(0,0,0); CurrentAutoShootKeyButton.BorderSizePixel=0; CurrentAutoShootKeyButton.Text="Q"; CurrentAutoShootKeyButton.TextColor3=Color3.fromRGB(255,255,255); CurrentAutoShootKeyButton.Font=Enum.Font.GothamBlack; CurrentAutoShootKeyButton.TextSize=11
Instance.new("UICorner", CurrentAutoShootKeyButton).CornerRadius=UDim.new(0,6)
ChangeAutoShootKeyButton = Instance.new("TextButton", AutoShootKeyPanel)
ChangeAutoShootKeyButton.Size=UDim2.new(0,60,0,28); ChangeAutoShootKeyButton.Position=UDim2.new(0,255,0.5,-14); ChangeAutoShootKeyButton.BackgroundColor3=Color3.fromRGB(0,0,0); ChangeAutoShootKeyButton.BorderSizePixel=0; ChangeAutoShootKeyButton.Text="Mudar"; ChangeAutoShootKeyButton.TextColor3=Color3.fromRGB(255,255,255); ChangeAutoShootKeyButton.Font=Enum.Font.GothamBlack; ChangeAutoShootKeyButton.TextSize=11
Instance.new("UICorner", ChangeAutoShootKeyButton).CornerRadius=UDim.new(0,6)

AutoShootKeyMenu = Instance.new("Frame", ScreenGui)
AutoShootKeyMenu.Size=UDim2.new(0,250,0,120); AutoShootKeyMenu.BackgroundColor3=COLORS.SECONDARY; AutoShootKeyMenu.BorderSizePixel=0; AutoShootKeyMenu.BackgroundTransparency=0.15; AutoShootKeyMenu.Visible=false; AutoShootKeyMenu.ZIndex=50
Instance.new("UICorner", AutoShootKeyMenu).CornerRadius=UDim.new(0,8)
local AutoShootKeyMenuTitle = Instance.new("TextLabel", AutoShootKeyMenu)
AutoShootKeyMenuTitle.Text="Pressione uma tecla..."; AutoShootKeyMenuTitle.Size=UDim2.new(1,0,0,40); AutoShootKeyMenuTitle.BackgroundColor3=Color3.fromRGB(0,0,0); AutoShootKeyMenuTitle.TextColor3=Color3.new(1,1,1); AutoShootKeyMenuTitle.Font=Enum.Font.GothamBlack; AutoShootKeyMenuTitle.TextSize=14; AutoShootKeyMenuTitle.TextXAlignment=Enum.TextXAlignment.Center
Instance.new("UICorner", AutoShootKeyMenuTitle).CornerRadius=UDim.new(0,8)
local AutoShootKeyMenuSub = Instance.new("TextLabel", AutoShootKeyMenu)
AutoShootKeyMenuSub.Text="Aguardando tecla..."; AutoShootKeyMenuSub.Size=UDim2.new(1,0,0,30); AutoShootKeyMenuSub.Position=UDim2.new(0,0,0,50); AutoShootKeyMenuSub.BackgroundTransparency=1; AutoShootKeyMenuSub.TextColor3=COLORS.TEXT; AutoShootKeyMenuSub.Font=Enum.Font.GothamBlack; AutoShootKeyMenuSub.TextSize=12; AutoShootKeyMenuSub.TextXAlignment=Enum.TextXAlignment.Center

local waitingForAutoShootKey=false; local autoShootKeyConnection=nil
local function closeAutoShootKeyMenu() AutoShootKeyMenu.Visible=false; if autoShootKeyConnection then autoShootKeyConnection:Disconnect(); autoShootKeyConnection=nil end; waitingForAutoShootKey=false end
ChangeAutoShootKeyButton.MouseButton1Click:Connect(function()
    if AutoShootKeyMenu.Visible then closeAutoShootKeyMenu() else
        AutoShootKeyMenu.Visible=true; if autoShootKeyConnection then autoShootKeyConnection:Disconnect() end; waitingForAutoShootKey=true; AutoShootKeyMenuTitle.Text="Pressione uma tecla..."; AutoShootKeyMenuTitle.BackgroundColor3=Color3.fromRGB(0,0,0)
        autoShootKeyConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
            if gameProcessed then return end
            if waitingForAutoShootKey then local key=input.KeyCode
                if key ~= Enum.KeyCode.Unknown then autoShootKey=key; CurrentAutoShootKeyButton.Text=tostring(key):gsub("Enum.KeyCode.",""); AutoShootKeyMenuTitle.Text="Tecla selecionada!"; AutoShootKeyMenuTitle.BackgroundColor3=Color3.fromRGB(0,0,0); waitingForAutoShootKey=false; task.wait(0.5); closeAutoShootKeyMenu() end
            end
        end)
    end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.UserInputType==Enum.UserInputType.MouseButton1 then
        if KeyMenu and KeyMenu.Visible then local mp=UserInputService:GetMouseLocation(); local p=KeyMenu.AbsolutePosition; local s=KeyMenu.AbsoluteSize; if not (mp.X>=p.X and mp.X<=p.X+s.X and mp.Y>=p.Y and mp.Y<=p.Y+s.Y) and ChangeKeyButton and not (mp.X>=ChangeKeyButton.AbsolutePosition.X and mp.X<=ChangeKeyButton.AbsolutePosition.X+ChangeKeyButton.AbsoluteSize.X and mp.Y>=ChangeKeyButton.AbsolutePosition.Y and mp.Y<=ChangeKeyButton.AbsolutePosition.Y+ChangeKeyButton.AbsoluteSize.Y) then closeKeyMenu() end end
        if AutoShootKeyMenu and AutoShootKeyMenu.Visible then local mp=UserInputService:GetMouseLocation(); local p=AutoShootKeyMenu.AbsolutePosition; local s=AutoShootKeyMenu.AbsoluteSize; if not (mp.X>=p.X and mp.X<=p.X+s.X and mp.Y>=p.Y and mp.Y<=p.Y+s.Y) and ChangeAutoShootKeyButton and not (mp.X>=ChangeAutoShootKeyButton.AbsolutePosition.X and mp.X<=ChangeAutoShootKeyButton.AbsolutePosition.X+ChangeAutoShootKeyButton.AbsoluteSize.X and mp.Y>=ChangeAutoShootKeyButton.AbsolutePosition.Y and mp.Y<=ChangeAutoShootKeyButton.AbsolutePosition.Y+ChangeAutoShootKeyButton.AbsoluteSize.Y) then closeAutoShootKeyMenu() end end
    end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == toggleKey then toggleMinimize() end
    if input.KeyCode == autoShootKey and autoShootEnabled then autoShoot() end
    if input.KeyCode == xrayKey then xrayEnabled = not xrayEnabled; if xrayEnabled then EnableXray() else DisableXray() end; if xrayToggle and xrayToggle.set then xrayToggle.set(xrayEnabled) end end
    if tpEnabled and input.UserInputType==Enum.UserInputType.MouseButton1 then local ctrl=UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl); if ctrl then teleportToMouse() end end
end)

local visualSection, extraSection, trollSection, farmSection
local function updateCategoryColors()
    local anyVisualActive = espEnabled or espNicksEnabled or espDistanceEnabled or espGunEnabled or xrayEnabled
    if visualSection then visualSection.TextColor3 = anyVisualActive and GREEN_COLOR or PURPLE_COLOR end
    
    if trollSection then
        local anyTrollActive = autoShootEnabled or tpEnabled or antiFlingEnabled
        trollSection.TextColor3 = anyTrollActive and GREEN_COLOR or PURPLE_COLOR
    end
    if farmSection then
        local anyFarmActive = autoFarmEnabled or stealthModeEnabled or autoResetEnabled or disableRenderEnabled or antiAFKEnabled
        farmSection.TextColor3 = anyFarmActive and GREEN_COLOR or PURPLE_COLOR
    end
    
    if extraSection then 
        local anyExtraActive = tpEnabled or autoShootEnabled or hitboxExpanderEnabled or xrayEnabled
        extraSection.TextColor3 = anyExtraActive and GREEN_COLOR or PURPLE_COLOR
    end
end

local function createSection(parent, name)
    local label = Instance.new("TextLabel", parent)
    label.Text=name; label.Size=UDim2.new(1,0,0,28); label.BackgroundTransparency=1; label.TextColor3=PURPLE_COLOR; label.Font=Enum.Font.GothamBlack; label.TextSize=14; label.TextXAlignment=Enum.TextXAlignment.Center
    return label
end

local function createToggleButton(parent, name, getState, onToggle)
    local button = Instance.new("Frame", parent)
    button.Size=UDim2.new(1,0,0,32); button.BackgroundColor3=OPTION_BUTTON_COLOR; button.BackgroundTransparency=OPTION_BUTTON_TRANSPARENCY; button.BorderSizePixel=0
    Instance.new("UICorner", button).CornerRadius=UDim.new(0,6)
    local statusIndicator = Instance.new("Frame", button)
    statusIndicator.Size=UDim2.new(0,14,0,14); statusIndicator.Position=UDim2.new(0,8,0.5,-7); statusIndicator.BorderSizePixel=0
    Instance.new("UICorner", statusIndicator).CornerRadius=UDim.new(0,7)
    local label = Instance.new("TextLabel", button)
    label.Text=name; label.Size=UDim2.new(1,-40,1,0); label.Position=UDim2.new(0,30,0,0); label.BackgroundTransparency=1; label.TextColor3=Color3.fromRGB(255,255,255); label.Font=Enum.Font.GothamBlack; label.TextSize=13; label.TextXAlignment=Enum.TextXAlignment.Left
    local hitBox = Instance.new("TextButton", button)
    hitBox.Size=UDim2.new(1,0,1,0); hitBox.BackgroundTransparency=1; hitBox.Text=""
    local state = getState()
    local function updateColor() statusIndicator.BackgroundColor3 = state and COLORS.ENABLED or COLORS.DISABLED; updateCategoryColors() end
    hitBox.MouseButton1Click:Connect(function()
        state = not state; onToggle(); updateColor()
        if name == "ESP" then if espEnabled then recreateAllESP() else clearAllESP(); clearAllGlow() end
        elseif name == "ESP Murderer" or name == "ESP Sheriff" or name == "ESP Innocent" then updateAllGlows()
        elseif name == "ESP Gun Drop" then
            if espGunEnabled then
                for _, v in ipairs(Workspace:GetDescendants()) do
                    if v.Name == "GunDrop" and v:IsA("BasePart") then
                        CreateGunESP(v)
                    end
                end
            else
                RemoveGunESP()
            end
        elseif name == "Hitbox Expander" then setHitboxExpanderEnabled(hitboxExpanderEnabled)
        elseif name == "Xray (X)" then if xrayEnabled then EnableXray() else DisableXray() end end
    end)
    updateColor()
    return {frame=button, set=function(v) state=v; updateColor() end}
end

-- NOVA FUNÇÃO PARA BOTÃO DE AÇÃO (sem toggle)
local function createActionButton(parent, name, callback)
    local button = Instance.new("Frame", parent)
    button.Size=UDim2.new(1,0,0,32); button.BackgroundColor3=OPTION_BUTTON_COLOR; button.BackgroundTransparency=OPTION_BUTTON_TRANSPARENCY; button.BorderSizePixel=0
    Instance.new("UICorner", button).CornerRadius=UDim.new(0,6)

    local label = Instance.new("TextLabel", button)
    label.Text=name; label.Size=UDim2.new(1,-20,1,0); label.Position=UDim2.new(0,10,0,0); label.BackgroundTransparency=1; label.TextColor3=Color3.fromRGB(255,255,255); label.Font=Enum.Font.GothamBlack; label.TextSize=13; label.TextXAlignment=Enum.TextXAlignment.Left

    local hitBox = Instance.new("TextButton", button)
    hitBox.Size=UDim2.new(1,0,1,0); hitBox.BackgroundTransparency=1; hitBox.Text=""
    hitBox.MouseButton1Click:Connect(callback)
    return button
end

local function createSlider(parent, labelText, minValue, maxValue, initialValue, step, onValueChanged)
    local container = Instance.new("Frame", parent)
    container.Size=UDim2.new(1,0,0,32); container.BackgroundColor3=OPTION_BUTTON_COLOR; container.BackgroundTransparency=OPTION_BUTTON_TRANSPARENCY; container.BorderSizePixel=0
    Instance.new("UICorner", container).CornerRadius=UDim.new(0,6)
    local label = Instance.new("TextLabel", container)
    label.Size=UDim2.new(0,150,1,0); label.Position=UDim2.new(0,8,0,0); label.BackgroundTransparency=1; label.TextColor3=Color3.fromRGB(255,255,255); label.Font=Enum.Font.GothamBlack; label.TextSize=11; label.TextXAlignment=Enum.TextXAlignment.Left
    local sliderBar = Instance.new("Frame", container)
    sliderBar.Size=UDim2.new(0,80,0,10); sliderBar.Position=UDim2.new(0,160,0.5,-5); sliderBar.BackgroundColor3=Color3.fromRGB(200,200,200); sliderBar.BorderSizePixel=0
    Instance.new("UICorner", sliderBar).CornerRadius=UDim.new(0,5)
    local sliderButton = Instance.new("TextButton", sliderBar)
    sliderButton.Size=UDim2.new(0,20,0,20); sliderButton.Position=UDim2.new(0,0,0.5,-10); sliderButton.BackgroundColor3=Color3.fromRGB(0,150,255); sliderButton.BorderSizePixel=0; sliderButton.Text=""
    Instance.new("UICorner", sliderButton).CornerRadius=UDim.new(0,10)
    local value = initialValue; local dragging=false
    local function updateLabel() label.Text = labelText..": "..string.format("%.2f", value) end
    local function setValue(newValue)
        value = math.clamp(newValue, minValue, maxValue); updateLabel(); local percent=(value-minValue)/(maxValue-minValue); sliderButton.Position=UDim2.new(percent,-10,0.5,-10); onValueChanged(value)
    end
    local function updateFromMouse(input) local bar=sliderBar.AbsolutePosition; local size=sliderBar.AbsoluteSize; local relX=math.clamp(input.Position.X-bar.X,0,size.X); local percent=relX/size.X; local raw=minValue+percent*(maxValue-minValue); if step and step>0 then raw=math.floor(raw/step+0.5)*step end; setValue(raw) end
    sliderButton.MouseButton1Down:Connect(function() dragging=true end)
    UserInputService.InputChanged:Connect(function(input) if dragging and input.UserInputType==Enum.UserInputType.MouseMovement then updateFromMouse(input) end end)
    UserInputService.InputEnded:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 then dragging=false end end)
    setValue(initialValue)
    return container
end

local ESPPage = Instance.new("Frame", ContentContainer); ESPPage.Size=UDim2.new(1,0,1,0); ESPPage.BackgroundTransparency=1; ESPPage.BorderSizePixel=0
local HitboxPage = Instance.new("Frame", ContentContainer); HitboxPage.Size=UDim2.new(1,0,1,0); HitboxPage.BackgroundTransparency=1; HitboxPage.BorderSizePixel=0; HitboxPage.Visible=false
local FlingPage = Instance.new("Frame", ContentContainer); FlingPage.Size=UDim2.new(1,0,1,0); FlingPage.BackgroundTransparency=1; FlingPage.BorderSizePixel=0; FlingPage.Visible=false
local TrollPage = Instance.new("Frame", ContentContainer); TrollPage.Size=UDim2.new(1,0,1,0); TrollPage.BackgroundTransparency=1; TrollPage.BorderSizePixel=0; TrollPage.Visible=false
local AutoFarmPage = Instance.new("Frame", ContentContainer); AutoFarmPage.Size=UDim2.new(1,0,1,0); AutoFarmPage.BackgroundTransparency=1; AutoFarmPage.BorderSizePixel=0; AutoFarmPage.Visible=false

local ESPList = Instance.new("UIListLayout", ESPPage); ESPList.Padding=UDim.new(0,6)
local ESPPadding = Instance.new("UIPadding", ESPPage); ESPPadding.PaddingTop=UDim.new(0,8)
local HitboxList = Instance.new("UIListLayout", HitboxPage); HitboxList.Padding=UDim.new(0,6)
local HitboxPadding = Instance.new("UIPadding", HitboxPage); HitboxPadding.PaddingTop=UDim.new(0,8)
local FlingList = Instance.new("UIListLayout", FlingPage); FlingList.Padding=UDim.new(0,6)
local FlingPadding = Instance.new("UIPadding", FlingPage); FlingPadding.PaddingTop=UDim.new(0,8)
local TrollList = Instance.new("UIListLayout", TrollPage); TrollList.Padding=UDim.new(0,6)
local TrollPadding = Instance.new("UIPadding", TrollPage); TrollPadding.PaddingTop=UDim.new(0,8)
local AutoFarmList = Instance.new("UIListLayout", AutoFarmPage); AutoFarmList.Padding=UDim.new(0,6)
local AutoFarmPadding = Instance.new("UIPadding", AutoFarmPage); AutoFarmPadding.PaddingTop=UDim.new(0,8)

-- ========== ABA ESP (SEM ESCRITAS ROXAS) ==========
createToggleButton(ESPPage, "ESP", function() return espEnabled end, function() espEnabled = not espEnabled end)
createToggleButton(ESPPage, "ESP Murderer", function() return espMurdererEnabled end, function() espMurdererEnabled = not espMurdererEnabled end)
createToggleButton(ESPPage, "ESP Sheriff", function() return espSheriffEnabled end, function() espSheriffEnabled = not espSheriffEnabled end)
createToggleButton(ESPPage, "ESP Innocent", function() return espInnocentEnabled end, function() espInnocentEnabled = not espInnocentEnabled end)

createToggleButton(ESPPage, "ESP Nicks", function() return espNicksEnabled end, function() espNicksEnabled = not espNicksEnabled end)
createToggleButton(ESPPage, "ESP Distance", function() return espDistanceEnabled end, function() espDistanceEnabled = not espDistanceEnabled end)
createToggleButton(ESPPage, "ESP Gun Drop", function() return espGunEnabled end, function() espGunEnabled = not espGunEnabled end)

local xrayToggle = createToggleButton(ESPPage, "Xray (X)", function() return xrayEnabled end, function() xrayEnabled = not xrayEnabled end)

-- ========== ABA HITBOX ==========
extraSection = createSection(HitboxPage, "HITBOX EXPANDER")
createToggleButton(HitboxPage, "Hitbox Expander", function() return hitboxExpanderEnabled end, function() hitboxExpanderEnabled = not hitboxExpanderEnabled end)
createSlider(HitboxPage, "Tamanho Hitbox", 2, 100, hitboxSize, 1, function(val) hitboxSize=val; updateHitboxSize() end)
createSlider(HitboxPage, "Transparência Hitbox", 0, 1, hitboxTransparency, 0.05, function(val) hitboxTransparency=val; updateHitboxTransparency() end)

FlingStatusLabel = Instance.new("TextLabel")
FlingStatusLabel.Size=UDim2.new(1,0,0,25); FlingStatusLabel.BackgroundTransparency=1; FlingStatusLabel.Text="Selecione os alvos"; FlingStatusLabel.TextColor3=Color3.fromRGB(255,255,255); FlingStatusLabel.Font=Enum.Font.GothamBlack; FlingStatusLabel.TextSize=14; FlingStatusLabel.TextXAlignment=Enum.TextXAlignment.Left; FlingStatusLabel.Parent=FlingPage

local FlingSelectionFrame = Instance.new("Frame", FlingPage)
FlingSelectionFrame.Size=UDim2.new(1,0,0,180); FlingSelectionFrame.BackgroundColor3=Color3.fromRGB(0,0,0); FlingSelectionFrame.BackgroundTransparency=0.3; FlingSelectionFrame.BorderSizePixel=0
Instance.new("UICorner", FlingSelectionFrame).CornerRadius=UDim.new(0,6)

FlingPlayerScrollFrame = Instance.new("ScrollingFrame", FlingSelectionFrame)
FlingPlayerScrollFrame.Position=UDim2.new(0,5,0,5); FlingPlayerScrollFrame.Size=UDim2.new(1,-10,1,-10); FlingPlayerScrollFrame.BackgroundTransparency=1; FlingPlayerScrollFrame.BorderSizePixel=0; FlingPlayerScrollFrame.ScrollBarThickness=4; FlingPlayerScrollFrame.CanvasSize=UDim2.new(0,0,0,0); FlingPlayerScrollFrame.AutomaticCanvasSize=Enum.AutomaticSize.Y

local FlingButtonsContainer = Instance.new("Frame", FlingPage)
FlingButtonsContainer.Size=UDim2.new(1,0,0,70); FlingButtonsContainer.BackgroundTransparency=1; FlingButtonsContainer.BorderSizePixel=0
local FlingButtonsLayout = Instance.new("UIListLayout", FlingButtonsContainer)
FlingButtonsLayout.FillDirection=Enum.FillDirection.Horizontal; FlingButtonsLayout.HorizontalAlignment=Enum.HorizontalAlignment.Center; FlingButtonsLayout.VerticalAlignment=Enum.VerticalAlignment.Center; FlingButtonsLayout.Padding=UDim.new(0,6)

local FlingStartButton = Instance.new("TextButton", FlingButtonsContainer)
FlingStartButton.Size=UDim2.new(0,120,0,35); FlingStartButton.BackgroundColor3=Color3.fromRGB(0,0,0); FlingStartButton.BackgroundTransparency=0.3; FlingStartButton.BorderSizePixel=0; FlingStartButton.Text="INICIAR FLING"; FlingStartButton.TextColor3=Color3.fromRGB(255,255,255); FlingStartButton.Font=Enum.Font.GothamBlack; FlingStartButton.TextSize=14
Instance.new("UICorner", FlingStartButton).CornerRadius=UDim.new(0,6)

local FlingStopButton = Instance.new("TextButton", FlingButtonsContainer)
FlingStopButton.Size=UDim2.new(0,80,0,35); FlingStopButton.BackgroundColor3=Color3.fromRGB(0,0,0); FlingStopButton.BackgroundTransparency=0.3; FlingStopButton.BorderSizePixel=0; FlingStopButton.Text="PARAR"; FlingStopButton.TextColor3=Color3.fromRGB(255,255,255); FlingStopButton.Font=Enum.Font.GothamBlack; FlingStopButton.TextSize=14
Instance.new("UICorner", FlingStopButton).CornerRadius=UDim.new(0,6)

local FlingSelectAllButton = Instance.new("TextButton", FlingButtonsContainer)
FlingSelectAllButton.Size=UDim2.new(0,130,0,30); FlingSelectAllButton.BackgroundColor3=Color3.fromRGB(0,0,0); FlingSelectAllButton.BackgroundTransparency=0.3; FlingSelectAllButton.BorderSizePixel=0; FlingSelectAllButton.Text="SELECIONAR TODOS"; FlingSelectAllButton.TextColor3=Color3.fromRGB(255,255,255); FlingSelectAllButton.Font=Enum.Font.GothamBlack; FlingSelectAllButton.TextSize=12
Instance.new("UICorner", FlingSelectAllButton).CornerRadius=UDim.new(0,6)

local FlingDeselectAllButton = Instance.new("TextButton", FlingButtonsContainer)
FlingDeselectAllButton.Size=UDim2.new(0,130,0,30); FlingDeselectAllButton.BackgroundColor3=Color3.fromRGB(0,0,0); FlingDeselectAllButton.BackgroundTransparency=0.3; FlingDeselectAllButton.BorderSizePixel=0; FlingDeselectAllButton.Text="LIMPAR SELEÇÃO"; FlingDeselectAllButton.TextColor3=Color3.fromRGB(255,255,255); FlingDeselectAllButton.Font=Enum.Font.GothamBlack; FlingDeselectAllButton.TextSize=12
Instance.new("UICorner", FlingDeselectAllButton).CornerRadius=UDim.new(0,6)

FlingStartButton.MouseButton1Click:Connect(StartFling)
FlingStopButton.MouseButton1Click:Connect(StopFling)
FlingSelectAllButton.MouseButton1Click:Connect(function() ToggleAllPlayers(true) end)
FlingDeselectAllButton.MouseButton1Click:Connect(function() ToggleAllPlayers(false) end)

createSection(FlingPage, "FLING MULTI-ALVO")

RefreshPlayerList()
UpdateFlingStatus()

-- Recarregar lista de jogadores a cada 5 segundos
task.spawn(function()
    while true do
        task.wait(5)
        if FlingPage.Visible then
            RefreshPlayerList()
            UpdateFlingStatus()
        end
    end
end)

-- ========== ABA TROLL (TÍTULO VERDE SE ATIVO) ==========
trollSection = createSection(TrollPage, "TROLL")
createToggleButton(TrollPage, "Auto Shoot (Q)", function() return autoShootEnabled end, function() autoShootEnabled = not autoShootEnabled end)
createToggleButton(TrollPage, "TP (Ctrl + Click)", function() return tpEnabled end, function() tpEnabled = not tpEnabled end)
createToggleButton(TrollPage, "Anti Fling", function() return antiFlingEnabled end, function()
    antiFlingEnabled = not antiFlingEnabled
    if antiFlingEnabled then startAntiFling() else stopAntiFling() end
end)

-- BOTÃO GRAB GUN (extraído do MM2 Hub)
createActionButton(TrollPage, "Grab Gun", function()
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    local gun = Workspace:FindFirstChild("GunDrop", true)
    if not gun then return end

    local originalCFrame = hrp.CFrame
    local target = gun:IsA("BasePart") and gun or gun:FindFirstChildWhichIsA("BasePart")
    if not target then return end

    hrp.CFrame = target.CFrame + Vector3.new(0,2,0)
    task.wait(0.15)
    hrp.CFrame = originalCFrame
end)

-- ========== ABA FARM (TÍTULO VERDE SE ATIVO) ==========
farmSection = createSection(AutoFarmPage, "AUTO FARM")
createToggleButton(AutoFarmPage, "Auto Farm Coins", function() return autoFarmEnabled end, function() autoFarmEnabled = not autoFarmEnabled end)
createToggleButton(AutoFarmPage, "Stealth Mode", function() return stealthModeEnabled end, function() stealthModeEnabled = not stealthModeEnabled end)
createToggleButton(AutoFarmPage, "Auto Reset", function() return autoResetEnabled end, function() autoResetEnabled = not autoResetEnabled end)
createToggleButton(AutoFarmPage, "Disable Render", function() return disableRenderEnabled end, function() disableRenderEnabled = not disableRenderEnabled; RunService:Set3dRenderingEnabled(not disableRenderEnabled) end)
createToggleButton(AutoFarmPage, "Anti-AFK", function() return antiAFKEnabled end, function()
    antiAFKEnabled = not antiAFKEnabled
    if antiAFKEnabled then
        task.spawn(function()
            while antiAFKEnabled do
                task.wait(60)
                if not antiAFKEnabled then break end
                simulateActivity()
            end
        end)
    end
end)

-- Slider para Tween Speed
createSlider(AutoFarmPage, "Tween Speed", 10, 40, tweenSpeed, 1, function(val)
    tweenSpeed = val
    if tweenSpeedWarning then
        tweenSpeedWarning.Visible = (val > 22)
    end
end)

-- Aviso sobre velocidades altas
local tweenSpeedWarning = Instance.new("TextLabel", AutoFarmPage)
tweenSpeedWarning.Size = UDim2.new(1,0,0,20)
tweenSpeedWarning.BackgroundTransparency = 1
tweenSpeedWarning.Text = "⚠️ Tween speeds above 22 may get you kicked!"
tweenSpeedWarning.TextColor3 = Color3.fromRGB(255,80,80)
tweenSpeedWarning.Font = Enum.Font.Gotham
tweenSpeedWarning.TextSize = 11
tweenSpeedWarning.Visible = (tweenSpeed > 22)

function setActiveTab(tabName)
    ESPPage.Visible = (tabName == "ESP")
    HitboxPage.Visible = (tabName == "Hitbox")
    FlingPage.Visible = (tabName == "Fling")
    TrollPage.Visible = (tabName == "Troll")
    AutoFarmPage.Visible = (tabName == "AutoFarm")
    ESPButton.BackgroundColor3 = (tabName == "ESP") and Color3.fromRGB(80,80,80) or Color3.fromRGB(0,0,0)
    HitboxButton.BackgroundColor3 = (tabName == "Hitbox") and Color3.fromRGB(80,80,80) or Color3.fromRGB(0,0,0)
    FlingButton.BackgroundColor3 = (tabName == "Fling") and Color3.fromRGB(80,80,80) or Color3.fromRGB(0,0,0)
    TrollButton.BackgroundColor3 = (tabName == "Troll") and Color3.fromRGB(80,80,80) or Color3.fromRGB(0,0,0)
    AutoFarmButton.BackgroundColor3 = (tabName == "AutoFarm") and Color3.fromRGB(80,80,80) or Color3.fromRGB(0,0,0)
end

setActiveTab("ESP")

panelLoaded = true
recreateAllESP()
if xrayEnabled then EnableXray() end

-- ========== EVENTOS DE AUTO FARM ==========
local CoinCollected, RoundStart, RoundEnd
local function connectAutoFarmEvents()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local gameplay = remotes and remotes:FindFirstChild("Gameplay")
    if gameplay then
        CoinCollected = gameplay:FindFirstChild("CoinCollected")
        RoundStart = gameplay:FindFirstChild("RoundStart")
        RoundEnd = gameplay:FindFirstChild("RoundEndFade") or gameplay:FindFirstChild("RoundEnd")
    end
    if CoinCollected then
        CoinCollected.OnClientEvent:Connect(function(_, current, max)
            if current == max and not resetting and autoResetEnabled then
                resetting = true; bag_full = true; task.wait(0.5)
                if LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Humanoid") then LocalPlayer.Character.Humanoid.Health = 0 end
                LocalPlayer.CharacterAdded:Wait(); task.wait(1.5); resetting=false; bag_full=false
            end
        end)
    end
    if RoundStart then RoundStart.OnClientEvent:Connect(function() farming = true end) else farming = true end
    if RoundEnd then RoundEnd.OnClientEvent:Connect(function() farming = false end) end
end
pcall(connectAutoFarmEvents)

task.spawn(function()
    while true do
        task.wait(1)
        if autoFarmEnabled and not farming then
            local _, dist = get_nearest_coin()
            if dist < 100 then farming = true else farming = false end
        end
    end
end)

RunService.Stepped:Connect(function()
    if stealthActive and autoFarmEnabled and farming then
        local char = LocalPlayer.Character
        if char then
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if hrp then hrp.AssemblyLinearVelocity = Vector3.zero; hrp.AssemblyAngularVelocity = Vector3.zero end
            for _, part in ipairs(char:GetDescendants()) do if part:IsA("BasePart") then part.CanCollide = false; part.CanTouch = true end end
        end
    end
end)

-- ========== LOOP DE FARM OTIMIZADO (stealth voando) ==========
local function ensureStealthActive()
    if not stealthModeEnabled or not autoFarmEnabled then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local humanoid = char and char:FindFirstChild("Humanoid")
    if not hrp or not humanoid then return end
    if not stealthActive then
        stealthActive = true
        humanoid.PlatformStand = true
        hrp.CFrame = CFrame.new(hrp.Position.X, hrp.Position.Y + 3, hrp.Position.Z) * CFrame.Angles(math.rad(90), 0, 0)
    end
end

local function ensureStealthInactive()
    if not stealthActive then return end
    stealthActive = false
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local humanoid = char and char:FindFirstChild("Humanoid")
    if humanoid then humanoid.PlatformStand = false end
    if hrp then hrp.CFrame = CFrame.new(hrp.Position + Vector3.new(0,4,0)) * CFrame.Angles(0,0,0) end
end

local function collectCoin(hrp, coin, targetCFrame)
    local start = tick()
    local timeout = 2

    if type(firetouchinterest) == "function" then
        repeat
            local currentDist = (hrp.Position - coin.Position).Magnitude
            if currentDist < 5 then
                firetouchinterest(hrp, coin, 0)
                task.wait(0.05)
                firetouchinterest(hrp, coin, 1)
                return true
            else
                hrp.CFrame = targetCFrame
                task.wait(0.05)
            end
        until (not coin.Parent or not farming or not autoFarmEnabled) or (tick() - start > timeout)
    else
        hrp.CFrame = coin.CFrame
        task.wait(0.2)
        if not coin.Parent then return true end
        hrp.CFrame = targetCFrame * CFrame.new(0, math.sin(tick() * 30) * 0.5, 0)
        task.wait(0.2)
        return not coin.Parent
    end
    return false
end

task.spawn(function()
    while true do
        if autoFarmEnabled and farming and not bag_full then
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local humanoid = char and char:FindFirstChild("Humanoid")
            local coin, dist = get_nearest_coin()
            if coin and hrp and humanoid then
                ensureStealthActive()
                local targetCFrame = coin.CFrame
                if stealthActive then targetCFrame = CFrame.new(coin.Position + Vector3.new(0, stealthDepth, 0)) * CFrame.Angles(math.rad(90), 0, 0) end
                if dist > 150 then
                    hrp.CFrame = targetCFrame
                else
                    if stealthActive then
                        hrp.CFrame = targetCFrame
                    end
                    local tween = TweenService:Create(hrp, TweenInfo.new(dist / tweenSpeed, Enum.EasingStyle.Linear), {CFrame = targetCFrame})
                    tween:Play()
                    local collected = collectCoin(hrp, coin, targetCFrame)
                    tween:Cancel()
                    if not collected then
                        hrp.CFrame = coin.CFrame
                        task.wait(0.2)
                    end
                end
            else
                if stealthModeEnabled then
                    ensureStealthActive()
                else
                    ensureStealthInactive()
                end
                task.wait(0.2)
            end
        else
            if stealthModeEnabled then
                ensureStealthActive()
            else
                ensureStealthInactive()
            end
            task.wait(0.2)
        end
    end
end)

-- Reativar stealth após respawn
LocalPlayer.CharacterAdded:Connect(function(char)
    task.wait(1)
    if stealthModeEnabled and autoFarmEnabled then
        ensureStealthActive()
    end
end)

-- ========== SISTEMA DE ARMA PEGADA (ESP amarelo) ==========
local function updatePlayerGunStatus(player)
    if player == LocalPlayer then return end
    local hasGun = hasTool(player, GUN_PATTERNS) ~= nil
    if playersWithGun[player] ~= hasGun then
        playersWithGun[player] = hasGun
        if espObjects[player] and espObjects[player].nameTag then
            espObjects[player].nameTag.Color = getTeamColor(player)
        end
        if glowObjects[player] and glowObjects[player][1] then
            glowObjects[player][1].FillColor = getTeamColor(player)
            glowObjects[player][1].OutlineColor = getTeamColor(player)
        end
    end
end

local function updatePlayerRole(player)
    if player == LocalPlayer then return end
    local newRole = getPlayerRole(player)
    if newRole == playerRoles[player] then
        updatePlayerGunStatus(player)
        return
    end
    playerRoles[player] = newRole
    if espObjects[player] and espObjects[player].nameTag then espObjects[player].nameTag.Color = getTeamColor(player) end
    if glowObjects[player] then for _, obj in pairs(glowObjects[player]) do pcall(function() obj:Destroy() end) end; glowObjects[player]=nil end
    if espEnabled and isRoleEnabled(newRole) then updateGlowForPlayer(player) end
    updatePlayerGunStatus(player)
end

local function setupCharacterDeathConnection(player, character)
    local humanoid = character:WaitForChild("Humanoid", 5)
    if humanoid then
        humanoid.Died:Connect(function()
            if glowObjects[player] then for _, obj in pairs(glowObjects[player]) do pcall(function() obj:Destroy() end) end; glowObjects[player]=nil end
            if espObjects[player] then removeESP(player) end
            local role = playerRoles[player] or getPlayerRole(player)
            if role == "Sheriff" and espSheriffEnabled then
                local gunTool = hasTool(player, GUN_PATTERNS)
                if gunTool then local handle = gunTool:FindFirstChild("Handle") or gunTool.PrimaryPart; if handle then createGunMarker(gunTool, handle.Position) end end
            end
            if playersWithGun[player] then playersWithGun[player]=nil end
            task.wait(0.5)
        end)
    end
end

local function setupPlayer(player)
    if player == LocalPlayer then return end
    playerRoles[player] = getPlayerRole(player)
    updatePlayerGunStatus(player)
    local function onToolChanged() updatePlayerRole(player) end
    task.spawn(function()
        local backpack = player:WaitForChild("Backpack", 10)
        if backpack then backpack.ChildAdded:Connect(onToolChanged); backpack.ChildRemoved:Connect(onToolChanged); onToolChanged() end
    end)
    local character = player.Character
    if character then
        character.ChildAdded:Connect(function(child) if child:IsA("Tool") then onToolChanged() end end)
        character.ChildRemoved:Connect(function(child) if child:IsA("Tool") then onToolChanged() end end)
        setupCharacterDeathConnection(player, character)
        if hitboxExpanderEnabled then pcall(applyHitboxToPlayer, player) end
    end
    player.CharacterAdded:Connect(function(char)
        task.wait(0.2)
        playerRoles[player] = nil
        updatePlayerRole(player)
        removeESP(player)
        createESP(player)
        updateGlowForPlayer(player)
        char.ChildAdded:Connect(function(child) if child:IsA("Tool") then onToolChanged() end end)
        char.ChildRemoved:Connect(function(child) if child:IsA("Tool") then onToolChanged() end end)
        setupCharacterDeathConnection(player, char)
        if hitboxExpanderEnabled then pcall(applyHitboxToPlayer, player) end
    end)
    player:GetPropertyChangedSignal("Team"):Connect(function() updatePlayerRole(player) end)
    if espEnabled and isRoleEnabled(playerRoles[player]) then updateGlowForPlayer(player) end
end

for _, player in ipairs(Players:GetPlayers()) do setupPlayer(player) end

Players.PlayerAdded:Connect(function(player)
    task.wait(0.3); setupPlayer(player)
    if FlingPage.Visible then RefreshPlayerList() end
end)

Players.PlayerRemoving:Connect(function(player)
    removeESP(player)
    if glowObjects[player] then for _, obj in pairs(glowObjects[player]) do pcall(function() obj:Destroy() end) end; glowObjects[player]=nil end
    restoreHitboxForPlayer(player); playerRoles[player]=nil; playersWithGun[player]=nil
    if SelectedTargets[player.Name] then SelectedTargets[player.Name]=nil; RefreshPlayerList(); UpdateFlingStatus() end
end)

-- ========== LOOPS PRINCIPAIS ==========
RunService.RenderStepped:Connect(function()
    if not panelLoaded then return end
    updateAllESP()
end)

task.spawn(function()
    while true do
        task.wait(0.5)
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer then
                pcall(updatePlayerRole, player)
            end
        end
        if espEnabled then updateAllGlows() else clearAllGlow() end
    end
end)

updateCategoryColors()