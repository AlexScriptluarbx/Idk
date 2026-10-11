-- LocalScript (ex: StarterPlayerScripts)
-- 1) TEST DE APROBARE: Start Test te teleporteazÄ la cĂ˘te un Runoff, tu rÄspunzi Aprobat / Neaprobat.
-- 2) GUI PRINCIPAL: dupÄ test, "Start Teleport" te duce doar la Runoff-urile APROBATE (ĂŽn buclÄ).
-- Tasta A = AFK Mode: 3..1 -> Starter (workspace.Interactive.Starter, TouchInterest, ĂŽn loop) + Teleport ODATÄ (2 min 1.4s)
-- -> Reset -> pauzÄ 50s + 3..1 -> de la capÄt.
-- ApeČi din nou A ca sÄ opreČti tot.
-- Ambele ferestre se pot muta (trage de bara de sus), au "-" (minimizeazÄ) Či "X" (ĂŽnchide).
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local env = workspace:WaitForChild("Environment")

local RACES = { "Race1", "Race2", "Race3" } -- verificÄ toate folderele din aceste Race-uri
local SKIP = { "Race2.15" }                 -- Runoff-uri ignorate
local HOVER = 4          -- cĂ˘t de sus deasupra Runoff-ului te pune
local CHECK_TIME = 0     -- ĂŽn test: verificÄ CFrame-ul dupÄ 1 frame
local EPS = 1e-4         -- toleranČÄ la compararea celor 12 numere ale CFrame-ului
local TOLERANCE = 25     -- ĂŽn test: distanČa maximÄ faČÄ de ČintÄ ca sÄ conteze "ajuns"
local DELAY = 0.1        -- ĂŽn GUI principal: pauzÄ ĂŽntre Runoff-uri
local LOOP_DELAY = 0.1   -- ĂŽn GUI principal: pauzÄ ĂŽntre ture

-- AFK Mode (tasta A): 3..1 -> Starter (TouchInterest, ĂŽn loop) + Teleport ODATÄ (2 min 1.4s) -> Reset -> pauzÄ 50s + 3..1 -> de la capÄt
local TELEPORT_TIME = 120 + 1.4 -- 2 minute Či 1400 ms: cĂ˘t Čine faza de teleport (secunde)
local WAIT_AFTER_RESET = 50  -- pauza dupÄ Reset (secunde); ultimele secunde = numÄrÄtoarea 3..1
local COUNTDOWN = 3          -- numÄrÄtoarea ĂŽnainte de teleport Či la sfĂ˘rČitul pauzei
local FIRST_RUN_WAIT = false -- true = Či la prima apÄsare pe A aČteaptÄ pauza de 50s (false = doar numÄrÄtoarea 3..1)
local STARTER_INTERVAL = 0.1 -- pauza dintre atingerile Starter-ului ĂŽn loop (secunde; 0 = la fiecare frame)

-- ===== Utilitare =====
local function posStr(v)
	return ("%.3f, %.3f, %.3f"):format(v.X, v.Y, v.Z)
end

local function sameCFrame(a, b)
	local ca = { a:GetComponents() }
	local cb = { b:GetComponents() }
	for i = 1, 12 do
		if math.abs(ca[i] - cb[i]) > EPS then
			return false
		end
	end
	return true
end

local function shortName(obj)
	return (obj:GetFullName():gsub("^Workspace%.Environment%.", ""))
end

local function getCF(obj)
	if obj:IsA("PVInstance") then
		return obj:GetPivot()
	end
	local p = obj:FindFirstChildWhichIsA("BasePart", true)
	return p and p.CFrame or nil
end

local function getHeight(obj)
	if obj:IsA("BasePart") then
		return obj.Size.Y
	end
	if obj:IsA("Model") then
		return obj:GetExtentsSize().Y
	end
	local p = obj:FindFirstChildWhichIsA("BasePart", true)
	return p and p.Size.Y or 0
end

-- ===== GÄsire Runoff (ĂŽn toate folderele din Race1, Race2, Race3) =====
local function stageNumber(obj)
	local p = obj.Parent
	while p and p ~= env do
		local n = tonumber(p.Name)
		if n then
			return n
		end
		p = p.Parent
	end
	return 0
end

