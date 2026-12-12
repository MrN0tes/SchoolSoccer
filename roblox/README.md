# School Soccer for Roblox

The browser game rebuilt for Roblox: the same top-down 2D pitch, players, ball, controls, computer players, intro and goal replays, drawn with Roblox's 2D interface objects.

## Open it in Roblox Studio

1. Download `SchoolSoccer.rbxlx` from this folder.
2. In Roblox Studio: **File > Open from File** and pick `SchoolSoccer.rbxlx`.
3. Press **Play** (F5).
4. To put it on Roblox: **File > Publish to Roblox As** and pick the experience (or create a new one).

If something goes wrong, open **View > Output** and copy any red error lines.

## What's in it so far

- Main menu with Easy / Normal / Hard and Kick off, with the computer playing in the background
- 5-a-side against the computer: 3 minutes, the same physics, passing, shooting, sprinting and computer players as the browser game
- The computer picks one of the 8 formations at random every match
- The intro (tunnel walk-out, line-up, coin toss), GOAL! banners and slow-motion goal replays
- Pause, full time, Play again
- Keyboard (WASD/Arrows, Shift, Space, E, Q, P), touch controls on phones and tablets, and controllers (left stick, A shoot, X pass, Y switch, R1 sprint)

Still to come: My Club, packs, the Market and online matches. On Roblox those use Roblox's own servers and DataStores instead of Firebase.

## How it's built

- `src/SoccerSim.luau` (ModuleScript in ReplicatedStorage): the match: rules, physics and computer players
- `src/SchoolSoccerClient.client.luau` (LocalScript in StarterPlayerScripts): the screen and the controls
- `src/NoCharacters.server.luau` (Script in ServerScriptService): no 3D characters, the game is all on screen
- `build.luau` builds `SchoolSoccer.rbxlx` from `src` with [Lune](https://github.com/lune-org/lune): `lune run build.luau`
- `test/`: Lune tests that play whole matches with no screen, and run the screen script against Roblox's class list
