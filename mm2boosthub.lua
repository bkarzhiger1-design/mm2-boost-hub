local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")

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
	local header = tostring(title or "MM2 Utility")
	local dur = tonumber(duration) or 3.5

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

		local toastGui = parentGui:FindFirstChild("MM2StandaloneToastGui")
		if not toastGui then
			toastGui = Instance.new("ScreenGui")
			toastGui.Name = "MM2StandaloneToastGui"
			toastGui.ResetOnSpawn = false
			toastGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			toastGui.Parent = parentGui
		end

		local toast = Instance.new("TextLabel")
		toast.Size = UDim2.new(0, 310, 0, 44)
		toast.Position = UDim2.new(1, -324, 1, -64)
		toast.BackgroundColor3 = Color3.fromRGB(24, 26, 33)
		toast.TextColor3 = Color3.fromRGB(240, 244, 248)
		toast.TextSize = 13
		toast.Font = Enum.Font.GothamMedium
		toast.TextWrapped = true
		toast.Text = " [" .. header .. "] " .. text
		toast.BorderSizePixel = 0
		toast.Parent = toastGui

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = toast

		task.delay(dur, function()
			if toast and toast.Parent then
				toast:Destroy()
			end
		end)
	end)
end

local autoGetDroppedGun = false
local gunDropTakeExp = false
local autoShootMurderer = false
local shootOffset = 2.8
local offsetToPingMult = 1.0
local killAllActive = false

local tweenAutoFarm = false
local resetAtFullBag = false
local fullBagLimit = 40
local maxCoinDistance = 2000
local farmTweenSpeed = 28
local collectedCoinsCount = 0
local activeFarmTween = nil
local coinCounterLabel = nil

-- Tracks coins we actually targeted/tweened to so switching coins never double-counts
local targetedCoins = setmetatable({}, { __mode = "k" })
local countedCoins = setmetatable({}, { __mode = "k" })
local hookedCoins = setmetatable({}, { __mode = "k" })

local function updateCoinReadout()
	if coinCounterLabel and coinCounterLabel.Parent then
		coinCounterLabel.Text = string.format("Coins: %d / %d", collectedCoinsCount, fullBagLimit)
	end
end

local function getCharacterParts()
	local char = localplayer and localplayer.Character
	if not char or not char.Parent then
		return nil, nil, nil
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return char, nil, nil
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	return char, hrp, humanoid
end

local function cancelActiveTween()
	if activeFarmTween then
		safeCall(function()
			activeFarmTween:Cancel()
		end)
		safeCall(function()
			activeFarmTween:Destroy()
		end)
		activeFarmTween = nil
	end
end

local function getMap()
	local ok, result = safeCall(function()
		for _, child in ipairs(Workspace:GetChildren()) do
			if child and child:IsA("Model") and child:FindFirstChild("CoinContainer") and child:FindFirstChild("Spawns") then
				return child
			end
		end
		for _, desc in ipairs(Workspace:GetDescendants()) do
			if desc and desc.Name == "CoinContainer" and desc.Parent and desc.Parent:IsA("Model") and desc.Parent:FindFirstChild("Spawns") then
				return desc.Parent
			end
		end
		return nil
	end)
	return ok and result or nil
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

local function shootAtMurderer()
	local murderer = findMurderer()
	if not murderer or murderer == localplayer then
		notify("MM2 Aim", "No murderer target found.")
		return false
	end

	local predictedPos = getPredictedPosition(murderer, shootOffset)
	if typeof(predictedPos) ~= "Vector3" then
		notify("MM2 Aim", "Could not calculate target position.")
		return false
	end

	local gun = getGunTool()
	if not gun then
		notify("MM2 Aim", "Gun not found in Backpack or Character.")
		return false
	end

	local char, hrp, humanoid = getCharacterParts()
	if not char or not hrp then
		notify("MM2 Aim", "Local character not ready.")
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