local function findRunoffs()
	local list = {}
	for raceIndex, raceName in ipairs(RACES) do
		local race = env:WaitForChild(raceName, 5)
		if race then
			for _, obj in ipairs(race:GetDescendants()) do
				local name = obj.Name:lower():gsub("%s", "")
				if name:match("^runoff%d*$") and getCF(obj) then
					local path, skip = shortName(obj), false
					for _, s in ipairs(SKIP) do
						if path:sub(1, #s) == s then
							skip = true
						end
					end
					if not skip then
						table.insert(list, { obj = obj, raceIndex = raceIndex, stage = stageNumber(obj) })
					end
				end
			end
		end
	end

	table.sort(list, function(a, b)
		if a.raceIndex ~= b.raceIndex then
			return a.raceIndex < b.raceIndex
		end
		if a.stage ~= b.stage then
			return a.stage < b.stage
		end
		local fa, fb = a.obj:GetFullName(), b.obj:GetFullName()
		if fa ~= fb then
			return fa < fb
		end
		return getCF(a.obj).Position.Z < getCF(b.obj).Position.Z
	end)

	return list
end

-- ===== Ferestre GUI (mutabile, cu "-" Či "X") =====
local function makeDraggable(handle, target)
	local dragging, dragStart, startPos

	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = target.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if dragging
			and (input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			target.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)
end

local function createWindow(guiName, title, width, position)
	local gui = Instance.new("ScreenGui")
	gui.Name = guiName
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0, width, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Position = position
	frame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
	frame.BackgroundTransparency = 0.1
	frame.BorderSizePixel = 0
	frame.Parent = gui
	Instance.new("UICorner", frame)

	local frameLayout = Instance.new("UIListLayout", frame)
	frameLayout.SortOrder = Enum.SortOrder.LayoutOrder

	-- bara de sus (de aici se trage fereastra)
	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, 0, 0, 30)
	bar.LayoutOrder = 0
	bar.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	bar.BorderSizePixel = 0
	bar.Active = true
	bar.Parent = frame
	Instance.new("UICorner", bar)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -74, 1, 0)
	titleLabel.Position = UDim2.new(0, 10, 0, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 14
	titleLabel.TextColor3 = Color3.new(1, 1, 1)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = title
	titleLabel.Parent = bar

	local function barButton(text, fromRight, color)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0, 26, 0, 22)
		b.Position = UDim2.new(1, -fromRight, 0.5, -11)
		b.BackgroundColor3 = color
		b.Font = Enum.Font.GothamBold
		b.TextSize = 16
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = text
		b.Parent = bar
		Instance.new("UICorner", b)
		return b
	end

	local minBtn = barButton("-", 64, Color3.fromRGB(90, 90, 90))
	local closeBtn = barButton("X", 34, Color3.fromRGB(200, 50, 50))

	-- conČinutul ferestrei
	local body = Instance.new("Frame")
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.LayoutOrder = 1
	body.BackgroundTransparency = 1
	body.Parent = frame

	local padding = Instance.new("UIPadding", body)
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)

	local bodyLayout = Instance.new("UIListLayout", body)
	bodyLayout.Padding = UDim.new(0, 6)
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder

	-- "-" minimizeazÄ / restaureazÄ, "X" ĂŽnchide
	local minimized = false
	minBtn.Activated:Connect(function()
		minimized = not minimized
		body.Visible = not minimized
		minBtn.Text = minimized and "+" or "-"
	end)
	closeBtn.Activated:Connect(function()
		gui:Destroy()
	end)

	makeDraggable(bar, frame)

	return gui, frame, body
end

local function makeLabel(parent, text, order, height)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 0, height)
	l.LayoutOrder = order
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamMedium
	l.TextSize = 13
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.Text = text
	l.Parent = parent
	return l
end

local function makeButton(parent, text, color, textColor, order)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 40)
	b.LayoutOrder = order
	b.BackgroundColor3 = color
	b.Font = Enum.Font.GothamBold
	b.TextSize = 19
	b.TextColor3 = textColor
	b.Text = text
	b.Parent = parent
	Instance.new("UICorner", b)
	return b
end

local function setActive(btn, active)
	btn.BackgroundTransparency = active and 0 or 0.6
	btn.TextTransparency = active and 0 or 0.5
end

local GREEN = Color3.fromRGB(0, 200, 80)
local RED = Color3.fromRGB(220, 40, 40)
local LIME = Color3.fromRGB(0, 255, 0)

