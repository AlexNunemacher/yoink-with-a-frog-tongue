---
tags: [index]
---
# Scripts Index
Back to [[00 Start Here]] · Systems in [[Systems Index]]

Every script in the Studio place, where it lives, and what it does. New ones use [[Script Template]].

| Script | Type (Server / Local / Module) | Location in Studio | System | Purpose |
|---|---|---|---|---|
| UIController | Local | `StarterPlayer.StarterPlayerScripts` (copy: `Scripts/UIController.client.luau`) | [[UI and HUD]] | Wires every Stud UI ScreenGui: menus ↔ HUD buttons, StudMotion open/close, HUD screen scaling, settings toggles, Frogedex filter, codes, HUD values and timers from `ClientData`, Studio test keys → [[UI Build - Phase 1]] |
| Main | Server | `ServerScriptService` (copy: `Scripts/Main.server.luau`) | Data | Creates `ReplicatedStorage.Remotes`, starts the services, leaderstats (Tongue, Coins), checks SetSetting / RedeemCode (codes list lives here) |
| DataService | Module | `ServerScriptService.Services` (copy: `Scripts/DataService.luau`) | Data | DataStore `PlayerData_v1`, key `Player_<UserId>`: load with session lock, reconcile with Template, autosave 60 s, save on leave and shutdown. Falls back to memory if DataStores are off |
| Template | Module | `ServerScriptService.Services.DataService` (copy: `Scripts/DataTemplate.luau`) | Data | The shape of one player's save. Add new fields here; old saves get them automatically |
| PondService | Module | `ServerScriptService.Services` (copy: `Scripts/PondService.luau`) | [[Pen and Passive Income]] | Free `Pond_1..8` per player; **Living Pond**: walk-in deposit, swap/sell when full, income every second, offline earnings, Slots / Pond Size prompts, sign texts, `PondIncome` billboard, `PondCritters` models, Critters-menu actions (`CritterAction`: To Pond, Sell, Favorite, Sell All; favorites never sold) |
| CritterModels | Module | `ServerScriptService.Services` (copy: `Scripts/CritterModels.luau`) | [[Zones and Rarity]] | Placeholder block models for all 14 critters (wild + pond): `Build(kind, cf, {glow, scale, mutation})`, Golden/Rainbow tints. Also `BuildDecor`, `BuildItem`, `BuildBloom` |
| PondClient | Local | `StarterPlayer.StarterPlayerScripts` (copy: `Scripts/PondClient.client.luau`) | [[Pen and Passive Income]] | Pond critters swim and bob (local), prompts only on your pond, deposit/upgrade sounds, "+X coins" pops |
| CollectionUI | Local | `StarterPlayer.StarterPlayerScripts` (copy: `Scripts/CollectionUI.client.luau`) | [[Zones and Rarity]] | Fills MenuCritters (belly + pond cards, To Pond / Sell / Favorite / Sell All via `CritterAction`) and MenuFrogedex (Critters/Decor tabs, per-zone cards, ??? until caught, odds, buffs, progress) |
| MusicClient | Local | `StarterPlayer.StarterPlayerScripts` (copy: `Scripts/MusicClient.client.luau`) | [[UI and HUD]] | Background smooth jazz playlist (3 free tracks, volume 0.28), follows the Music setting |
| ClientData | Module | `ReplicatedStorage` (copy: `Scripts/ClientData.luau`) | Data | Client copy of the player's data: Get, Changed, ServerNow, SetSetting, RedeemCode |
| YoinkConfig | Module | `ReplicatedStorage` (copy: `Scripts/YoinkConfig.luau`) | [[Catch Mechanic]] | Shared yoink numbers: reach formula (log curve), cooldown, bug types + weights, 14 critters (zone, rarity, weight, emoji), `CrittersInZone`, tug start, Perfect ring timing, mutations, sizes, spawn counts, 5 Decor + 5 Items, respawn times |
| EconomyConfig | Module | `ReplicatedStorage` (copy: `Scripts/EconomyConfig.luau`) | [[Balance and Progression]] | **The balance sheet:** zones (gate, bug value, critter coins, expected Strength), evolutions, pond slots, stat costs/effects, lollipops, tug TapPower/Pull, pity, shop sizing (coin packs, wagon). Change numbers here, not in each system |
| YoinkService | Module | `ServerScriptService.Services` (copy: `Scripts/YoinkService.luau`) | [[Catch Mechanic]] | Spawns bugs (Fly/Butterfly/Dragonfly/Beetle/Golden) and critters by weight per zone in `SpawnArea_*` (into `Workspace.Yoinkables`), Rare/Epic/Legendary pity, checks every yoink (distance, cooldown, busy), bug value by zone + Golden Fly pity, runs tug-of-war (pull from zone/rarity, tap from Strength, instant win when way stronger), Perfect Yoink check, rolls catches, tutorial steps 1–3 |
| YoinkClient | Local | `StarterPlayer.StarterPlayerScripts` (copy: `Scripts/YoinkClient.client.luau`) | [[Catch Mechanic]], [[Frog Abilities]] | Aim + outline, tongue animation, inputs (click / E / R2 / mobile button), Perfect ring, tug meter, **hold to pull** (6 taps/s while held), "+1 👅" popups, bug bobbing, other players' tongues, sounds, bug rides the tongue back. Pickups (decor/items/Blooms) ride back with a pop; magnet auto-yoink tongues (swing removed in Phase 6) |
| MovementClient | Local | `StarterPlayer.StarterPlayerScripts` (copy: `Scripts/MovementClient.client.luau`) | [[Frog Abilities]] | Super Hop (hold Jump to hop ~2× higher), trampolines (`Trampoline` tag + `BouncePower`), local gate barrier + "🔒 Garden: x / 100 👅" sign, `Notice` messages |
| MovementConfig | Module | `ReplicatedStorage` (copy: `Scripts/MovementConfig.luau`) | [[Frog Abilities]] | Super Hop, trampoline and zone-lock numbers; zone areas for the gate check |
| GateService | Module | `ServerScriptService.Services` (copy: `Scripts/GateService.luau`) | [[Map Design]] | Every 0.5 s sends players inside a locked zone (tongue < `RequiredLength`) back to the gate with a `Notice` |
| FrogSounds | Module | `ReplicatedStorage` (copy: `Scripts/FrogSounds.luau`) | [[Catch Mechanic]] | Gameplay sound effects (free Creator Store audio): Thwip, Slurp, Pop, Perfect, Catch, Fail, Grab, Swoosh, Boing, Unlock |
| ~~MockData~~ | — | deleted (copy kept: `Scripts/MockData.luau`) | [[UI and HUD]] | Phase 1 fake data, replaced by ClientData in Phase 2 |
| StudUI / StudMotion / CheckUIIcons | Module | `ReplicatedStorage` | [[UI and HUD]] | Stud UI Clean Roblox kit (MIT): UI builders, motion, 1,022 icons |
| StudKit.Build | Module | `ServerStorage.StudKit` | [[Map Design]] | Edit-time map builders (studded floors, cliffs, pines, rocks, palette) |
