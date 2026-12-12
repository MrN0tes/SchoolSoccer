# School Soccer

A top-down five-a-side soccer game that runs in the browser. Play the computer, or a friend online.

**Play:** https://mrn0tes.github.io/SchoolSoccer/ (once GitHub Pages is turned on)

## Controls

| Key | Action |
|---|---|
| WASD / Arrows | Move |
| Shift | Sprint |
| Space | Hold to charge, release to shoot |
| E | Pass (to the teammate you're facing, keeper included) |
| Q | Switch to the teammate nearest the ball (keeper included) |
| P / Esc | Pause (not in online games) |

On phones and tablets an on-screen joystick and buttons appear instead.

Every match opens with an intro like a real match: the teams walk out of the tunnel behind the referee, line up, the referee tosses a coin to decide who kicks off, and everyone runs to their positions. Press **Space** or tap the pitch to skip it.

After every goal you get a slow-motion **replay** of the last few seconds before it, with a REPLAY bar like on TV. Press **Space** or tap the pitch to skip it. Online, anyone can skip it for everyone.

## My Club

Click **My Club** on the main menu to manage your team for matches against the computer.

- **Players and OVR:** every player is a card with an overall rating (OVR) and four stats: PAC (speed), SHO (shot power), PAS (passing accuracy) and DEF (strength and stamina). Keepers have DIV, REF, POS and KIC instead. Better stats really change how your players play.
- **Formation:** pick 2-2, 1-2-1, 2-1-1, 1-1-2, 3-1, 1-3, 1-1-1-1 (defender, two midfielders and a forward in one line from goal to attack) or 4 (a flat back four). Click a player on the pitch, then another player or a card from your list, to swap them. Players out of position (red rating and a "!") play worse.
- **Equip best:** puts your highest-rated team for the chosen formation on the pitch in one click.
- **Reset club:** starts over with a new squad, 0 points and a clean record (click twice to confirm).
- **Points:** finish a match against the computer to earn points: **250** for a win, **150** for a draw, **100** for a loss. Quitting a match early earns nothing.
- **Packs:** 500 points buys a pack of 3 random players (bronze, silver, gold or a rare hero), opened with a reveal cut-scene. Your club holds up to 100 players; a pack needs room for its 3, so sell players you don't need to make space.
- **Saving:** your club, points and record save in your browser automatically, so they're still there after you close the tab. They're kept per browser and device.

Your club is only used against the computer. Online 1v1 and 2v2 always use the standard teams.

The computer picks one of the 8 formations at random every match, so each game is different.

## Market

Selling a player in My Club puts them on the **Market**, where everyone playing School Soccer can buy them with their points. You don't get anything when you list a player: you get the points when someone buys them, straight away if your game is open, otherwise the next time you open it. The buyer gets the player in their club.

- **Price:** fixed by OVR, about 7.5% more for every point: OVR 48 costs 25 pts, 65 costs 85, 74 costs 164, 75 costs 176, 85 costs 363 and 94 costs 696.
- **Your players for sale:** up to 10 at a time, shown as (1/10). Listed players leave your club until they're sold. Click **Cancel** to take one back.
- Filter by position and sort by rating, price or newest.

### Setting up the Market

The Market keeps its listings in a free [Firebase](https://firebase.google.com/) database. Until it's set up, the Market says it isn't switched on and selling is paused.

1. Go to the [Firebase console](https://console.firebase.google.com/) and click **Create a project** (Google Analytics isn't needed).
2. In the menu, open **Build > Firestore Database**, click **Create database**, pick a location and start in **production mode**.
3. Open the **Rules** tab, replace everything with the contents of `firestore.rules` and click **Publish**.
4. Go to **Project settings** (the gear icon) > **Your apps**, click the web icon `</>`, give the app a name and click **Register app**. Firebase hosting isn't needed.
5. Copy the `firebaseConfig = { ... }` values into `firebase-config.js`, so it reads `window.SCHOOL_SOCCER_FIREBASE = { apiKey: "...", ... };`

The config values aren't secrets: every Firebase web app has them in its page. Points are kept in each player's browser, so the Market works on trust: someone who edits their browser's data could cheat.

## Playing online with friends

**1v1:** click **Host 1v1** and send your friend the 5-letter code. They type it into **Friend's code** and click **Join**, and the match starts.

**2v2:** click **Host 2v2** and send the code to up to three friends. Everyone who joins appears in the lobby; anyone can **Switch team** while there's room. The host clicks **Start match**. Empty spots are played by the computer, so you can also play 2v1.

Everyone sees their own team in blue. Rings show who is who: yellow is you, light blue is a teammate, white is an opponent. If someone leaves mid-match, the computer takes over their player. Online play uses [PeerJS](https://peerjs.com/), so it needs an internet connection.

## Roblox version

The `roblox` folder has the game rebuilt for Roblox Studio: open `roblox/SchoolSoccer.rbxlx` (see `roblox/README.md`).

## Files

- `index.html` - the page and menus
- `style.css` - the look
- `club.js` - My Club: player cards, formations, points, packs and saving
- `market.js` - the Market: listing, buying and getting paid
- `firebase-config.js` - the Firebase settings for the Market
- `firestore.rules` - the Market's database rules, to paste into Firebase
- `script.js` - the game: physics, computer players, online play
