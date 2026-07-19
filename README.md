# Hang Ypres

**3D real-time strategy — Ypres Salient (1917 composite)**

Trenches, small arms, artillery, tanks, poison gas, and biplanes over Flanders mud.

Built with **Godot 4.7** (GDScript). Touch-first. Self-play learning AI + cinematic director (same studio pattern as Hang Megiddo / Hang Calhoun).

## Play in the browser

**Live game:** [https://drewarrowood.github.io/hangypres/](https://drewarrowood.github.io/hangypres/)

> First load downloads a large WASM pack (~40 MB). Tap/click the canvas once if the browser blocks input or audio.

### Controls

| Input | Action |
|-------|--------|
| Tap unit | Select (Allies) / engage (enemy) |
| Tap ground | Move selected |
| **ATTACK-MOVE** | Advance and fire |
| Pinch / wheel | Zoom |
| Drag / WASD | Pan |
| Space | Pause |
| **P** | Self-play |
| **B** | Paste AI brain |
| **M** | Music |

### Victory

Shatter enemy strength, **hold the enemy trench line** long enough, or win on remaining strength at time limit.

## Desktop / source

```powershell
godot --path godot
# or
godot\launch.bat
```

Re-export web:

```powershell
godot --headless --path godot --export-release "Web" godot/build/web/index.html
# copy runtime files into docs/ (skip *.import)
```

## GitHub Pages

Served from the `docs/` folder on branch `main` (Godot Web export + `.nojekyll`).

## Related

- [Hang Megiddo](https://github.com/drewarrowood/hangmegiddo) — Battle of Megiddo RTS  
- [Hang Calhoun](https://github.com/drewarrowood/hangcalhoun) — 1830 operational wargame  
