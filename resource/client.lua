local ESX = nil

-- ragdoll loop state
local Ragdoll = {
  active = false,
  thread = nil
}

-- simple UI controller
local DeathUI = {
  Opened = false
}

-- fetch ESX, push UI config once
CreateThread(function()
  while ESX == nil do
    TriggerEvent("esx:getSharedObject", function(obj) ESX = obj end)
    Wait(0)
  end

  SendNUIMessage({
    type     = "update:config",
    config   = Config,
    configUI = ConfigUI
  })

  SendNUIMessage({
    type = "update:timer",
    time = (Config.DefaultRespawnTime or 0) / 60
  })
end)

-- ragdoll loop on/off
local function SetPlayerRagdollLoop(enable)
  if enable then
    if Ragdoll.active then return end
    Ragdoll.active = true
    if Ragdoll.thread then return end

    Ragdoll.thread = CreateThread(function()
      while Ragdoll.active do
        local ped = PlayerPedId()
        SetPedToRagdoll(ped, 1000, 1000, 0, false, false, false)
        ResetPedRagdollTimer(ped)
        Wait(500)
      end
      Ragdoll.thread = nil
    end)
  else
    Ragdoll.active = false
    local ped = PlayerPedId()
    if IsPedRagdoll(ped) then
      ClearPedTasks(ped)
      SetPedCanRagdoll(ped, false)
      Wait(100)
      SetPedCanRagdoll(ped, true)
    end
  end
end

-- helpers for HUD export (safe if hud resource absent)
local function HudVisible(visible)
  if exports and exports.hud and exports.hud.ToggleVisible then
    exports.hud:ToggleVisible(visible)
  end
end

-- OPEN/CLOSE UI
function DeathUI:Open()
  if self.Opened then return end
  self.Opened = true
  menumortisopen = true -- keep compatibility if other scripts check this

  HudVisible(false)
  if Config.HideRadar then DisplayRadar(false) end

  SetNuiFocus(true, true)
  SetPlayerRagdollLoop(true)

  SendNUIMessage({ type = "deathscreen:open" })

  -- safety: if something blocked focus, retry once
  SetTimeout(500, function()
    if not self.Opened then
      print("[DeathScreen] Retrying open")
      self:Open()
    end
  end)
end

function DeathUI:Close()
  if not self.Opened then return end
  self.Opened = false
  menumortisopen = false

  HudVisible(true)
  if Config.HideRadar then DisplayRadar(true) end

  SetNuiFocus(false, false)
  SetPlayerRagdollLoop(false)

  SendNUIMessage({ type = "deathscreen:close" })
end

function DeathUI.medicUnitShow()
  SendNUIMessage({ type = "medicUnit:show" })
end

function DeathUI.medicUnitHide()
  SendNUIMessage({ type = "medicUnit:hide" })
end

-- Events -> UI
RegisterNetEvent("deathscreen:notifyEMS", function()
  SendNUIMessage({ type = "notified" })
end)

RegisterNetEvent("deathscreen:open", function()
  DeathUI:Open()
end)

RegisterNetEvent("deathscreen:close", function()
  DeathUI:Close()
end)

RegisterNetEvent("deathscreen:medicUnitShow", function()
  DeathUI.medicUnitShow()
end)

RegisterNetEvent("deathscreen:medicUnitHide", function()
  DeathUI.medicUnitHide()
end)

-- NUI callbacks
RegisterNUICallback("deathscreen:end", function(_, cb)
  DeathUI:Close()
  if cb then cb(true) end
end)

RegisterNUICallback("deathscreen:call", function(_, cb)
  local ped = PlayerPedId()
  local x, y, z = table.unpack(GetEntityCoords(ped))
  -- FIX: include Z and send a proper vector3 to the server
  TriggerServerEvent("sunny:ambulance:call", vector3(x, y, z))
  if cb then cb(true) end
end)

RegisterNUICallback("deathscreen:respawn", function(_, cb)
  TriggerEvent("sunny:ambulance:resetFlags")
  TriggerServerEvent("sunny:ambulance:respawn")
  DeathUI:Close()
  if cb then cb(true) end
end)

-- /kill (permission-protected)
RegisterCommand("kill", function()
  if not (Config and Config.AllowKillCommand) then return end
  ESX.TriggerServerCallback("neva-deathscreen:checkPermission", function(allowed)
    if allowed then
      SetEntityHealth(PlayerPedId(), 0)
    else
      TriggerEvent("chat:addMessage", {
        color = {255, 0, 0},
        multiline = true,
        args = {"System", "You don't have permission to use this command."}
      })
    end
  end)
end, false)

-- extra info event for UI
RegisterNetEvent("death:info", function(reason, killerId)
  SendNUIMessage({
    type     = "death:info",
    reason   = reason,
    killerId = killerId
  })
end)

-- report from UI (optional)
RegisterNUICallback("deathscreen:report", function(data, cb)
  if not (Config and Config.Report and Config.Report.Enabled) then
    if cb then cb(false) end
    return
  end
  local msg = (data and data.message) or "Freekill (Report EMS Auto)"
  ExecuteCommand(("%s %s"):format(Config.Report.Command, msg))
  if cb then cb(true) end
end)

-- reset flags sequence used by EMS revive/respawn
RegisterNetEvent("sunny:ambulance:resetFlags", function()
  TriggerServerEvent("sunny:ambulance:resetFlagsSv")

  -- stop ragdoll loop and safely stand up
  SetPlayerRagdollLoop(false)

  local ped = PlayerPedId()
  ClearPedTasks(ped)
  SetPedCanRagdoll(ped, false)
  Wait(100)
  SetPedCanRagdoll(ped, true)

  TaskPlayAnim(
    ped,
    "get_up@directional@movement@from_knees@standard",
    "getup_r_0",
    8.0, -8.0, -1, 0, 0.0, false, false, false
  )
end)

-- ensure anim dict is loaded early
CreateThread(function()
  local dict = "get_up@directional@movement@from_knees@standard"
  RequestAnimDict(dict)
  while not HasAnimDictLoaded(dict) do
    Wait(100)
  end
end)

-- keep player ragdolled on death start
AddEventHandler("esx:onPlayerDeath", function()
  SetPlayerRagdollLoop(true)
end)
