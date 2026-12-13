# Donald Duck: Goin' Quackers — Web Port

A one-game player for **Disney's Donald Duck: Goin' Quackers** (GameCube) that runs in your web browser. It is built on [gamecube-webgpu](https://github.com/alishobeiri/gamecube-webgpu) by Ali Shobeiri, a browser port of the [Dolphin](https://dolphin-emu.org/) emulator: WebAssembly runs the GameCube's CPU, WebGPU draws the picture and Web Audio plays the sound.

**This repository does not include the game.** You need your own copy of the disc image (`.iso`, `.rvz`, `.gcm`, `.gcz`, `.ciso` or `.wia`, or a `.zip` containing one).

## What's different from gamecube-webgpu

- Plays only Goin' Quackers: no game shelf, file picker or drag-and-drop.
- Skips the 3D console screen and boots straight into the game.
- Adds a loading screen with a progress bar (reading the disc, starting the emulator, booting the game) and control tips.
- Asks for your copy of the game once (zip or disc image) and keeps it in the browser, so later visits start right away.
- Works on static hosts such as GitHub Pages.
- Comes with a Windows launcher (`Play.bat`) that stores the game inside the folder and serves it locally.

## Play in your browser

Open the site (for example on GitHub Pages) in Chrome or Edge. The first time, click **Choose game file** and pick your copy of the game: the `.zip` or the disc image inside it. It's read on your computer, never uploaded, and kept in the browser's own storage, so every visit after that starts the game straight away. Clearing the site's data in your browser removes it.

Hosts like GitHub Pages can't send the headers the emulator needs, so a small service worker (`sw.js`) adds them; the page reloads once on the first visit to switch this on.

## Play on Windows with Play.bat

1. Download this repository (**Code → Download ZIP**) and extract it anywhere.
2. Double-click **`Play.bat`**.
3. The first time, it asks for your game file (zip or disc image) and keeps a copy in the `game` folder. After that, the original file is no longer needed.
4. The game opens in a tab of your default browser. Keep the black launcher window open while you play; close it to stop.

Chrome or Edge with a recent graphics card works best (they support WebGPU).

### Optional: cover art

Put a portrait (2:3) image of the box art at `web/img/cover.jpg` and it appears on the loading screen. Without it, the loading screen uses a plain background.

## Controls

| GameCube | Keyboard |
| --- | --- |
| Control stick | Arrow keys (Shift for half tilt) |
| A / B / X / Y | X / Z / S / A |
| L / R / Z | Q / W / D |
| C-stick | I / J / K / L |
| D-pad | T / F / G / H |
| Start | Enter |

A game controller works too: plug it in and press a button. **F5** saves a state and **F7** loads it, **V** toggles fullscreen and **?** shows all controls. In-game saves are kept in the browser.

## Other systems

The hosted page works on any system with Chrome or Edge. To self-host with the game on the server for your own use, put your disc in `game/` (for example `game/goin-quackers.rvz`), create `game/game.json` containing `{"file":"goin-quackers.rvz"}`, and serve the folder with the cross-origin isolation headers the emulator needs (`Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp`), for example with `tools/serve.py` from gamecube-webgpu.

## License and credits

Licensed under [GPL-2.0-or-later](LICENSE), like gamecube-webgpu and Dolphin. The 3D model and controller image come from gamecube-webgpu; see their license files in `web/`. *Donald Duck: Goin' Quackers* is a trademark of Disney and Ubisoft. This project is not affiliated with them and includes none of their game files or artwork.