local function killAllAsMurderer()
	if killAllActive then
		return
	end
	if findMurderer() ~= localplayer then
		notify("MM2 Kill All", "You are not the Murderer.")
		return
	end

	local char, hrp, humanoid = getCharacterParts()
	if not char or not hrp or not humanoid then
		notify("MM2 Kill All", "Character missing.")
		return
	end

	local bp = localplayer:FindFirstChild("Backpack")
	local knife = char:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife"))
	if not knife or not knife:IsA("Tool") then
		notify("MM2 Kill All", "Knife not found.")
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
				task.wait(0.06)
			end
		end
	end

	killAllActive = false
	notify("MM2 Kill All", "Finished Kill All pass.")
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
		notify("MM2 Gun", "No dropped gun found.")
		return false
	end

	local char, hrp = getCharacterParts()
	if not char or not hrp then
		notify("MM2 Gun", "Character or HumanoidRootPart missing.")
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
		notify("MM2 Gun", "Could not read dropped gun position.")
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
		notify("MM2 Gun", "Picked up dropped gun!")
		return true
	else
		notify("MM2 Gun", "Moved to gun; equip/touch if pickup was delayed.")
		return false
	end
end

local function resolveCoinVisual(obj)
	if not obj or not obj.Parent then
		return nil
	end
	if obj.Name == "CoinVisual" then
		return obj
	end
	local direct = obj:FindFirstChild("CoinVisual")
	if direct then
		return direct
	end
	if obj.Parent then
		local sibling = obj.Parent:FindFirstChild("CoinVisual")
		if sibling then
			return sibling
		end
	end
	return obj:FindFirstChildWhichIsA("BasePart", true) or obj
end

local function getObjectPosition(obj)
	if not obj or not obj.Parent then
		return nil
	end
	if obj:IsA("BasePart") then
		local pos = obj.Position
		return typeof(pos) == "Vector3" and pos or nil
	end
	if obj:IsA("Model") then
		local ok, piv = safeCall(function()
			return obj:GetPivot()
		end)
		return (ok and typeof(piv) == "CFrame") and piv.Position or nil
	end
	local part = obj:FindFirstChildWhichIsA("BasePart", true)
	if part and part:IsA("BasePart") then
		return part.Position
	end
	return nil
end

local function isCoinCollectedVisual(visual)
	if not visual or not visual.Parent then
		return true
	end
	local okAttr, collected = safeCall(function()
		return visual:GetAttribute("Collected")
	end)
	if okAttr and collected == true then
		return true
	end
	if visual:IsA("BasePart") and type(visual.Transparency) == "number" and visual.Transparency >= 0.9 then
		return true
	end
	return false
end

local function isValidCoinServer(obj)
	if not obj or not obj.Parent then
		return false
	end
	if obj.Name ~= "Coin_Server" then
		return false
	end
	local visual = resolveCoinVisual(obj)
	if not visual or isCoinCollectedVisual(visual) then
		return false
	end
	local pos = getObjectPosition(visual)
	if typeof(pos) ~= "Vector3" then
		pos = getObjectPosition(obj)
	end
	return typeof(pos) == "Vector3"
end

local function getNearestCoinServer(hrp)
	if not hrp or not hrp.Parent then
		return nil, nil, math.huge
	end
	local hrpPos = hrp.Position
	if typeof(hrpPos) ~= "Vector3" then
		return nil, nil, math.huge
	end

	local map = getMap()
	local container = map and map:FindFirstChild("CoinContainer")
	local searchRoot = container or Workspace

	local nearestObj = nil
	local nearestPos = nil
	local shortestDist = math.huge

	local ok, descendants = safeCall(function()
		return searchRoot:GetDescendants()
	end)
	if not ok or type(descendants) ~= "table" then
		return nil, nil, math.huge
	end

	for _, desc in ipairs(descendants) do
		if isValidCoinServer(desc) then
			local visual = resolveCoinVisual(desc)
			local pos = getObjectPosition(visual) or getObjectPosition(desc)
			if typeof(pos) == "Vector3" then
				local dist = (hrpPos - pos).Magnitude
				if dist < shortestDist then
					shortestDist = dist
					nearestObj = desc
					nearestPos = pos
				end
			end
		end
	end

	return nearestObj, nearestPos, shortestDist
