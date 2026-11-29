-- ============================================================
-- Barriga Viado 4.0 Logic + Health ESP | APOKALYPSE 混沌 Premium
-- ============================================================

local Players              = game:GetService("Players")
local TweenService         = game:GetService("TweenService")
local VirtualInputManager  = game:GetService("VirtualInputManager")
local RunService           = game:GetService("RunService")
local UserInputService     = game:GetService("UserInputService")
local CoreGui              = game:GetService("CoreGui")
local LocalPlayer          = Players.LocalPlayer

local Config = {
    ParryAtivo     = false,
    ESPAtivo       = false,
    DistanciaMax   = 15,
    VelocidadeMax  = 30,
    DelaySoco      = 0.35,    
    DelayVampiro   = 0.15,    
    RequireFacing  = false, 
    DebugAnims     = true, 
}

-- ============================================================
-- BLACKLIST / WHITELIST
-- ============================================================
local BlacklistAnims = {
    ["107546386335957"] = "Dash Frente", 
}

local WhitelistAnims = {
    ["93714225208571"] = "R - Action3",
    ["95087908252024"] = "R - Action4",
}

local NomesIgnorados = {
    "dash", "dodge", "skate", "roll", "run", "jump", "fall", "flip",
    "equip", "draw", "pull", "stance", "sheathe", "style", "feint", "cancel", "fake"
}

local VampiroIDs = {
    "108396674048832",
    "85268909291243",
    "77941425490793"
}

-- ========= RADAR DE VELOCIDADE =========
local ultimasPosicoes = {}
local velocidadesReais = {}

RunService.Heartbeat:Connect(function(dt)
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local root = p.Character:FindFirstChild("HumanoidRootPart")
            if root then
                local pos = root.Position
                local lastPos = ultimasPosicoes[p.Name]
                if lastPos and dt > 0 then
                    local dist = (pos - lastPos).Magnitude
                    velocidadesReais[p.Name] = dist / dt
                end
                ultimasPosicoes[p.Name] = pos
            end
        end
    end
end)

-- ========= ESTADO E HELPERS =========
local Conexoes           = {}
local UltimoParryVampiro = {}
local UltimoParryOutros  = {}
local FEmAndamento       = false

local function limparConexoes()
    for _, c in ipairs(Conexoes) do pcall(function() c:Disconnect() end) end
    table.clear(Conexoes)
    table.clear(UltimoParryVampiro)
    table.clear(UltimoParryOutros)
end

local function registrarConexao(conn)
    table.insert(Conexoes, conn)
    return conn
end

local function apertarF()
    if FEmAndamento then return end
    FEmAndamento = true
    pcall(function()
        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.F, false, game)
        task.wait(0.12)
        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.F, false, game)
    end)
    FEmAndamento = false
end

local function ehVampiro(animId)
    local id = animId and animId:match("%d+")
    if not id then return false end
    for _, v in ipairs(VampiroIDs) do
        if id == v then return true end
    end
    return false
end

local function verificarVelocidadeFinal(nome)
    local velReal = velocidadesReais[nome] or 0
    if velReal > Config.VelocidadeMax then
        print(("🚫 PARRY CANCELADO! Dash detectado (Vel: %.1f)"):format(velReal))
        return false
    end
    return true
end

local function ehSoco(track, nome)
    local anim = track.Animation
    if not anim then return false end
    local animId = anim.AnimationId
    if not animId then return false end
    local id = animId:match("%d+")
    if not id then return end

    if WhitelistAnims[id] then return true end
    if BlacklistAnims[id] then return false end

    local nomeAnim = string.lower(anim.Name or "")
    for _, palavra in ipairs(NomesIgnorados) do
        if string.find(nomeAnim, palavra, 1, true) then
            return false
        end
    end

    local velReal = velocidadesReais[nome] or 0
    if velReal > Config.VelocidadeMax then return false end

    local prio = track.Priority
    if prio == Enum.AnimationPriority.Action or prio == Enum.AnimationPriority.Action2 
    or prio == Enum.AnimationPriority.Action3 or prio == Enum.AnimationPriority.Action4 then
        return true
    end

    return false
end

