# School Soccer for Roblox

The browser game rebuilt for Roblox: the same top-down 2D pitch, players, ball, controls, menus, cards and screens, drawn with Roblox's 2D interface objects.

## Open it in Roblox Studio

1. Download `SchoolSoccer.rbxlx` from this folder.
2. In Roblox Studio: **File > Open from File** and pick `SchoolSoccer.rbxlx`.
3. Press **Play** (F5).

If something goes wrong, open **View > Output** and copy any red error lines.

### Saving clubs and the Market

Clubs are saved in a DataStore and the Market lives in a MemoryStore. Both only work once the place is on Roblox:

1. **File > Publish to Roblox As** and pick the experience (or create a new one).
2. **Home > Game Settings > Security** and turn on **Enable Studio Access to API Services**.

Without that, the game still runs in Studio, but clubs aren't kept and the full-time message says so.

### Icon and thumbnails

`art/icon.png` (512×512) is the game icon and `art/thumbnail-1.png` to `art/thumbnail-4.png` (1920×1080) are the thumbnails. Upload them on the Roblox Creator Dashboard: open the experience, then **Configure > Places > (the place) > Icon / Thumbnails**.

### Online with friends

Host 1v1 or Host 2v2 gives a 5-letter code. A friend types it under **Friend's code** and presses Join. If they're in a different server of the same game, they're moved to yours. To try it in Studio: **Test > Clients and Servers**, 2 or more players.

## What's in it

- Main menu with Easy / Normal / Hard and Kick off, with the computer playing in the background, and the list of controls
- 5-a-side against the computer: 3 minutes, the same physics, passing, shooting, sprinting and computer players as the browser game; the computer picks one of the 8 formations at random
- The intro (tunnel walk-out, line-up, coin toss), GOAL! banners and slow-motion goal replays, pause, full time, Play again
- **My Club**: club name, points, Team OVR, the 8 formations, the mini pitch to swap players, Equip best, Reset club, all your players with Sell
- **Player packs** for 500 pts with the full opening scene: shaking pack, burst, position and rating clues, the big card, confetti for gold and heroes
- Points for every match against the computer (win 250, draw 150, loss 100)
- **Market**: list up to 10 players, filters, sorting, buying, and the seller gets paid even when they're offline
- **Online**: Host 1v1, Host 2v2 with a lobby (teams, Switch team, Start match), Join by code, rematches; empty spots are played by the computer
- Keyboard (WASD/Arrows, Shift, Space, E, Q, P), touch controls on phones and tablets, and controllers (left stick, A shoot, X pass, Y switch, R1 sprint)

### Differences from the browser game

- Fonts: Roblox can't load Teko or Barlow, so headings use Oswald and text uses Roboto.
- The code box's Copy button selects the code for Ctrl+C: Roblox games can't write to the clipboard.
- Roblox can't blur what's behind a panel, so panels sit on a dark see-through background instead.
- The light beams in the pack scene are made of small pieces instead of a smooth gradient.
- The secret name still works, and its points are kept apart from your real ones, as in the browser.

## How it's built

- `src/SoccerSim.luau` (ModuleScript in ReplicatedStorage): the match: rules, physics, computer players, and the snapshots sent in online matches
- `src/ClubCore.luau` (ModuleScript in ReplicatedStorage): club rules shared by server and screen: cards, formations, ratings, prices
- `src/ClubServer.server.luau` (Script in ServerScriptService): saves clubs, packs, rewards and the Market
- `src/RoomServer.server.luau` (Script in ServerScriptService): online rooms: codes, lobby and running the match
- `src/client/` (LocalScript in StarterPlayerScripts with its ModuleScripts): the screens and the controls
- `src/NoCharacters.server.luau` (Script in ServerScriptService): no 3D characters, the game is all on screen
- `build.luau` builds `SchoolSoccer.rbxlx` from `src` with [Lune](https://github.com/lune-org/lune): `lune run build.luau`

### Tests

- `lune run test/compile.luau`: every script compiles
- `lune run test/sim_test.luau`: whole matches with no screen
- `lune run test/e2e.luau`: the real server scripts and two players' screens together (with stand-ins for Roblox's DataStore, MemoryStore and text filter): club, packs, selling and buying, 1v1 and 2v2 online, rewards
- `SNAP=/some/folder lune run test/e2e.luau` also saves each screen as an HTML page; `node test/screenshots.js /some/folder` turns them into pictures (needs Playwright)