end

local function resetCharacterForFullBag()
	cancelActiveTween()
	collectedCoinsCount = 0
	updateCoinReadout()
	notify("Auto Farm", "Bag reached " .. tostring(fullBagLimit) .. " coins! Resetting character...")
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

local function recordCollectedCoin(coinObj, visualObj)
	if not tweenAutoFarm then
		return
	end
	if coinObj and not targetedCoins[coinObj] and not (visualObj and targetedCoins[visualObj]) then
		return
	end
	if (coinObj and countedCoins[coinObj]) or (visualObj and countedCoins[visualObj]) then
		return
	end

	if coinObj then
		countedCoins[coinObj] = true
	end
	if visualObj then
		countedCoins[visualObj] = true
	end

	collectedCoinsCount += 1
	updateCoinReadout()
	if resetAtFullBag and collectedCoinsCount >= fullBagLimit then
		resetCharacterForFullBag()
	end
end

local function hookCoinServerPickup(coinObj)
	if not coinObj or hookedCoins[coinObj] then
		return
	end
	hookedCoins[coinObj] = true
	local visualObj = resolveCoinVisual(coinObj)

	safeCall(function()
		coinObj.AncestryChanged:Connect(function(_, parent)
			if not parent then
				recordCollectedCoin(coinObj, visualObj)
			end
		end)
	end)

	if visualObj and visualObj ~= coinObj then
		safeCall(function()
			visualObj.AncestryChanged:Connect(function(_, parent)
				if not parent then
					recordCollectedCoin(coinObj, visualObj)
				end
			end)
		end)
		safeCall(function()
			visualObj.AttributeChanged:Connect(function(attrName)
				if attrName == "Collected" and isCoinCollectedVisual(visualObj) then
					recordCollectedCoin(coinObj, visualObj)
				end
			end)
		end)
		if visualObj:IsA("BasePart") then
			safeCall(function()
				visualObj:GetPropertyChangedSignal("Transparency"):Connect(function()
					if isCoinCollectedVisual(visualObj) then
						recordCollectedCoin(coinObj, visualObj)
					end
				end)
			end)
		end
	end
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
		elseif ch.Name == "Coin_Server" then
			hookCoinServerPickup(ch)
		end
	end)
end)

safeCall(function()
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc and desc.Name == "Coin_Server" then
			hookCoinServerPickup(desc)
		end
	end
end)

safeCall(function()
	localplayer.CharacterAdded:Connect(function()
		collectedCoinsCount = 0
		updateCoinReadout()
		cancelActiveTween()
	end)
end)