-- ===== Notificare rainbow (sus) =====
local notifyGui, notifyLabel, notifyConn
local notifyId = 0

local function notify(text, seconds)
	if not notifyGui or not notifyGui.Parent then
		notifyGui = Instance.new("ScreenGui")
		notifyGui.Name = "AFKNotification"
		notifyGui.ResetOnSpawn = false
		notifyGui.DisplayOrder = 100
		notifyGui.Parent = player:WaitForChild("PlayerGui")

		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.new(0.5, 0, 0, 8)
		label.Size = UDim2.new(0, 340, 0, 44)
		label.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
		label.BackgroundTransparency = 0.25
		label.Font = Enum.Font.GothamBold
		label.TextSize = 24
		label.TextColor3 = Color3.new(1, 0, 0)
		label.Visible = false
		label.Parent = notifyGui
		Instance.new("UICorner", label)
		notifyLabel = label

		notifyConn = RunService.Heartbeat:Connect(function()
			if label.Visible then
				label.TextColor3 = Color3.fromHSV((os.clock() * 0.6) % 1, 1, 1)
			end
		end)
		notifyGui.Destroying:Connect(function()
			notifyConn:Disconnect()
		end)
	end

	notifyId += 1
	local id = notifyId
	notifyLabel.Text = text
	notifyLabel.Visible = true
	task.delay(seconds or 3, function()
		if notifyId == id and notifyLabel then
			notifyLabel.Visible = false
		end
	end)
end

-- ===== Remote-uri AFK / Reset =====
local function getRemote(name)
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
	return remotes and remotes:WaitForChild(name, 5)
end

-- ApeleazÄ remote-ul (RemoteFunction -> InvokeServer, RemoteEvent -> FireServer)
local function callRemote(name, ...)
	local ev = getRemote(name)
	if not ev then
		return
	end
	local args = table.pack(...)
	pcall(function()
		if ev:IsA("RemoteFunction") then
			ev:InvokeServer(table.unpack(args, 1, args.n))
		elseif ev:IsA("RemoteEvent") then
			ev:FireServer(table.unpack(args, 1, args.n))
		end
	end)
end

-- workspace.Interactive.Starter (TouchInterest) cu firetouchinterest (OBLIGATORIU)
local function touchStarter()
	if not firetouchinterest then
		return false
	end

	local interactive = workspace:FindFirstChild("Interactive")
	local starter = interactive and interactive:FindFirstChild("Starter")
	local part = starter and (starter:IsA("BasePart") and starter or starter:FindFirstChildWhichIsA("BasePart", true))
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not part or not hrp then
		return false
	end

	pcall(function()
		firetouchinterest(hrp, part, 0) -- ĂŽncepe atingerea
		firetouchinterest(hrp, part, 1) -- terminÄ atingerea
	end)
	return true
end

-- ReplicatedStorage.Remotes.Reset:FireServer(true)  (opreČte AFK)
local function fireReset()
	task.spawn(function()
		callRemote("Reset", true)
	end)
end

