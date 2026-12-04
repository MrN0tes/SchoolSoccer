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
| M | Mute |

On phones and tablets an on-screen joystick and buttons appear instead.

Every match opens with an intro like a real match: the teams walk out of the tunnel behind the referee, line up, the referee tosses a coin to decide who kicks off, and everyone runs to their positions. Press **Space** or tap the pitch to skip it.

## Playing online with friends

**1v1:** click **Host 1v1** and send your friend the 5-letter code. They type it into **Friend's code** and click **Join**, and the match starts.

**2v2:** click **Host 2v2** and send the code to up to three friends. Everyone who joins appears in the lobby; anyone can **Switch team** while there's room. The host clicks **Start match**. Empty spots are played by the computer, so you can also play 2v1.

Everyone sees their own team in blue. Rings show who is who: yellow is you, light blue is a teammate, white is an opponent. If someone leaves mid-match, the computer takes over their player. Online play uses [PeerJS](https://peerjs.com/), so it needs an internet connection.

## Files

- `index.html` - the page and menus
- `style.css` - the look
- `script.js` - the game: physics, computer players, online play
