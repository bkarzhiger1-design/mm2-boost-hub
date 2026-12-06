local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")

local SCRIPT_NAME = "Boost Hub"
local DISCORD_LINK = "https://discord.gg/Wr7cgHxYF"
local FULL_BAG_RESET_DELAY = 90 -- 1.5 minutes in seconds

local localplayer = Players.LocalPlayer
if not localplayer then
	repeat
		task.wait(0.1)
		localplayer = Players.LocalPlayer
	until localplayer
end

local function safeCall(fn, ...)
	if type(fn) ~= "function" then
		return false, nil
	end
	return pcall(fn, ...)
end

local function notify(title, content, duration)
	local text = tostring(content or title or "")
	local header = tostring(title or SCRIPT_NAME)
	local dur = 2.0

	local handled = false
	safeCall(function()
		if type(fu) == "table" and type(fu.notification) == "function" then
			fu.notification(text)
			handled = true
		end
	end)
	if handled then
		return
	end

	safeCall(function()
		if type(Window) == "table" and type(Window.Notify) == "function" then
			Window:Notify({
				Title = header,
				Content = text,
				Duration = dur,
			})
			handled = true
		end
	end)
	if handled then
		return
	end

	safeCall(function()
		local parentGui = nil
		local okCore, core = pcall(function()
			return CoreGui
		end)
		if okCore and core then
			parentGui = core
		else
			local pg = localplayer:FindFirstChildOfClass("PlayerGui")
			parentGui = pg
		end
		if not parentGui then
			return
		end

		local toastGui = parentGui:FindFirstChild("BoostHubToastGui")
		if not toastGui then
			toastGui = Instance.new("ScreenGui")
			toastGui.Name = "BoostHubToastGui"
			toastGui.ResetOnSpawn = false
			toastGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			toastGui.Parent = parentGui
		end

		local toast = Instance.new("TextLabel")
		toast.Size = UDim2.new(0, 228, 0, 34)
		toast.Position = UDim2.new(1, -238, 1, 44)
		toast.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
		toast.TextColor3 = Color3.fromRGB(235, 240, 248)
		toast.TextSize = 11
		toast.Font = Enum.Font.GothamMedium
		toast.TextWrapped = true
		toast.Text = "[" .. header .. "] " .. text
		toast.BorderSizePixel = 0
		toast.Parent = toastGui

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 7)
		corner.Parent = toast

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(42, 48, 66)
		stroke.Thickness = 1
		stroke.Parent = toast

		safeCall(function()
			TweenService:Create(
				toast,
				TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Position = UDim2.new(1, -238, 1, -46) }
			):Play()
		end)

		task.delay(dur, function()
			if toast and toast.Parent then
				safeCall(function()
					local outTween = TweenService:Create(
						toast,
						TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
						{ Position = UDim2.new(1, -238, 1, 44), TextTransparency = 1, BackgroundTransparency = 1 }
					)
					outTween:Play()
					outTween.Completed:Wait()
				end)
				if toast and toast.Parent then
					toast:Destroy()
				end
			end
		end)
	end)
end

local autoGetDroppedGun = false
local gunDropTakeExp = false
local autoShootMurderer = false
local wallCheckEnabled = true
local shootOffset = 2.8
local offsetToPingMult = 1.0
local killAllActive = false
local autoKillEveryone = false
local espEnabled = false

local tweenAutoFarm = false
local xpFarmEnabled = false
local noclipDuringFarm = true
local resetAtFullBag = false
local fullBagLimit = 40
local farmTweenSpeed = 22
local collectedCoinsCount = 0
local isMovingToCoin = false
local fullBagActionRunning = false
local resetCountdownSeconds = 0
local coinCounterLabel = nil
local openDiscordPopupFn = nil

local targetedCoins = setmetatable({}, { __mode = "k" })
local recentlyTouchedCoins = setmetatable({}, { __mode = "k" })
local countedCoins = setmetatable({}, { __mode = "k" })
local hookedCoins = setmetatable({}, { __mode = "k" })
local skippedCoins = setmetatable({}, { __mode = "k" })
local savedPartCollisions = setmetatable({}, { __mode = "k" })

local function isFarmActive()
	return tweenAutoFarm or xpFarmEnabled
end

local function updateCoinReadout()
	if coinCounterLabel and coinCounterLabel.Parent then
		if resetCountdownSeconds > 0 then
			coinCounterLabel.Text = string.format(
				"Coins: %d/%d | Reset: %.0fs",
				collectedCoinsCount,
				fullBagLimit,
				resetCountdownSeconds
			)
		else
			coinCounterLabel.Text = string.format("Coins: %d / %d", collectedCoinsCount, fullBagLimit)
		end
	end
end

local function getCharacterParts()
	local char = localplayer and localplayer.Character
	if not char or not char.Parent then
		return nil, nil, nil
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		hrp = char:FindFirstChildWhichIsA("BasePart")
	end
	if not hrp or not hrp:IsA("BasePart") then
		return char, nil, nil
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	return char, hrp, humanoid
end

local function applyFarmNoclip(enable)
	local char = localplayer and localplayer.Character
	if not char or not char.Parent then
		return
	end
	for _, part in ipairs(char:GetDescendants()) do
		if part and part:IsA("BasePart") then
			if enable then
				if savedPartCollisions[part] == nil then
					savedPartCollisions[part] = part.CanCollide
				end
				safeCall(function()
					part.CanCollide = false
				end)
			else
				local prev = savedPartCollisions[part]
				if prev ~= nil then
					safeCall(function()
						part.CanCollide = prev
					end)
					savedPartCollisions[part] = nil
				end
			end
		end
	end
end

local function cancelActiveTween()
	isMovingToCoin = false
	local _, hrp, humanoid = getCharacterParts()
	if hrp and hrp.Anchored then
		safeCall(function()
			hrp.Anchored = false
		end)
	end
	if humanoid then
		safeCall(function()
			humanoid.PlatformStand = false
		end)
	end
	applyFarmNoclip(false)
end

local function getCoinContainer()
	local ok, res = safeCall(function()
		for _, child in ipairs(Workspace:GetChildren()) do
			if child then
				if child.Name == "CoinContainer" then
					return child
				end
				local cc = child:FindFirstChild("CoinContainer", true)
				if cc then
					return cc
				end
			end
		end
		return Workspace:FindFirstChild("CoinContainer", true)
	end)
	return ok and res or nil
end

local function getMap()
	local cc = getCoinContainer()
	if cc and cc.Parent and cc.Parent:IsA("Model") then
		return cc.Parent
	end
	return nil
end

local function hasItem(player, itemName)
	if not player or type(itemName) ~= "string" then
		return false
	end
	local ok, found = safeCall(function()
		local bp = player:FindFirstChild("Backpack")
		if bp and bp:FindFirstChild(itemName) then
			return true
		end
		local char = player.Character
		if char and char:FindFirstChild(itemName) then
			return true
		end
		return false
	end)
	return ok and found == true
end

local function getPlayerData()
	local ok, data = safeCall(function()
		local remotes = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage
		if not remotes then
			return nil
		end
		local getData = remotes:FindFirstChild("GetPlayerData") or ReplicatedStorage:FindFirstChild("GetPlayerData", true)
		if getData and getData:IsA("RemoteFunction") then
			local invokedOk, res = pcall(function()
				return getData:InvokeServer()
			end)
			if invokedOk and type(res) == "table" then
				return res
			end
		end
		return nil
	end)
	return ok and data or nil