-- ========= MONITOR DE PARRY =========
local function monitorar(char, nome)
    local hum = char:WaitForChild("Humanoid", 5)
    if not hum then return end
    local animator = hum:WaitForChild("Animator", 5)
    if not animator then return end

    registrarConexao(animator.AnimationPlayed:Connect(function(track)
        if not Config.ParryAtivo then return end

        local anim = track.Animation
        local animId = anim and anim.AnimationId
        if not animId then return end
        local id = animId:match("%d+")
        if not id then return end

        local meuChar   = LocalPlayer.Character
        local meuRoot   = meuChar and meuChar:FindFirstChild("HumanoidRootPart")
        local rootInimigo = char:FindFirstChild("HumanoidRootPart")
        if not (meuRoot and rootInimigo) then return end

        local dist = (meuRoot.Position - rootInimigo.Position).Magnitude

        if Config.DebugAnims and dist <= Config.DistanciaMax then
            local animName = anim.Name or "SemNome"
            local vel = velocidadesReais[nome] or 0
            print(("[DEBUG] ID: %s | Nome: %s | Vel: %.1f | Prio:%s | Dist: %.1f"):format(id, animName, vel, tostring(track.Priority), dist))
        end

        local prio = track.Priority
        if prio == Enum.AnimationPriority.Idle or prio == Enum.AnimationPriority.Movement or prio == Enum.AnimationPriority.Core then
            return
        end
        if dist > Config.DistanciaMax then return end 

        local agora = tick()
        local isWhitelist = WhitelistAnims[id] ~= nil

        if ehVampiro(animId) then
            if (agora - (UltimoParryVampiro[nome] or 0)) > 0.25 then
                UltimoParryVampiro[nome] = agora
                
                local animacaoCanceladaVamp = false
                local conexaoStoppedVamp = track.Stopped:Connect(function()
                    animacaoCanceladaVamp = true
                end)

                task.delay(Config.DelayVampiro, function()
                    conexaoStoppedVamp:Disconnect()
                    if not Config.ParryAtivo then return end
                    if animacaoCanceladaVamp or not track.IsPlaying then
                        print(("🚫 FINTA VAMP DETECTADA! O %s cancelou a animação."):format(nome))
                        return
                    end
                    if verificarVelocidadeFinal(nome) then
                        apertarF()
                        print("🛡️ PARRY VAMP! " .. nome)
                    end
                end)
            end
            return
        end

        if not ehSoco(track, nome) then return end

        if (agora - (UltimoParryOutros[nome] or 0)) > 0.4 then
            UltimoParryOutros[nome] = agora
            
            local delayAtual = isWhitelist and Config.DelayVampiro or Config.DelaySoco

            local animacaoCancelada = false
            local conexaoStopped = track.Stopped:Connect(function()
                animacaoCancelada = true
            end)

            local conexaoInterrupcao = animator.AnimationPlayed:Connect(function(novaTrack)
                if novaTrack ~= track and novaTrack.Animation and novaTrack.Animation.AnimationId ~= animId then
                    if novaTrack.Priority == Enum.AnimationPriority.Action or novaTrack.Priority == Enum.AnimationPriority.Action2 then
                        animacaoCancelada = true
                    end
                end
            end)

            task.delay(delayAtual, function()
                conexaoStopped:Disconnect()
                conexaoInterrupcao:Disconnect()
                
                if not Config.ParryAtivo then return end

                if not isWhitelist and (animacaoCancelada or not track.IsPlaying or (track.TimePosition < 0.05 and track.Speed == 0)) then
                    print(("🚫 FINTA DETECTADA! A animação do %s foi interrompida."):format(nome))
                    return
                end

                if verificarVelocidadeFinal(nome) then
                    apertarF()
                    local tipo = isWhitelist and "PARRY R!" or "PARRY SOCO!"
                    print(("🛡️ %s %s | %s"):format(tipo, nome, anim.Name or id))
                end
            end)
        end
    end))
end

local function iniciarParry()
    limparConexoes()
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            monitorar(p.Character, p.Name)
        end
    end
    registrarConexao(Players.PlayerAdded:Connect(function(p)
        registrarConexao(p.CharacterAdded:Connect(function(char)
            if Config.ParryAtivo then monitorar(char, p.Name) end
        end))
    end))
    registrarConexao(Players.PlayerRemoving:Connect(function(p)
        UltimoParryVampiro[p.Name] = nil
        UltimoParryOutros[p.Name]  = nil
        ultimasPosicoes[p.Name] = nil
        velocidadesReais[p.Name] = nil
    end))
    print("✅ APOKALYPSE 混沌 ATIVADO.")
end

-- ============================================================
-- SISTEMA DE HEALTH ESP (ANTI-BAN)
-- ============================================================
local espFolder = nil

