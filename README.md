# SchoolSoccer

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

## Playing online with a friend

1. Click **Host a game** and send your friend the 5-letter code.
2. Your friend types the code into **Friend's code** and clicks **Join**.

Each of you sees yourself in blue. Online play uses [PeerJS](https://peerjs.com/), so it needs an internet connection.

## Files

- `index.html` - the page and menus
- `style.css` - the look
- `script.js` - the game: physics, computer players, online play
