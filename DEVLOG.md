# Build log

How the game grew, day by day. The repository was opened on 24 December 2026, near the end of the first chapter; until then the work lived on one computer. From then on every tested build is a commit here. The [live game](https://lofi-snowmother.vercel.app) and the [contract on Sui testnet](README.md#proof) carry their own dates.

| When | What was built |
|---|---|
| **23 Nov 2026** | The project begins in Godot 4.7. A side view and a flat top view are tried and dropped the same day; the game becomes isometric, with a test room, running, attacking and the flash step |
| **24 Nov** | Lofi is drawn, cut into parts and animated. Then the decision that shaped everything after it: characters are modelled in 3D and rendered into inked 2D drawings |
| **25 Nov** | Run, sprint, cape and the five-hit combo with its slam |
| **30 Nov to 1 Dec** | Twenty character sheets: villagers, Ullr and his followers, wolves, mammoth, humans |
| **3 to 5 Dec** | The hand-drawn line and the colours. The combo flows from move to move. The talk box |
| **8 to 13 Dec** | The first village and the training yard, painted over 3D and joined into one map. Health, falling and getting up again, the first wolf, survival's first waves. 174 tests |
| **17 to 18 Dec** | Villagers walk about, children follow each other, everyone turns to look at Lofi. Mouse, keyboard and controller. The HUD |
| **20 to 21 Dec** | The village street, flowing water, the rune stone. Phone controls that each player can move and resize. The menu |
| **21 to 22 Dec** | The rest of the cast in 3D. Wolves hunt as a pack: they circle, strike in turn and get bolder as they get fewer |
| **23 Dec** | First version online. The Move contract goes to Sui testnet, with Google sign-in, sponsored fees and the leaderboard. The road out of the village, the open land with twelve painted tiles, the frozen village gate, fires to rest at, day and night, rain. Music and sound. Travelling from fire to fire |
| **24 Dec** | The boss: the wounded mammoth, hunted by humans, in the Bone Canyon. The vine attack. Yetis that hunt together, a shield yeti and an assassin who comes out of portals. Then in one day: enemies that are dealt anew after every rest, a camp of Ullr's followers, a healing flask, a map of the whole land, Lofi's own page, difficulty that climbs along the trail, the mammoth in survival, the hunt, a second kind of survival across the whole map, and in both kinds of survival the Cowards, humans who circle Lofi with clubs and throw spears. And arctic foxes by the frozen lake, who only run away. In the evening a version for iPhones that fits into the memory Safari gives a page, a button for the whole screen on phones, the opening, seven paintings in which an old yeti tells how it all began, and the way through the village: the chief, a sick child and the merchant, who set Lofi on his path |

**How it is tested:** a suite of game tests plays every rule without a screen, a robot walks the whole trail and fights whoever it meets, another one survives waves for minutes on end, and a hidden browser plays every exported build on a computer and as a phone before it goes online.

**How the difficulty is measured:** other robots can fall. They see most blows coming, but not all, and play the trail, the hunt and survival at different levels ([`tests/soak_trail.gd`](tests/soak_trail.gd), [`tests/soak_waves.gd`](tests/soak_waves.gd), [`tests/soak_hunt.gd`](tests/soak_hunt.gd)). On 24 December they showed that the trail was too easy: one that never took a level came through without a single fall, by hammering one button. Since then a place far above Lofi's level hurts more until he has caught up, the later places hold more enemies, and the stronger ones stop flinching after a few strikes and answer.

| Robot | What happens |
|---|---|
| The trail, never levelling up | falls 1 to 8 times, almost always in the last third |
| The trail, levelling up at the fires | falls once at most |
| The mammoth at level 4, 6, 8 | loses, wins every second time, wins |
| Survival at level 1, 5, 10, 16 | falls in wave 8, 10 to 11, 15, 20 to 21 |
| The hunt | lasts 4 to 12 minutes, longer at a higher level |

