Config = {}

-- Shared stash for all personal vehicles of one citizenid (ox_inventory right panel).
Config.StashId = 'pvp_personal_vehicle'
Config.StashLabel = 'Fahrzeug-Inventar'
Config.StashSlots = 50
Config.StashWeight = 150000

-- When a personal vehicle is destroyed, dump shared stash to a ground salvage drop.
Config.EnableSalvageOnDestroy = true
Config.SalvageLifetimeMinutes = 20
Config.SalvageSlots = 50
Config.SalvageWeight = 150000
Config.SalvageLabelPrefix = 'Fahrzeug-Bergung'
Config.DestroyedEngineHealth = 100.0
Config.SalvageReportCooldownMs = 4000
Config.InteractionDistance = 3.5
Config.InteractionKey = 38 -- E
Config.InteractionHelp = '[E] Fahrzeug-Loot bergen'

Config.Blip = {
    enabled = true,
    sprite = 67,
    colour = 3,
    scale = 0.9,
    shortRange = false,
    name = 'Fahrzeug-Loot'
}

-- Migrate classic trunk/glovebox into the shared stash once when the owner opens it.
Config.MigrateTrunkGloveboxOnOpen = true
