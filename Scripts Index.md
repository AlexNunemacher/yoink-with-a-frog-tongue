---
tags: [index]
---
# Scripts Index
Back to [[00 Start Here]] · Systems in [[Systems Index]]

Every script in the Studio place, where it lives, and what it does. New ones use [[Script Template]].

| Script | Type (Server / Local / Module) | Location in Studio | System | Purpose |
|---|---|---|---|---|
| UIController | Local | `StarterPlayer.StarterPlayerScripts` (copy: `Scripts/UIController.client.luau`) | [[UI and HUD]] | Wires every Stud UI ScreenGui: menus ↔ HUD buttons, StudMotion open/close, HUD screen scaling, settings toggles, Frogedex filter, codes, HUD values and timers from `ClientData`, Studio test keys → [[UI Build - Phase 1]] |
| Main | Server | `ServerScriptService` (copy: `Scripts/Main.server.luau`) | Data | Creates `ReplicatedStorage.Remotes`, starts the services, leaderstats (Tongue, Coins), checks SetSetting / RedeemCode (codes list lives here), pond income tick |
| DataService | Module | `ServerScriptService.Services` (copy: `Scripts/DataService.luau`) | Data | DataStore `PlayerData_v1`, key `Player_<UserId>`: load with session lock, reconcile with Template, autosave 60 s, save on leave and shutdown. Falls back to memory if DataStores are off |
| Template | Module | `ServerScriptService.Services.DataService` (copy: `Scripts/DataTemplate.luau`) | Data | The shape of one player's save. Add new fields here; old saves get them automatically |
| PondService | Module | `ServerScriptService.Services` (copy: `Scripts/PondService.luau`) | [[Map Design]] | Gives each joining player a free `Pond_1..8` (Owner attribute + sign), frees it on leave |
| ClientData | Module | `ReplicatedStorage` (copy: `Scripts/ClientData.luau`) | Data | Client copy of the player's data: Get, Changed, ServerNow, SetSetting, RedeemCode |
| ~~MockData~~ | — | deleted (copy kept: `Scripts/MockData.luau`) | [[UI and HUD]] | Phase 1 fake data, replaced by ClientData in Phase 2 |
| StudUI / StudMotion / CheckUIIcons | Module | `ReplicatedStorage` | [[UI and HUD]] | Stud UI Clean Roblox kit (MIT): UI builders, motion, 1,022 icons |
| StudKit.Build | Module | `ServerStorage.StudKit` | [[Map Design]] | Edit-time map builders (studded floors, cliffs, pines, rocks, palette) |