local function initESP()
    if espFolder then espFolder:Destroy() end
    espFolder = Instance.new("Folder")
    espFolder.Name = "ApokalypseESP"
    espFolder.Parent = CoreGui

    local function createESP(char)
        if not Config.ESPAtivo then return end
        local head = char:WaitForChild("Head", 5)
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not head or not hum then return end

        local bg = Instance.new("BillboardGui")
        bg.Name = "HealthESP"
        bg.Adornee = head
        bg.Size = UDim2.new(0, 120, 0, 30)
        bg.StudsOffset = Vector3.new(0, 2.5, 0)
        bg.AlwaysOnTop = true
        bg.Parent = espFolder

        local text = Instance.new("TextLabel")
        text.Size = UDim2.new(1, 0, 0.5, 0)
        text.BackgroundTransparency = 1
        text.TextColor3 = Color3.fromRGB(255, 255, 255)
        text.TextStrokeTransparency = 0
        text.Font = Enum.Font.GothamBold
        text.TextSize = 12
        text.Parent = bg

        local barBg = Instance.new("Frame")
        barBg.Size = UDim2.new(1, 0, 0.3, 0)
        barBg.Position = UDim2.new(0, 0, 0.5, 0)
        barBg.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
        barBg.BorderSizePixel = 0
        barBg.Parent = bg
        Instance.new("UICorner", barBg).CornerRadius = UDim.new(1, 0)

        local barFill = Instance.new("Frame")
        barFill.Size = UDim2.new(1, 0, 1, 0)
        barFill.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
        barFill.BorderSizePixel = 0
        barFill.Parent = barBg
        Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)

        local function update()
            if not char or not char.Parent then return end
            local health = hum.Health
            local maxHealth = hum.MaxHealth
            local percent = math.floor((health / maxHealth) * 100)
            
            text.Text = string.format("%s [%d%%]", char.Name, percent)
            
            if percent > 50 then 
                barFill.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
            elseif percent > 25 then 
                barFill.BackgroundColor3 = Color3.fromRGB(255, 255, 0)
            else 
                barFill.BackgroundColor3 = Color3.fromRGB(255, 0, 0) 
            end
            
            TweenService:Create(barFill, TweenInfo.new(0.2), {Size = UDim2.new(math.clamp(health / maxHealth, 0, 1), 0, 1, 0)}):Play()
        end

        update()
        hum.HealthChanged:Connect(update)
        hum.Died:Connect(function()
            task.wait(2)
            if bg then bg:Destroy() end
        end)
    end

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            if p.Character then createESP(p.Character) end
            p.CharacterAdded:Connect(createESP)
        end
    end

    Players.PlayerAdded:Connect(function(p)
        p.CharacterAdded:Connect(createESP)
    end)
end

local function stopESP()
    if espFolder then 
        espFolder:Destroy() 
        espFolder = nil 
    end
end