end

local function findMurderer()
	local data = getPlayerData()
	local playersList = Players:GetPlayers()
	for _, plr in ipairs(playersList) do
		if plr then
			if hasItem(plr, "Knife") then
				return plr
			end
			local pData = data and data[plr.Name]
			if type(pData) == "table" and pData.Role == "Murderer" then
				return plr
			end
		end
	end
	return nil
end

local function findSheriff()
	local data = getPlayerData()
	local playersList = Players:GetPlayers()
	for _, plr in ipairs(playersList) do
		if plr then
			if hasItem(plr, "Gun") then
				return plr
			end
			local pData = data and data[plr.Name]
			if type(pData) == "table" and (pData.Role == "Sheriff" or pData.Role == "Hero") then
				return plr
			end
		end
	end
	return nil
end

local function getPlayerRole(plr)
	if not plr then
		return "Innocent"
	end
	if hasItem(plr, "Knife") then
		return "Murderer"
	end
	if hasItem(plr, "Gun") or findSheriff() == plr then
		return "Sheriff"
	end
	local data = getPlayerData()
	local pData = data and data[plr.Name]
	if type(pData) == "table" then
		if pData.Role == "Murderer" then
			return "Murderer"
		elseif pData.Role == "Sheriff" or pData.Role == "Hero" then
			return "Sheriff"
		end
	end
	return "Innocent"
end

-- Role ESP system (Sheriff = Blue, Murderer = Red, Innocent = Green)
local espFolder = nil
local function getESPFolder()
	if espFolder and espFolder.Parent then
		return espFolder
	end
	local okParent, parent = safeCall(function()
		return CoreGui
	end)
	if not okParent or not parent then
		parent = localplayer and localplayer:FindFirstChildOfClass("PlayerGui")
	end
	if not parent then
		return nil
	end
	local existing = parent:FindFirstChild("BoostHubRoleESPFolder")
	if existing then
		espFolder = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "BoostHubRoleESPFolder"
	f.Parent = parent
	espFolder = f
	return f
end

local function clearESP()
	if espFolder then
		safeCall(function()
			espFolder:ClearAllChildren()
		end)
	end
end

local function getRoleStyle(role)
	if role == "Murderer" then
		return Color3.fromRGB(255, 65, 65), "[Murderer]"
	elseif role == "Sheriff" then
		return Color3.fromRGB(70, 155, 255), "[Sheriff]"
	else
		return Color3.fromRGB(75, 220, 120), "[Innocent]"
	end
end

local function updateRoleESP()
	local folder = getESPFolder()
	if not folder then
		return
	end
	if not espEnabled then
		clearESP()
		return
	end

	local activeChars = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr and plr ~= localplayer and plr.Character and plr.Character.Parent then
			local char = plr.Character
			local head = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
			local hum = char:FindFirstChildOfClass("Humanoid")
			if head and head:IsA("BasePart") and hum and hum.Health > 0 then
				activeChars[char] = true
				local role = getPlayerRole(plr)
				local color, tagPrefix = getRoleStyle(role)

				local tagName = "ESP_" .. tostring(plr.UserId)
				local entryFrame = folder:FindFirstChild(tagName)
				if not entryFrame then
					entryFrame = Instance.new("Folder")
					entryFrame.Name = tagName
					entryFrame.Parent = folder
				end

				local highlight = entryFrame:FindFirstChild("RoleHighlight")
				if not highlight then
					highlight = Instance.new("Highlight")
					highlight.Name = "RoleHighlight"
					highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					highlight.FillTransparency = 0.65
					highlight.OutlineTransparency = 0
					highlight.Parent = entryFrame
				end
				highlight.Adornee = char
				highlight.FillColor = color
				highlight.OutlineColor = color

				local billboard = entryFrame:FindFirstChild("RoleBillboard")
				if not billboard then
					billboard = Instance.new("BillboardGui")
					billboard.Name = "RoleBillboard"
					billboard.AlwaysOnTop = true
					billboard.Size = UDim2.new(0, 150, 0, 28)
					billboard.StudsOffset = Vector3.new(0, 2.5, 0)
					billboard.Parent = entryFrame

					local lbl = Instance.new("TextLabel")
					lbl.Name = "Label"
					lbl.Size = UDim2.new(1, 0, 1, 0)
					lbl.BackgroundTransparency = 0.35
					lbl.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
					lbl.Font = Enum.Font.GothamBold
					lbl.TextSize = 11
					lbl.Parent = billboard

					local corner = Instance.new("UICorner")
					corner.CornerRadius = UDim.new(0, 6)
					corner.Parent = lbl
				end

				billboard.Adornee = head
				local lbl = billboard:FindFirstChild("Label")
				if lbl and lbl:IsA("TextLabel") then
					local distText = ""
					local _, myHRP = getCharacterParts()
					if myHRP then
						local d = math.floor((myHRP.Position - head.Position).Magnitude)
						distText = string.format(" [%dm]", d)
					end
					lbl.TextColor3 = color
					lbl.Text = string.format("%s %s%s", tagPrefix, plr.DisplayName, distText)
				end
			end
		end
	end

	for _, child in ipairs(folder:GetChildren()) do
		local hl = child:FindFirstChild("RoleHighlight")
		if hl and hl:IsA("Highlight") and not activeChars[hl.Adornee] then
			child:Destroy()
		end
	end
end

local function isTargetVisibleAndInCamera(targetPlayer)
	if not targetPlayer or not targetPlayer.Parent then
		return false
	end
	local char = targetPlayer.Character
	if not char or not char.Parent then
		return false
	end
	local targetPart = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Head")
	if not targetPart or not targetPart:IsA("BasePart") then
		return false
	end

	local cam = Workspace.CurrentCamera
	local originPos = nil
	if cam then
		local _, onScreen = cam:WorldToViewportPoint(targetPart.Position)
		if not onScreen then
			return false
		end
		originPos = cam.CFrame.Position
	end

	if typeof(originPos) ~= "Vector3" then
		local _, myHRP = getCharacterParts()
		if myHRP then
			originPos = myHRP.Position
		else
			return false
		end
	end

	local direction = targetPart.Position - originPos
	local dist = direction.Magnitude
	if dist <= 0.05 then
		return true
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludeList = {}
	if localplayer and localplayer.Character then
		table.insert(excludeList, localplayer.Character)
	end
	table.insert(excludeList, char)
	if espFolder then
		table.insert(excludeList, espFolder)
	end
	params.FilterDescendantsInstances = excludeList
	params.IgnoreWater = true

	local ok, rayResult = safeCall(function()
		return Workspace:Raycast(originPos, direction, params)
	end)
	if ok and rayResult then
		return false
	end

	return true
end

local function getPingSeconds()
	local ok, ping = safeCall(function()
		return localplayer:GetNetworkPing()
	end)
	if ok and type(ping) == "number" and ping == ping and ping > 0 then
		return math.clamp(ping, 0, 2)
	end
	return 0.08
end

