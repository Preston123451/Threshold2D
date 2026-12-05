# THRESHOLD

*A top-down Backrooms survival horror game. The 2D game of the [THRESHOLD Minecraft mod](https://github.com/Preston123451/Threshold).*

> **Threshold Recovery Corp.** is hiring. You'll be sent into the Backrooms with a bodycam,
> a flashlight and a pager. Get footage. Get out. Get paid.
> TRC is not responsible for what follows you home.

**▶ Play in your browser:** https://preston123451.github.io/Threshold2D/ (works on phones too)
**⬇ Download:** [Windows / Linux / Mac](https://github.com/Preston123451/Threshold2D/releases/latest) (the desktop version updates itself)

![Level 0](docs/level0.png)

## How it plays

1. **Take a contract** at the TRC Field Office, buy supplies at the **Supply Terminal**, and pack them.
2. **Deploy.** You start in Level 0. Find an **Exit Door** to go deeper. Watch out for **Door Mimics**.
3. **Film everything.** Footage of entities is what TRC pays for. First-ever footage pays double.
4. **Extract** by answering a ringing **payphone** and surviving until TRC pulls you out. Or push your luck and go deeper.
5. **Die**, and you lose your pack. TRC pays 30% for the recovered bodycam.
6. **Upgrade** your flashlight, battery, camcorder, shoes, vest, backpack and nerves. Climb the ranks from Trainee to Site Lead.
7. At the very bottom is **Level !**, and past it **THE THRESHOLD**: a causeway across a sunset sea. At the end is the Door. There are two endings.

After your first extraction, some nights a **Nightmare** follows you home. Survive until dawn, or shove it until it breaks. A Dreamcatcher keeps it away.

| | |
|---|---|
| ![Closing Time](docs/closing-time.png) | ![Parking Deep](docs/parking-deep.png) |
| ![Blue Hour](docs/blue-hour.png) | ![TRC Field Office](docs/hq.png) |

## Levels

| # | Level | |
|---|---|---|
| **0** | The Yellow Rooms | The endless maze. Atriums, flooded rooms, cubicle farms, offices. |
| **1** | The Warehouse | Storage aisles, container yards, puddles. Crates that bite. |
| **2** | Pipe Tunnels | Cramped and hot. Steam vents. Holes in the floor go down. |
| **3** | Parking Deep | Sodium lights and abandoned cars. Don't set off an alarm. |
| **4** | Hotel Vacancy | Red-and-gold corridors, a grand lobby. Not every door leads to a room. |
| **5** | Static Office | Cubicles, CRTs, glass conference rooms. Hide under the desks. |
| **6** | Closing Time | A dead mall. The mannequins move when the lights flicker. |
| **7** | Blue Hour | A school at dusk. The Hall Monitor is always on duty. Hide in a locker. |
| **8** | Research Facility | TRC's own site. The containment cells aren't all empty. |
| **9** | The Poolrooms | White tile, warm water. Nothing hunts you here. |
| **?** | Drained | Under the Grand Natatorium. The deep end is not empty. (boss) |
| **!** | Run | One long red corridor. RUN. |
| **∞** | THE THRESHOLD | A causeway across a sunset sea. At the end, the Door. |
| **6** | Lights Out | No lights. There never were. (secret: noclip and you might land here) |
| **974** | Kitty | Pastel walls, soft carpet, cats. (secret: look for a pink EXIT sign) |

## Entities

Stalker · Smiler · Hound · Lurker · Party Guest · Hollow · Wanderer · Faceling · Carpet Crawler · Flicker · Ceiling Watcher · Camera Man · Mannequin · Hall Monitor · Specimen · Nightmare · The Deep End — and the mimics: Door Mimic, Crate Mimic, Wanderer Mimic, Contractor Mimic. Every one has a tell. The **Entity Archive** fills in as you film them.

## Also

- **12 VHS tapes** hidden through the levels tell you what TRC really wants.
- **Night Shift**: endless random levels that keep getting harder.
- **Daily Deployment**: everyone gets the same levels today.
- **TRC Bulletin**: a daily bonus contract that pays double.
- 25 commendations, Easy / Normal / Hardcore, sanity and hallucinations, blackouts, hiding, sitting, noclipping, Wanderers to trade with, lost contractors to rescue.
- Items: Almond Water, batteries, med kits, glowsticks, flares, flashbulbs, Calm Pills, Noise Makers, the TRC Locator, Extraction Beacons, Noclip Charges, Golden Almond Water, Dreamcatchers.
- Minimap, full map, and a bodycam photo button (F12) that saves a still with the overlay burned in.
- Bodycam look: REC overlay, timestamp, scanlines, static, camera shake. Every effect can be turned off in Settings.
- Keyboard + mouse, gamepad, and touch controls.

## Controls

| Key | Action |
|---|---|
| WASD | move |
| Shift | sprint (Hounds hear it) |
| Ctrl / C | sneak (quiet). Push into a wall while sneaking to noclip |
| Mouse | aim your flashlight |
| F | flashlight |
| Right-click / Q | hold to film |
| E | use (doors, crates, phones, chairs, lockers, trade) |
| Space | shove |
| 1-8 | items |
| Tab / M | map |
| F12 | bodycam photo |
| Esc | pause |

## Building

Made with [Godot 4.7](https://godotengine.org). All art, sound and music are generated in code; there are no asset files.

```
godot --path .                                  # run it
godot --headless --path . -- --autotest         # tests
sh tools/release.sh vX.Y.Z                      # build + publish a release
sh tools/deploy_pages.sh                        # publish the web version
```

## License

All Rights Reserved. You may download and play THRESHOLD. Do not reupload it or reuse its code or assets without permission.
