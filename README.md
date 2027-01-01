# pvp-vehicle-inventory

Shared personal vehicle inventory and salvage drop system for the OLFW PvP server (ND_Core + ox_inventory + vi-hud).

## Features

- **Shared stash** across all owned personal vehicles — one inventory per player, accessible from any personal vehicle
- **Salvage on destroy** — when a personal vehicle is destroyed, its inventory is placed as a ground drop at the crash site with a blip on the map
- **[E] loot prompt** — press E within interaction range to open the salvage drop
- **Auto-cleanup** — drops disappear after 20 minutes if not collected or emptied
- **Trunk/glovebox migration** — one-time migration of classic trunk/glovebox entries into the shared stash on first open

## Dependencies

| Resource | Role |
|---|---|
| `ox_inventory` | Stash and drop management |
| `ox_lib` | TextUI interaction prompt, notification fallback |
| `nd-pvp-bridge` | Server-side notifications (routed through vi-hud when active) |
| `ND_Core` | Player and vehicle data |

**Optional:** `vi-hud` — when running, server notifications (vehicle destroyed, too far away, …) are displayed through vi-hud via `nd-pvp-bridge`. No hard dependency; the resource works without it and falls back to ox_lib notifications.

## HUD / vi-hud Integration

| HUD element | Implementation |
|---|---|
| "Fahrzeug zerstört" / "zu weit entfernt" / "nicht dein Fahrzeug" notifications | `nd-pvp-bridge:Notify` → `ox_lib:notify` → **vi-hud** (patched by txAdmin recipe) with ox_lib fallback |
| `[E] Fahrzeug-Loot bergen` interaction hint | `lib.showTextUI` / `lib.hideTextUI` (ox_lib) — same pattern as `nd-pvp-revive` |
| Salvage blip | GTA native minimap blip |

## Installation

The resource is installed automatically by the txAdmin recipe (`nd-main.yaml`) into `[nd-pvp]/pvp-vehicle-inventory`.

Manual install: place the folder in your server's `resources` directory and add `ensure pvp-vehicle-inventory` to your server config after `ox_inventory`, `ox_lib`, `nd-pvp-bridge`, and `ND_Core`.

## Configuration (`config.lua`)

| Key | Default | Description |
|---|---|---|
| `StashId` | `pvp_personal_vehicle` | ox_inventory stash ID (shared across all personal vehicles per player) |
| `StashLabel` | `Fahrzeug-Inventar` | Display label for the stash |
| `StashSlots` | `50` | Slot count per player stash |
| `StashWeight` | `150000` | Max weight in grams |
| `EnableSalvageOnDestroy` | `true` | Drop stash contents on vehicle death |
| `SalvageLifetimeMinutes` | `20` | Seconds until an uncollected drop is removed |
| `SalvageSlots` | `50` | Slot count for the salvage drop inventory |
| `SalvageWeight` | `150000` | Max weight of the salvage drop |
| `SalvageLabelPrefix` | `Fahrzeug-Bergung` | Label prefix shown on the salvage drop |
| `DestroyedEngineHealth` | `100.0` | Engine health threshold below which a vehicle counts as destroyed |
| `SalvageReportCooldownMs` | `4000` | Min milliseconds between destruction reports per player |
| `InteractionDistance` | `3.5` | Metres within which the [E] prompt appears |
| `InteractionKey` | `38` | FiveM control index for the salvage interaction (38 = E) |
| `InteractionHelp` | `[E] Fahrzeug-Loot bergen` | Text shown in the lib.showTextUI interaction prompt |
| `Blip.enabled` | `true` | Show a minimap blip for each salvage drop |
| `MigrateTrunkGloveboxOnOpen` | `true` | One-time migrate old trunk/glovebox items into the shared stash |

## Exports

### Client

```lua
-- Try to open the shared stash for the vehicle the player is in / near.
-- Returns true when the stash was opened, false otherwise.
exports.pvp_vehicle_inventory:TryOpenSharedVehicleInventory(vehicle --[[ entity handle ]])
```

### Server

```lua
-- Open the shared stash for netId's vehicle on behalf of src.
-- Returns true on success, false when the player doesn't own the vehicle.
exports.pvp_vehicle_inventory:TryOpenSharedForNetId(src, netId)
```