local function getPredictedPosition(targetPlayer, customOffset)
	if not targetPlayer or not targetPlayer.Parent then
		return nil
	end
	local char = targetPlayer.Character
	if not char or not char.Parent then
		return nil
	end

	local root = char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
	if not root or not root:IsA("BasePart") then
		return nil
	end

	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local offset = tonumber(customOffset)
	if offset == nil or offset ~= offset then
		offset = shootOffset
	end

	local pingMult = tonumber(offsetToPingMult)
	if pingMult == nil or pingMult ~= pingMult then
		pingMult = 1.0
	end

	local pingSeconds = getPingSeconds()

	local velocity = Vector3.zero
	safeCall(function()
		local v = root.AssemblyLinearVelocity
		if typeof(v) == "Vector3" then
			velocity = v
		end
	end)

	local moveDir = Vector3.zero
	if humanoid then
		safeCall(function()
			local m = humanoid.MoveDirection
			if typeof(m) == "Vector3" then
				moveDir = m
			end
		end)
	end

	local walkSpeed = 16
	if humanoid and type(humanoid.WalkSpeed) == "number" then
		walkSpeed = humanoid.WalkSpeed
	end

	local rootPos = root.Position
	if typeof(rootPos) ~= "Vector3" then
		return nil
	end

	local leadTime = (offset * 0.04) + (pingSeconds * pingMult)
	return rootPos + (velocity * leadTime) + (moveDir * (walkSpeed * leadTime * 0.5))
end

local function getGunTool()
	local char = localplayer and localplayer.Character
	if char then
		local gun = char:FindFirstChild("Gun")
		if gun and gun:IsA("Tool") then
			return gun
		end
	end
	local bp = localplayer and localplayer:FindFirstChild("Backpack")
	if bp then
		local gun = bp:FindFirstChild("Gun")
		if gun and gun:IsA("Tool") then
			return gun
		end
	end
	return nil
end

local function shootAtMurderer(silentNoTarget, bypassWallCheck)
	local murderer = findMurderer()
	if not murderer or murderer == localplayer then
		if not silentNoTarget then
			notify(SCRIPT_NAME, "No murderer target found.")
		end
		return false
	end

	if wallCheckEnabled and not bypassWallCheck and not isTargetVisibleAndInCamera(murderer) then
		return false
	end

	local predictedPos = getPredictedPosition(murderer, shootOffset)
	if typeof(predictedPos) ~= "Vector3" then
		if not silentNoTarget then
			notify(SCRIPT_NAME, "Could not calculate target position.")
		end
		return false
	end

	local gun = getGunTool()
	if not gun then
		if not silentNoTarget then
			notify(SCRIPT_NAME, "Gun not found in Backpack or Character.")
		end
		return false
	end

	local char, hrp, humanoid = getCharacterParts()
	if not char or not hrp then
		if not silentNoTarget then
			notify(SCRIPT_NAME, "Local character not ready.")
		end
		return false
	end

	local bp = localplayer:FindFirstChild("Backpack")
	if gun.Parent == bp and humanoid then
		safeCall(function()
			humanoid:EquipTool(gun)
		end)
		task.wait(0.05)
	end

	local fired = false
	safeCall(function()
		local knifeLocal = gun:FindFirstChild("KnifeLocal")
		local createBeam = knifeLocal and knifeLocal:FindFirstChild("CreateBeam")
		local remoteFunc = createBeam and createBeam:FindFirstChild("RemoteFunction")
		if remoteFunc and remoteFunc:IsA("RemoteFunction") then
			remoteFunc:InvokeServer(1, predictedPos, "AH2")
			fired = true
		end
	end)

	if not fired then
		safeCall(function()
			local shootRemote = gun:FindFirstChild("Shoot")
			if shootRemote and shootRemote:IsA("RemoteEvent") then
				local originCF = (hrp and hrp.Parent) and hrp.CFrame or CFrame.identity
				local targetCF = CFrame.lookAt(predictedPos, predictedPos + Vector3.new(0, 0, -1))
				shootRemote:FireServer(originCF, targetCF)
				fired = true
			end
		end)
	end

	return fired
end

local function killAllAsMurderer(silent)
	if killAllActive then
		return
	end
	if findMurderer() ~= localplayer then
		if not silent then
			notify(SCRIPT_NAME, "You are not the Murderer.")
		end
		return
	end

	local char, hrp, humanoid = getCharacterParts()
	if not char or not hrp or not humanoid then
		if not silent then
			notify(SCRIPT_NAME, "Character missing.")
		end
		return
	end

	local bp = localplayer:FindFirstChild("Backpack")
	local knife = char:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife"))
	if not knife or not knife:IsA("Tool") then
		if not silent then
			notify(SCRIPT_NAME, "Knife not found.")
		end
		return
	end

	if knife.Parent ~= char then
		safeCall(function()
			humanoid:EquipTool(knife)
		end)
		task.wait(0.05)
	end

	killAllActive = true
	local stabRemote = knife:FindFirstChild("Stab")

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr and plr ~= localplayer and plr.Character then
			local _, currentHRP = getCharacterParts()
			if not currentHRP then
				break
			end
			local targetHRP = plr.Character:FindFirstChild("HumanoidRootPart")
			local targetHum = plr.Character:FindFirstChildOfClass("Humanoid")
			if targetHRP and targetHRP:IsA("BasePart") and targetHum and targetHum.Health > 0 then
				safeCall(function()
					targetHRP.Anchored = true
					targetHRP.CFrame = currentHRP.CFrame + (currentHRP.CFrame.LookVector * 1)
					if stabRemote and stabRemote:IsA("RemoteEvent") then
						stabRemote:FireServer("Slash")
					end
				end)
				task.wait(0.05)
			end
		end
	end

	killAllActive = false
	if not silent then
		notify(SCRIPT_NAME, "Finished Kill All pass.")
	end
end

local function teleportToSpawnLocation()
	local char, hrp = getCharacterParts()
	if not char or not hrp then
		return false
	end

	local spawnCF = nil
	safeCall(function()
		for _, desc in ipairs(Workspace:GetDescendants()) do
			if desc and desc:IsA("SpawnLocation") then
				spawnCF = desc.CFrame * CFrame.new(0, 3, 0)
				break
			end
		end
	end)

	if typeof(spawnCF) == "CFrame" then
		safeCall(function()
			hrp.Anchored = false
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = spawnCF
		end)
		return true
	end
	return false
end

local function getDroppedGun()
	local map = getMap()
	if not map then
		return nil
	end
	return map:FindFirstChild("GunDrop")
end

local function collectDroppedGun(useTouchExploit)
	local gunDrop = getDroppedGun()
	if not gunDrop or not gunDrop.Parent then
		notify(SCRIPT_NAME, "No dropped gun found.")
		return false
	end

	local char, hrp = getCharacterParts()
	if not char or not hrp then
		notify(SCRIPT_NAME, "Character or HumanoidRootPart missing.")
		return false
	end

	local targetCFrame = nil
	if gunDrop:IsA("Model") then
		local ok, piv = safeCall(function()
			return gunDrop:GetPivot()
		end)
		if ok and typeof(piv) == "CFrame" then
			targetCFrame = piv
		end
	elseif gunDrop:IsA("BasePart") then
		targetCFrame = gunDrop.CFrame
	else
		local fallbackPart = gunDrop:FindFirstChildWhichIsA("BasePart", true)
		if fallbackPart then
			targetCFrame = fallbackPart.CFrame
		end
	end

	if typeof(targetCFrame) ~= "CFrame" then
		notify(SCRIPT_NAME, "Could not read dropped gun position.")
		return false
	end

	if useTouchExploit and type(firetouchinterest) == "function" then
		local touchPart = gunDrop:FindFirstChildWhichIsA("BasePart", true) or (gunDrop:IsA("BasePart") and gunDrop or nil)
		if touchPart and touchPart:IsA("BasePart") then
			safeCall(function()
				if gunDrop:IsA("Model") then
					gunDrop:PivotTo(hrp.CFrame)
				elseif gunDrop:IsA("BasePart") then
					gunDrop.CFrame = hrp.CFrame
				end
				firetouchinterest(hrp, touchPart, 0)
				task.wait()
				firetouchinterest(hrp, touchPart, 1)
			end)
		end
	end

	local prevCFrame = hrp.CFrame
	safeCall(function()
		hrp.CFrame = targetCFrame * CFrame.new(0, 1.5, 0)
	end)

	local gotGun = false
	local bp = localplayer:FindFirstChild("Backpack")
	local conn = nil
	if bp then
		conn = bp.ChildAdded:Connect(function(item)
			if item and item.Name == "Gun" then
				gotGun = true
			end
		end)
	end

	local deadline = os.clock() + 1.5
	repeat
		task.wait(0.05)
	until gotGun or not gunDrop or not gunDrop.Parent or os.clock() >= deadline

	if conn then
		safeCall(function()
			conn:Disconnect()
		end)
	end

	local _, restoredHRP = getCharacterParts()
	if restoredHRP then
		safeCall(function()
			restoredHRP.CFrame = prevCFrame
		end)
	end

	if gotGun then
		notify(SCRIPT_NAME, "Picked up dropped gun!")
		return true
	else
		notify(SCRIPT_NAME, "Moved to gun; equip/touch if pickup was delayed.")
		return false
	end
