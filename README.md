# Yoink with a Frog Tongue: scripts

Luau source for the Roblox experience **Yoink with a Frog Tongue**.
The live copy runs in Roblox Studio; these files are the backup and history. After changing a script in Studio, copy it back here and commit.

| File | Goes in Studio as |
|---|---|
| `Main.server.luau` | `ServerScriptService.Main` (Script) |
| `DataService.luau` | `ServerScriptService.Services.DataService` (ModuleScript) |
| `DataTemplate.luau` | `ServerScriptService.Services.DataService.Template` (ModuleScript) |
| `PondService.luau` | `ServerScriptService.Services.PondService` (ModuleScript) |
| `ClientData.luau` | `ReplicatedStorage.ClientData` (ModuleScript) |
| `UIController.client.luau` | `StarterPlayer.StarterPlayerScripts.UIController` (LocalScript) |
| `YoinkConfig.luau` | `ReplicatedStorage.YoinkConfig` (ModuleScript) |
| `YoinkService.luau` | `ServerScriptService.Services.YoinkService` (ModuleScript) |
| `YoinkClient.client.luau` | `StarterPlayer.StarterPlayerScripts.YoinkClient` (LocalScript) |
| `MockData.luau` | Phase 1 only, no longer in the game |

Details for each script: `Scripts Index.md`.

To push changes: `git add -A`, `git commit -m "..."`, then `git -c credential.helper=manager push`.
