local salvageBlips = {}
local openSalvageId = nil
local reportedVehicles = {}
local salvageTextUIShown = false

local function ensureBlip(dropId, coords)
    if not Config.Blip or not Config.Blip.enabled then return end
    if salvageBlips[dropId] then return end

    local blip = AddBlipForCoord(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0)
    SetBlipSprite(blip, Config.Blip.sprite or 67)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, Config.Blip.scale or 0.9)
    SetBlipColour(blip, Config.Blip.colour or 3)
    SetBlipAsShortRange(blip, Config.Blip.shortRange == true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(Config.Blip.name or 'Fahrzeug-Loot')
    EndTextCommandSetBlipName(blip)

    salvageBlips[dropId] = blip
end

local function removeBlip(dropId)
    local blip = salvageBlips[dropId]
    if not blip then return end
    if DoesBlipExist(blip) then
        RemoveBlip(blip)
    end
    salvageBlips[dropId] = nil
end

--- Used by dual-weaponwheel (and others): open shared stash for owned personal vehicles.
---@param vehicle number
---@return boolean handled
local function tryOpenSharedVehicleInventory(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then
        return false
    end

    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    if not netId or netId == 0 then
        return false
    end

    -- Only attempt shared stash when vehicle looks personal (state vehicleid).
    local vehicleId = Entity(vehicle).state.vehicleid
    if not vehicleId then
        return false
    end

    TriggerServerEvent('pvp_vehicle_inventory:server:tryOpenShared', netId)
    return true
end

exports('TryOpenSharedVehicleInventory', tryOpenSharedVehicleInventory)

RegisterNetEvent('pvp_vehicle_inventory:client:openSharedStash', function(stashId)
    if not stashId then return end
    exports.ox_inventory:openInventory('stash', stashId)
end)

RegisterNetEvent('pvp_vehicle_inventory:client:openNativeFallback', function(netId)
    netId = tonumber(netId)
    if not netId then return end
    exports.ox_inventory:openInventory('trunk', { netid = netId })
end)

RegisterNetEvent('pvp_vehicle_inventory:client:createSalvageBlip', function(dropId, coords)
    dropId = tostring(dropId or '')
    if dropId == '' or not coords then return end
    ensureBlip(dropId, coords)
end)

RegisterNetEvent('pvp_vehicle_inventory:client:removeSalvageBlip', function(dropId)
    dropId = tostring(dropId or '')
    if dropId == '' then return end
    removeBlip(dropId)
    if openSalvageId == dropId then
        openSalvageId = nil
    end
end)

local function reportDestroyedVehicle(vehicle)
    if not Config.EnableSalvageOnDestroy then return end
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return end

    local vehicleId = Entity(vehicle).state.vehicleid
    if not vehicleId then return end

    local key = tostring(vehicleId)
    if reportedVehicles[key] then return end
    reportedVehicles[key] = true

    local coords = GetEntityCoords(vehicle)
    local netId = NetworkGetNetworkIdFromEntity(vehicle)

    if netId and netId ~= 0 then
        TriggerServerEvent('pvp_vehicle_inventory:server:vehicleDestroyed', netId, {
            x = coords.x,
            y = coords.y,
            z = coords.z
        })
    else
        TriggerServerEvent('pvp_vehicle_inventory:server:vehicleDestroyedById', vehicleId, {
            x = coords.x,
            y = coords.y,
            z = coords.z
        })
    end
end

local function isVehicleDestroyed(vehicle)
    if not DoesEntityExist(vehicle) then return true end
    if IsEntityDead(vehicle) then return true end

    local engine = GetVehicleEngineHealth(vehicle)
    local body = GetVehicleBodyHealth(vehicle)
    local threshold = Config.DestroyedEngineHealth or 100.0

    if engine <= threshold and body <= threshold then
        return true
    end

    if engine <= 0.0 then
        return true
    end

    return false
end

-- Scan nearby personal vehicles for destruction → salvage drop.
CreateThread(function()
    while true do
        local sleep = 1000
        local ped = cache.ped
        local pcoords = GetEntityCoords(ped)
        local pool = GetGamePool('CVehicle')

        for i = 1, #pool do
            local vehicle = pool[i]
            if DoesEntityExist(vehicle) and NetworkGetEntityIsNetworked(vehicle) then
                local vehicleId = Entity(vehicle).state.vehicleid
                if vehicleId then
                    local dist = #(pcoords - GetEntityCoords(vehicle))
                    if dist < 120.0 then
                        sleep = 500
                        if isVehicleDestroyed(vehicle) then
                            reportDestroyedVehicle(vehicle)
                        end
                    end
                end
            end
        end

        Wait(sleep)
    end
end)

-- E interaction near salvage blips / drop coords.
CreateThread(function()
    while true do
        local sleep = 750
        local ped = cache.ped
        local pcoords = GetEntityCoords(ped)
        local nearestId, nearestDist = nil, Config.InteractionDistance or 3.5

        for dropId, blip in pairs(salvageBlips) do
            if DoesBlipExist(blip) then
                local bcoords = GetBlipCoords(blip)
                local dist = #(pcoords - bcoords)
                if dist <= nearestDist then
                    nearestDist = dist
                    nearestId = dropId
                end
            end
        end

        if nearestId then
            sleep = 0
            if not salvageTextUIShown then
                lib.showTextUI(Config.InteractionHelp or '[E] Fahrzeug-Loot bergen')
                salvageTextUIShown = true
            end

            if IsControlJustPressed(0, Config.InteractionKey or 38) then
                TriggerServerEvent('pvp_vehicle_inventory:server:openSalvage', nearestId)
                Wait(400)
            end
        else
            if salvageTextUIShown then
                lib.hideTextUI()
                salvageTextUIShown = false
            end
        end

        Wait(sleep)
    end
end)

RegisterNetEvent('ox_inventory:openInventory', function(invType, data)
    if invType == 'drop' then
        local dropId = type(data) == 'table' and data.id or data
        dropId = dropId and tostring(dropId) or nil
        if dropId and salvageBlips[dropId] then
            openSalvageId = dropId
        else
            openSalvageId = nil
        end
        return
    end

    openSalvageId = nil
end)

RegisterNetEvent('ox_inventory:closeInventory', function()
    if not openSalvageId then return end
    local dropId = openSalvageId
    openSalvageId = nil
    TriggerServerEvent('pvp_vehicle_inventory:server:tryCleanupSalvage', dropId)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= cache.resource then return end
    for dropId in pairs(salvageBlips) do
        removeBlip(dropId)
    end
    if salvageTextUIShown then
        lib.hideTextUI()
        salvageTextUIShown = false
    end
end)