end

local function getExactCFrame(obj)
	if not obj or not obj.Parent then
		return nil
	end
	if obj:IsA("BasePart") then
		local cf = obj.CFrame
		return typeof(cf) == "CFrame" and cf or nil
	end
	if obj:IsA("Model") then
		local ok, piv = safeCall(function()
			return obj:GetPivot()
		end)
		if ok and typeof(piv) == "CFrame" then
			return piv
		end
	end
	local part = obj:FindFirstChildWhichIsA("BasePart", true)
	if part and part:IsA("BasePart") then
		return part.CFrame
	end
	return nil
end

local function isCoinTargetCollected(obj)
	if not obj or not obj.Parent then
		return true
	end
	if skippedCoins[obj] then
		return true
	end
	local okAttr, collected = safeCall(function()
		return obj:GetAttribute("Collected")
	end)
	if okAttr and collected == true then
		return true
	end
	if obj:IsA("BasePart") then
		if type(obj.Transparency) == "number" and obj.Transparency >= 0.98 then
			return true
		end
	end
	return false
end

local function isValidCoinTarget(obj)
	local container = getCoinContainer()
	if not container or not obj or not obj.Parent then
		return false
	end
	if not obj:IsDescendantOf(container) then
		return false
	end
	if isCoinTargetCollected(obj) then
		return false
	end
	return typeof(getExactCFrame(obj)) == "CFrame"
end

-- Finds nearest child inside CoinContainer (Coin_Server, CoinVisual, or any child)
local function getNearestCoinTarget(hrp)
	if not hrp or not hrp.Parent then
		return nil, nil, math.huge
	end
	local hrpPos = hrp.Position
	if typeof(hrpPos) ~= "Vector3" then
		return nil, nil, math.huge
	end

	local container = getCoinContainer()
	if not container then
		return nil, nil, math.huge
	end

	local nearestObj = nil
	local nearestCF = nil
	local shortestDist = math.huge

	local ok, items = safeCall(function()
		return container:GetDescendants()
	end)
	if not ok or type(items) ~= "table" then
		return nil, nil, math.huge
	end

	for _, desc in ipairs(items) do
		if desc and isValidCoinTarget(desc) then
			local cf = getExactCFrame(desc)
			if typeof(cf) == "CFrame" then
				local dist = (hrpPos - cf.Position).Magnitude
				if dist < shortestDist then
					shortestDist = dist
					nearestObj = desc
					nearestCF = cf
				end
			end
		end
	end

	return nearestObj, nearestCF, shortestDist
end

local function resetCharacterForFullBag()
	cancelActiveTween()
	collectedCoinsCount = 0
	resetCountdownSeconds = 0
	updateCoinReadout()
	local char, _, hum = getCharacterParts()
	if hum then
		safeCall(function()
			hum.Health = 0
		end)
		safeCall(function()
			hum:ChangeState(Enum.HumanoidStateType.Dead)
		end)
	end
	if char then
		safeCall(function()
			char:BreakJoints()
		end)
	end
end

local function handleFullBag()
	if fullBagActionRunning then
		return
	end
	fullBagActionRunning = true

	task.spawn(function()
		notify(SCRIPT_NAME, "Bag full (" .. tostring(fullBagLimit) .. ")! Resetting in 1.5m...")
		for remaining = FULL_BAG_RESET_DELAY, 1, -1 do
			resetCountdownSeconds = remaining
			updateCoinReadout()
			task.wait(1)
		end
		resetCountdownSeconds = 0
		updateCoinReadout()

		if xpFarmEnabled then
			local role = getPlayerRole(localplayer)
			if role == "Sheriff" then
				notify(SCRIPT_NAME, "1.5m done (Sheriff) - Auto shooting murderer!")
				shootAtMurderer(true, true)
				collectedCoinsCount = 0
				updateCoinReadout()
			elseif role == "Murderer" then
				notify(SCRIPT_NAME, "1.5m done (Murderer) - Auto killing all!")
				killAllAsMurderer(true)
				collectedCoinsCount = 0
				updateCoinReadout()
			else
				notify(SCRIPT_NAME, "1.5m done (Innocent) - TP to SpawnLocation!")
				teleportToSpawnLocation()
				collectedCoinsCount = 0
				updateCoinReadout()
			end
		elseif resetAtFullBag then
			resetCharacterForFullBag()
		end

		fullBagActionRunning = false
	end)
end

local function isCoinCollectedByLocalPlayer(coinObj)
	if targetedCoins[coinObj] then
		return true
	end
	if recentlyTouchedCoins[coinObj] and (os.clock() - recentlyTouchedCoins[coinObj]) <= 1.2 then
		return true
	end

	local _, hrp = getCharacterParts()
	local coinCF = getExactCFrame(coinObj)
	if hrp and typeof(coinCF) == "CFrame" then
		local dist = (hrp.Position - coinCF.Position).Magnitude
		if dist <= 6.5 then
			return true
		end
	end

	return false
end

-- Counts coins ONLY when collected by the local player (farm or manual walk/tap)
local function recordCollectedCoin(coinObj)
	if not coinObj or countedCoins[coinObj] then
		return
	end
	if not isCoinCollectedByLocalPlayer(coinObj) then
		return
	end

	countedCoins[coinObj] = true
	if coinObj.Parent then
		for _, sib in ipairs(coinObj.Parent:GetChildren()) do
			if sib == coinObj or sib.Name == "CoinVisual" or sib.Name == "Coin_Server" then
				countedCoins[sib] = true
			end
		end
	end

	collectedCoinsCount += 1
	updateCoinReadout()
	if collectedCoinsCount >= fullBagLimit and (xpFarmEnabled or resetAtFullBag) then
		handleFullBag()
	end
end

