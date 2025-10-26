-- ESX Integration
ESX = nil
TriggerEvent("esx:getSharedObject", function(obj)
    ESX = obj
end)

ESX.RegisterServerCallback("neva-deathscreen:checkPermission", function(source, cb)
    local player = ESX.GetPlayerFromId(source)
    
    if player and player.getGroup() == "fondateur" then
        cb(true)
    else
        cb(false)
    end
end)