local NDCore = require '@ND_Core.init'

local activeSalvages = {}
local salvagedVehicleIds = {}
local lastSalvageReport = {}

local function notify(src, message, nType)
    exports['nd-pvp-bridge']:Notify(src, message, nType or 'inform')
end

local function getPlayer(src)
    return exports['nd-pvp-bridge']:GetPlayer(src)
end

local function normalizePlate(plate)
    if not plate then return '' end
    return (tostring(plate):gsub('%s+', '')):upper()
end

local function resolveVehicleEntity(netId)
    local id = tonumber(netId)
    if not id or id <= 0 then return 0 end
    local entity = NetworkGetEntityFromNetworkId(id)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return 0 end
    return entity
end

local function resolveOwnedVehicle(entity)
    if entity == 0 then return nil end

    local vehicleId = Entity(entity).state.id
    local owner = Entity(entity).state.owner
    local rawPlate = GetVehicleNumberPlateText(entity)

    vehicleId = tonumber(vehicleId)
    if not vehicleId or not owner then return nil end

    local row = NDCore.getVehicleById(vehicleId)
    if not row or not row.owner then return nil end

    local plate = row.plate or rawPlate

    return {
        vehicleId = vehicleId,
        citizenid = tostring(row.owner),
        plate = plate,
        plateNormalized = normalizePlate(plate)
    }
end

local function sharedInvRef(citizenid)
    return { id = Config.StashId, owner = citizenid }
end

local function stashItemsToDropPayload(items)
    local dropItems = {}
    if not items then return dropItems end

    for _, item in pairs(items) do
        if item and item.name and item.count and item.count > 0 then
            dropItems[#dropItems + 1] = {
                item.name,
                item.count,
                item.metadata or {}
            }
        end
    end

    return dropItems
end

local function migratePlateStorageIntoShared(citizenid, plate)
    if not Config.MigrateTrunkGloveboxOnOpen or not plate or plate == '' then return end

    local candidates = {
        plate,
        normalizePlate(plate),
        plate:upper(),
        normalizePlate(plate):upper()
    }

    local seen = {}
    for i = 1, #candidates do
        local p = candidates[i]
        if p and p ~= '' and not seen[p] then
            seen[p] = true
            local sources = {
                ('trunk%s'):format(p),
                ('glove%s'):format(p)
            }

            for s = 1, #sources do
                local invId = sources[s]
                local items = exports.ox_inventory:GetInventoryItems(invId)
                if items and next(items) then
                    for _, item in pairs(items) do
                        if item and item.name and item.count and item.count > 0 then
                            exports.ox_inventory:AddItem(sharedInvRef(citizenid), item.name, item.count, item.metadata or {})
                        end
                    end
                    exports.ox_inventory:ClearInventory(invId)
                end
            end
        end
    end
end

local function removeSalvageRecord(dropId)
    if not activeSalvages[dropId] then return end
    activeSalvages[dropId] = nil
    TriggerClientEvent('pvp_vehicle_inventory:client:removeSalvageBlip', -1, dropId)
end

local function removeSalvageInventory(dropId)
    if not exports.ox_inventory:GetInventory(dropId) then return end
    exports.ox_inventory:RemoveInventory(dropId)
end

local function isSalvageEmpty(dropId)
    local items = exports.ox_inventory:GetInventoryItems(dropId)
    if not items then return true end
    return next(items) == nil
end

local function scheduleSalvageCleanup(dropId, lifetimeMs)
    return SetTimeout(lifetimeMs, function()
        if not activeSalvages[dropId] then return end
        removeSalvageInventory(dropId)
        removeSalvageRecord(dropId)
    end)
end

local function createSalvageDrop(owned, coords)
    if not Config.EnableSalvageOnDestroy then return end
    if not owned or salvagedVehicleIds[owned.vehicleId] then return end

    local items = exports.ox_inventory:GetInventoryItems(Config.StashId, owned.citizenid)
    local dropItems = stashItemsToDropPayload(items)
    if #dropItems == 0 then
        salvagedVehicleIds[owned.vehicleId] = true
        return
    end

    salvagedVehicleIds[owned.vehicleId] = true

    local dropId = exports.ox_inventory:CustomDrop(
        Config.SalvageLabelPrefix or 'Fahrzeug-Bergung',
        dropItems,
        vec3(coords.x, coords.y, coords.z),
        Config.SalvageSlots,
        Config.SalvageWeight
    )

    if not dropId then
        salvagedVehicleIds[owned.vehicleId] = nil
        return
    end

    exports.ox_inventory:ClearInventory(sharedInvRef(owned.citizenid))

    local lifetimeMs = math.max(1, (Config.SalvageLifetimeMinutes or 20) * 60 * 1000)
    activeSalvages[dropId] = {
        coords = vec3(coords.x, coords.y, coords.z),
        citizenid = owned.citizenid,
        vehicleId = owned.vehicleId,
        expireTimer = scheduleSalvageCleanup(dropId, lifetimeMs)
    }

    TriggerClientEvent('pvp_vehicle_inventory:client:createSalvageBlip', -1, dropId, {
        x = coords.x,
        y = coords.y,
        z = coords.z
    })

    return dropId