local function hookCoinPickup(coinObj)
	if not coinObj or hookedCoins[coinObj] then
		return
	end
	hookedCoins[coinObj] = true

	safeCall(function()
		coinObj.AncestryChanged:Connect(function(_, parent)
			if not parent then
				recordCollectedCoin(coinObj)
			end
		end)
	end)

	safeCall(function()
		coinObj.AttributeChanged:Connect(function(attrName)
			if attrName == "Collected" then
				local okAttr, collected = safeCall(function()
					return coinObj:GetAttribute("Collected")
				end)
				if okAttr and collected == true then
					recordCollectedCoin(coinObj)
				end
			end
		end)
	end)

	if coinObj:IsA("BasePart") then
		safeCall(function()
			coinObj:GetPropertyChangedSignal("Transparency"):Connect(function()
				if type(coinObj.Transparency) == "number" and coinObj.Transparency >= 0.98 then
					recordCollectedCoin(coinObj)
				end
			end)
			coinObj.Touched:Connect(function(hit)
				local char = localplayer and localplayer.Character
				if char and hit and hit:IsDescendantOf(char) then
					recentlyTouchedCoins[coinObj] = os.clock()
					task.delay(0.12, function()
						if not coinObj or not coinObj.Parent or (coinObj:IsA("BasePart") and coinObj.Transparency >= 0.98) then
							recordCollectedCoin(coinObj)
						end
					end)
				end
			end)
		end)
	end
end

local function hookAllCoinsInContainer(container)
	if not container then
		return
	end
	safeCall(function()
		for _, desc in ipairs(container:GetDescendants()) do
			if desc and (desc.Name == "Coin_Server" or desc.Name == "CoinVisual" or desc.Parent == container) then
				hookCoinPickup(desc)
			end
		end
		container.DescendantAdded:Connect(function(desc)
			if desc and (desc.Name == "Coin_Server" or desc.Name == "CoinVisual" or desc.Parent == container) then
				hookCoinPickup(desc)
			end
		end)
	end)
end

safeCall(function()
	Workspace.DescendantAdded:Connect(function(ch)
		if not ch then
			return
		end
		if ch.Name == "GunDrop" and autoGetDroppedGun then
			task.spawn(function()
				task.wait(0.2)
				collectDroppedGun(gunDropTakeExp)
			end)
		elseif ch.Name == "CoinContainer" then
			hookAllCoinsInContainer(ch)
		elseif ch.Name == "Coin_Server" or ch.Name == "CoinVisual" then
			hookCoinPickup(ch)
		end
	end)
end)

safeCall(function()
	local cc = getCoinContainer()
	if cc then
		hookAllCoinsInContainer(cc)
	end
end)

safeCall(function()
	localplayer.CharacterAdded:Connect(function()
		collectedCoinsCount = 0
		resetCountdownSeconds = 0
		table.clear(skippedCoins)
		updateCoinReadout()
		cancelActiveTween()
	end)
end)

-- Noclip loop while auto farm or XP farm is enabled
safeCall(function()
	RunService.Stepped:Connect(function()
		if isFarmActive() and noclipDuringFarm then
			applyFarmNoclip(true)
		end
	end)
end)

-- Smooth constant-speed movement to CoinContainer child on Heartbeat
local function tweenToCoinTarget(hrp, humanoid, targetObj)
	if not hrp or not hrp.Parent or not humanoid or not targetObj then
		return
	end
	if not isValidCoinTarget(targetObj) then
		return
	end

	local targetCF = getExactCFrame(targetObj)
	if typeof(targetCF) ~= "CFrame" then
		skippedCoins[targetObj] = true
		return
	end

	targetedCoins[targetObj] = true

	if noclipDuringFarm then
		applyFarmNoclip(true)
	end

	isMovingToCoin = true
	safeCall(function()
		hrp.Anchored = false
		humanoid.PlatformStand = true
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
	end)

	local maxTravelTime = 8.0
	local elapsed = 0
	local reachedTarget = false

	while elapsed < maxTravelTime do
		if not isFarmActive() or not isMovingToCoin or not isValidCoinTarget(targetObj) or not hrp or not hrp.Parent then
			break
		end

		local liveCF = getExactCFrame(targetObj)
		if typeof(liveCF) == "CFrame" then
			targetCF = liveCF
		end

		local dt = RunService.Heartbeat:Wait()
		local stepDt = (type(dt) == "number" and dt > 0) and math.min(dt, 0.1) or 0.016
		elapsed += stepDt

		local curPos = hrp.Position
		if typeof(curPos) ~= "Vector3" then
			break
		end

		local goalPos = targetCF.Position
		local delta = goalPos - curPos
		local dist = delta.Magnitude

		if dist <= 1.35 then
			reachedTarget = true
			safeCall(function()
				hrp.CFrame = CFrame.new(goalPos)
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
			end)
			break
		end

		local speed = math.clamp(tonumber(farmTweenSpeed) or 22, 16, 25)
		local moveDist = math.min(dist, speed * stepDt)
		local nextPos = curPos + (delta.Unit * moveDist)

		safeCall(function()
			if noclipDuringFarm then
				applyFarmNoclip(true)
			end
			humanoid.PlatformStand = true
			hrp.Anchored = false
			hrp.CFrame = CFrame.new(nextPos)
			hrp.AssemblyLinearVelocity = delta.Unit * speed
			hrp.AssemblyAngularVelocity = Vector3.zero
		end)
	end

	isMovingToCoin = false
	safeCall(function()
		if hrp and hrp.Parent then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end
		if humanoid and humanoid.Parent and not isFarmActive() then
			humanoid.PlatformStand = false
		end
	end)

	task.wait(0.06)
	if not isValidCoinTarget(targetObj) then
		recordCollectedCoin(targetObj)
	elseif reachedTarget then
		task.wait(0.1)
		if not isValidCoinTarget(targetObj) then
			recordCollectedCoin(targetObj)
		else
			skippedCoins[targetObj] = true
		end
	end
end

task.spawn(function()
	while true do
		if autoShootMurderer then
			safeCall(shootAtMurderer, true, false)
		end
		task.wait(0.15)
	end
end)

task.spawn(function()
	while true do
		if autoKillEveryone then
			safeCall(killAllAsMurderer, true)
			task.wait(0.35)
		else
			task.wait(0.25)
		end
	end
end)

task.spawn(function()
	while true do
		if espEnabled then
			safeCall(updateRoleESP)
			task.wait(0.2)
		else
			clearESP()
			task.wait(0.35)
		end
	end
end)

task.spawn(function()
	local noCoinWarned = false
	while true do
		if isFarmActive() then
			local cc = getCoinContainer()
			if cc then
				hookAllCoinsInContainer(cc)
			end
			local _, hrp, humanoid = getCharacterParts()
			if hrp and humanoid and type(humanoid.Health) == "number" and humanoid.Health > 0 then
				local targetObj = getNearestCoinTarget(hrp)
				if targetObj then
					noCoinWarned = false
					tweenToCoinTarget(hrp, humanoid, targetObj)
				else
					if not noCoinWarned then
						noCoinWarned = true
						notify(SCRIPT_NAME, "No Coins Were Found In Coin container")
					end
					task.wait(0.25)
				end
			else
				task.wait(0.3)
			end
		else
			noCoinWarned = false
			cancelActiveTween()
			task.wait(0.2)
		end
		task.wait(0.02)
	end
end)