-- ===== GUI PRINCIPAL: Teleport la Runoff-urile aprobate =====
local function buildMain(approved, position)
	local gui, _, body = createWindow("RunoffTeleportMain", "Runoff Teleport", 230, position)

	local info = makeLabel(body, "", 1, 34)

	-- text rainbow, deasupra butonului Start Teleport
	local rainbow = Instance.new("TextLabel")
	rainbow.Size = UDim2.new(1, 0, 0, 24)
	rainbow.LayoutOrder = 2
	rainbow.BackgroundTransparency = 1
	rainbow.Font = Enum.Font.GothamBold
	rainbow.TextSize = 18
	rainbow.TextColor3 = Color3.new(1, 0, 0)
	rainbow.Text = "By Shadow.Sasuke"
	rainbow.Parent = body

	local rainbowConn = RunService.Heartbeat:Connect(function()
		rainbow.TextColor3 = Color3.fromHSV((os.clock() * 0.4) % 1, 1, 1)
	end)

	local startBtn = makeButton(body, "Start Teleport", GREEN, Color3.new(1, 1, 1), 3)

	-- Moduri: "off" (oprit), "manual" (buton Start Teleport), "afk" (tasta A)
	local mode = "off"
	local runId = 0
	local phaseActive = false -- true cĂ˘t Čine faza Starter + Teleport
	local teleportAllowed = false -- teleportul merge DOAR cĂ˘nd e true

	local function setInfo(text)
		info.Text = text
	end

	local function idleText()
		return ("Oprit | Runoff aprobate: %d\nTasta A = AFK Mode"):format(#approved)
	end
	setInfo(idleText())

	local function updateButton()
		startBtn.Text = mode == "manual" and "Stop Teleport" or "Start Teleport"
		startBtn.BackgroundColor3 = mode == "manual" and RED or GREEN
		setActive(startBtn, mode ~= "afk")
	end

	-- O turÄ prin toate Runoff-urile aprobate (se opreČte la deadline, dacÄ existÄ)
	local function teleportPass(id, deadline)
		local char = player.Character or player.CharacterAdded:Wait()
		local hrp = char:WaitForChild("HumanoidRootPart")

		for _, e in ipairs(approved) do
			if not teleportAllowed or runId ~= id or not hrp.Parent or (deadline and os.clock() >= deadline) then
				break
			end
			local cf = (e.obj.Parent and getCF(e.obj)) or e.cf
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			hrp.CFrame = cf + Vector3.new(0, e.h / 2 + HOVER, 0)
			task.wait(DELAY)
		end

		task.wait(LOOP_DELAY)
	end

	local function manualLoop(id)
		teleportAllowed = true
		while runId == id do
			teleportPass(id, nil)
		end
	end

	-- AČteaptÄ "secs" secunde; false dacÄ ĂŽntre timp s-a oprit mecanismul
	local function waitSeconds(id, secs, label)
		local untilT = os.clock() + secs
		while runId == id do
			local left = untilT - os.clock()
			if left <= 0 then
				return true
			end
			setInfo(("%s %ds"):format(label, math.ceil(left)))
			task.wait(0.25)
		end
		return false
	end

	-- Loop pentru TouchInterest: atinge Starter-ul cĂ˘t Čine faza (se opreČte ĂŽnainte de Reset)
	local function starterLoop(id, deadline)
		while runId == id and phaseActive and os.clock() < deadline do
			touchStarter()
			task.wait(STARTER_INTERVAL)
		end
	end

	-- NumÄrÄtoare n..1 (ĂŽn fereastrÄ Či sus); false dacÄ s-a oprit mecanismul
	local function countdown(id, n, label)
		for i = n, 1, -1 do
			if runId ~= id then
				return false
			end
			local text = ("%s %d"):format(label, i)
			setInfo("AFK Mode: " .. text)
			notify(text, 1)
			task.wait(1)
		end
		return runId == id
	end

	-- Ciclul AFK Mode:
	-- 1) pauzÄ 50s (la prima apÄsare doar dacÄ FIRST_RUN_WAIT) + numÄrÄtoare 3..1
	-- 2) Starter (TouchInterest) + Teleport pornesc ODATÄ, TELEPORT_TIME secunde (2 min 1.4s)
	-- 3) Teleportul se opreČte, apoi Reset  -> de la capÄt
	local function afkSequence(id)
		local first = true
		while runId == id do
			-- 1) pauza + numÄrÄtoarea (ultimele 3 secunde din cele 50 sunt numÄrÄtoarea)
			local pause = WAIT_AFTER_RESET - COUNTDOWN
			if first and not FIRST_RUN_WAIT then
				pause = 0
			end
			first = false

			if pause > 0 and not waitSeconds(id, pause, "AFK Mode: pauzÄ") then
				return
			end
			if not countdown(id, COUNTDOWN, "Starter + Teleport ĂŽn") then
				return
			end

			-- 2) Starter (loop TouchInterest) + Teleport ĂŽn acelaČi moment
			phaseActive = true
			teleportAllowed = true
			local deadline = os.clock() + TELEPORT_TIME
			task.spawn(starterLoop, id, deadline)

			while runId == id and os.clock() < deadline do
				setInfo(("AFK Mode: Starter + Teleport (%ds)"):format(math.ceil(deadline - os.clock())))
				teleportPass(id, deadline)
			end
			if runId ~= id then
				return
			end

			-- 3) Teleportul se opreČte OBLIGATORIU ĂŽnainte de Reset
			teleportAllowed = false
			phaseActive = false
			setInfo("AFK Mode: Reset")
			fireReset()
		end
	end

	-- OpreČte tot; dacÄ faza era activÄ (Starter + Teleport), trimite Reset
	local function stopAll()
		local wasAFK = phaseActive
		runId += 1
		teleportAllowed = false
		mode = "off"
		phaseActive = false
		if wasAFK then
			fireReset()
		end
		setInfo(idleText())
		updateButton()
	end

	local function toggleAFK()
		if mode == "afk" then
			stopAll()
			notify("AFK Mode Dezactivat!")
			return
		end
		if not firetouchinterest then
			setInfo("LipseČte firetouchinterest.\nAFK Mode nu poate porni.")
			notify("firetouchinterest lipseČte!", 4)
			return
		end
		local interactive = workspace:FindFirstChild("Interactive")
		if not (interactive and interactive:FindFirstChild("Starter")) then
			setInfo("Nu gÄsesc workspace.Interactive.Starter.")
			return
		end
		if #approved == 0 then
			setInfo("Nu ai Runoff aprobate.")
			return
		end

		runId += 1 -- opreČte bucla manualÄ, dacÄ ruleazÄ
		mode = "afk"
		updateButton()
		notify("AFK Mode Activat!")
		task.spawn(afkSequence, runId)
	end

	startBtn.Activated:Connect(function()
		if mode == "afk" then
			return
		end
		if mode == "manual" then
			stopAll()
			return
		end
		if #approved == 0 then
			setInfo("Nu ai Runoff aprobate.")
			return
		end

		runId += 1
		mode = "manual"
		updateButton()
		setInfo(("RuleazÄ | Runoff aprobate: %d"):format(#approved))
		task.spawn(manualLoop, runId)
	end)

	-- Tasta A porneČte / opreČte tot mecanismul AFK
	local keyConn = UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.A then
			toggleAFK()
		end
	end)

	gui.Destroying:Connect(function()
		keyConn:Disconnect()
		rainbowConn:Disconnect()
		stopAll()
	end)
end

-- ===== TEST DE APROBARE =====
local function buildTest(position)
	local gui, frame, body = createWindow("RunoffTest", "Test Runoff", 230, position)

	local status = makeLabel(body, "ApasÄ Start Test ca sÄ te teleportez la un Runoff.", 1, 112)
	local startBtn = makeButton(body, "Start Test", Color3.fromRGB(60, 120, 255), Color3.new(1, 1, 1), 2)
	-- RoČu deasupra, Lime dedesubt
	local rejectBtn = makeButton(body, "Neaprobat", RED, Color3.new(1, 1, 1), 3)
	local approveBtn = makeButton(body, "Aprobat", LIME, Color3.new(0, 0, 0), 4)
	local finishBtn = makeButton(body, "TerminÄ testul", Color3.fromRGB(90, 90, 90), Color3.new(1, 1, 1), 5)

	-- StÄri: "idle" (poČi apÄsa Start), "busy" (se teleporteazÄ), "awaiting" (aČtept rÄspunsul tÄu)
	local state = "idle"
	local list, index = nil, 1
	local approved, rejectedCount = {}, 0
	local current = nil
	local closed = false

	gui.Destroying:Connect(function()
		closed = true
	end)

	local function refresh()
		setActive(startBtn, state == "idle")
		setActive(rejectBtn, state == "awaiting")
		setActive(approveBtn, state == "awaiting")
		setActive(finishBtn, state == "idle")
	end
	refresh()

	-- trece la GUI-ul principal cu Runoff-urile aprobate
	local function finish()
		if state ~= "idle" or closed then
			return
		end
		local pos = frame.Position
		gui:Destroy()
		buildMain(approved, pos)
	end

	startBtn.Activated:Connect(function()
		if state ~= "idle" then
			return
		end
		state = "busy"
		refresh()

		if not list then
			status.Text = "Caut Runoff..."
			list, index = findRunoffs(), 1
			if closed then
				return
			end
		end

		-- urmÄtorul Runoff care ĂŽncÄ existÄ
		local entry
		while index <= #list do
			local cand = list[index]
			if cand.obj.Parent and getCF(cand.obj) then
				entry = cand
				break
			end
			index += 1
		end

		if not entry then
			state = "idle"
			refresh()
			if #list == 0 then
				status.Text = "Nu am gÄsit niciun Runoff."
				list = nil
			else
				finish()
			end
			return
		end

		local obj = entry.obj
		local cf = getCF(obj)
		local h = getHeight(obj)
		local name = ("%s [Z %.3f]"):format(shortName(obj), cf.Position.Z)
		local target = cf + Vect