end

CreateThread(function()
    exports.ox_inventory:RegisterStash(
        Config.StashId,
        Config.StashLabel,
        Config.StashSlots,
        Config.StashWeight,
        true
    )
end)

RegisterNetEvent('pvp_vehicle_inventory:server:tryOpenShared', function(netId)
    local src = source
    local player = getPlayer(src)
    if not player then return end

    local entity = resolveVehicleEntity(netId)
    local owned = resolveOwnedVehicle(entity)
    if not owned then
        TriggerClientEvent('pvp_vehicle_inventory:client:openNativeFallback', src, netId)
        return
    end

    if owned.citizenid ~= tostring(player.id) then
        notify(src, 'Das ist nicht dein persönliches Fahrzeug-Inventar.', 'error')
        return
    end

    migratePlateStorageIntoShared(owned.citizenid, owned.plate)
    TriggerClientEvent('pvp_vehicle_inventory:client:openSharedStash', src, Config.StashId)
end)

exports('TryOpenSharedForNetId', function(src, netId)
    local player = getPlayer(src)
    if not player then return false end

    local entity = resolveVehicleEntity(netId)
    local owned = resolveOwnedVehicle(entity)
    if not owned or owned.citizenid ~= tostring(player.id) then
        return false
    end

    migratePlateStorageIntoShared(owned.citizenid, owned.plate)
    TriggerClientEvent('pvp_vehicle_inventory:client:openSharedStash', src, Config.StashId)
    return true
end)

RegisterNetEvent('pvp_vehicle_inventory:server:vehicleDestroyed', function(netId, coords)
    local src = source
    local now = GetGameTimer()
    local last = lastSalvageReport[src] or 0
    if now - last < (Config.SalvageReportCooldownMs or 4000) then return end
    lastSalvageReport[src] = now

    if type(coords) ~= 'table' or not coords.x or not coords.y or not coords.z then return end

    local entity = resolveVehicleEntity(netId)
    local owned = resolveOwnedVehicle(entity)
    if not owned then return end

    local dropId = createSalvageDrop(owned, coords)
    if dropId then
        notify(src, 'Fahrzeug zerstört: Inventar liegt als Bergungs-Loot bereit.', 'error')
    end
end)

RegisterNetEvent('pvp_vehicle_inventory:server:vehicleDestroyedById', function(vehicleId, coords)
    local src = source
    local now = GetGameTimer()
    local last = lastSalvageReport[src] or 0
    if now - last < (Config.SalvageReportCooldownMs or 4000) then return end
    lastSalvageReport[src] = now

    vehicleId = tonumber(vehicleId)
    if not vehicleId or type(coords) ~= 'table' then return end
    if salvagedVehicleIds[vehicleId] then return end

    local row = NDCore.getVehicleById(vehicleId)
    if not row or not row.owner then return end

    local dropId = createSalvageDrop({
        vehicleId = vehicleId,
        citizenid = tostring(row.owner),
        plate = row.plate
    }, coords)

    if dropId then
        notify(src, 'Fahrzeug zerstört: Inventar liegt als Bergungs-Loot bereit.', 'error')
    end
end)

RegisterNetEvent('pvp_vehicle_inventory:server:openSalvage', function(dropId)
    local src = source
    dropId = tostring(dropId or '')
    if dropId == '' or not activeSalvages[dropId] then return end

    local ped = GetPlayerPed(src)
    if ped == 0 then return end

    local pcoords = GetEntityCoords(ped)
    local entry = activeSalvages[dropId]
    if #(pcoords - entry.coords) > ((Config.InteractionDistance or 3.5) + 1.5) then
        notify(src, 'Du bist zu weit vom Fahrzeug-Loot entfernt.', 'error')
        return
    end

    exports.ox_inventory:forceOpenInventory(src, 'drop', dropId)
end)

RegisterNetEvent('pvp_vehicle_inventory:server:tryCleanupSalvage', function(dropId)
    dropId = tostring(dropId or '')
    if not activeSalvages[dropId] then return end

    if isSalvageEmpty(dropId) then
        removeSalvageInventory(dropId)
        removeSalvageRecord(dropId)
    end
end)

local function syncSalvagesForPlayer(src)
    for dropId, entry in pairs(activeSalvages) do
        TriggerClientEvent('pvp_vehicle_inventory:client:createSalvageBlip', src, dropId, {
            x = entry.coords.x,
            y = entry.coords.y,
            z = entry.coords.z
        })
    end
end

AddEventHandler('ND:characterLoaded', function(player)
    if not player or not player.source then return end
    syncSalvagesForPlayer(player.source)
end)

AddEventHandler('ND:characterUnloaded', function(playerSource)
    lastSalvageReport[playerSource] = nil
end)

AddEventHandler('playerDropped', function()
    lastSalvageReport[source] = nil
end)

CreateThread(function()
    while true do
        Wait(30000)

        for dropId in pairs(activeSalvages) do
            if isSalvageEmpty(dropId) then
                removeSalvageInventory(dropId)
                removeSalvageRecord(dropId)
            elseif not exports.ox_inventory:GetInventory(dropId) then
                removeSalvageRecord(dropId)
            end
        end
    end
end)