local module = {
	{
		Type = "Toggle",
		Args = {
			"Auto Farm",
			function(_, state)
				tweenAutoFarm = state == true
				if not isFarmActive() then
					cancelActiveTween()
				elseif noclipDuringFarm then
					applyFarmNoclip(true)
				end
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"XP Farm",
			function(_, state)
				xpFarmEnabled = state == true
				if not isFarmActive() then
					cancelActiveTween()
				elseif noclipDuringFarm then
					applyFarmNoclip(true)
				end
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Noclip Auto Farm",
			function(_, state)
				noclipDuringFarm = state == true
				if isFarmActive() then
					applyFarmNoclip(noclipDuringFarm)
				elseif not noclipDuringFarm then
					applyFarmNoclip(false)
				end
			end,
		},
	},
	{
		Type = "Slider",
		Args = {
			"Tween Speed",
			16,
			25,
			farmTweenSpeed,
			1,
			function(_, value)
				local num = tonumber(value)
				if num ~= nil and num == num then
					farmTweenSpeed = math.clamp(num, 16, 25)
				end
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Reset At Full Bag",
			function(_, state)
				resetAtFullBag = state == true
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Role ESP",
			function(_, state)
				espEnabled = state == true
				if not espEnabled then
					clearESP()
				else
					safeCall(updateRoleESP)
				end
			end,
		},
	},
	{
		Type = "Button",
		Args = {
			"TP to Dropped Gun",
			function()
				collectDroppedGun(gunDropTakeExp)
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Auto Grab Gun",
			function(_, state)
				autoGetDroppedGun = state == true
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Exp Gun Grab",
			function(_, state)
				gunDropTakeExp = state == true
			end,
		},
	},
	{
		Type = "Button",
		Args = {
			"Shoot Murderer",
			function()
				shootAtMurderer(false, false)
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Auto Shoot",
			function(_, state)
				autoShootMurderer = state == true
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Wall Check",
			function(_, state)
				wallCheckEnabled = state == true
			end,
		},
	},
	{
		Type = "Slider",
		Args = {
			"Aim Offset",
			0,
			10,
			shootOffset,
			0.1,
			function(_, value)
				local num = tonumber(value)
				if num ~= nil and num == num then
					shootOffset = num
				end
			end,
		},
	},
	{
		Type = "Button",
		Args = {
			"Kill Everyone",
			function()
				killAllAsMurderer(false)
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Auto Kill Everyone",
			function(_, state)
				autoKillEveryone = state == true
			end,
		},
	},
	{
		Type = "Button",
		Args = {
			"Join Discord Server",
			function()
				if type(openDiscordPopupFn) == "function" then
					openDiscordPopupFn()
				end
			end,
		},
	},
}

local function animateButtonPress(btn, baseColor, pressColor)
	if not btn or not btn.Parent then
		return
	end
	safeCall(function()
		TweenService:Create(
			btn,
			TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundColor3 = pressColor or Color3.fromRGB(48, 56, 78) }
		):Play()
	end)
	task.delay(0.11, function()
		if btn and btn.Parent then
			safeCall(function()
				TweenService:Create(
					btn,
					TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ BackgroundColor3 = baseColor }
				):Play()
			end)
		end
	end)
end

