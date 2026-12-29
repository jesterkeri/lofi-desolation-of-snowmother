<p align="center">
  <a href="https://lofi-snowmother.vercel.app">
    <img src=".github/assets/banner.webp" alt="Lofi: Desolation of Snowmother. The game's title screen: Lofi the Yeti in a torn blue cape looks over a frozen valley at night." width="100%">
  </a>
</p>

<h1 align="center">Lofi: Desolation of Snowmother</h1>

<p align="center">
  <b>An isometric action game about Lofi the Yeti, played in your browser.</b><br>
  Follow your best friend's frozen trail through the snow, or hold out in survival and put your score on Sui.
</p>

<p align="center">
  <b><a href="https://lofi-snowmother.vercel.app">Play now</a></b> ·
  <b><a href="https://youtu.be/PNsiRXDPUkU">Watch the demo</a></b> ·
  <b><a href="#proof">Proof on Sui testnet</a></b> ·
  <b><a href="#how-it-meets-the-hackathon">Hackathon</a></b> ·
  <b><a href="#run-it-locally">Run it</a></b> ·
  <b><a href="DEVLOG.md">Build log</a></b>
</p>

<p align="center">
  Reviewing? <a href="https://lofi-snowmother.vercel.app/?survival=open">This link</a> opens survival without playing the story first.<br>
  The first visit loads for 20 to 60 seconds. After that it is quick.
</p>

Lofi: Desolation of Snowmother lets you play the story behind Lofi's ice. It is a prequel to the official lore: the ice age is ending, and only the Ice Gem can bring the cold back. Lofi wants to save just his village with it and let the rest of the world change. His best friend Ullr wants the whole world frozen, and has gone to find it. You fight your way after him with a five-hit sword combo, a dodge roll and a flash step, seen from above like a painted picture book. A survival mode feeds a leaderboard written in **Move on Sui**. Players sign in with **Google (zkLogin through Enoki)** or a Sui wallet, and nobody needs SUI, because the fee is paid for them.