local function tweenToCoin(hrp, humanoid, coinObj, coinPos)
	if not hrp or not hrp.Parent or not humanoid or not coinObj or typeof(coinPos) ~= "Vector3" then
		return
	end
	if not isValidCoinServer(coinObj) then
		return
	end

	local visualObj = resolveCoinVisual(coinObj)
	local targetPos = getObjectPosition(visualObj) or coinPos
	if typeof(targetPos) ~= "Vector3" then
		return
	end

	local currentHRPPos = hrp.Position
	if typeof(currentHRPPos) ~= "Vector3" then
		return
	end

	local dist = (currentHRPPos - targetPos).Magnitude
	if dist > maxCoinDistance then
		return
	end

	-- Mark this specific coin as targeted only when we actually start tweening to it
	targetedCoins[coinObj] = true
	if visualObj then
		targetedCoins[visualObj] = true
	end

	safeCall(function()
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end)

	local speed = math.max(tonumber(farmTweenSpeed) or 28, 1)
	local duration = math.clamp(dist / speed, 0.03, 2.5)
	local targetCF = CFrame.new(targetPos + Vector3.new(0, 1.25, 0))

	local okCreate, tween = safeCall(function()
		return TweenService:Create(
			hrp,
			TweenInfo.new(duration, Enum.EasingStyle.Linear),
			{ CFrame = targetCF }
		)
	end)
	if not okCreate or not tween then
		return
	end

	activeFarmTween = tween
	safeCall(function()
		tween:Play()
	end)

	local elapsed = 0
	while tween.PlaybackState == Enum.PlaybackState.Playing do
		if not tweenAutoFarm or not isValidCoinServer(coinObj) or not hrp or not hrp.Parent then
			safeCall(function()
				tween:Cancel()
			end)
			break
		end
		local liveHRPPos = hrp.Position
		local liveCoinPos = getObjectPosition(visualObj) or getObjectPosition(coinObj)
		if typeof(liveHRPPos) == "Vector3" and typeof(liveCoinPos) == "Vector3" then
			if (liveHRPPos - liveCoinPos).Magnitude > maxCoinDistance then
				safeCall(function()
					tween:Cancel()
				end)
				break
			end
		end
		local dt = RunService.Heartbeat:Wait()
		elapsed += (type(dt) == "number" and dt or 0.016)
		if elapsed > duration + 0.3 then
			safeCall(function()
				tween:Cancel()
			end)
			break
		end
	end

	if activeFarmTween == tween then
		activeFarmTween = nil
	end
	safeCall(function()
		tween:Destroy()
	end)

	if not isValidCoinServer(coinObj) then
		recordCollectedCoin(coinObj, visualObj)
	end
end

task.spawn(function()
	while true do
		if autoShootMurderer then
			safeCall(shootAtMurderer)
		end
		task.wait(0.15)
	end
end)

task.spawn(function()
	while true do
		if tweenAutoFarm then
			local _, hrp, humanoid = getCharacterParts()
			if hrp and humanoid and type(humanoid.Health) == "number" and humanoid.Health > 0 then
				local coinObj, coinPos, dist = getNearestCoinServer(hrp)
				if coinObj and typeof(coinPos) == "Vector3" and type(dist) == "number" then
					if dist <= maxCoinDistance then
						tweenToCoin(hrp, humanoid, coinObj, coinPos)
					else
						task.wait(0.35)
					end
				else
					task.wait(0.3)
				end
			else
				task.wait(0.4)
			end
		else
			cancelActiveTween()
			task.wait(0.25)
		end
		task.wait(0.03)
	end
end)