local function createStandaloneUI()
	local okParent, targetParent = safeCall(function()
		return CoreGui
	end)
	if not okParent or not targetParent then
		targetParent = localplayer:FindFirstChildOfClass("PlayerGui")
	end
	if not targetParent then
		return
	end

	local existing = targetParent:FindFirstChild("BoostHubPanel")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "BoostHubPanel"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = targetParent

	-- Discord pop-out modal
	local discordBackdrop = Instance.new("Frame")
	discordBackdrop.Name = "DiscordPopup"
	discordBackdrop.Size = UDim2.new(0, 236, 0, 124)
	discordBackdrop.Position = UDim2.new(0.5, -118, 0.5, -62)
	discordBackdrop.BackgroundColor3 = Color3.fromRGB(11, 13, 19)
	discordBackdrop.BackgroundTransparency = 1
	discordBackdrop.ClipsDescendants = true
	discordBackdrop.BorderSizePixel = 0
	discordBackdrop.Visible = false
	discordBackdrop.ZIndex = 20
	discordBackdrop.Parent = gui

	local dcCorner = Instance.new("UICorner")
	dcCorner.CornerRadius = UDim.new(0, 9)
	dcCorner.Parent = discordBackdrop

	local dcStroke = Instance.new("UIStroke")
	dcStroke.Color = Color3.fromRGB(56, 68, 102)
	dcStroke.Thickness = 1
	dcStroke.Parent = discordBackdrop

	local dcTitle = Instance.new("TextLabel")
	dcTitle.Size = UDim2.new(1, -36, 0, 26)
	dcTitle.Position = UDim2.new(0, 10, 0, 4)
	dcTitle.BackgroundTransparency = 1
	dcTitle.Text = "Join Our Discord Server"
	dcTitle.TextColor3 = Color3.fromRGB(238, 243, 255)
	dcTitle.TextXAlignment = Enum.TextXAlignment.Left
	dcTitle.Font = Enum.Font.GothamBold
	dcTitle.TextSize = 12
	dcTitle.ZIndex = 21
	dcTitle.Parent = discordBackdrop

	local dcClose = Instance.new("TextButton")
	dcClose.Size = UDim2.new(0, 20, 0, 20)
	dcClose.Position = UDim2.new(1, -26, 0, 7)
	dcClose.BackgroundColor3 = Color3.fromRGB(92, 26, 34)
	dcClose.Text = "X"
	dcClose.TextColor3 = Color3.fromRGB(245, 248, 255)
	dcClose.Font = Enum.Font.GothamBold
	dcClose.TextSize = 10
	dcClose.ZIndex = 21
	dcClose.Parent = discordBackdrop

	local dcCloseCorner = Instance.new("UICorner")
	dcCloseCorner.CornerRadius = UDim.new(0, 5)
	dcCloseCorner.Parent = dcClose

	local dcBox = Instance.new("TextBox")
	dcBox.Size = UDim2.new(1, -20, 0, 28)
	dcBox.Position = UDim2.new(0, 10, 0, 36)
	dcBox.BackgroundColor3 = Color3.fromRGB(18, 21, 30)
	dcBox.TextColor3 = Color3.fromRGB(142, 182, 255)
	dcBox.Text = DISCORD_LINK
	dcBox.ClearTextOnFocus = false
	dcBox.TextEditable = false
	dcBox.Font = Enum.Font.GothamMedium
	dcBox.TextSize = 11
	dcBox.ZIndex = 21
	dcBox.Parent = discordBackdrop

	local dcBoxCorner = Instance.new("UICorner")
	dcBoxCorner.CornerRadius = UDim.new(0, 6)
	dcBoxCorner.Parent = dcBox

	local dcCopyBtn = Instance.new("TextButton")
	dcCopyBtn.Size = UDim2.new(1, -20, 0, 30)
	dcCopyBtn.Position = UDim2.new(0, 10, 0, 76)
	dcCopyBtn.BackgroundColor3 = Color3.fromRGB(48, 76, 148)
	dcCopyBtn.TextColor3 = Color3.fromRGB(245, 248, 255)
	dcCopyBtn.Text = "Copy Discord Link"
	dcCopyBtn.Font = Enum.Font.GothamBold
	dcCopyBtn.TextSize = 11
	dcCopyBtn.ZIndex = 21
	dcCopyBtn.Parent = discordBackdrop

	local dcCopyCorner = Instance.new("UICorner")
	dcCopyCorner.CornerRadius = UDim.new(0, 6)
	dcCopyCorner.Parent = dcCopyBtn

	openDiscordPopupFn = function()
		discordBackdrop.Visible = true
		discordBackdrop.Size = UDim2.new(0, 236, 0, 60)
		discordBackdrop.BackgroundTransparency = 1
		safeCall(function()
			TweenService:Create(
				discordBackdrop,
				TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Size = UDim2.new(0, 236, 0, 124), BackgroundTransparency = 0 }
			):Play()
		end)
	end

	dcClose.MouseButton1Click:Connect(function()
		animateButtonPress(dcClose, Color3.fromRGB(92, 26, 34), Color3.fromRGB(134, 38, 48))
		safeCall(function()
			local t = TweenService:Create(
				discordBackdrop,
				TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Size = UDim2.new(0, 236, 0, 40), BackgroundTransparency = 1 }
			)
			t:Play()
			t.Completed:Wait()
		end)
		discordBackdrop.Visible = false
	end)

	dcCopyBtn.MouseButton1Click:Connect(function()
		animateButtonPress(dcCopyBtn, Color3.fromRGB(48, 76, 148), Color3.fromRGB(70, 106, 198))
		local copied = false
		if type(setclipboard) == "function" then
			local ok = pcall(setclipboard, DISCORD_LINK)
			copied = ok == true
		elseif type(toclipboard) == "function" then
			local ok = pcall(toclipboard, DISCORD_LINK)
			copied = ok == true
		end
		if copied then
			notify(SCRIPT_NAME, "Copied Discord invite link!")
		else
			notify(SCRIPT_NAME, "Link: " .. DISCORD_LINK)
		end
	end)

	local toggleOpenBtn = Instance.new("TextButton")
	toggleOpenBtn.Name = "ToggleOpenButton"
	toggleOpenBtn.Size = UDim2.new(0, 88, 0, 34)
	toggleOpenBtn.Position = UDim2.new(0, 10, 0, 10)
	toggleOpenBtn.BackgroundColor3 = Color3.fromRGB(16, 18, 25)
	toggleOpenBtn.TextColor3 = Color3.fromRGB(232, 238, 248)
	toggleOpenBtn.Font = Enum.Font.GothamBold
	toggleOpenBtn.TextSize = 12
	toggleOpenBtn.Text = SCRIPT_NAME
	toggleOpenBtn.Parent = gui

	local toggleOpenCorner = Instance.new("UICorner")
	toggleOpenCorner.CornerRadius = UDim.new(0, 8)
	toggleOpenCorner.Parent = toggleOpenBtn

	local toggleOpenStroke = Instance.new("UIStroke")
	toggleOpenStroke.Color = Color3.fromRGB(44, 50, 68)
	toggleOpenStroke.Thickness = 1
	toggleOpenStroke.Parent = toggleOpenBtn

	local openPos = UDim2.new(0, 10, 0, 50)
	local hiddenPos = UDim2.new(0, 10, 0, 26)
	local fullSize = UDim2.new(0, 244, 0, 336)
	local minSize = UDim2.new(0, 244, 0, 32)
	local panelVisible = true
	local minimized = false
	local panelAnimToken = 0

	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.Size = UDim2.new(0, 244, 0, 20)
	mainFrame.Position = hiddenPos
	mainFrame.BackgroundColor3 = Color3.fromRGB(10, 12, 17)
	mainFrame.BackgroundTransparency = 1
	mainFrame.ClipsDescendants = true
	mainFrame.BorderSizePixel = 0
	mainFrame.Active = true
	mainFrame.Draggable = true
	mainFrame.Visible = true
	mainFrame.Parent = gui

	local function setPanelOpen(openState)
		panelAnimToken += 1
		local token = panelAnimToken
		panelVisible = openState

		if openState then
			mainFrame.Visible = true
			local targetSize = minimized and minSize or fullSize
			safeCall(function()
				TweenService:Create(
					mainFrame,
					TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Size = targetSize, Position = openPos, BackgroundTransparency = 0 }
				):Play()
			end)
		else
			safeCall(function()
				local closeTween = TweenService:Create(
					mainFrame,
					TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{ Size = UDim2.new(0, 244, 0, 16), Position = hiddenPos, BackgroundTransparency = 1 }
				)
				closeTween:Play()
				closeTween.Completed:Connect(function()
					if panelAnimToken == token and not panelVisible then
						mainFrame.Visible = false
					end
				end)
			end)
		end
	end

	toggleOpenBtn.MouseButton1Click:Connect(function()
		animateButtonPress(toggleOpenBtn, Color3.fromRGB(16, 18, 25), Color3.fromRGB(36, 42, 60))
		setPanelOpen(not panelVisible)
	end)

	local mainCorner = Instance.new("UICorner")
	mainCorner.CornerRadius = UDim.new(0, 10)
	mainCorner.Parent = mainFrame

	local mainStroke = Instance.new("UIStroke")
	mainStroke.Color = Color3.fromRGB(32, 37, 50)
	mainStroke.Thickness = 1
	mainStroke.Parent = mainFrame

	local titleBar = Instance.new("Frame")
	titleBar.Size = UDim2.new(1, 0, 0, 32)
	titleBar.BackgroundColor3 = Color3.fromRGB(15, 17, 24)
	titleBar.BorderSizePixel = 0
	titleBar.Parent = mainFrame

	local titleCorner = Instance.new("UICorner")
	titleCorner.CornerRadius = UDim.new(0, 10)
	titleCorner.Parent = titleBar

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -60, 1, 0)
	titleLabel.Position = UDim2.new(0, 10, 0, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = SCRIPT_NAME
	titleLabel.TextColor3 = Color3.fromRGB(235, 240, 250)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 12
	titleLabel.Parent = titleBar

	local minBtn = Instance.new("TextButton")
	minBtn.Size = UDim2.new(0, 22, 0, 22)
	minBtn.Position = UDim2.new(1, -50, 0, 5)
	minBtn.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
	minBtn.Text = "-"
	minBtn.TextColor3 = Color3.fromRGB(215, 222, 236)
	minBtn.Font = Enum.Font.GothamBold
	minBtn.TextSize = 13
	minBtn.Parent = titleBar

	local minCorner = Instance.new("UICorner")
	minCorner.CornerRadius = UDim.new(0, 6)
	minCorner.Parent = minBtn

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.new(0, 22, 0, 22)
	closeBtn.Position = UDim2.new(1, -25, 0, 5)
	closeBtn.BackgroundColor3 = Color3.fromRGB(92, 26, 34)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.fromRGB(245, 248, 255)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 11
	closeBtn.Parent = titleBar

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = closeBtn

	local counterBar = Instance.new("Frame")
	counterBar.Size = UDim2.new(1, -12, 0, 24)
	counterBar.Position = UDim2.new(0, 6, 0, 36)
	counterBar.BackgroundColor3 = Color3.fromRGB(16, 19, 27)
	counterBar.BorderSizePixel = 0
	counterBar.Parent = mainFrame

	local counterCorner = Instance.new("UICorner")
	counterCorner.CornerRadius = UDim.new(0, 6)
	counterCorner.Parent = counterBar

	coinCounterLabel = Instance.new("TextLabel")
	coinCounterLabel.Size = UDim2.new(1, -10, 1, 0)
	coinCounterLabel.Position = UDim2.new(0, 6, 0, 0)
	coinCounterLabel.BackgroundTransparency = 1
	coinCounterLabel.TextColor3 = Color3.fromRGB(245, 198, 72)
	coinCounterLabel.TextXAlignment = Enum.TextXAlignment.Left
	coinCounterLabel.Font = Enum.Font.GothamBold
	coinCounterLabel.TextSize = 11
	coinCounterLabel.Parent = counterBar
	updateCoinReadout()

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -12, 1, -66)
	scroll.Position = UDim2.new(0, 6, 0, 64)
	scroll.BackgroundTransparency = 1
	scroll.ScrollBarThickness = 4
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = mainFrame

	minBtn.MouseButton1Click:Connect(function()
		animateButtonPress(minBtn, Color3.fromRGB(24, 28, 38), Color3.fromRGB(44, 50, 68))
		minimized = not minimized
		scroll.Visible = not minimized
		counterBar.Visible = not minimized
		minBtn.Text = minimized and "+" or "-"
		safeCall(function()
			TweenService:Create(
				mainFrame,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = minimized and minSize or fullSize }
			):Play()
		end)
	end)

	closeBtn.MouseButton1Click:Connect(function()
		animateButtonPress(closeBtn, Color3.fromRGB(92, 26, 34), Color3.fromRGB(134, 38, 48))
		setPanelOpen(false)
	end)

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	for idx, entry in ipairs(module) do
		if type(entry) == "table" and type(entry.Args) == "table" then
			local kind = entry.Type
			local args = entry.Args

			if kind == "Button" and type(args[1]) == "string" and type(args[2]) == "function" then
				local baseColor = Color3.fromRGB(24, 29, 42)
				local btn = Instance.new("TextButton")
				btn.LayoutOrder = idx
				btn.Size = UDim2.new(1, -4, 0, 34)
				btn.BackgroundColor3 = baseColor
				btn.TextColor3 = Color3.fromRGB(234, 240, 250)
				btn.Font = Enum.Font.GothamMedium
				btn.TextSize = 11
				btn.Text = args[1]
				btn.Parent = scroll

				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(0, 7)
				c.Parent = btn

				btn.MouseButton1Click:Connect(function()
					animateButtonPress(btn, baseColor, Color3.fromRGB(46, 56, 82))
					safeCall(args[2])
				end)

			elseif kind == "Toggle" and type(args[1]) == "string" and type(args[2]) == "function" then
				local initialState = false
				if args[1] == "Noclip Auto Farm" then
					initialState = noclipDuringFarm
				elseif args[1] == "Wall Check" then
					initialState = wallCheckEnabled
				end
				local state = initialState
				local onColor = Color3.fromRGB(22, 68, 48)
				local offColor = Color3.fromRGB(17, 20, 28)
				local btn = Instance.new("TextButton")
				btn.LayoutOrder = idx
				btn.Size = UDim2.new(1, -4, 0, 34)
				btn.BackgroundColor3 = state and onColor or offColor
				btn.TextColor3 = Color3.fromRGB(220, 228, 240)
				btn.Font = Enum.Font.GothamMedium
				btn.TextSize = 11
				btn.Text = (state and "[ON] " or "[OFF] ") .. args[1]
				btn.Parent = scroll

				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(0, 7)
				c.Parent = btn

				btn.MouseButton1Click:Connect(function()
					state = not state
					btn.Text = (state and "[ON] " or "[OFF] ") .. args[1]
					local targetColor = state and onColor or offColor
					safeCall(function()
						TweenService:Create(
							btn,
							TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
							{ BackgroundColor3 = targetColor }
						):Play()
					end)
					safeCall(args[2], nil, state)
				end)

			elseif kind == "Slider" and type(args[1]) == "string" and type(args[6]) == "function" then
				local minVal = tonumber(args[2]) or 0
				local maxVal = tonumber(args[3]) or 10
				local curVal = tonumber(args[4]) or 2.8
				local stepVal = tonumber(args[5]) or 0.1
				if stepVal <= 0 then
					stepVal = 0.1
				end

				local isInteger = (stepVal >= 1 and math.floor(stepVal) == stepVal and math.floor(minVal) == minVal and math.floor(maxVal) == maxVal)
				local function formatSliderText(val)
					if isInteger then
						return string.format("%s: %d", args[1], math.floor(val + 0.5))
					end
					return string.format("%s: %.1f", args[1], val)
				end

				local holder = Instance.new("Frame")
				holder.LayoutOrder = idx
				holder.Size = UDim2.new(1, -4, 0, 44)
				holder.BackgroundColor3 = Color3.fromRGB(17, 20, 28)
				holder.Parent = scroll

				local hc = Instance.new("UICorner")
				hc.CornerRadius = UDim.new(0, 7)
				hc.Parent = holder

				local label = Instance.new("TextLabel")
				label.Size = UDim2.new(1, -10, 0, 18)
				label.Position = UDim2.new(0, 6, 0, 2)
				label.BackgroundTransparency = 1
				label.TextColor3 = Color3.fromRGB(220, 226, 238)
				label.TextXAlignment = Enum.TextXAlignment.Left
				label.Font = Enum.Font.GothamMedium
				label.TextSize = 11
				label.Text = formatSliderText(curVal)
				label.Parent = holder

				local track = Instance.new("TextButton")
				track.Size = UDim2.new(1, -14, 0, 16)
				track.Position = UDim2.new(0, 7, 0, 22)
				track.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
				track.Text = ""
				track.AutoButtonColor = false
				track.Parent = holder

				local tc = Instance.new("UICorner")
				tc.CornerRadius = UDim.new(0, 6)
				tc.Parent = track

				local fill = Instance.new("Frame")
				local initAlpha = math.clamp((curVal - minVal) / math.max(maxVal - minVal, 0.0001), 0, 1)
				fill.Size = UDim2.new(initAlpha, 0, 1, 0)
				fill.BackgroundColor3 = Color3.fromRGB(64, 122, 224)
				fill.BorderSizePixel = 0
				fill.Parent = track

				local fc = Instance.new("UICorner")
				fc.CornerRadius = UDim.new(0, 6)
				fc.Parent = fill

				local dragging = false
				local function updateFromInput(inputX)
					local absPos = track.AbsolutePosition.X
					local absSize = math.max(track.AbsoluteSize.X, 1)
					local alpha = math.clamp((inputX - absPos) / absSize, 0, 1)
					local raw = minVal + (maxVal - minVal) * alpha
					local snapped = math.floor((raw / stepVal) + 0.5) * stepVal
					snapped = math.clamp(snapped, minVal, maxVal)
					curVal = snapped
					local newAlpha = math.clamp((curVal - minVal) / math.max(maxVal - minVal, 0.0001), 0, 1)
					safeCall(function()
						TweenService:Create(
							fill,
							TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
							{ Size = UDim2.new(newAlpha, 0, 1, 0) }
						):Play()
					end)
					label.Text = formatSliderText(curVal)
					safeCall(args[6], nil, curVal)
				end

				track.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
						dragging = true
						updateFromInput(input.Position.X)
					end
				end)

				UserInputService.InputChanged:Connect(function(input)
					if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
						updateFromInput(input.Position.X)
					end
				end)

				UserInputService.InputEnded:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
						dragging = false
					end
				end)
			end
		end
	end

	setPanelOpen(true)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.RightShift then
			setPanelOpen(not panelVisible)
		end
	end)
end

createStandaloneUI()

return {
	Name = SCRIPT_NAME,
	Discord = DISCORD_LINK,
	Module = module,
	GetMap = getMap,
	FindMurderer = findMurderer,
	FindSheriff = findSheriff,
	GetPredictedPosition = getPredictedPosition,
	ShootMurderer = shootAtMurderer,
	KillAll = killAllAsMurderer,
	CollectDroppedGun = collectDroppedGun,
	GetNearestCoinTarget = getNearestCoinTarget,
	ResetAtFullBag = resetCharacterForFullBag,
}