-- ===================== INTERFACE APOKALYPSE =====================
local function criarPainel()
    local playerGui = LocalPlayer:WaitForChild("PlayerGui")
    local antigo = playerGui:FindFirstChild("ApokalypseUI")
    if antigo then antigo:Destroy() end

    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = "ApokalypseUI"
    ScreenGui.ResetOnSpawn = false
    ScreenGui.Parent = playerGui

    local ColorBgDark   = Color3.fromRGB(8, 8, 8)
    local ColorBgSide   = Color3.fromRGB(12, 12, 12)
    local ColorBox      = Color3.fromRGB(18, 18, 18)
    local ColorWhite    = Color3.fromRGB(255, 255, 255)
    local ColorText     = Color3.fromRGB(240, 240, 240)
    local ColorGray     = Color3.fromRGB(130, 130, 130)
    local ColorDarkGray = Color3.fromRGB(45, 45, 45)
    local IMAGE_ID      = "rbxthumb://type=Asset&id=95506967771629&w=150&h=150"

    local function makeDraggable(frame)
        local dragging, dragInput, dragStart, startPos
        frame.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = frame.Position
                input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then dragging = false end
                end)
            end
        end)
        frame.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                dragInput = input
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if input == dragInput and dragging then
                local delta = input.Position - dragStart
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end)
    end

    -- ================= ÍCONE FLUTUANTE =================
    local iconFrame = Instance.new("Frame")
    iconFrame.Size = UDim2.new(0, 50, 0, 50)
    iconFrame.Position = UDim2.new(0.05, 0, 0.3, 0)
    iconFrame.BackgroundColor3 = ColorBgDark
    iconFrame.Parent = ScreenGui
    Instance.new("UICorner", iconFrame).CornerRadius = UDim.new(0, 10)
    local strokeIcone = Instance.new("UIStroke", iconFrame); strokeIcone.Color = ColorWhite; strokeIcone.Thickness = 1.5

    local imgFlutuante = Instance.new("ImageLabel")
    imgFlutuante.Size = UDim2.new(1, 0, 1, 0)
    imgFlutuante.BackgroundTransparency = 1
    imgFlutuante.Image = IMAGE_ID
    imgFlutuante.ImageColor3 = ColorWhite
    imgFlutuante.ScaleType = Enum.ScaleType.Crop
    imgFlutuante.Parent = iconFrame
    Instance.new("UICorner", imgFlutuante).CornerRadius = UDim.new(0, 10)

    local btnAbrir = Instance.new("TextButton")
    btnAbrir.Size = UDim2.new(1, 0, 1, 0)
    btnAbrir.BackgroundTransparency = 1
    btnAbrir.Text = ""
    btnAbrir.Parent = iconFrame
    
    makeDraggable(iconFrame)

    -- ================= PAINEL PRINCIPAL =================
    local mainFrame = Instance.new("Frame")
    mainFrame.Size = UDim2.new(0, 700, 0, 450)
    mainFrame.Position = UDim2.new(0.5, -350, 0.5, -225)
    mainFrame.BackgroundColor3 = ColorBgDark
    mainFrame.Visible = false
    mainFrame.Parent = ScreenGui
    Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 10)
    
    local sMain1 = Instance.new("UIStroke", mainFrame); sMain1.Color = ColorWhite; sMain1.Thickness = 1.2
    local sMain2 = Instance.new("UIStroke", mainFrame); sMain2.Color = ColorWhite; sMain2.Thickness = 7; sMain2.Transparency = 0.85

    makeDraggable(mainFrame)

    -- ================= TOP BAR =================
    local topBar = Instance.new("Frame")
    topBar.Size = UDim2.new(1, 0, 0, 65)
    topBar.BackgroundTransparency = 1
    topBar.Parent = mainFrame

    local headerIconBg = Instance.new("Frame")
    headerIconBg.Size = UDim2.new(0, 40, 0, 40)
    headerIconBg.Position = UDim2.new(0, 20, 0.5, -20)
    headerIconBg.BackgroundColor3 = ColorBox
    headerIconBg.Parent = topBar
    Instance.new("UICorner", headerIconBg).CornerRadius = UDim.new(0, 8)
    local sHI = Instance.new("UIStroke", headerIconBg); sHI.Color = ColorGray; sHI.Thickness = 1

    local headerImg = Instance.new("ImageLabel")
    headerImg.Size = UDim2.new(1, 0, 1, 0)
    headerImg.BackgroundTransparency = 1
    headerImg.Image = IMAGE_ID
    headerImg.ScaleType = Enum.ScaleType.Crop
    headerImg.Parent = headerIconBg
    Instance.new("UICorner", headerImg).CornerRadius = UDim.new(0, 8)

    local titulo = Instance.new("TextLabel")
    titulo.Size = UDim2.new(0, 300, 1, 0)
    titulo.Position = UDim2.new(0, 70, 0, 0)
    titulo.BackgroundTransparency = 1
    titulo.Text = "APOKALYPSE 混沌"
    titulo.TextColor3 = ColorWhite
    titulo.Font = Enum.Font.GothamBold
    titulo.TextSize = 20
    titulo.TextXAlignment = Enum.TextXAlignment.Left
    titulo.Parent = topBar

    local btnMinTop = Instance.new("TextButton")
    btnMinTop.Size = UDim2.new(0, 30, 0, 30)
    btnMinTop.Position = UDim2.new(1, -80, 0.5, -15)
    btnMinTop.BackgroundTransparency = 1
    btnMinTop.Text = "-"
    btnMinTop.TextColor3 = ColorWhite
    btnMinTop.Font = Enum.Font.GothamBold
    btnMinTop.TextSize = 24
    btnMinTop.Parent = topBar
    
    local btnXTop = Instance.new("TextButton")
    btnXTop.Size = UDim2.new(0, 30, 0, 30)
    btnXTop.Position = UDim2.new(1, -40, 0.5, -15)
    btnXTop.BackgroundTransparency = 1
    btnXTop.Text = "X"
    btnXTop.TextColor3 = ColorWhite
    btnXTop.Font = Enum.Font.GothamBold
    btnXTop.TextSize = 16
    btnXTop.Parent = topBar

    local function minimizePanel()
        mainFrame.Visible = false
        iconFrame.Visible = true
    end
    local function closeScript()
        Config.ParryAtivo = false
        Config.ESPAtivo = false
        limparConexoes()
        stopESP()
        ScreenGui:Destroy()
        print("✅ APOKALYPSE encerrado.")
    end

    btnAbrir.MouseButton1Click:Connect(function()
        iconFrame.Visible = false
        mainFrame.Visible = true
        mainFrame.Size = UDim2.new(0, 0, 0, 0)
        TweenService:Create(mainFrame, TweenInfo.new(0.3, Enum.EasingStyle.Quint), {Size = UDim2.new(0, 700, 0, 450)}):Play()
    end)
    btnMinTop.MouseButton1Click:Connect(minimizePanel)
    btnXTop.MouseButton1Click:Connect(closeScript)

    local lineTop = Instance.new("Frame")
    lineTop.Size = UDim2.new(1, 0, 0, 1)
    lineTop.Position = UDim2.new(0, 0, 0, 65)
    lineTop.BackgroundColor3 = ColorWhite
    lineTop.BackgroundTransparency = 0.85
    lineTop.BorderSizePixel = 0
    lineTop.Parent = mainFrame

    -- ================= SIDEBAR =================
    local sidebar = Instance.new("Frame")
    sidebar.Size = UDim2.new(0, 180, 1, -66)
    sidebar.Position = UDim2.new(0, 0, 0, 66)
    sidebar.BackgroundColor3 = ColorBgSide
    sidebar.BorderSizePixel = 0
    sidebar.Parent = mainFrame
    
    local lineSide = Instance.new("Frame")
    lineSide.Size = UDim2.new(0, 1, 1, 0)
    lineSide.Position = UDim2.new(0, 180, 0, 0)
    lineSide.BackgroundColor3 = ColorWhite
    lineSide.BackgroundTransparency = 0.85
    lineSide.BorderSizePixel = 0
    lineSide.Parent = sidebar

    local function createSideBtn(text, yPos)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -30, 0, 45)
        btn.Position = UDim2.new(0, 15, 0, yPos)
        btn.BackgroundColor3 = ColorBox
        btn.Text = "  " .. text
        btn.TextColor3 = ColorText
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 14
        btn.TextXAlignment = Enum.TextXAlignment.Left
        btn.Parent = sidebar
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
        local s = Instance.new("UIStroke", btn); s.Color = ColorDarkGray
        
        local pad = Instance.new("Frame")
        pad.Size = UDim2.new(0, 4, 1, -20)
        pad.Position = UDim2.new(0, 0, 0, 10)
        pad.BackgroundColor3 = ColorWhite
        pad.Visible = false
        pad.Parent = btn
        Instance.new("UICorner", pad).CornerRadius = UDim.new(1, 0)
        
        return btn, pad
    end

    local btnTabParry, padParry = createSideBtn("Auto Parry", 20)
    local btnTabMisc, padMisc = createSideBtn("Misc", 75)

    local function createActionButton(text, imgId, yPos, clickFunc)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -30, 0, 45)
        btn.Position = UDim2.new(0, 15, 1, yPos)
        btn.BackgroundColor3 = ColorBgDark
        btn.Text = ""
        btn.Parent = sidebar
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
        local s = Instance.new("UIStroke", btn); s.Color = ColorWhite; s.Transparency = 0.5

        local iconImg = Instance.new("ImageLabel")
        iconImg.Size = UDim2.new(0, 20, 0, 20)
        iconImg.Position = UDim2.new(0, 15, 0.5, -10)
        iconImg.BackgroundTransparency = 1
        iconImg.Image = imgId
        iconImg.ImageColor3 = ColorWhite
        iconImg.Parent = btn

        local textLbl = Instance.new("TextLabel")
        textLbl.Size = UDim2.new(1, -50, 1, 0)
        textLbl.Position = UDim2.new(0, 45, 0, 0)
        textLbl.BackgroundTransparency = 1
        textLbl.Text = text
        textLbl.TextColor3 = ColorWhite
        textLbl.Font = Enum.Font.GothamBold
        textLbl.TextSize = 13
        textLbl.TextXAlignment = Enum.TextXAlignment.Left
        textLbl.Parent = btn

        btn.MouseEnter:Connect(function()
            TweenService:Create(btn, TweenInfo.new(0.2), {BackgroundColor3 = ColorBox}):Play()
            TweenService:Create(s, TweenInfo.new(0.2), {Transparency = 0.2}):Play()
        end)
        btn.MouseLeave:Connect(function()
            TweenService:Create(btn, TweenInfo.new(0.2), {BackgroundColor3 = ColorBgDark}):Play()
            TweenService:Create(s, TweenInfo.new(0.2), {Transparency = 0.5}):Play()
        end)

        btn.MouseButton1Click:Connect(clickFunc)
    end

    local imgX = "rbxassetid://7072725342" 
    local imgPower = "rbxassetid://7072706620"

    createActionButton("Fechar Painel", imgX, -105, minimizePanel)
    createActionButton("Fechar Script", imgPower, -50, closeScript)

    -- ================= ÁREA DE CONTEÚDO =================
    local contentFrame = Instance.new("Frame")
    contentFrame.Size = UDim2.new(1, -181, 1, -66)
    contentFrame.Position = UDim2.new(0, 181, 0, 66)
    contentFrame.BackgroundTransparency = 1
    contentFrame.Parent = mainFrame

    local pageParry = Instance.new("Frame")
    pageParry.Size = UDim2.new(1, 0, 1, 0)
    pageParry.BackgroundTransparency = 1
    pageParry.Visible = true
    pageParry.Parent = contentFrame

    local pageMisc = Instance.new("Frame")
    pageMisc.Size = UDim2.new(1, 0, 1, 0)
    pageMisc.BackgroundTransparency = 1
    pageMisc.Visible = false
    pageMisc.Parent = contentFrame

    local function selectTab(selected, padSel, other, padOther, pageSel, pageOther)
        padSel.Visible = true
        selected.BackgroundColor3 = ColorBgSide
        selected.TextColor3 = ColorWhite
        
        padOther.Visible = false
        other.BackgroundColor3 = ColorBox
        other.TextColor3 = ColorText
        
        pageSel.Visible = true
        pageOther.Visible = false
    end

    btnTabParry.MouseButton1Click:Connect(function() selectTab(btnTabParry, padParry, btnTabMisc, padMisc, pageParry, pageMisc) end)
    btnTabMisc.MouseButton1Click:Connect(function() selectTab(btnTabMisc, padMisc, btnTabParry, padParry, pageMisc, pageParry) end)
    selectTab(btnTabParry, padParry, btnTabMisc, padMisc, pageParry, pageMisc)

    -- ================= CONTEÚDO: AUTO PARRY =================
    local contentTitle = Instance.new("TextLabel")
    contentTitle.Size = UDim2.new(1, -60, 0, 35)
    contentTitle.Position = UDim2.new(0, 30, 0, 25)
    contentTitle.BackgroundTransparency = 1
    contentTitle.Text = "Auto Parry"
    contentTitle.TextColor3 = ColorWhite
    contentTitle.Font = Enum.Font.GothamBold
    contentTitle.TextSize = 24
    contentTitle.TextXAlignment = Enum.TextXAlignment.Left
    contentTitle.Parent = pageParry
    
    local contentSub = Instance.new("TextLabel")
    contentSub.Size = UDim2.new(1, -60, 0, 20)
    contentSub.Position = UDim2.new(0, 30, 0, 60)
    contentSub.BackgroundTransparency = 1
    contentSub.Text = "Configurações de parry automático."
    contentSub.TextColor3 = ColorGray
    contentSub.Font = Enum.Font.Gotham
    contentSub.TextSize = 14
    contentSub.TextXAlignment = Enum.TextXAlignment.Left
    contentSub.Parent = pageParry

    -- Box 1: Toggle Parry
    local boxToggle = Instance.new("Frame")
    boxToggle.Size = UDim2.new(1, -60, 0, 75)
    boxToggle.Position = UDim2.new(0, 30, 0, 100)
    boxToggle.BackgroundColor3 = ColorBox
    boxToggle.Parent = pageParry
    Instance.new("UICorner", boxToggle).CornerRadius = UDim.new(0, 8)
    local sBox1 = Instance.new("UIStroke", boxToggle); sBox1.Color = ColorWhite; sBox1.Transparency = 0.85

    local lblToggle = Instance.new("TextLabel")
    lblToggle.Size = UDim2.new(1, -100, 0, 24)
    lblToggle.Position = UDim2.new(0, 20, 0, 15)
    lblToggle.BackgroundTransparency = 1
    lblToggle.Text = "Auto Parry"
    lblToggle.TextColor3 = ColorWhite
    lblToggle.Font = Enum.Font.GothamBold
    lblToggle.TextSize = 16
    lblToggle.TextXAlignment = Enum.TextXAlignment.Left
    lblToggle.Parent = boxToggle
    
    local subToggle = Instance.new("TextLabel")
    subToggle.Size = UDim2.new(1, -100, 0, 15)
    subToggle.Position = UDim2.new(0, 20, 0, 42)
    subToggle.BackgroundTransparency = 1
    subToggle.Text = "Ativa o parry automático."
    subToggle.TextColor3 = ColorGray
    subToggle.Font = Enum.Font.Gotham
    subToggle.TextSize = 12
    subToggle.TextXAlignment = Enum.TextXAlignment.Left
    subToggle.Parent = boxToggle

    local switchBg = Instance.new("Frame")
    switchBg.Size = UDim2.new(0, 50, 0, 26)
    switchBg.Position = UDim2.new(1, -70, 0.5, -13)
    switchBg.BackgroundColor3 = ColorDarkGray
    switchBg.Parent = boxToggle
    Instance.new("UICorner", switchBg).CornerRadius = UDim.new(1, 0)
    local sSw = Instance.new("UIStroke", switchBg); sSw.Color = ColorGray; sSw.Transparency = 0.5

    local switchThumb = Instance.new("Frame")
    switchThumb.Size = UDim2.new(0, 20, 0, 20)
    switchThumb.Position = UDim2.new(0, 3, 0.5, -10)
    switchThumb.BackgroundColor3 = ColorWhite
    switchThumb.Parent = switchBg
    Instance.new("UICorner", switchThumb).CornerRadius = UDim.new(1, 0)

    local btnSwitchHitbox = Instance.new("TextButton")
    btnSwitchHitbox.Size = UDim2.new(1, 0, 1, 0)
    btnSwitchHitbox.BackgroundTransparency = 1
    btnSwitchHitbox.Text = ""
    btnSwitchHitbox.Parent = switchBg

    local function updateToggleUI()
        if Config.ParryAtivo then
            TweenService:Create(switchBg, TweenInfo.new(0.2), {BackgroundColor3 = ColorWhite}):Play()
            TweenService:Create(switchThumb, TweenInfo.new(0.2), {Position = UDim2.new(1, -23, 0.5, -10), BackgroundColor3 = ColorBgDark}):Play()
            sSw.Color = ColorWhite
        else
            TweenService:Create(switchBg, TweenInfo.new(0.2), {BackgroundColor3 = ColorDarkGray}):Play()
            TweenService:Create(switchThumb, TweenInfo.new(0.2), {Position = UDim2.new(0, 3, 0.5, -10), BackgroundColor3 = ColorWhite}):Play()
            sSw.Color = ColorGray
        end
    end

    btnSwitchHitbox.MouseButton1Click:Connect(function()
        Config.ParryAtivo = not Config.ParryAtivo
        updateToggleUI()
        if Config.ParryAtivo then
            iniciarParry()
        else
            limparConexoes()
        end
    end)

    -- Box 2: Slider
    local boxSlider = Instance.new("Frame")
    boxSlider.Size = UDim2.new(1, -60, 0, 75)
    boxSlider.Position = UDim2.new(0, 30, 0, 195)
    boxSlider.BackgroundColor3 = ColorBox
    boxSlider.Parent = pageParry
    Instance.new("UICorner", boxSlider).CornerRadius = UDim.new(0, 8)
    local sBox2 = Instance.new("UIStroke", boxSlider); sBox2.Color = ColorWhite; sBox2.Transparency = 0.85

    local lblSlider = Instance.new("TextLabel")
    lblSlider.Size = UDim2.new(1, -100, 0, 24)
    lblSlider.Position = UDim2.new(0, 20, 0, 15)
    lblSlider.BackgroundTransparency = 1
    lblSlider.Text = "Auto Parry Distance"
    lblSlider.TextColor3 = ColorWhite
    lblSlider.Font = Enum.Font.GothamBold
    lblSlider.TextSize = 16
    lblSlider.TextXAlignment = Enum.TextXAlignment.Left
    lblSlider.Parent = boxSlider
    
    local subSlider = Instance.new("TextLabel")
    subSlider.Size = UDim2.new(1, -100, 0, 15)
    subSlider.Position = UDim2.new(0, 20, 0, 42)
    subSlider.BackgroundTransparency = 1
    subSlider.Text = "Ajusta a área de detecção."
    subSlider.TextColor3 = ColorGray
    subSlider.Font = Enum.Font.Gotham
    subSlider.TextSize = 12
    subSlider.TextXAlignment = Enum.TextXAlignment.Left
    subSlider.Parent = boxSlider

    local sliderContainer = Instance.new("Frame")
    sliderContainer.Size = UDim2.new(0, 260, 0, 30)
    sliderContainer.Position = UDim2.new(1, -280, 0.5, -15)
    sliderContainer.BackgroundTransparency = 1
    sliderContainer.Parent = boxSlider

    local trackBg = Instance.new("Frame")
    trackBg.Size = UDim2.new(1, -50, 0, 5)
    trackBg.Position = UDim2.new(0, 0, 0.5, -2.5)
    trackBg.BackgroundColor3 = ColorDarkGray
    trackBg.Parent = sliderContainer
    Instance.new("UICorner", trackBg).CornerRadius = UDim.new(1, 0)

    local trackFill = Instance.new("Frame")
    trackFill.Size = UDim2.new(0.5, 0, 1, 0)
    trackFill.BackgroundColor3 = ColorWhite
    trackFill.Parent = trackBg
    Instance.new("UICorner", trackFill).CornerRadius = UDim.new(1, 0)

    local thumb = Instance.new("Frame")
    thumb.Size = UDim2.new(0, 18, 0, 18)
    thumb.Position = UDim2.new(0.5, -9, 0.5, -9)
    thumb.BackgroundColor3 = ColorWhite
    thumb.Parent = trackBg
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)
    
    local thumbHitbox = Instance.new("TextButton")
    thumbHitbox.Size = UDim2.new(2, 0, 3, 0)
    thumbHitbox.Position = UDim2.new(0.5, -1, 0.5, -1.5)
    thumbHitbox.BackgroundTransparency = 1
    thumbHitbox.Text = ""
    thumbHitbox.Parent = thumb

    local valueBox = Instance.new("TextLabel")
    valueBox.Size = UDim2.new(0, 40, 0, 28)
    valueBox.Position = UDim2.new(1, -40, 0.5, -14)
    valueBox.BackgroundColor3 = ColorBgDark
    valueBox.Text = tostring(Config.DistanciaMax)
    valueBox.TextColor3 = ColorWhite
    valueBox.Font = Enum.Font.GothamBold
    valueBox.TextSize = 13
    valueBox.Parent = sliderContainer
    Instance.new("UICorner", valueBox).CornerRadius = UDim.new(0, 4)
    local sVal = Instance.new("UIStroke", valueBox); sVal.Color = ColorGray; sVal.Transparency = 0.5

    local minDist, maxDist = 3, 30
    local isDragging = false

    local function updateDistanceVisuals(dist)
        local percent = (dist - minDist) / (maxDist - minDist)
        percent = math.clamp(percent, 0, 1)
        
        thumb.Position = UDim2.new(percent, -9, 0.5, -9)
        trackFill.Size = UDim2.new(percent, 0, 1, 0)
        valueBox.Text = tostring(dist)
        Config.DistanciaMax = dist
    end

    local function processInput(input)
        local mouseX = input.Position.X
        local trackAbsX = trackBg.AbsolutePosition.X
        local trackWidth = trackBg.AbsoluteSize.X
        
        local percent = (mouseX - trackAbsX) / trackWidth
        percent = math.clamp(percent, 0, 1)
        
        local dist = math.floor(minDist + (maxDist - minDist) * percent + 0.5)
        updateDistanceVisuals(dist)
    end

    thumbHitbox.MouseButton1Down:Connect(function() isDragging = true end)
    trackBg.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            isDragging = true
            processInput(input)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            isDragging = false
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if isDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            processInput(input)
        end
    end)

    updateDistanceVisuals(Config.DistanciaMax)
    updateToggleUI()

    -- ================= CONTEÚDO: MISC (ESP) =================
    local miscTitle = Instance.new("TextLabel")
    miscTitle.Size = UDim2.new(1, -60, 0, 35)
    miscTitle.Position = UDim2.new(0, 30, 0, 25)
    miscTitle.BackgroundTransparency = 1
    miscTitle.Text = "Misc"
    miscTitle.TextColor3 = ColorWhite
    miscTitle.Font = Enum.Font.GothamBold
    miscTitle.TextSize = 24
    miscTitle.TextXAlignment = Enum.TextXAlignment.Left
    miscTitle.Parent = pageMisc
    
    local miscSub = Instance.new("TextLabel")
    miscSub.Size = UDim2.new(1, -60, 0, 20)
    miscSub.Position = UDim2.new(0, 30, 0, 60)
    miscSub.BackgroundTransparency = 1
    miscSub.Text = "Configurações extras."
    miscSub.TextColor3 = ColorGray
    miscSub.Font = Enum.Font.Gotham
    miscSub.TextSize = 14
    miscSub.TextXAlignment = Enum.TextXAlignment.Left
    miscSub.Parent = pageMisc

    -- Box: Health ESP
    local boxESP = Instance.new("Frame")
    boxESP.Size = UDim2.new(1, -60, 0, 75)
    boxESP.Position = UDim2.new(0, 30, 0, 100)
    boxESP.BackgroundColor3 = ColorBox
    boxESP.Parent = pageMisc
    Instance.new("UICorner", boxESP).CornerRadius = UDim.new(0, 8)
    local sESP = Instance.new("UIStroke", boxESP); sESP.Color = ColorWhite; sESP.Transparency = 0.85

    local lblESP = Instance.new("TextLabel")
    lblESP.Size = UDim2.new(1, -100, 0, 24)
    lblESP.Position = UDim2.new(0, 20, 0, 15)
    lblESP.BackgroundTransparency = 1
    lblESP.Text = "Health ESP"
    lblESP.TextColor3 = ColorWhite
    lblESP.Font = Enum.Font.GothamBold
    lblESP.TextSize = 16
    lblESP.TextXAlignment = Enum.TextXAlignment.Left
    lblESP.Parent = boxESP
    
    local subESP = Instance.new("TextLabel")
    subESP.Size = UDim2.new(1, -100, 0, 15)
    subESP.Position = UDim2.new(0, 20, 0, 42)
    subESP.BackgroundTransparency = 1
    subESP.Text = "Ver a vida dos jogadores (Anti-Ban)."
    subESP.TextColor3 = ColorGray
    subESP.Font = Enum.Font.Gotham
    subESP.TextSize = 12
    subESP.TextXAlignment = Enum.TextXAlignment.Left
    subESP.Parent = boxESP

    local espSwitchBg = Instance.new("Frame")
    espSwitchBg.Size = UDim2.new(0, 50, 0, 26)
    espSwitchBg.Position = UDim2.new(1, -70, 0.5, -13)
    espSwitchBg.BackgroundColor3 = ColorDarkGray
    espSwitchBg.Parent = boxESP
    Instance.new("UICorner", espSwitchBg).CornerRadius = UDim.new(1, 0)
    local sEspSw = Instance.new("UIStroke", espSwitchBg); sEspSw.Color = ColorGray; sEspSw.Transparency = 0.5

    local espSwitchThumb = Instance.new("Frame")
    espSwitchThumb.Size = UDim2.new(0, 20, 0, 20)
    espSwitchThumb.Position = UDim2.new(0, 3, 0.5, -10)
    espSwitchThumb.BackgroundColor3 = ColorWhite
    espSwitchThumb.Parent = espSwitchBg
    Instance.new("UICorner", espSwitchThumb).CornerRadius = UDim.new(1, 0)

    local btnEspHitbox = Instance.new("TextButton")
    btnEspHitbox.Size = UDim2.new(1, 0, 1, 0)
    btnEspHitbox.BackgroundTransparency = 1
    btnEspHitbox.Text = ""
    btnEspHitbox.Parent = espSwitchBg

    local function updateEspUI()
        if Config.ESPAtivo then
            TweenService:Create(espSwitchBg, TweenInfo.new(0.2), {BackgroundColor3 = ColorWhite}):Play()
            TweenService:Create(espSwitchThumb, TweenInfo.new(0.2), {Position = UDim2.new(1, -23, 0.5, -10), BackgroundColor3 = ColorBgDark}):Play()
            sEspSw.Color = ColorWhite
        else
            TweenService:Create(espSwitchBg, TweenInfo.new(0.2), {BackgroundColor3 = ColorDarkGray}):Play()
            TweenService:Create(espSwitchThumb, TweenInfo.new(0.2), {Position = UDim2.new(0, 3, 0.5, -10), BackgroundColor3 = ColorWhite}):Play()
            sEspSw.Color = ColorGray
        end
    end

    btnEspHitbox.MouseButton1Click:Connect(function()
        Config.ESPAtivo = not Config.ESPAtivo
        updateEspUI()
        if Config.ESPAtivo then
            initESP()
        else
            stopESP()
        end
    end)
end

criarPainel()