local module = {
	{
		Type = "Toggle",
		Args = {
			"Tween Auto Farm (CoinVisual)",
			function(_, state)
				tweenAutoFarm = state == true
				if not tweenAutoFarm then
					cancelActiveTween()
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
		Type = "Button",
		Args = {
			"Teleport to dropped gun",
			function()
				collectDroppedGun(gunDropTakeExp)
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Automatically get gun on drop",
			function(_, state)
				autoGetDroppedGun = state == true
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Experimental dropped gun take",
			function(_, state)
				gunDropTakeExp = state == true
			end,
		},
	},
	{
		Type = "Button",
		Args = {
			"Shoot murderer",
			function()
				shootAtMurderer()
			end,
		},
	},
	{
		Type = "Toggle",
		Args = {
			"Auto-shooting",
			function(_, state)
				autoShootMurderer = state == true
			end,
		},
	},
	{
		Type = "Slider",
		Args = {
			"Shoot prediction offset",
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
			"Kill EVERYONE as murderer",
			function()
				killAllAsMurderer()
			end,
		},
	},
}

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

	local existing = targetParent:FindFirstChild("MM2StandalonePanel")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "MM2StandalonePanel"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = targetParent

	local toggleOpenBtn = Instance.new("TextButton")
	toggleOpenBtn.Name = "ToggleOpenButton"
	toggleOpenBtn.Size = UDim2.new(0, 74, 0, 30)
	toggleOpenBtn.Position = UDim2.new(0, 14, 0, 14)
	toggleOpenBtn.BackgroundColor3 = Color3.fromRGB(30, 33, 42)
	toggleOpenBtn.TextColor3 = Color3.fromRGB(240, 244, 248)
	toggleOpenBtn.Font = Enum.Font.GothamBold
	toggleOpenBtn.TextSize = 12
	toggleOpenBtn.Text = "MM2 Menu"
	toggleOpenBtn.Parent = gui

	local toggleOpenCorner = Instance.new("UICorner")
	toggleOpenCorner.CornerRadius = UDim.new(0, 7)
	toggleOpenCorner.Parent = toggleOpenBtn

	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.Size = UDim2.new(0, 290, 0, 416)
	mainFrame.Position = UDim2.new(0, 14, 0.5, -208)
	mainFrame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	mainFrame.BorderSizePixel = 0
	mainFrame.Active = true
	mainFrame.Draggable = true
	mainFrame.Parent = gui

	toggleOpenBtn.MouseButton1Click:Connect(function()
		mainFrame.Visible = not mainFrame.Visible
	end)

	local mainCorner = Instance.new("UICorner")
	mainCorner.CornerRadius = UDim.new(0, 10)
	mainCorner.Parent = mainFrame

	local titleBar = Instance.new("Frame")
	titleBar.Size = UDim2.new(1, 0, 0, 36)
	titleBar.BackgroundColor3 = Color3.fromRGB(30, 33, 42)
	titleBar.BorderSizePixel = 0
	titleBar.Parent = mainFrame

	local titleCorner = Instance.new("UICorner")
	titleCorner.CornerRadius = UDim.new(0, 10)
	titleCorner.Parent = titleBar

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -44, 1, 0)
	titleLabel.Position = UDim2.new(0, 12, 0, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = "MM2 Utility (RightShift)"
	titleLabel.TextColor3 = Color3.fromRGB(240, 244, 248)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 13
	titleLabel.Parent = titleBar

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.new(0, 28, 0, 24)
	closeBtn.Position = UDim2.new(1, -34, 0, 6)
	closeBtn.BackgroundColor3 = Color3.fromRGB(48, 52, 66)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.fromRGB(230, 235, 240)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 12
	closeBtn.Parent = titleBar

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = closeBtn

	closeBtn.MouseButton1Click:Connect(function()
		mainFrame.Visible = false
	end)

	local counterBar = Instance.new("Frame")
	counterBar.Size = UDim2.new(1, -16, 0, 26)
	counterBar.Position = UDim2.new(0, 8, 0, 42)
	counterBar.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
	counterBar.BorderSizePixel = 0
	counterBar.Parent = mainFrame

	local counterCorner = Instance.new("UICorner")
	counterCorner.CornerRadius = UDim.new(0, 6)
	counterCorner.Parent = counterBar

	coinCounterLabel = Instance.new("TextLabel")
	coinCounterLabel.Size = UDim2.new(1, -12, 1, 0)
	coinCounterLabel.Position = UDim2.new(0, 6, 0, 0)
	coinCounterLabel.BackgroundTransparency = 1
	coinCounterLabel.TextColor3 = Color3.fromRGB(255, 214, 92)
	coinCounterLabel.TextXAlignment = Enum.TextXAlignment.Left
	coinCounterLabel.Font = Enum.Font.GothamBold
	coinCounterLabel.TextSize = 12
	coinCounterLabel.Parent = counterBar
	updateCoinReadout()

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -16, 1, -76)
	scroll.Position = UDim2.new(0, 8, 0, 72)
	scroll.BackgroundTransparency = 1
	scroll.ScrollBarThickness = 4
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = mainFrame

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 7)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	for idx, entry in ipairs(module) do
		if type(entry) == "table" and type(entry.Args) == "table" then
			local kind = entry.Type
			local args = entry.Args

			if kind == "Button" and type(args[1]) == "string" and type(args[2]) == "function" then
				local btn = Instance.new("TextButton")
				btn.LayoutOrder = idx
				btn.Size = UDim2.new(1, -6, 0, 32)
				btn.BackgroundColor3 = Color3.fromRGB(42, 48, 64)
				btn.TextColor3 = Color3.fromRGB(240, 244, 248)
				btn.Font = Enum.Font.GothamMedium
				btn.TextSize = 12
				btn.Text = args[1]
				btn.Parent = scroll

				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(0, 7)
				c.Parent = btn

				btn.MouseButton1Click:Connect(function()
					safeCall(args[2])
				end)

			elseif kind == "Toggle" and type(args[1]) == "string" and type(args[2]) == "function" then
				local state = false
				local btn = Instance.new("TextButton")
				btn.LayoutOrder = idx
				btn.Size = UDim2.new(1, -6, 0, 32)
				btn.BackgroundColor3 = Color3.fromRGB(32, 35, 45)
				btn.TextColor3 = Color3.fromRGB(220, 225, 232)
				btn.Font = Enum.Font.GothamMedium
				btn.TextSize = 12
				btn.Text = "[OFF] " .. args[1]
				btn.Parent = scroll

				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(0, 7)
				c.Parent = btn

				btn.MouseButton1Click:Connect(function()
					state = not state
					btn.Text = (state and "[ON]  " or "[OFF] ") .. args[1]
					btn.BackgroundColor3 = state and Color3.fromRGB(36, 92, 64) or Color3.fromRGB(32, 35, 45)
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

				local holder = Instance.new("Frame")
				holder.LayoutOrder = idx
				holder.Size = UDim2.new(1, -6, 0, 48)
				holder.BackgroundColor3 = Color3.fromRGB(32, 35, 45)
				holder.Parent = scroll

				local hc = Instance.new("UICorner")
				hc.CornerRadius = UDim.new(0, 7)
				hc.Parent = holder

				local label = Instance.new("TextLabel")
				label.Size = UDim2.new(1, -12, 0, 20)
				label.Position = UDim2.new(0, 6, 0, 2)
				label.BackgroundTransparency = 1
				label.TextColor3 = Color3.fromRGB(225, 230, 238)
				label.TextXAlignment = Enum.TextXAlignment.Left
				label.Font = Enum.Font.GothamMedium
				label.TextSize = 11
				label.Text = string.format("%s: %.1f", args[1], curVal)
				label.Parent = holder

				local track = Instance.new("TextButton")
				track.Size = UDim2.new(1, -16, 0, 14)
				track.Position = UDim2.new(0, 8, 0, 26)
				track.BackgroundColor3 = Color3.fromRGB(52, 57, 72)
				track.Text = ""
				track.AutoButtonColor = false
				track.Parent = holder

				local tc = Instance.new("UICorner")
				tc.CornerRadius = UDim.new(0, 5)
				tc.Parent = track

				local fill = Instance.new("Frame")
				local initAlpha = math.clamp((curVal - minVal) / math.max(maxVal - minVal, 0.0001), 0, 1)
				fill.Size = UDim2.new(initAlpha, 0, 1, 0)
				fill.BackgroundColor3 = Color3.fromRGB(82, 148, 255)
				fill.BorderSizePixel = 0
				fill.Parent = track

				local fc = Instance.new("UICorner")
				fc.CornerRadius = UDim.new(0, 5)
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
					fill.Size = UDim2.new(newAlpha, 0, 1, 0)
					label.Text = string.format("%s: %.1f", args[1], curVal)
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

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.RightShift then
			mainFrame.Visible = not mainFrame.Visible
		end
	end)
end

createStandaloneUI()

return {
	Module = module,
	GetMap = getMap,
	FindMurderer = findMurderer,
	FindSheriff = findSheriff,
	GetPredictedPosition = getPredictedPosition,
	ShootMurderer = shootAtMurderer,
	KillAll = killAllAsMurderer,
	CollectDroppedGun = collectDroppedGun,
	GetNearestCoinServer = getNearestCoinServer,
	ResetAtFullBag = resetCharacterForFullBag,
}