**Built for CLAY Hackathon III · "Build a mini-game featuring Lofi"** ([how it meets the brief](#how-it-meets-the-hackathon)). Snowmother is the yetis' homeland.

## Demo video

<p align="center">
  <a href="https://youtu.be/PNsiRXDPUkU">
    <img src=".github/assets/demo-cover.webp" alt="Watch the demo, 3:46: the wounded mammoth charges at Lofi, who stands in its way with his green sword." width="100%">
  </a>
</p>

Filmed by the game itself. Jump to [the story](https://youtu.be/PNsiRXDPUkU?t=5) · [the village](https://youtu.be/PNsiRXDPUkU?t=46) · [the fights](https://youtu.be/PNsiRXDPUkU?t=75) · [the mammoth](https://youtu.be/PNsiRXDPUkU?t=125) · [survival](https://youtu.be/PNsiRXDPUkU?t=157) · [the leaderboard on Sui](https://youtu.be/PNsiRXDPUkU?t=177).

## At a glance

| | |
|---|---|
| **What it is** | A 2D isometric action game in the browser. No install, no wallet and no account needed to play |
| **Who it's for** | The Lofi community, and anyone with a browser and two free minutes |
| **What you can play today** | The whole first chapter, from the yetis' village over snow, forest and open land to its boss, a wounded mammoth. Whoever has beaten it can play two kinds of survival: waves in the boss's canyon, and a hunt across the whole map |
| **Sui** | [One Move module](move/sources/leaderboard.move) with a shared top 20 board on testnet, Google sign-in, wallet sign-in, sponsored fees |
| **How you control it** | Mouse and keyboard, controller, or touch with [buttons you can move and resize](scripts/ui/touch_editor.gd) |
| **Safety** | The server only pays for [one call it builds itself](web/lib/call.js), nobody can write a score or a name for someone else, and guests can play everything |
| **Proof** | [Real scores on testnet](#proof), 28 Move tests, 149 server tests, 1,043 game tests, 260 tests of survival and the leaderboard, 88 of the tornado |
| **Size** | About 59,000 lines of GDScript, shaders, Move and JavaScript, tests included |
| **Try it** | Open [the game with survival unlocked](https://lofi-snowmother.vercel.app/?survival=open), choose **Survival**, then **The canyon**, defeat one wolf, fall, sign in with Google and look for your name |

### Reviewing? Two minutes are enough

1. **[Play](https://lofi-snowmother.vercel.app/?survival=open):** nothing to install, no account. Survival and its leaderboard open once the story is done. This link opens them at once, for whoever has only two minutes.
2. **What Sui does here:** it holds the survival leaderboard. A Google account becomes a Sui address, the player signs the score, the sponsor pays the fee, and nobody can write a score for someone else ([how it works](#how-it-works)).
3. **[Proof](#proof):** the contract and the first scores on Sui testnet, with their transactions.
4. **[Build log](DEVLOG.md):** how the game grew, day by day, since 23 November. [Two early versions](https://github.com/jesterkeri/lofi-desolation-of-snowmother/releases/tag/old-builds) can be downloaded and played.

With an AI assistant, give it this file and [`web/README.md`](web/README.md), which holds the server's rules, settings and test record. Every claim below links to the code that does it, and the [code map](#code-map) says where each piece lives.

## The problem

Everyone who knows Lofi knows that he was frozen for ten thousand years. Nobody gets to play what happened before.

There is a second problem for a community game with a blockchain in it. A visitor who clicks a link in a post will not install a wallet, find test coins and approve a fee before they have had any fun. Most leave at the first pop-up. Without them a leaderboard stays empty, and an empty leaderboard gives nobody a reason to come back.

## The idea

**Play first.** The page opens on the game's own menu, and everything can be played without an account. Sui comes in at the one moment a player wants it: when they have a score to show.

One run, as a player sees it who has finished the story:

1. Choose **Survival**, then **The canyon**. One wolf comes in wave 1, two in wave 2, a yeti with two mammoth tusks in wave 3.
2. You fall in wave 9 with 11,950 points. The card shows score, wave, defeated enemies and time.
3. Choose **Sign in to put this score on the leaderboard**, then **Google**. There is no seed phrase and no extension.
4. The first time, you choose a player name and one of 15 yeti faces.
5. The score is sent by itself. The card says which place you took, and your row shows your face, your name, the wave you reached and your score.

Those are the real numbers of [a run sent from a phone](https://suiscan.xyz/testnet/tx/D8HZqQfJ9CAMbAeRUnr77FfGfuCeLa3gZGHJWUduihM4) on 23 December, when survival still ran in the village's training yard. The player held no SUI, and the fee was paid by the sponsor.

<p align="center">
  <img src=".github/assets/survival.webp" alt="Survival in the Bone Canyon, wave 30: Lofi slams the ground between two mammoths, and ice falls around him." width="49%">
  <img src=".github/assets/leaderboard.webp" alt="The live leaderboard: Jester is number 1 with wave 9 and 11,950 points." width="49%">
</p>
<p align="center">
  <img src=".github/assets/boss.webp" alt="The boss: Lofi's green blade meets the wounded mammoth in the Bone Canyon, with its health bar on top." width="49%">
  <img src=".github/assets/map.webp" alt="The map in the game menu: the whole land on old paper, from Snowmother Village in the west to the Last Clearing in the east." width="49%">
</p>
<p align="center">
  <img src=".github/assets/forest.webp" alt="The snow forest: a wolf attacks Lofi beside the bones of a huge animal." width="49%">
  <img src=".github/assets/village.webp" alt="Snowmother village at night: Lofi runs past two yeti children below the elder's fire." width="49%">
</p>

### Who can do what

| Question | Answer | Kept by |
|---|---|---|
| Can someone write a score for another player? | No. The player is whoever signed the transaction | [`submit_score`](move/sources/leaderboard.move) |
| Can someone take another player's name? | They can pick the same word, but not change yours. A name is signed by the address it belongs to, and the board shows the short address beside it | [`profiles.js`](web/lib/profiles.js) |
| Can the game's makers change a score? | No. The admin can only remove an entry, and every removal is a public event | [`remove_entry`](move/sources/leaderboard.move) |
| Can a player send a made-up score? | Yes, if it is a possible one. The score comes from the player's browser. The contract refuses runs that can't happen, and the board says that scores are not checked | [limits in the contract](move/sources/leaderboard.move), [the board's text](scripts/ui/score_screens.gd) |
| Can a player make up a hunt? | Only one that is no longer than they have really waited. Our server notes when a hunt begins and refuses more time than has passed since then | [`hunts.js`](web/lib/hunts.js) |
| Does the game see keys or a Google name? | No. It asks Google only for the account's ID, and wallets sign on their own | [`sui_bridge.js`](web/sui_bridge.js), [privacy page](https://lofi-snowmother.vercel.app/privacy.html) |

## How it works

```mermaid
flowchart LR
    subgraph Browser
        G["Godot game<br/>(WebAssembly)"] <--> B["sui_bridge.js<br/>window.LofiSui"]
    end
    B -- "sign in" --> E["Enoki<br/>Google zkLogin"]
    B -- "run or name" --> V["Vercel functions<br/>/api"]
    V -- "limits, names, player count" --> R[("Redis")]
    V -- "sponsor this one call" --> E
    E -- "signed by the player,<br/>paid by the sponsor" --> S[("Sui testnet<br/>leaderboard.move")]
    B -- "read the board" --> S
```

What happens between "send" and "you are number 1":

```mermaid
sequenceDiagram
    actor P as Player
    participant W as Page (sui_bridge.js)
    participant A as /api/sponsor, /api/execute
    participant E as Enoki
    participant S as Sui testnet
    P->>W: score, waves cleared, enemies, time
    W->>A: numbers and address only
    A->>A: rate limits, is this run possible?
    A->>E: the one submit_score call, built by the server
    E-->>A: transaction with the fee paid
    A-->>W: bytes to sign
    W->>W: checks that it is only submit_score, from this player
    W->>A: the player's signature
    A->>E: execute
    E->>S: submit_score
    S-->>W: ScoreSubmitted event with the place
    W-->>P: "You are number 1 on the leaderboard."
```

### Built on

| Piece | What it does here | Where |
|---|---|---|
| **Sui Move** | The shared leaderboard, one best run per player, top 20 | [`move/sources/leaderboard.move`](move/sources/leaderboard.move) |
| **zkLogin with Enoki** | A Google account becomes a Sui address | [`web/sui_bridge.js`](web/sui_bridge.js) |
| **Enoki sponsored transactions** | Pays the fee, for our one call only | [`web/lib/server.js`](web/lib/server.js), [`web/lib/call.js`](web/lib/call.js) |
| **Wallet Standard** | Wallets such as Slush show up in the same sign-in list | [`web/sui_bridge.js`](web/sui_bridge.js) |
| **Sui gRPC** | Reads the board and checks signatures from the player | [`web/sui_bridge.js`](web/sui_bridge.js), [`web/lib/verify.js`](web/lib/verify.js) |
| **Godot 4.7.2** | The game, exported to the web with the Compatibility renderer | [`project.godot`](project.godot) |
| **Vercel Functions, Upstash Redis** | The small server functions, the saved games, the hunt's ranking and the counters | [`web/api/`](web/api) |

## Everything the game does

<details>
<summary><b>Lofi</b>: a five-hit combo, a roll, a flash step and a sprint</summary>

Every number is in [`player_tuning.gd`](scripts/player/player_tuning.gd), the moves are in [`lofi.gd`](scripts/player/lofi.gd).

| Move | What it does |
|---|---|
| **Attack, five hits** | A swing all the way round, a rising cut, a chop into the snow, a spinning leap for twice the damage, and a finisher: Lofi vanishes, hangs in the air and slams down on everything around him for three times the damage. Stop pressing and the chain starts over |
| **Blows find their target** | Push the stick towards somebody, and the next blow, the vines and the tornado go at them. Let go, and it is whoever is nearest. With the mouse the cursor decides. Gold corners show who is meant. Nothing is locked, and there is no button for it ([`soft_target.gd`](scripts/player/soft_target.gd)) |
| **Dodge roll** | Can't be hit in the middle of it. Enemies' bodies stop it. Takes a fifth of his stamina |
| **Flash step** | Covers the same ground, can't be hit, goes straight through enemies. Takes a quarter of his stamina |
| **Sprint** | 1.3 times running speed, for seven seconds at a stretch. Wolves outrun a run, not a sprint |
| **Stamina** | The small bar under his health. Sprints, rolls and flash steps take it, attacks never do. A moment after the last of them it comes back, all of it within three seconds. Whoever sprints until it is empty only runs until he has let go of the button |
| **Vines** | He plants his sword, and thorny vines hurt whoever they reach and hold wolves, yetis and humans for a moment. A mammoth is too strong to be held, but the thorns stay round its legs and go on hurting it. Bought in the village ([`vines.gd`](scripts/player/vines.gd)) |
| **Tornado** | He whirls, and a tornado taller than the mammoth rises in front of him and goes after his enemies by itself. Wolves, yetis and humans are lifted off their feet, carried round and hurt; the mammoth it follows and tears at. It breaks the ice of lakes in its way, with everybody who stands on it. The dearest thing at the workshop ([`tornado.gd`](scripts/player/tornado.gd)) |
| **Abilities grow with him** | At a higher level both come sooner, last longer, reach further and strike faster ([`growth.gd`](scripts/story/growth.gd)) |
| **Healing** | 5% of his health for every enemy beaten. After 4 quiet seconds, 2% a second |
| **Flasks** | Two, filled by a rest at a fire. One gives back 45% of his health. He can run while he drinks, and only a blow in the first moment interrupts him. None in the canyon |

Lofi is drawn in 32 directions when he stands, runs and sprints, and he turns through them instead of snapping.

**His own page** in the menu shows his level, health and what each blow takes. The same numbers jump off whoever he hits, smaller on a thick hide and on somebody far stronger, with a switch in Settings ([`hit_number.gd`](scripts/fx/hit_number.gd)).

</details>

<details>
<summary><b>Survival, the canyon</b>: endless waves, one score, one board</summary>

[`survival.gd`](scripts/modes/survival.gd) runs it, [`survival_waves.json`](data/survival_waves.json) holds the waves. It opens once the story is finished ([`progress.gd`](scripts/story/progress.gd)) and is played in the Bone Canyon, where the mammoth fell: a small level of its own, so nothing else has to load for it.

- Twelve planned waves, from one wolf to a crowd as strong as nine wolves and four yetis. After that every wave is stronger than the last.
- **Who comes is dealt anew in every run,** always with the same total strength: wolves, club yetis, from wave 5 dagger yetis who come out of portals, from wave 7 shield yetis. From wave 6 on the Cowards may come instead of Ullr's yetis.
- **The number of the wave is the level of everybody in it,** and that decides what they take and how hard they hit ([`growth.gd`](scripts/story/growth.gd)). The first waves are for learning. From wave 4 on they also run a little faster.
- **Every tenth wave brings a mammoth,** smaller in health than the story's, with a few wolves that join later. From wave 30 on there are two. They take turns, and one that charges can run into the other ([`mammoth_pair.gd`](scripts/enemies/mammoth_pair.gd)).
- **Points:** 100 for a wolf, 150 for a coward, 200 for a club yeti, 250 for a dagger yeti, 300 for a shield yeti, 1,000 for a mammoth, 50 more when the slam finishes it, and 250 times the wave number for clearing a wave.
- **The story makes Lofi stronger here too.** His level and what he has bought come along ([`progress.gd`](scripts/story/progress.gd)): more health, harder blows, and the vines. A new player starts at level 1.
- **They come from all sides,** from just outside the picture and never twice running from the same one, and only from where they can walk to him. A test throws Lofi against the rocks everywhere and sends enemies out of every corner ([`run_tests.gd`](tests/run_tests.gd)).
- The card at the end offers **Try again**, sending the score, the leaderboard, the profile and the main menu ([`score_screens.gd`](scripts/ui/score_screens.gd)).
- **Challenge a friend:** a link that opens the game with your score to beat ([`challenge.js`](web/public/challenge.js)).

</details>

<details>
<summary><b>Survival, the hunt</b>: chased across the whole map</summary>

[`hunt.gd`](scripts/modes/hunt.gd) runs it. What counts is how long Lofi holds out.

- He starts somewhere out in the land, and party after party picks up his trail: wolves, Ullr's yetis and the Cowards.
- **A new wave begins every 25 seconds, and its number is the level of everybody in it.** It starts at 1 for everybody, so Lofi's own level decides how far he gets. Three are after him at first, up to eight later.
- **From wave 15 on the mammoths come:** one at first, one more every two waves, up to four. They look for a way round the rocks that is wide enough for them, turn round where there is none, and strike one after another while the others come up from other sides ([`mammoth_herd.gd`](scripts/enemies/mammoth_herd.gd), [`ways.gd`](scripts/world/ways.gd)). A frozen lake doesn't carry them. Where no mammoth can follow, everybody else comes in greater numbers.
- He may run wherever he likes. Only the village and the boss's canyon are shut.
- **There are three cold fires.** Lighting one gives health and full flasks, once. Then it burns down for good, and when all three have burnt there is no more help.
- His level and what he has bought count here too, and the story's save stays untouched. The best time is kept in the browser, and for whoever is signed in it goes on [a ranking of its own](#the-hunts-ranking) as soon as the hunt is over ([`hunt_page.gd`](scripts/ui/hunt_page.gd)).

</details>

<details>
<summary><b>The story</b>: from the village to the wounded mammoth</summary>

**New Game opens with the old yeti's story** ([`picture_story.gd`](scripts/story/picture_story.gd)): seven paintings and 72 seconds about why the ice is melting, what Ullr wants to do about it, and why Lofi has to stop him. The words appear as they are spoken, the music steps back while he talks and follows along when a player goes on early, and any player can skip it.

**Then the village sends him on his way** ([`village_path.gd`](scripts/story/village_path.gd), the words in [`village.json`](data/dialogue/village.json)). The chief calls him and sends him up to the training ground first. When the straw dummy lies in the snow he comes back, and they speak about Ullr: Lofi had asked him to use the Ice Gem for their village only and let the rest of the world change, but Ullr believes that yetis stand above every other creature and wants the whole world to stay frozen. A sick child and the merchant are still waiting for a word, then the road is his. A line, the HUD and a dim blue light on the ground, which runs all the way to whoever he should see, say what comes next ([`first_steps.gd`](scripts/story/first_steps.gd)). Until the chief has spoken the gate and the road stay shut, after that nobody has to do anything in order.

Places, fires, fights and people are listed in [`level1.json`](data/story/level1.json) and run by [`story.gd`](scripts/story/story.gd).

| Place | What is there |
|---|---|
| **Snowmother village** | The square with the chief's fire, the training yard with a dummy, a hunter to spar with and things to break, a street over a footbridge with the merchant's workshop, seven villagers who stand, walk or follow each other, and a gate that Ullr froze shut |
| **The snowfield** | An old fire ring to light |
| **The snow forest** | The first fights, always with wolves, one at a time |
| **The hunter's camp** | A yeti hunter who has heard Ullr pass, and a fire |
| **The Thaw and the Rock Spires** | Open land in the rain and among tall rocks, with wolves and Ullr's yetis spread over it, a fire, and a frozen lake that breaks under those who follow you ([`ice_patch.gd`](scripts/world/ice_patch.gd)) |
| **The followers' camp** | Five of Ullr's yetis stand before their tents. They have something to say to Lofi before they fight |
| **The Bone Canyon** | The chapter's end. Seven humans fight a mammoth more than three times Lofi's height, and then it turns on him ([`mammoth.gd`](scripts/enemies/mammoth.gd), [`boss_fight.gd`](scripts/story/boss_fight.gd)) |

- **Fires are save points** ([`save_fire.gd`](scripts/story/save_fire.gd)). Lofi lights them himself. Resting heals him and brings every beaten enemy back.
- **Travel** goes from any fire to the others he has lit, and from one rune stone to the other ([`travel_page.gd`](scripts/ui/travel_page.gd)). It brings the enemies back too.
- **Mork** is what Lofi gets for every enemy he beats in the story ([`growth.gd`](scripts/story/growth.gd)): from 15 for a wolf to 200 for the mammoth, and 15% more for every level the enemy has. He spends it on levels at a fire, up to level 30, or on what the merchant sells at his workshop: vines that hold small enemies for a moment, for 150 mork, and a tornado, for 750. Points only exist in survival.
- **The trail climbs** from level 1 at the edge of the forest to level 12 at its end, and the mammoth waits at level 15. Places Lofi has outgrown follow him, three levels behind.
- **Levels count** ([`growth.gd`](scripts/story/growth.gd)). With every level an enemy gains health, defence, harder blows and poise, which is how much it takes without flinching ([`poise.gd`](scripts/story/poise.gd)). Every kind grows in its own way: at the same level an assassin is the frailest and a shield yeti the toughest. And every level an enemy has over Lofi counts on top of that: his blows do less, and theirs hurt more. Four levels above him it takes nearly twice as many blows, and two or three of its own are his end. Somebody who dodges well can still win; ten levels above nobody can take a single blow. The map and the numbers over the enemies' heads show such places in red. Robots that can fall [measure how hard it is](DEVLOG.md).
- **Everybody shows how strong they are** ([`foe_tags.gd`](scripts/ui/foe_tags.gd)): the level stands over every enemy's head, in red when it is far above Lofi's. The health bar only appears on those who are fighting him, and a shield has a bar of its own. In survival the level is the number of the wave.
- **Nobody stands where they stood before.** After every rest, journey or new level the enemies in the open land are dealt anew ([`shuffle.gd`](scripts/story/shuffle.gd)). Only the forest always belongs to the wolves. One or two wait at a place. A crowd only stands where one can see it coming: at the followers' tents, and under the last spire.
- **Fourteen arctic foxes** live alone, each on ground of its own, from the pond outside the village to the far end of the open land ([`fox.gd`](scripts/world/fox.gd), [`wildlife.gd`](scripts/world/wildlife.gd)). They never bite, they only run. Whoever catches one gets more mork than for a wolf, and a hunter in the village tells Lofi where to look.
- **The map** shows the land Lofi has seen, with its fires, rune stones and names ([`map_page.gd`](scripts/ui/map_page.gd)).
- **Saving** ([`progress.gd`](scripts/story/progress.gd)) keeps the spot, health, level, fires and beaten enemies, and **Continue** brings them back. It saves by itself after a beaten pack, a fire and a fall, every 20 seconds in between, and as you close the page. There is no saving and no resting while something hunts you. The game survives a crash, an update and a browser that forgets, and it [goes with your profile](#the-saved-game) to any device.
- **After the mammoth** a last page thanks the player: this is the beta, and Lofi is still being built ([`ending_page.gd`](scripts/ui/ending_page.gd)). Survival and the hunt are open from then on. **Continue** still leads back into the story, for whoever wants to gain more levels first.

</details>

<details>
<summary><b>Enemies</b>: packs that hunt together, and a boss</summary>

| Enemy | How it fights | Code |
|---|---|---|
| **Dire wolf** (brown, grey, white) | Crouches first, then leaps at where you stood, bites, and is open for a moment | [`dire_wolf.gd`](scripts/enemies/dire_wolf.gd) |
| **Wolf pack** | Runs in as a line, closes a ring around you and strikes from behind: one after another, or two from opposite sides. The fewer are left, the bolder they get | [`wolf_pack.gd`](scripts/enemies/wolf_pack.gd) |
| **Club yeti** | Two mammoth tusks. Swings from close up, leaps from far away. Hit him during the swing's wind-up and it breaks off. Several of them spread out round you, and two may strike at once | [`yeti_mob.gd`](scripts/enemies/yeti_mob.gd), [`yeti_pack.gd`](scripts/enemies/yeti_pack.gd) |
| **Shield yeti** | Nothing hurts him until his shield breaks. Then he stands stunned for a moment and fights on with the spear alone | [`yeti_shield.gd`](scripts/enemies/yeti_shield.gd) |
| **Dagger yeti** | Fast and frail. Cuts twice, or dives into a portal and comes out of a second one behind you, ten times a minute. His blades are poisoned: for ten seconds Lofi loses health every second, more to a stronger assassin. A flask washes it out | [`yeti_dagger.gd`](scripts/enemies/yeti_dagger.gd) |
| **The Cowards** | Humans with clubs and spears who only dare to come as a band. The one with the club runs in and strikes with both hands, the one with the spears keeps his distance and throws. Quick, but two good strikes and one is down. They come after Lofi in both kinds of survival | [`hunter_club.gd`](scripts/enemies/hunter_club.gd), [`hunter_spear.gd`](scripts/enemies/hunter_spear.gd) |
| **The Wounded Mammoth** | Sweeps its tusks, stomps so that ice falls, and has three charges. Step aside late and it runs into the rocks and is dazed. Blows from the side count double. Below 40% of its health it gets angry. Drawn in 32 directions. In survival two may come at once, in the hunt up to four | [`mammoth.gd`](scripts/enemies/mammoth.gd) |

Every attack has a warning you can read. In this chapter of the story the humans only fight the mammoth. In survival they come after Lofi too.

</details>

<details>
<summary><b>Controls</b>: the game notices what you play with</summary>

The key tags on screen follow the last device you touched ([`input_device.gd`](scripts/input/input_device.gd)).

| | Mouse and keyboard | Controller | Touch |
|---|---|---|---|
| Move | Hold left mouse or click a spot, or W A S D | Left stick | Thumbstick |
| Attack | Right mouse, or J | X, aim with the right stick | Attack button, slide off it to aim |
| Dodge roll | Space | B | Roll button |
| Flash step | Q or K | A or RB | Flash button |
| Sprint | Hold Shift | Click the left stick | Sprint button |
| Drink from a flask | F | Right trigger | Flask button |
| Vines, once he has them | R | LB | Vine button |
| Tornado, once he has it | T | Left trigger | Tornado button |
| Talk, light a fire, rest | E | Y | Talk button |
| Map | M | View | Tap the small map |
| Menu | Esc | Start | Pause button |

On phones every button can be moved, resized and made see-through, and the layout is kept ([`touch_editor.gd`](scripts/ui/touch_editor.gd), [`touch_layout.gd`](scripts/ui/touch_layout.gd)).

Phones also have a **Full screen** button in every menu. iPhones give no page the whole screen, only videos get that, so there the game asks for one swipe up, and the browser puts its bars away ([`index.loader.js`](tools/web/index.loader.js)).

</details>

<details>
<summary><b>Sign-in, profile and leaderboard</b>: optional, for playing on elsewhere and for the board</summary>

The game asks the page through [`sui_link.gd`](scripts/net/sui_link.gd) and checks every answer. If the bridge is missing, sign-in switches off and everything else plays.

- **Sign in** from the main menu, the leaderboard or the card after a run, with Google or a Sui wallet that supports testnet. A Google sign-in is remembered after a refresh until it runs out ([`session.js`](web/session.js)).
- **Profile:** a name of 3 to 16 letters or digits and one of 15 faces from the game's own cast. Whoever holds a Mystic Yeti, one of Lofi's own NFTs, can show that one instead: the game finds it on Sui mainnet ([how](web/README.md#mystic-yetis-as-pictures)). Players on a controller can take a made-up name such as "Snow Tusk".
- **Your game goes with you:** sign in on another device and **Continue** is there. Played on both? The main menu asks which game you want, and the other one is put aside ([`saves_page.gd`](scripts/ui/saves_page.gd)).
- **Leaderboard:** two tabs. **The canyon** has place, face, name, the wave the player fell in, and score, and it is on Sui. **The hunt** has how long the player held out, the wave, and Lofi's level, and it is on our own server. Guests can read both. Players without a profile show their short address.
- **Browsers don't open Google's window for a controller button.** The game says so and opens it at the next click or Enter.

</details>

<details>
<summary><b>The world</b>: painted tiles with snow, shadows and light on top</summary>

- **Footprints** stay in the snow behind Lofi. On stairs and bridges he only leaves the snow still on his feet ([`snow_trail.gd`](scripts/world/snow_trail.gd)).
- **Shadows** fall from one light for everybody: characters, trees, huts and rocks. Whoever stands in shade gets darker ([`cast_shadow.gd`](scripts/world/cast_shadow.gd), [`world_shade.gd`](scripts/world/world_shade.gd)).
- **Things break** in the yard after a few hits ([`breakable.gd`](scripts/world/breakable.gd)), and behind a rock or a hut Lofi and his enemies show as a thin outline ([`see_through.gd`](scripts/world/see_through.gd)).
- **Day, night and weather:** a day lasts 24 minutes ([`day_night.gd`](scripts/world/day_night.gd)), it snows in the cold lands and rains in the thaw ([`weather.gd`](scripts/world/weather.gd)).
- **Music and sound:** one lullaby of our own, set for every scene from the menu to the boss, and effects for steps, blades, wolves and wind. The page plays them, not the engine ([`index.music.js`](tools/web/index.music.js), [`index.sound.js`](tools/web/index.sound.js)).
- **A rune stone** in the street wakes and lights up when Lofi comes near ([`rune_stone.gd`](scripts/world/rune_stone.gd)).
- **The land past the village** is loaded tile by tile as Lofi walks and let go behind him ([`outland.gd`](scripts/world/outland.gd)).

</details>

## Under the hood

<details>
<summary><b>The contract</b>: one best run per player, and impossible runs are refused</summary>

[`leaderboard.move`](move/sources/leaderboard.move), tested by [28 Move tests](move/tests/leaderboard_tests.move).

- `submit_score` takes score, waves cleared, enemies defeated and time. The player is the sender. A lower score than your own best changes nothing.
- It refuses a run that can't happen: more than 100 waves, more enemies than the waves can hold, more points than those enemies are worth, or less time than they need to appear.
- The board is one shared object with 20 places, so reading it takes a single request.
- Events: `ScoreSubmitted` with the place taken, and `EntryRemoved`.
- `AdminCap` can call `remove_entry` and nothing else. Without it, 20 made-up scores could fill the board for good.
- [`test_sui.gd`](tests/test_sui.gd) reads the limits out of the Move source and checks the game's own waves and points against them, so a balance change can't quietly make honest runs impossible.

</details>

<details>
<summary><b>Paying the fee</b>: the browser never says what we pay for</summary>

[`server.js`](web/lib/server.js) holds the rules, [`server.test.js`](web/tests/server.test.js) shows each one refusing the bad case.

1. The browser sends five values: address, score, waves, enemies and time.
2. The server checks them against the same limits as the contract and builds the call itself ([`call.js`](web/lib/call.js)).
3. The page takes the returned bytes apart and signs only if they hold a single `submit_score` from this player ([`checkCall`](web/sui_bridge.js)).
4. `/api/execute` accepts only a transaction `/api/sponsor` made, and only once.

| Limit | Value |
|---|---|
| Requests from one network | 6 a minute, 40 a day |
| Scores from one player | 10 a day |
| Scores from everybody | 300 a day |
| Store commands | 1,000,000 a month, then scores and counting stop and the game goes on |

A missing or malformed setting stops all sponsoring.

</details>

<details>
<summary><b>Names</b>: signed by their owner, kept off the chain</summary>

[`profiles.js`](web/lib/profiles.js), tested in [`profiles.test.js`](web/tests/profiles.test.js).

- The player signs a [short plain text](web/lib/profile_text.js) with the name, picture, address and time. It is not a transaction. A Sui node checks the signature ([`verify.js`](web/lib/verify.js)), because only a node can check a zkLogin signature.
- A signature is good for 5 minutes. A player can change the profile 10 times a day.
- Letters with accents and dots work, for example "Ṣadé". Slurs and names that pretend to be the team are refused, and the maker can take a name off.
- Names live in the same Redis store as the counters for 400 days after the last visit. The contract has no field for them.

</details>

<details id="the-saved-game">
<summary><b>The saved game</b>: three copies, and never the wrong one on top</summary>

[`index.save.js`](tools/web/index.save.js) on the page, [`saves.js`](web/lib/saves.js) on the server, tested in [`page_save.test.js`](web/tests/page_save.test.js) and [`saves.test.js`](web/tests/saves.test.js).

- **Three copies:** the game's own file in the browser's database, one in localStorage that is written at once, and one on our server. Safari deletes everything a page has stored after a week without a visit, but not a cookie that comes from the server, so guests find their game again as well.
- **Whose game it is** stands in a sealed cookie that no script can read. A profile proves itself once per browser with a signature over a [short plain text](web/lib/save_text.js). It is not a transaction.
- **Which copy counts:** every game sent gets a tag, and a browser says which tags its game has grown out of. The server never lets a game land on one it doesn't know. The page then takes the newer one, or the player is asked.
- **How we know that nothing gets lost:** a test lets three devices and two people do anything in any order, with lost answers, crashes and wiped browsers, and checks at every step that a game only gives way to one that has grown out of it, or because its player said so. Another opens a real save of every version since the first one.

</details>

<details id="the-hunts-ranking">
<summary><b>The hunt's ranking</b>: every hunt is timed twice</summary>

[`hunts.js`](web/lib/hunts.js), tested in [`hunt.test.js`](web/tests/hunt.test.js) and [`page_hunt.test.js`](web/tests/page_hunt.test.js).

- **When a hunt begins** the page asks our server for a ticket. It says when that was, and it is sealed, so only we can make one. When the hunt is over the ticket comes back with the game's numbers.
- **Refused:** a hunt longer than the time that has passed since its ticket, one with more beaten enemies than the hunt can send, and any second hunt on the same ticket. The numbers come from the player's browser, so somebody can still make one up. But whoever makes up half an hour has to wait half an hour first.
- **Whose hunt it is** stands in the sealed cookie of [the saved game](#the-saved-game). So it takes one signature in a browser's life, and none for each hunt. There is no transaction and no fee.
- **One place for each player,** with their best hunt. The first twenty are shown, and everybody further down reads which number they are.
- **Without a connection** nothing holds up the game. A hunt that began offline can't be ranked, and says so.

</details>

<details>
<summary><b>Counting players</b>: guests count, nobody is tracked</summary>

[`players.js`](web/lib/players.js) counts browsers with a HyperLogLog, a small sketch that is right to about 1% and can't be turned back into a list. The page sends a random number it made up itself. No name, address or IP address is stored. IP addresses are only used as a keyed hash for the rate limits, which are deleted after two days.

</details>

<details>
<summary><b>Loading</b>: the second visit is quick</summary>

- [`index.loader.js`](tools/web/index.loader.js) downloads what the game can't start without behind a living title picture, keeps every file in the browser under its fingerprint, and next time fetches only what changed.
- Enemies and extra drawings come in while you already play ([`late_art.gd`](scripts/boot/late_art.gd)).
- Phones get their own, smaller drawings: 68 MB before the menu opens, 57 MB on an iPhone, instead of 106 MB on a computer. After that, 57 or 153 MB come in the background.
- iPhones close a page that takes too much memory, so they get a lighter one: smaller pictures of the village ([`pack_phone.py`](tools/pack_phone.py)), every file handed straight to the game without a second copy, and the rest only after the start has settled. Measured in Safari's own engine, the page takes about a third less than before and the drawing 60% less, not counting what an empty game needs. If a phone still closes the page, it comes back by itself with less ([`index.loader.js`](tools/web/index.loader.js)).
- What not everybody meets is only fetched when it comes near: the vines, the shield and dagger yetis, and the mammoth with its canyon (53 MB on a phone, 158 MB on a computer).

</details>

<details>
<summary><b>The page's security policy</b>: made anew for every build</summary>

[`make_site.js`](web/make_site.js) puts the release together, writes a Content Security Policy with the fingerprint of the one inline script, and stops if a private key, an `.env` file or the test wallet would get in. Scripts may only come from our own site, and connections only go to our own site, the Sui node and Enoki.

</details>

<details>
<summary><b>The art</b>: painted places, characters rendered to drawings</summary>

Places are first laid out in 3D from the game's camera and then painted over, so walls, shadows and what can hide Lofi come from real shapes. Characters are 3D models rendered into sprite sheets with ink lines and packed by the scripts in [`tools/art/`](tools/art). Those scripts read source files that are not in this repository, so they show the method but don't run from a fresh copy.

</details>

## How it meets the hackathon

The brief, from the announcement of CLAY Hackathon III: *"Build a mini-game featuring Lofi"*. The site adds: *"The Lofi team reviews every submission."* No criteria or weights are published, so this table answers the brief and the [submission form](https://hackathon.lofitheyeti.com/).

| Asked for | How it is met | Check it |
|---|---|---|
| A mini-game | Survival is a full game in a few minutes: waves, score, leaderboard, try again. The story is a whole chapter with a boss | [Play with survival unlocked](https://lofi-snowmother.vercel.app/?survival=open), choose **Survival**, then **The canyon** |
| Featuring Lofi | Lofi is the hero, with his blue cape and green sword, in a prequel to his own lore | [Play](https://lofi-snowmother.vercel.app), choose **New Game** |
| Demo video, 3 to 5 minutes | 3:46, filmed by the game itself | [YouTube](https://youtu.be/PNsiRXDPUkU) |
| The site: *"shipping on Sui Network, learning the Move language"* | A Move contract with 28 tests holds the leaderboard. A Google account becomes a Sui address, and the player signs the score without paying | [Built on](#built-on), [Proof](#proof) |
| Public GitHub repository | This one | [Code map](#code-map) |
| Website (optional) | The game itself | [lofi-snowmother.vercel.app](https://lofi-snowmother.vercel.app) |
| Package ID (optional) | `0x5e9f8a1f83d9af140a7a0b82c9487fba22af47e6fa156057441c46327b9fbd14` on testnet | [Suiscan](https://suiscan.xyz/testnet/object/0x5e9f8a1f83d9af140a7a0b82c9487fba22af47e6fa156057441c46327b9fbd14) |
| Additional documentation (optional) | This file, the web side in depth and the build log | [`web/README.md`](web/README.md), [`DEVLOG.md`](DEVLOG.md) |

## Proof

### On Sui testnet

| When | What | Transaction |
|---|---|---|
| 23 Dec 2026, 02:53 UTC | The contract is published, the board is shared | [`BpWdT5tJ…`](https://suiscan.xyz/testnet/tx/BpWdT5tJi5se62iPckYjqLFET3SNUWZtUD4tjrhaRD53) |
| 23 Dec 2026, 03:03 UTC | First score, 100 points, from a Slush wallet that paid its own fee | [`8YBW9CuC…`](https://suiscan.xyz/testnet/tx/8YBW9CuCZ4woFamxhRviBZGL7ZUEanLRigYbf9W3x198) |
| 23 Dec 2026, 06:14 UTC | 7,050 points with Google sign-in from the live site, fee sponsored | [`GYMnpr7K…`](https://suiscan.xyz/testnet/tx/GYMnpr7KbPDKt6UaEoKagMP9BU4LBVjCs1vKFN3e2Fro) |
| 23 Dec 2026, 15:34 UTC | 11,950 points with Google sign-in on a phone, fee sponsored | [`D8HZqQfJ…`](https://suiscan.xyz/testnet/tx/D8HZqQfJ9CAMbAeRUnr77FfGfuCeLa3gZGHJWUduihM4) |

The board, as it is now: [`0x4bbf4e7b…aa49`](https://suiscan.xyz/testnet/object/0x4bbf4e7ba93fe11a2979052853370e99842de143e5eb6a278e7e29214fe8aa49). The three scores above were made by the team while testing.

### Tests

| Suite | Passing on 29 Dec 2026 | Command |
|---|---|---|
| Contract | 28 | `sui move test` in [`move/`](move) |
| Server, signatures, names, player count, saved games on several devices, the hunt's ranking, Mystic Yetis | 149 | `npm test` in [`web/`](web) |
| The game: movement, combat, enemies, levels, saving, menus, the boss, the hunt, the foxes, the opening, the way through the village, levels, poise, poison and stamina, saves of older versions | 1,043 | [`tests/run_tests.gd`](tests/run_tests.gd) |
| Survival and the leaderboard side of the game, with a stand-in wallet | 260 | [`tests/test_sui.gd`](tests/test_sui.gd) |
| The tornado: whom it lifts and whom it follows, walls, lakes, the gate, and what every level adds | 88 | [`tests/tornado_test.gd`](tests/tornado_test.gd) |

What was tried on the live site, and what was not, is listed in [`web/README.md`](web/README.md#what-has-been-run-and-what-has-not).

## Code map

```text
move/                     the contract
  sources/leaderboard.move
  tests/leaderboard_tests.move
web/                      everything about Sui that is not Godot
  sui_bridge.js           puts window.LofiSui on the page: sign in, send, read, profile
  api/                    the Vercel functions: sponsor, execute, profile, yetis, save (and the hunt's ranking), play, stats
  lib/                    their rules, without framework code, so plain Node can test them
  public/                 privacy page, player numbers, Google's return page
  tests/                  tests, and a local server with a stand-in wallet
  make_site.js            puts a release together
scripts/                  the game, 117 GDScript files
  player/                 Lofi: moves, combo, soft aim, flasks, vines, tornado, drawings, tuning
  enemies/                wolves, yetis, the Cowards (`hunter_*`), the mammoth, and how packs hunt
  modes/survival.gd       the canyon: waves and score
  modes/hunt.gd           the hunt across the map
  story/                  places, fights, fires, levels, who stands where, saving, the boss fight
  world/                  snow, shadows, villagers, foxes, land that loads as you walk
  levels/                 a room, its camera, exits and people to talk to
  props/                  the training dummies
  ui/                     HUD, menus, the map, touch controls, leaderboard screens
  net/                    the game's side of the bridge, and the stand-in for tests
  input/  fx/  boot/      devices, effects and shaders, start-up
data/                     waves, places, dialogue and tuning as text
scenes/                   the levels, built by scripts in tools/
art/                      paintings, sprite sheets, interface, font
tests/                    game tests, and robots that play survival, the hunt and the story
tools/                    build, export, demo and test-browser scripts, and the loading page
  art/                    how the drawings were cut and packed
```

**Read these first:** [`leaderboard.move`](move/sources/leaderboard.move) · [`server.js`](web/lib/server.js) · [`sui_bridge.js`](web/sui_bridge.js) · [`survival.gd`](scripts/modes/survival.gd) · [`hunt.gd`](scripts/modes/hunt.gd) · [`lofi.gd`](scripts/player/lofi.gd) · [`wolf_pack.gd`](scripts/enemies/wolf_pack.gd)

## Run it locally

Nothing in this part needs an account.

**The contract** ([Sui CLI](https://docs.sui.io/guides/developer/getting-started/sui-install), tested with 1.86.1):

```sh
cd move
sui move test
```

**The server and the page script** (Node 22 or newer):

```sh
cd web
npm ci --ignore-scripts
npm test
npm run build
```

**The game** ([Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/), standard version, called `godot` here). The first line imports all the art and takes a few minutes:

```sh
godot --headless --path . --import
godot --headless --fixed-fps 60 --path . --script res://tests/run_tests.gd
godot --headless --fixed-fps 60 --path . --script res://tests/test_sui.gd
godot --path .
```

Outside the browser a stand-in wallet answers, so sign-in and the leaderboard can be tried without the internet. It is never used in a web build ([`pretend_sui.gd`](scripts/net/pretend_sui.gd)).

**The web build** (Windows, with Godot's web export templates and Python). Set your Godot path in [`tools/godot.ps1`](tools/godot.ps1) first:

```sh
powershell -File tools/export_web.ps1
node web/tests/local_server.js build/web pretend
```

Then open http://localhost:3000.

### Your own copy with real sign-in

This part needs accounts: Google Cloud for the client ID, Enoki for sign-in and fees, Vercel for hosting with a Redis store, and a wallet with a little test SUI to publish the contract. The steps are in [`web/README.md`](web/README.md#setting-it-up). The public IDs go at the top of [`sui_bridge.js`](web/sui_bridge.js), and these are set in Vercel:

| Setting | What it turns on |
|---|---|
| `ENOKI_PRIVATE_KEY` | Paying the players' fees (secret) |
| `SUI_NETWORK`, `LOFI_PACKAGE_ID`, `LOFI_BOARD_ID`, `LOFI_BOARD_INITIAL_VERSION` | Which contract the fees are paid for |
| `KV_REST_API_URL`, `KV_REST_API_TOKEN` | Rate limits, names and the player count |
| `LOFI_STATS_PASSWORD` | The page with the player numbers (secret) |

## Honest limits

- **The story is one chapter.** It ends after the mammoth. More of it is being built.
- **Survival opens after the story,** and both leaderboards belong to survival. Reviewers and friends can [open it at once](https://lofi-snowmother.vercel.app/?survival=open).
- **The first visit takes a while:** 20 to 60 seconds in our tests from Lagos.
- **The canyon's leaderboard runs on testnet,** and its scores come from the player's own browser. The hunt's is on our own server: it checks the time, not how well somebody fought.
- **A Google sign-in lasts a day or two,** and wallets have to be connected again after a refresh. That only matters for sending a score: the saved game goes with the profile until you sign out.
- **There is no continuous integration.** The tests above are run by hand before each release.
- **The repository was opened on 24 December,** so the earlier work is in the [build log](DEVLOG.md), not in the commits. With its art it is over a gigabyte: `git clone --depth 1` saves some of it.

## Licence and credits

The code is under the [MIT licence](LICENSE). The art is not: [all rights reserved](ART_LICENSE.md), it is here so the game can be built and judged.

**Made with AI tools.** The paintings and character sheets were made with ChatGPT, the character models with Tripo and the storyteller's voice with Qwen3-TTS, from the maker's own designs and direction. Much of the code was written with Claude.

Lofi the Yeti, his name and his look belong to the Lofi team. This is a fan-made entry for their hackathon.

Third-party code, art and fonts with their licences are listed in [`CREDITS.md`](CREDITS.md): Godot Engine, Crimson Pro, REEBOO's slash shader, Kenney's smoke particles, and the seven Creative Commons models and Poly Haven scans under the paintings. The npm packages are in [`web/package.json`](web/package.json).
