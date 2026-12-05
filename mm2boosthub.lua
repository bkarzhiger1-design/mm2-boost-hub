local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
​local localplayer = Players.LocalPlayer
if not localplayer then
repeat
task.wait(0.1)
localplayer = Players.LocalPlayer
until localplayer
end
​local function safeCall(fn, ...)
if type(fn) ~= "function" then
return false, nil
end
return pcall(fn, ...)
end
​local function notify(title, content, duration)
safeCall(function()
if type(fu) == "table" and type(fu.notification) == "function" then
fu.notification(tostring(content or title or ""))
return
end
end)
safeCall(function()
if type(Window) == "table" and type(Window.Notify) == "function" then
Window:Notify({
Title = tostring(title or "Boost Hub"),
Content = tostring(content or ""),
Duration = tonumber(duration) or 4
})
end
end)
end
​local autoGetDroppedGun = false
local gunDropTakeExp = false
local autoShootMurderer = false
local shootOffset = 2.8
local offsetToPingMult = 1.0
local killAllActive = false
​local tweenAutoFarm = false
local resetAtFullBag = false
local fullBagLimit = 40
local maxCoinDistance = 2000
local farmTweenSpeed = 28
local collectedCoinsCount = 0
local activeFarmTween = nil
local hookedCoins = setmetatable({}, { __mode = "k" })
​local function getCharacterParts()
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
​local function cancelActiveTween()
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
​local function getMap()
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
​local function hasItem(player, itemName)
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
​local function getPlayerData()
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
​local function findMurderer()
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
​local function findSheriff()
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
​local function getPingSeconds()
local ok, ping = safeCall(function()
return localplayer:GetNetworkPing()
end)
if ok and type(ping) == "number" and ping == ping and ping > 0 then
return math.clamp(ping, 0, 2)
end
return 0.08
end
​local function getPredictedPosition(targetPlayer, customOffset)
if not targetPlayer or not targetPlayer.Parent then
return nil
end
local char = targetPlayer.Character
if not char or not char.Parent then
return nil
end
​local root = char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
if not root or not root:IsA("BasePart") then
return nil
end
​local humanoid = char:FindFirstChildOfClass("Humanoid")
local offset = tonumber(customOffset)
if offset == nil or offset ~= offset then
offset = shootOffset
end
​local pingMult = tonumber(offsetToPingMult)
if pingMult == nil or pingMult ~= pingMult then
pingMult = 1.0
end
​local pingSeconds = getPingSeconds()
​local velocity = Vector3.zero
safeCall(function()
local v = root.AssemblyLinearVelocity
if typeof(v) == "Vector3" then
velocity = v
end
end)
​local moveDir = Vector3.zero
if humanoid then
safeCall(function()
local m = humanoid.MoveDirection
if typeof(m) == "Vector3" then
moveDir = m
end
end)
end
​local walkSpeed = 16
if humanoid and type(humanoid.WalkSpeed) == "number" then
walkSpeed = humanoid.WalkSpeed
end
​local rootPos = root.Position
if typeof(rootPos) ~= "Vector3" then
return nil
end
​local leadTime = (offset * 0.04) + (pingSeconds * pingMult)
return rootPos + (velocity * leadTime) + (moveDir * (walkSpeed * leadTime * 0.5))
end
​local function getGunTool()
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
​local function shootAtMurderer()
local murderer = findMurderer()
if not murderer or murderer == localplayer then
notify("MM2 Aim", "No murderer target found.")
return false
end
​local predictedPos = getPredictedPosition(murderer, shootOffset)
if typeof(predictedPos) ~= "Vector3" then
notify("MM2 Aim", "Could not calculate target position.")
return false
end
​local gun = getGunTool()
if not gun then
notify("MM2 Aim", "Gun not found in Backpack or Character.")
return false
end
​local char, hrp, humanoid = getCharacterParts()
if not char or not hrp then
notify("MM2 Aim", "Local character not ready.")
return false
end
​local bp = localplayer:FindFirstChild("Backpack")
if gun.Parent == bp and humanoid then
safeCall(function()
humanoid:EquipTool(gun)
end)
task.wait(0.05)
end
​local fired = false
safeCall(function()
local knifeLocal = gun:FindFirstChild("KnifeLocal")
local createBeam = knifeLocal and knifeLocal:FindFirstChild("CreateBeam")
local remoteFunc = createBeam and createBeam:FindFirstChild("RemoteFunction")
if remoteFunc and remoteFunc:IsA("RemoteFunction") then
remoteFunc:InvokeServer(1, predictedPos, "AH2")
fired = true
end
end)
​if not fired then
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
​return fired
end
​local function killAllAsMurderer()
if killAllActive then
return
end
if findMurderer() ~= localplayer then
notify("MM2 Kill All", "You are not the Murderer.")
return
end
​local char, hrp, humanoid = getCharacterParts()
if not char or not hrp or not humanoid then
notify("MM2 Kill All", "Character missing.")
return
end
​local bp = localplayer:FindFirstChild("Backpack")
local knife = char:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife"))
if not knife or not knife:IsA("Tool") then
notify("MM2 Kill All", "Knife not found.")
return
end
​if knife.Parent ~= char then
safeCall(function()
humanoid:EquipTool(knife)
end)
task.wait(0.05)
end
​killAllActive = true
local stabRemote = knife:FindFirstChild("Stab")
​for _, plr in ipairs(Players:GetPlayers()) do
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
​killAllActive = false
notify("MM2 Kill All", "Finished Kill All pass.")
end
​local function getDroppedGun()
local map = getMap()
if not map then
return nil
end
return map:FindFirstChild("GunDrop")
end
​local function collectDroppedGun(useTouchExploit)
local gunDrop = getDroppedGun()
if not gunDrop or not gunDrop.Parent then
notify("MM2 Gun", "No dropped gun found.")
return false
end
​local char, hrp = getCharacterParts()
if not char or not hrp then
notify("MM2 Gun", "Character or HumanoidRootPart missing.")
return false
end
​local targetCFrame = nil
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
​if typeof(targetCFrame) ~= "CFrame" then
notify("MM2 Gun", "Could not read dropped gun position.")
return false
end
​if useTouchExploit and type(firetouchinterest) == "function" then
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
​local prevCFrame = hrp.CFrame
safeCall(function()
hrp.CFrame = targetCFrame * CFrame.new(0, 1.5, 0)
end)
​local gotGun = false
local bp = localplayer:FindFirstChild("Backpack")
local conn = nil
if bp then
conn = bp.ChildAdded:Connect(function(item)
if item and item.Name == "Gun" then
gotGun = true
end
end)
end
​local deadline = os.clock() + 1.5
repeat
task.wait(0.05)
until gotGun or not gunDrop or not gunDrop.Parent or os.clock() >= deadline
​if conn then
safeCall(function()
conn:Disconnect()
end)
end
​local _, restoredHRP = getCharacterParts()
if restoredHRP then
safeCall(function()
restoredHRP.CFrame = prevCFrame
end)
end
​if gotGun then
notify("MM2 Gun", "Picked up dropped gun!")
return true
else
notify("MM2 Gun", "Moved to gun; equip/touch if pickup was delayed.")
return false
end
end
​local function getCoinServerPosition(obj)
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
​local function isValidCoinServer(obj)
if not obj or not obj.Parent then
return false
end
if obj.Name ~= "Coin_Server" then
return false
end
local pos = getCoinServerPosition(obj)
if typeof(pos) ~= "Vector3" then
return false
end
local visual = obj:FindFirstChild("CoinVisual") or (obj.Parent and obj.Parent:FindFirstChild("CoinVisual"))
if visual then
local okAttr, collected = safeCall(function()
return visual:GetAttribute("Collected")
end)
if okAttr and collected == true then
return false
end
if visual:IsA("BasePart") and type(visual.Transparency) == "number" and visual.Transparency >= 0.9 then
return false
end
end
return true
end
​local function getNearestCoinServer(hrp)
if not hrp or not hrp.Parent then
return nil, nil, math.huge
end
local hrpPos = hrp.Position
if typeof(hrpPos) ~= "Vector3" then
return nil, nil, math.huge
end
​local map = getMap()
local container = map and map:FindFirstChild("CoinContainer")
local searchRoot = container or Workspace
​local nearestObj = nil
local nearestPos = nil
local shortestDist = math.huge
​local ok, descendants = safeCall(function()
return searchRoot:GetDescendants()
end)
if not ok or type(descendants) ~= "table" then
return nil, nil, math.huge
end
​for _, desc in ipairs(descendants) do
if isValidCoinServer(desc) then
local pos = getCoinServerPosition(desc)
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
​return nearestObj, nearestPos, shortestDist
end
​local function resetCharacterForFullBag()
cancelActiveTween()
collectedCoinsCount = 0
notify("Auto Farm", "Bag reached 40 coins! Resetting character...")
local _, _, hum = getCharacterParts()
if hum then
safeCall(function()
hum.Health = 0
end)
safeCall(function()
hum:ChangeState(Enum.HumanoidStateType.Dead)
end)
end
end
​local function onCoinCollected()
collectedCoinsCount += 1
if resetAtFullBag and collectedCoinsCount >= fullBagLimit then
resetCharacterForFullBag()
end
end
​local function hookCoinServerPickup(coinObj)
if not coinObj or hookedCoins[coinObj] then
return
end
hookedCoins[coinObj] = true
safeCall(function()
coinObj.AncestryChanged:Connect(function(_, parent)
if not parent and tweenAutoFarm then
onCoinCollected()
end
end)
end)
end
​safeCall(function()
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
​safeCall(function()
for _, desc in ipairs(Workspace:GetDescendants()) do
if desc and desc.Name == "Coin_Server" then
hookCoinServerPickup(desc)
end
end
end)
​safeCall(function()
localplayer.CharacterAdded:Connect(function()
collectedCoinsCount = 0
cancelActiveTween()
end)
end)
​local function tweenToCoin(hrp, humanoid, coinObj, coinPos)
if not hrp or not hrp.Parent or not humanoid or not coinObj or typeof(coinPos) ~= "Vector3" then
return
end
if not isValidCoinServer(coinObj) then
return
end
​local currentHRPPos = hrp.Position
if typeof(currentHRPPos) ~= "Vector3" then
return
end
​local dist = (currentHRPPos - coinPos).Magnitude
if dist > maxCoinDistance then
return
end
​safeCall(function()
humanoid:ChangeState(Enum.HumanoidStateType.Physics)
end)
​local speed = math.max(tonumber(farmTweenSpeed) or 28, 1)
local duration = math.clamp(dist / speed, 0.03, 2.5)
local targetCF = CFrame.new(coinPos + Vector3.new(0, 1.25, 0))
​local okCreate, tween = safeCall(function()
return TweenService:Create(
hrp,
TweenInfo.new(duration, Enum.EasingStyle.Linear),
{ CFrame = targetCF }
)
end)
if not okCreate or not tween then
return
end
​activeFarmTween = tween
safeCall(function()
tween:Play()
end)
​local elapsed = 0
while tween.PlaybackState == Enum.PlaybackState.Playing do
if not tweenAutoFarm or not isValidCoinServer(coinObj) or not hrp or not hrp.Parent then
safeCall(function()
tween:Cancel()
end)
break
end
local liveHRPPos = hrp.Position
local liveCoinPos = getCoinServerPosition(coinObj)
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
​if activeFarmTween == tween then
activeFarmTween = nil
end
safeCall(function()
tween:Destroy()
end)
end
​task.spawn(function()
while true do
if autoShootMurderer then
safeCall(shootAtMurderer)
end
task.wait(0.15)
end
end)
​task.spawn(function()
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
​local module = {
{
Type = "Toggle",
Args = {"Tween Auto Farm (Coin_Server)", function(, state)
tweenAutoFarm = state == true
if not tweenAutoFarm then
cancelActiveTween()
end
end}
},
{
Type = "Toggle",
Args = {"Reset At Full Bag", function(, state)
resetAtFullBag = state == true
end}
},
{
Type = "Button",
Args = {"Reset At Full Bag", function()
resetAtFullBag = not resetAtFullBag
notify("Auto Farm", "Reset At Full Bag: " .. (resetAtFullBag and "Enabled (40 coins)" or "Disabled"))
end}
},
{
Type = "Button",
Args = {"Teleport to dropped gun", function()
collectDroppedGun(gunDropTakeExp)
end}
},
{
Type = "Toggle",
Args = {"Automatically get gun on drop", function(, state)
autoGetDroppedGun = state == true
end}
},
{
Type = "Toggle",
Args = {"Experimental dropped gun take", function(, state)
gunDropTakeExp = state == true
end}
},
{
Type = "Button",
Args = {"Shoot murderer", function()
shootAtMurderer()
end}
},
{
Type = "Toggle",
Args = {"Auto-shooting", function(, state)
autoShootMurderer = state == true
end}
},
{
Type = "Slider",
Args = {"Shoot prediction offset", 0, 10, shootOffset, 0.1, function(, value)
local num = tonumber(value)
if num ~= nil and num == num then
shootOffset = num
end
end}
},
{
Type = "Button",
Args = {"Kill EVERYONE as murderer", function()
killAllAsMurderer()
end}
}
}
​local function attachToWindUI(windowObj)
if type(windowObj) ~= "table" or type(windowObj.Tab) ~= "function" then
return
end
local okTab, tab = safeCall(function()
return windowObj:Tab({ Title = "Murder Mystery 2", Icon = "crosshair" })
end)
if not okTab or type(tab) ~= "table" then
return
end
​for _, entry in ipairs(module) do
if type(entry) == "table" and type(entry.Args) == "table" then
local kind = entry.Type
local args = entry.Args
if kind == "Button" and type(tab.Button) == "function" and type(args[1]) == "string" and type(args[2]) == "function" then
safeCall(function()
tab:Button({
Title = args[1],
Callback = args[2]
})
end)
elseif kind == "Toggle" and type(tab.Toggle) == "function" and type(args[1]) == "string" and type(args[2]) == "function" then
safeCall(function()
tab:Toggle({
Title = args[1],
Default = false,
Callback = function(val)
safeCall(args[2], nil, val)
end
})
end)
elseif kind == "Slider" and type(tab.Slider) == "function" and type(args[1]) == "string" and type(args[6]) == "function" then
safeCall(function()
tab:Slider({
Title = args[1],
Min = tonumber(args[2]) or 0,
Max = tonumber(args[3]) or 10,
Default = tonumber(args[4]) or 2.8,
Step = tonumber(args[5]) or 0.1,
Callback = function(val)
safeCall(args[6], nil, val)
end
})
end)
end
end
end
end
​if type(Window) == "table" then
attachToWindUI(Window)
end
​return {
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
AttachToWindUI = attachToWindUI
}
