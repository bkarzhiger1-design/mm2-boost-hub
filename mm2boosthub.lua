local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
​local localplayer = Players.LocalPlayer
​local function notify(title, content, duration)
pcall(function()
if typeof(fu) == "table" and typeof(fu.notification) == "function" then
fu.notification(content or title)
return
end
end)
pcall(function()
if Window and typeof(Window.Notify) == "function" then
Window:Notify({
Title = title or "Boost Hub",
Content = content or "",
Duration = duration or 4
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
​local function getMap()
for _, child in ipairs(Workspace:GetChildren()) do
if child:IsA("Model") and child:FindFirstChild("CoinContainer") and child:FindFirstChild("Spawns") then
return child
end
end
for _, desc in ipairs(Workspace:GetDescendants()) do
if desc.Name == "CoinContainer" and desc.Parent and desc.Parent:IsA("Model") and desc.Parent:FindFirstChild("Spawns") then
return desc.Parent
end
end
return nil
end
​local function hasItem(player, itemName)
if not player then return false end
local bp = player:FindFirstChild("Backpack")
if bp and bp:FindFirstChild(itemName) then
return true
end
local char = player.Character
if char and char:FindFirstChild(itemName) then
return true
end
return false
end
​local function getPlayerData()
local remotes = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage
local getData = remotes:FindFirstChild("GetPlayerData") or ReplicatedStorage:FindFirstChild("GetPlayerData", true)
if getData and getData:IsA("RemoteFunction") then
local ok, data = pcall(function()
return getData:InvokeServer()
end)
if ok and typeof(data) == "table" then
return data
end
end
return nil
end
​local function findMurderer()
local data = getPlayerData()
for _, plr in ipairs(Players:GetPlayers()) do
if hasItem(plr, "Knife") then
return plr
end
if data and data[plr.Name] and data[plr.Name].Role == "Murderer" then
return plr
end
end
return nil
end
​local function findSheriff()
local data = getPlayerData()
for _, plr in ipairs(Players:GetPlayers()) do
if hasItem(plr, "Gun") then
return plr
end
if data and data[plr.Name] and (data[plr.Name].Role == "Sheriff" or data[plr.Name].Role == "Hero") then
return plr
end
end
return nil
end
​local function getPingSeconds()
local ok, ping = pcall(function()
return localplayer:GetNetworkPing()
end)
if ok and typeof(ping) == "number" and ping > 0 then
return ping
end
return 0.08
end
​local function getPredictedPosition(targetPlayer, customOffset)
local ogplayer = targetPlayer
if not ogplayer or not ogplayer.Character then
return nil
end
​local char = ogplayer.Character
local root = char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
local humanoid = char:FindFirstChildOfClass("Humanoid")
if not root then
return nil
end
​local offset = tonumber(customOffset) or shootOffset
local pingMult = tonumber(offsetToPingMult) or 1.0
local pingSeconds = getPingSeconds()
​local velocity = Vector3.zero
pcall(function()
velocity = root.AssemblyLinearVelocity
end)
​local moveDir = Vector3.zero
if humanoid then
moveDir = humanoid.MoveDirection
end
​local walkSpeed = humanoid and humanoid.WalkSpeed or 16
local leadTime = (offset * 0.04) + (pingSeconds * pingMult)
local predicted = root.Position + (velocity * leadTime) + (moveDir * (walkSpeed * leadTime * 0.5))
​return predicted
end
​local function getGunTool()
local char = localplayer.Character
if char and char:FindFirstChild("Gun") then
return char.Gun
end
local bp = localplayer:FindFirstChild("Backpack")
if bp and bp:FindFirstChild("Gun") then
return bp.Gun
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
if not predictedPos then
notify("MM2 Aim", "Could not calculate target position.")
return false
end
​local gun = getGunTool()
if not gun then
notify("MM2 Aim", "Gun not found in Backpack or Character.")
return false
end
​if gun.Parent == localplayer:FindFirstChild("Backpack") and localplayer.Character then
pcall(function()
localplayer.Character:FindFirstChildOfClass("Humanoid"):EquipTool(gun)
end)
task.wait(0.05)
end
​local fired = false
pcall(function()
local knifeLocal = gun:FindFirstChild("KnifeLocal")
local createBeam = knifeLocal and knifeLocal:FindFirstChild("CreateBeam")
local remoteFunc = createBeam and createBeam:FindFirstChild("RemoteFunction")
if remoteFunc and remoteFunc:IsA("RemoteFunction") then
remoteFunc:InvokeServer(1, predictedPos, "AH2")
fired = true
end
end)
​if not fired then
pcall(function()
local shootRemote = gun:FindFirstChild("Shoot")
if shootRemote and shootRemote:IsA("RemoteEvent") then
local char = localplayer.Character
local hrp = char and char:FindFirstChild("HumanoidRootPart")
local originCF = hrp and hrp.CFrame or CFrame.identity
local targetCF = CFrame.lookAt(predictedPos, predictedPos + Vector3.new(0, 0, -1))
shootRemote:FireServer(originCF, targetCF)
fired = true
end
end)
end
​return fired
end
​local function killAllAsMurderer()
if killAllActive then return end
if findMurderer() ~= localplayer then
notify("MM2 Kill All", "You are not the Murderer.")
return
end
​local char = localplayer.Character
local hrp = char and char:FindFirstChild("HumanoidRootPart")
local humanoid = char and char:FindFirstChildOfClass("Humanoid")
if not char or not hrp or not humanoid then
notify("MM2 Kill All", "Character missing.")
return
end
​local knife = char:FindFirstChild("Knife") or (localplayer:FindFirstChild("Backpack") and localplayer.Backpack:FindFirstChild("Knife"))
if not knife then
notify("MM2 Kill All", "Knife not found.")
return
end
​if knife.Parent ~= char then
pcall(function()
humanoid:EquipTool(knife)
end)
task.wait(0.05)
end
​killAllActive = true
local stabRemote = knife:FindFirstChild("Stab")
​for _, plr in ipairs(Players:GetPlayers()) do
if plr ~= localplayer and plr.Character then
local targetHRP = plr.Character:FindFirstChild("HumanoidRootPart")
local targetHum = plr.Character:FindFirstChildOfClass("Humanoid")
if targetHRP and targetHum and targetHum.Health > 0 then
pcall(function()
targetHRP.Anchored = true
targetHRP.CFrame = hrp.CFrame + (hrp.CFrame.LookVector * 1)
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
if not map then return nil end
return map:FindFirstChild("GunDrop")
end
​local function collectDroppedGun(useTouchExploit)
local gunDrop = getDroppedGun()
if not gunDrop then
notify("MM2 Gun", "No dropped gun found.")
return false
end
​local char = localplayer.Character
local hrp = char and char:FindFirstChild("HumanoidRootPart")
if not hrp then
notify("MM2 Gun", "Character or HumanoidRootPart missing.")
return false
end
​local targetCFrame = gunDrop:IsA("Model") and gunDrop:GetPivot() or gunDrop.CFrame
​if useTouchExploit and typeof(firetouchinterest) == "function" then
local touchPart = gunDrop:FindFirstChildWhichIsA("BasePart", true) or (gunDrop:IsA("BasePart") and gunDrop or nil)
if touchPart then
pcall(function()
if gunDrop:IsA("Model") then
gunDrop:PivotTo(hrp.CFrame)
else
gunDrop.CFrame = hrp.CFrame
end
firetouchinterest(hrp, touchPart, 0)
task.wait()
firetouchinterest(hrp, touchPart, 1)
end)
end
end
​local prevCFrame = hrp.CFrame
hrp.CFrame = targetCFrame * CFrame.new(0, 1.5, 0)
​local gotGun = false
local conn
conn = localplayer.Backpack.ChildAdded:Connect(function(item)
if item.Name == "Gun" then
gotGun = true
end
end)
​local deadline = os.clock() + 1.5
repeat
task.wait(0.05)
until gotGun or not gunDrop.Parent or os.clock() >= deadline
​if conn then
conn:Disconnect()
end
​if char and char.Parent and char:FindFirstChild("HumanoidRootPart") then
char.HumanoidRootPart.CFrame = prevCFrame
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
if not obj or not obj.Parent then return nil end
if obj:IsA("BasePart") then
return obj.Position
end
if obj:IsA("Model") then
return obj:GetPivot().Position
end
local part = obj:FindFirstChildWhichIsA("BasePart", true)
return part and part.Position or nil
end
​local function isValidCoinServer(obj)
if not obj or not obj.Parent then return false end
if obj.Name ~= "Coin_Server" then return false end
local pos = getCoinServerPosition(obj)
if not pos then return false end
local visual = obj:FindFirstChild("CoinVisual") or (obj.Parent and obj.Parent:FindFirstChild("CoinVisual"))
if visual then
if visual:GetAttribute("Collected") then
return false
end
if visual:IsA("BasePart") and visual.Transparency >= 0.9 then
return false
end
end
return true
end
​local function getNearestCoinServer(hrp)
local map = getMap()
local container = map and map:FindFirstChild("CoinContainer")
local searchRoot = container or Workspace
​local nearestObj = nil
local nearestPos = nil
local shortestDist = math.huge
​for _, desc in ipairs(searchRoot:GetDescendants()) do
if isValidCoinServer(desc) then
local pos = getCoinServerPosition(desc)
if pos then
local dist = (hrp.Position - pos).Magnitude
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
if activeFarmTween then
pcall(function() activeFarmTween:Cancel() end)
activeFarmTween = nil
end
collectedCoinsCount = 0
notify("Auto Farm", "Bag reached 40 coins! Resetting character...")
local char = localplayer.Character
local hum = char and char:FindFirstChildOfClass("Humanoid")
if hum then
hum.Health = 0
pcall(function()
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
if not coinObj or not coinObj.Parent then return end
if coinObj:IsA("BasePart") then
coinObj.AncestryChanged:Connect(function(_, parent)
if not parent and tweenAutoFarm then
onCoinCollected()
end
end)
end
end
​Workspace.DescendantAdded:Connect(function(ch)
if not ch then return end
if ch.Name == "GunDrop" and autoGetDroppedGun then
task.spawn(function()
task.wait(0.2)
collectDroppedGun(gunDropTakeExp)
end)
elseif ch.Name == "Coin_Server" then
hookCoinServerPickup(ch)
end
end)
​localplayer.CharacterAdded:Connect(function()
collectedCoinsCount = 0
if activeFarmTween then
pcall(function() activeFarmTween:Cancel() end)
activeFarmTween = nil
end
end)
​local function tweenToCoin(hrp, humanoid, coinObj, coinPos)
if not hrp or not humanoid or not coinObj or not coinPos then return end
if not isValidCoinServer(coinObj) then return end
​local dist = (hrp.Position - coinPos).Magnitude
if dist > maxCoinDistance then
return
end
​pcall(function()
humanoid:ChangeState(Enum.HumanoidStateType.Physics)
end)
​local duration = math.clamp(dist / math.max(farmTweenSpeed, 1), 0.03, 2.5)
local targetCF = CFrame.new(coinPos + Vector3.new(0, 1.25, 0))
​local tween = TweenService:Create(
hrp,
TweenInfo.new(duration, Enum.EasingStyle.Linear),
{ CFrame = targetCF }
)
activeFarmTween = tween
tween:Play()
​local elapsed = 0
while tween.PlaybackState == Enum.PlaybackState.Playing do
if not tweenAutoFarm or not isValidCoinServer(coinObj) or not hrp.Parent then
tween:Cancel()
break
end
local currentPos = getCoinServerPosition(coinObj)
if currentPos and (hrp.Position - currentPos).Magnitude > maxCoinDistance then
tween:Cancel()
break
end
elapsed += RunService.Heartbeat:Wait()
if elapsed > duration + 0.3 then
tween:Cancel()
break
end
end
​if activeFarmTween == tween then
activeFarmTween = nil
end
end
​task.spawn(function()
while true do
if autoShootMurderer then
pcall(shootAtMurderer)
end
task.wait(0.15)
end
end)
​task.spawn(function()
while true do
if tweenAutoFarm then
local char = localplayer.Character
local hrp = char and char:FindFirstChild("HumanoidRootPart")
local humanoid = char and char:FindFirstChildOfClass("Humanoid")
​if hrp and humanoid and humanoid.Health > 0 then
local coinObj, coinPos, dist = getNearestCoinServer(hrp)
if coinObj and coinPos then
if dist <= maxCoinDistance then
tweenToCoin(hrp, humanoid, coinObj, coinPos)
else
-- Coin is very far away (~2000 studs): do not tween, wait until a coin is near
task.wait(0.35)
end
else
task.wait(0.3)
end
else
task.wait(0.4)
end
else
if activeFarmTween then
pcall(function() activeFarmTween:Cancel() end)
activeFarmTween = nil
end
task.wait(0.25)
end
task.wait(0.03)
end
end)
​local module = {
{
Type = "Toggle",
Args = {"Tween Auto Farm (Coin_Server)", function(Self, state)
tweenAutoFarm = state
if not state and activeFarmTween then
pcall(function() activeFarmTween:Cancel() end)
activeFarmTween = nil
end
end}
},
{
Type = "Toggle",
Args = {"Reset At Full Bag", function(Self, state)
resetAtFullBag = state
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
Args = {"Automatically get gun on drop", function(Self, state)
autoGetDroppedGun = state
end}
},
{
Type = "Toggle",
Args = {"Experimental dropped gun take", function(Self, state)
gunDropTakeExp = state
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
Args = {"Auto-shooting", function(Self, state)
autoShootMurderer = state
end}
},
{
Type = "Slider",
Args = {"Shoot prediction offset", 0, 10, shootOffset, 0.1, function(Self, value)
shootOffset = value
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
if not windowObj or typeof(windowObj.Tab) ~= "function" then
return
end
local tab = windowObj:Tab({ Title = "Murder Mystery 2", Icon = "crosshair" })
for _, entry in ipairs(module) do
local kind = entry.Type
local args = entry.Args
if kind == "Button" and typeof(tab.Button) == "function" then
tab:Button({
Title = args[1],
Callback = args[2]
})
elseif kind == "Toggle" and typeof(tab.Toggle) == "function" then
tab:Toggle({
Title = args[1],
Default = false,
Callback = function(val)
args[2](nil, val)
end
})
elseif kind == "Slider" and typeof(tab.Slider) == "function" then
tab:Slider({
Title = args[1],
Min = args[2],
Max = args[3],
Default = args[4],
Step = args[5] or 0.1,
Callback = function(val)
args[6](nil, val)
end
})
end
end
end
​if typeof(Window) == "table" then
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
