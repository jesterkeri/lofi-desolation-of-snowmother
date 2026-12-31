# Sign-in, runs on Sui and the leaderboards: the web side

The Sui part of the game that is not Godot. The contract is in `../move`. This folder is meant to be the Vercel project's root folder.

| File | What it is |
|---|---|
| `sui_bridge.js` | Puts `window.LofiSui` on the page: wallets, Google sign-in, telling Sui of a run while it is played, claiming it, reading the leaderboards |
| `api/run.js`, `lib/runs.js` | A run of survival on Sui: opened, told wave by wave, ended, and taken off a leaderboard (password). The rules, without any package |
| `api/sponsor.js`, `api/execute.js` | The two server functions with which a player claims a run, and we pay the gas |
| `lib/chain.js` | What the server does on Sui, as the contract's `referee`: writes the runs, and says who may claim one |
| `lib/ids.js` | Where everything is on Sui. Public. The server, the page and `proof.html` read the same file |
| `lib/run_types.js` | The shapes of `../move/sources/runs.move`, for reading them |
| `public/proof.html`, `proof.js`, `proof.css` | The page on which everybody can look at the runs. It asks Sui's public index and not our server |
| `lib/check_run.js` | What that page works out again in the visitor's browser |
| `tools/make_proof_art.py` | Cuts its pictures out of the game's own |
| `api/profile.js`, `lib/profiles.js` | The players' names and pictures: read, save (signed by the player), take away (password) |
| `lib/profile_text.js` | The text a player signs for that. The page and the server both build it from here |
| `lib/verify.js` | Asks a Sui node whether that signature is real |
| `api/yetis.js`, `api/yeti.js`, `lib/yetis.js` | Mystic Yetis as players' pictures: which ones an address holds, and the small picture of one |
| `lib/yeti_picture.js` | Makes that small round picture out of the big one. Only this needs the package `sharp` |
| `api/save.js`, `lib/saves.js` | The players' saved games: a guest's under a random number in a cookie, a profile's under its address |
| `lib/save_text.js` | The text a player signs once in a browser, so that the saved game goes with the profile |
| `../tools/web/index.save.js` | The page's part of that: which copy of a saved game counts. It belongs to the game's export and works without a server too |
| `session.js` | Is a remembered Google sign-in still good? |
| `tools/make_faces.py` | Cuts `art/ui/faces/faces.png` from the game's character sheets |
| `lib/server.js` | What all functions share: settings ("missing = nothing is written or paid"), caps, the counter store |
| `public/privacy.html` | What the game keeps about a player. Google wants it. Change it when that changes |
| `public/auth.html` | The empty page Google's window comes back to |
| `api/play.js`, `api/stats.js`, `lib/players.js` | Counting players and runs, guests too |
| `public/play_count.js` | The part of that on the page: a random number per browser, nothing else |
| `public/challenge.js` | "Beat my score": makes and reads the link a player sends to a friend. Survival opens after the story, and a friend who hasn't finished it is told so |
| `/?judge` (also `/judge`, and `/?survival=open` from before) | Not a file but the judges' link: the game's loader (`tools/web/index.loader.js`) says what there is to see and fetches the mammoth first, and `scripts/story/judge.gd` lends a level 15 Lofi and opens the page with every part of the game. Survival then stays open in that browser |
| `public/numbers.html` | The page with the numbers, behind a password |
| `tests/*.test.js` | The rules, each shown refusing the bad case |
| `tests/local_server.js` | The site on this computer, at http://localhost:3000, with counters in memory |
| `tests/fake_chain.js` | A pretend Sui with kiosks and yetis in them, for the tests and for that local server |
| `tests/fake_sui.js`, `seed_runs.js` | A pretend Sui with the hall and some runs in it: the contract's rules once more, in JavaScript |
| `tests/on_chain.mjs`, `station.js` | The real contract and this server on a real Sui network that runs on this computer. By hand, not part of `npm test` |
| `tests/signin.html`, `signin.js` | The real sign-in without a survival run first. Local only |
| `tests/slush.html`, `slush_page.js` | Shows the contract to a wallet, to flag it for review. Local only |
| `tests/pretend_page.js` | A stand-in wallet for that local server only. Never copy it into `public/` |

In the game: `scripts/net/save_link.gd` (hands the saved game to the page and takes a newer one in), `scripts/ui/saves_page.gd` (two games: which one?), `scripts/net/sui_link.gd` (asks the page, checks every answer), `scripts/net/pretend_sui.gd` (stand-in for the editor and tests, never used in a web build), `scripts/net/play_count.gd`, `scripts/ui/score_screens.gd` (end of a run, sign-in list, profile, leaderboard), and `scripts/ui/yeti_faces.gd` (the pictures of players' yetis).

## What has been run, and what has not

Last changed on 31 December 2026. Times are Lagos time (UTC+1).

**Runs on Sui, on the live site since 29 December, 22:18, with small updates at 23:10 and 23:29 on 30 December at 06:26, 09:34 and 10:19 and on 31 December at 00:18, 09:52, 10:13 and 15:43:**
- **Every file** is the one that was built and tested, byte for byte. The engine comes packed (`Content-Encoding: br`), and `/judge` leads to the judges' link.
- **The referee, through Enoki's sponsor:** a run opened, two waves told, a made-up wave refused because its time was ahead of Sui's clock, the run closed, the same message a second time without harm, and a claim made ready for signing. A request from another website is refused.
- **Whole runs as a guest,** from the judges' link in hidden Chrome: in the canyon until he fell in wave 5 (3,850 points on the card, on Sui and on the proof page), a longer one until wave 13 (30,850 points, [run 8](https://lofi-snowmother.vercel.app/proof.html#0x1bac6f568af1316cbe186934868a493db5cbc8fbe75cc9e7531a6bfda611c3e8)), and a hunt until wave 4 (1:37). Sui heard of every wave a moment after it was over, and the proof page says yes to all of it.
- **The judges' link** by keys, as a phone, and in Safari's engine as an iPhone: the mammoth, the canyon, the hunt, the map, the leaderboard. First visits from Lagos: ready after 17 seconds on a computer, 21 on a phone, 25 in Safari's engine, and up to 45 with three browsers loading at once.
- **Found there at 22:18, mended at 23:10:** a hunt told Sui Lofi's level before he had it, so [run 7](https://lofi-snowmother.vercel.app/proof.html#0x0731ab2bd30596b1702e3b41780b5b7f4cc33e34805b016649f93d1fce7199a3) says "level 1". And the card after a run had no way to its own proof.
- **The build of 23:10,** played there again: a hunt by keys ([run 11](https://lofi-snowmother.vercel.app/proof.html#0x50cc656728deb1956d24a617b337e27aadb1a897f6cffc9942ccc9616951af72), level 15), the canyon as a phone (run 10) and as an iPhone in Safari's engine (run 9). Each time **See the proof on Sui** opened the proof of that very run beside the game. While run 8 was played, its proof page grew wave by wave.
- **Found there after 23:10, mended at 23:29:** one of about fifteen first visits took 143 seconds instead of 16 to 27, because the last four megabytes, all of them sounds, crawled in over a broken connection. The start waits five seconds for sounds alone now, and they join in when they arrive. On such a line made on purpose it takes 21 seconds, and before it more than 95.
- **A player with a wallet, 29 December, 23:51:** signed in, chose a name, put a hunt on the leaderboard ([8:50](https://lofi-snowmother.vercel.app/proof.html#0x282fa286916112a005a6cdf73ca612773c72e584179ed4c0d138056e6ca3d17f)) and eleven minutes later a canyon run ([68,150 points](https://lofi-snowmother.vercel.app/proof.html#0xe50453cd0e546cd848a4ce63b679df5c50128a24e0c1f950515207e9a29454e9)). The wallet signed both, the sponsor paid. They found one flaw: the leaderboard always opened on the canyon's tab, which was still empty, while they stood on the hunt's. Now it opens on the kind that was played last, or where the player stands, or where anybody stands.
- **A player with Google, 30 December, 00:07:** a first run at level 1 took its place on the canyon's leaderboard ([3,550 points](https://lofi-snowmother.vercel.app/proof.html#0x318e83144f3c76f54418ae63f372d7ebaca8d30b8773081771af7b91b2dacfbc)). Twelve minutes later a better one at level 17 took its place, and number 1 ([83,800 points, wave 21](https://lofi-snowmother.vercel.app/proof.html#0x04a59148b80af39a2e666722757c7100e164b4a1d11b79566d763a18e9110088)). The sponsor paid both times.
- **The build of 30 December, 06:26,** with both of what these two showed: the leaderboard opens where the player is to be found, and a sign springs up when a run takes its place. Every live file is again the one that was tested. Played there: the judges' link by keys, as a phone and in Safari's engine as an iPhone, and the start of the story with a controller alone. The sign itself was tried here with stand-in players, by keys, by controller, by touch and with a Mystic Yeti as the picture; on the live site it waits for the next player who takes a place.
- **The build of 30 December, 09:34:** the hackathon's form holds the normal link, so that one leads judges to theirs now, by a line in the main menu and a plate on the loading screen (`node tools/web_probe.mjs door`). Tried on the finished build by keys, by controller alone, as a phone and in Safari's engine as an iPhone, and on the live site by keys. On narrow phones the proof page keeps each wave on one line.
- **The build of 30 December, 10:19:** Lofi answers the stick at once, and a phone's tap anywhere on the attack button strikes where the stick points (`tests/probe_controls.gd` measures both). The contract's rules hold as before: nobody strikes faster, and robots with these controls get as far as they did. Played on the finished build by the game's maker with a controller, and by the checks as a phone, in Safari's engine as an iPhone and with a controller alone.
- **The build of 31 December, 00:18:** the stone golem. He makes Lofi stronger, so the contract's limits were looked at again: the fastest robots at level 30 with him need at least twice as long for a wave of the canyon as `runs.move` asks for, so no fair run is refused. Before it went live: every test, the judges' link on a computer and a phone, and a saved game of the build before, which loads and goes on. Played on the live site: the judges' link with the golem in the canyon until wave 1 was cleared, the map as an iPhone in Safari's engine, and the menu. Not tried: a real phone.
- **The build of 31 December, 09:52:** the same game with 18 MB less to download before the menu. Nine of our own test pictures had slipped into the main file of the build before, and a few pictures of this website had been in it for days. `tools/check_pack.mjs` looks into every finished build now and stops a release that holds anything but the game.
- **The build of 31 December, 10:13:** another 18 MB less before the menu on a computer, 82 MB in all, and 50 on an iPhone. The drawing files carry no shrunken copies of their sheets any more (`tools/squeeze_packs.mjs`), and a shader reads the full ones more finely where a character is shown small (`scripts/fx/fine.gdshaderinc`). Before it went live: every test, the judges' link by controller and in Safari's engine, the golem on an Android phone, a saved game of the build before, a slowed-down phone in a fight beside the build before, and an iPhone's memory.
- **The build of 31 December, 15:43:** what a second review from outside had proved. Only the tab in which somebody began to play last keeps the game (`tools/web/index.save.js`), "Saved" is only said when it is true, a file that doesn't come holds up no other, a line that always breaks at the same place ends in a message, and a second tab on a phone is no longer taken for a crash (`tools/web/index.loader.js`). The proof page and the privacy page say what happens to runs that can't reach Sui. Before it went live: every test, two tabs, two devices, a crash, a forgotten browser and a wallet in real browsers (`tools/save_probe.mjs`), and the judges' link on a computer and a phone.

**On the live site before that, https://lofi-snowmother.vercel.app:**
- **Google sign-in to a score on the chain:** on a computer, 7,050 points at 07:14 (`GYMnpr7KbPDKt6UaEoKagMP9BU4LBVjCs1vKFN3e2Fro`), and on a phone, 11,950 points at 16:34 (`D8HZqQfJ9CAMbAeRUnr77FfGfuCeLa3gZGHJWUduihM4`; the phone's model and browser were not noted). Enoki's sponsor paid the gas both times. The Google window works under the security policy.
- **A profile saved with Google:** "Jester", read back by everyone.
- **Counting:** the server logs count players and runs.
- **Refused as they should be:** another website, an impossible run, a name signed by someone else, a wrong password. `lib/`, `package.json` and `vercel.json` are not served.
- **Loads without console messages** in hidden Chrome as desktop and as phone: menu, leaderboard, sign-in list, survival. First visit 47 s and 38 s from Lagos.
- **24 Dec, the boss build:** first visit as desktop (menu after 32 s, and after 60 s with two browsers loading at once) and as phone (24 s), survival with sound, the real board with the name "Jester", and Google's window opens. No console messages. Not played there: the boss fight and a new sign-in to the end.
- **25 Dec, 13:01, the saved games:** a guest's game was saved through `/api/save` and came back to the same browser by its cookie; the same request from another website was refused, and so was nonsense. Not tried there yet: a profile on two devices.
- **25 Dec, 14:19, the hunt's ranking:** an empty list from the real store, a sealed ticket for our own page, none for another website. Not yet: a hunt sent by a signed-in player.
- **27 Dec, 18:02, Mystic Yetis:** two real holders looked up on Sui mainnet, one with two yetis and one whose seven are all still frozen, in 0.6 and 1.3 seconds. The first picture took 21 seconds to come from the collection's website, and 0.4 seconds from then on. A wrong key and a wrong address are refused. Not yet: a holder who picks one there.
- **27 Dec, 18:33, the menus with a controller:** three pushes of the stick are three steps in the main menu (`node tools/web_probe.mjs stick --menu --url=https://lofi-snowmother.vercel.app/`), the leaderboard with both lists, the first tap on a phone, and the yeti lookup again. No console messages.
- **27 Dec, 20:27, phones:** held upright it asks to be turned, on the loading screen and in the menu, and lets go as soon as it is. "Sui wallet" in the sign-in list opens the note with the link into Slush's app, in Chrome and in Safari's engine. The yeti lookup, the first yeti picture and both leaderboards as before. No console messages. Not yet: the real Slush app, and a real iPhone.

**On this computer:**
- `npm test`: 154 pass (loading on a bad connection, server, runs on Sui, checking a run again, the page while somebody plays, players, player count, packages, session, profiles, challenge, saved games, Mystic Yetis). `tests/test_sui.gd`: 300 pass. `sui move test`: 75 pass.
- **Runs on Sui, 29 Dec,** on a real Sui network on this computer (`tests/on_chain.mjs`): the package published as it is on testnet, upgraded, the hall made, runs in the canyon and hunts opened, told and claimed with real signatures, made-up waves refused each for its own reason, a place taken off. Then the whole site against it in a real browser (`node tools/save_probe.mjs runs`), with the security policy, a wallet that signs, and the connection cut in between.
- **The judges' link, 29 Dec,** on the finished site with its security policy, in Chrome by keys, by controller alone and as a phone, and in Safari's engine (`node tools/web_probe.mjs judge`): the mammoth begins two to five seconds after it is chosen, survival, the whole map, the story and the leaderboard follow, and nothing of it gets into a player's saved game. The first and the second visit, the opening as an iPhone, the boss on the usual way, a phone's thumbs, a saved game over the update from the version before, and Google's window were played again with the new loader.
- Mystic Yetis, 27 Dec: 36 real holders looked up through this code, 34 of them complete; the other two belong to one collector with more than 80 kiosks, who still gets 93 yetis. Choosing one, with a real signature and the site's own security policy, and seen by a second visitor (`node tools/save_probe.mjs yeti`). The picture tool also ran on Linux, and Vercel's own build packs it into `/api/yeti`.
- **In Safari's engine, 27 Dec** (Playwright's WebKit, `tools/safari.mjs`; any check of `web_probe.mjs` and `save_probe.mjs` with `--safari`), as an iPhone, an iPad and a Mac: the first tap, menus by touch, keys and controller, signing in, taking a yeti with a real signature, both leaderboards, talks, running and striking with two thumbs, the canyon's first wave, the mammoth's scene and fight, and a saved game after the tab was closed, the browser killed and everything forgotten. That engine has no sound here and says nothing about a phone's memory.
- The exported game with the stand-in wallet: a profile made and saved with mouse and keyboard, as a phone (the browser's own name box) and with a pretend controller.
- The remembered sign-in with Enoki's real code and made-up data: comes back after a refresh, is cleared when it has run out or on signing out.
- A real testnet node accepts a profile signed with an ordinary key and refuses a changed text and another address.

**Contract:** first version published on 23 Dec (package `0x5e9f8a1f83d9af140a7a0b82c9487fba22af47e6fa156057441c46327b9fbd14`, the first leaderboard `0x4bbf4e7ba93fe11a2979052853370e99842de143e5eb6a278e7e29214fe8aa49`; its first score came from a Slush wallet, `8YBW9CuCZ4woFamxhRviBZGL7ZUEanLRigYbf9W3x198`). Second version, with `runs` in it: package `0x382fb10a89e91daf5e52c834318eb267a347ba9d7b4057e5fa91069686aec3e9`, hall `0x9358eec4690f03f9cede268f2bfafe886babb336f9c60699ee4c0845aae4f8f9`.

**NOT run:** another person's Google account (sign-in is open to everyone since 23 Dec, 16:30), `numbers.html` with its password, taking a name away on the live site. **iPhones:** players had it running on an iPhone 16 Pro Max and a 13 Pro Max on 24 December, and on another iPhone Safari closed the page while loading. The lighter version made for that is measured in Safari's engine on a computer, but we have not heard yet whether that phone plays it.

## Saved games

Since 25 December 2026. Three copies: the game's own file in the browser's database, one in localStorage that is written at once, and one here. Safari deletes the first two after seven days without a visit, but not a cookie that comes from the server.

- **Who owns a game:** the cookie `lofi_game` (HttpOnly, only sent to `/api/save`, 400 days, sealed with the store's own token, so there is no new setting in Vercel). A guest gets one with the first saved game. A profile gets it by signing a text once; after that it works even when the Google sign-in has run out.
- **Which one counts:** every game sent has a tag, and the browser says which tags its game has grown out of (`over`). A game never lands on one it doesn't know. Then the page takes the other one, if nothing has happened here since, or the player is asked in the main menu. What is given up stays under `game-before:` for 400 days.
- **When it is sent:** at most every five minutes while someone plays, and once more as they leave the page.
- **Taking a game back for a player** who writes to us: `game-before:p<address without 0x>` in the store holds the one they gave up.
- **Tests:** `tests/saves.test.js` (the rules here), `tests/page_save.test.js` (the page against these rules, with several devices, lost connections and random play), and in real browsers `node tools/save_probe.mjs update|restart|forget|devices|offline` from the game's folder.

## Runs on Sui

Since 29 December 2026. Both kinds of survival, the canyon and the hunt, are written to Sui while they are played, and both leaderboards are there too. Before that the canyon's scores were sent at the end and believed if they were possible, and the hunt's ranking lay on our own server.

**What happens in a run:**

1. Survival begins, and the page asks `/api/run` for a run. The server opens one on Sui: an object of its own, with Sui's clock as its first second.
2. After every wave the page says who has fallen. The server passes it on, and the contract adds up the points itself. In the hunt a wave is 25 seconds.
3. Lofi falls. The page says so, and the run is over on Sui.
4. A player who wants the place signs that the run is theirs (`/api/sponsor`, `/api/execute`). With Google they notice nothing, a wallet asks them. A run that isn't their best is not signed for at all.

Guests' runs are written down as well, because they may sign in at the end. Nobody's name or address is in a run before that.

| Request | Answer |
|---|---|
| `POST /api/run { mode, level }` | `{ ticket, run, number, openedAt }` |
| `PUT /api/run { ticket, first, waves: [{ fallen, slams, ms }], over }` | `{ told, over, score, kills }`: what Sui knows now. `first` = the number of the first of these waves |
| `POST /api/sponsor { ticket, address }` | `{ bytes, digest }`: the one `claim` for this player to sign |
| `POST /api/execute { digest, signature }` | `{ digest }` |
| `DELETE /api/run { address, mode }`, with the password of `numbers.html` | `{}`: that player's run is off the leaderboard. Everybody can see on Sui that it happened. They can put another one there |
| `GET /api/run` | `{ referee, key }`: the address that writes the runs, and its public key |

- **Who writes:** only the `referee`, an address whose key is made from the store's token (`refereeOf` in `lib/chain.js`), so there is no new secret in Vercel. The hall on Sui knows its public half. If the store's token ever changes, the hall needs the new one: `runs::set_referee`, with the `AdminCap`.
- **Who may claim:** whoever holds the ticket has played the run. The ticket is the run's ID, sealed by us, and only that page has it. For the claim the referee signs "this run belongs to" that player, and the contract checks that signature and the player's own.
- **What Sui refuses:** more or stronger enemies than a wave brings, a mammoth before its time, a wave that was cleared faster than anyone can, a time that is ahead of Sui's clock, a wave twice, a wave left out, anything after the end, a run that is claimed twice. The reason stands in our log (`refused`), by the name it has in the contract.
- **The numbers of the game** that this needs (points, how strong a wave is, how long one lasts) are in the hall on Sui, in `rules`, and every run keeps the ones it began with. `tests/test_sui.gd` compares them with the game. **Whoever changes the waves or the points has to change them on Sui too**, before the new build goes online: `runs::set_rules`, with the `AdminCap`.
- **The least times** are half of what the fastest robot needs with the strongest Lofi (`tests/wave_times.gd`: 2.7 seconds for one wolf, 13.4 for fourteen enemies).
- **A bad connection:** the game never waits. Waves pile up and go out together later. The same waves may be sent again, Sui has them once. A run that couldn't be opened in the first ten seconds or so can't be ranked, and says so.
- **What nobody can prove:** that a person played. A program could tell of a run that never was. But it has to do that live, wave after wave, while Sui's clock is running, and it can't send a score, because nothing takes one.
- **Limits:** from one network 12 runs a minute and 400 a day, 150 messages a minute, 6 claims a minute. One player: 40 claims a day. Everybody together: 2,000 runs and 1,000 claims a day.
- **What it costs in the store** (counted in the code): a run 7 commands to open, 3 for every message, 22 to claim. The gas is paid by Enoki, on testnet for nothing.
- **Tests:** `tests/runs.test.js` (the rules), `tests/page_runs.test.js` (the page against them: Google, wallets, a bad line), `tests/check_run.test.js` (the proof page's checks, with runs somebody has tampered with), and by hand `tests/on_chain.mjs`.

**The proof page** is `/proof.html`, and `/proof.html#<the run's ID>` for one run. It gets the hall, the run and its transactions from Sui's public index (`graphql.testnet.sui.io`), and only the names from us. `lib/check_run.js` then works the run out again in the visitor's browser. While a run goes on, the page looks again every three seconds and adds each new wave. As long as a leaderboard is empty it shows the latest runs.

## Mystic Yetis as pictures

Since 27 December 2026. Whoever holds a [Mystic Yeti](https://suiscan.xyz/mainnet/object/0xb07b09b016d28f989b6adda8069096da0c0a0ff6490f6e0866858c023b061bee), one of Lofi's own NFTs, can take it as their picture. Everybody sees it beside their name on both leaderboards.

| Request | Answer |
|---|---|
| `GET /api/yetis?of=<address>` | `{ yetis: [{ n, key }], frozen, more }`: the revealed ones with the key to each picture (60 at most, `more` = how many didn't fit in), and how many are still frozen |
| `GET /api/yeti?of=<key>` | the small round picture, a WebP of 192 pixels |

- **Two networks:** the yetis are on Sui mainnet, our leaderboard is on testnet. A wallet has the same address on both. So the game only reads mainnet, through Sui's public index, and nobody signs or pays anything there. A Google player's address is made for this game alone and holds no yeti, so for them the page doesn't ask. They read that they can sign in with the wallet that holds it.
- **Kiosks:** every one of the 5,555 lies in a Sui kiosk, and whoever has the kiosk's key has what is in it. There are two kinds of keys (`KioskOwnerCap`, and the `PersonalKioskCap` of most marketplaces), and we look for both. A kiosk also names an owner. That one is often out of date, so it doesn't count.
- **Choosing one:** its number is part of the text the player signs for the profile. Then the server looks for itself whether they hold it, and refuses otherwise: `not_your_yeti`, `yeti_frozen`, or `yeti_unknown` when Sui doesn't answer. The picture of ours that they had before stays in the profile, for whenever the yeti can't be shown.
- **A yeti can be sold:** once a day the server looks again, when somebody reads the names, for one player in each request at most. If it is gone, their other picture is shown. When Sui can't be asked, the last look counts for eight days.
- **The pictures:** they come from the collection's own website, where one can have over 3 MB and take half a minute. The server cuts out the head once and keeps the small picture, about 14 KB, in our store. A key only exists for a yeti that the chain shows as revealed.
- **Nobody waits for them:** the profile and the leaderboards are there at once with our own pictures, and each yeti appears when it has come. If one doesn't come, nothing else changes.
- **On phones** a wallet is an app of its own, and no browser there has it. So the sign-in list has a line "Sui wallet" on phones, which opens a short note with a link into Slush: `https://my.slush.app/browse/<our address>` ([Slush's own way](https://sdk.mystenlabs.com/slush-wallet/deep-linking), and its file for iPhones names `/browse/`). Slush opens the game inside itself, and there the wallet is found as on a computer. Other wallets have a browser of their own too. A game begun outside stays outside, until the player signs in. The link is checked, the app itself is not tried yet.
- **Limits:** from one network 12 looks into a wallet a minute and 300 a day, and 240 pictures a minute. In one wallet we look through 80 kiosks.
- **In the store:** `yeti-of:<address>` (which one, and when we last looked) and `yeti-pic:<number>`, each for 400 days.
- **Tests:** `tests/yetis.test.js` (the rules), and in a real browser `node tools/web_probe.mjs yeti [--pad|--phone|--google]` from the game's folder, with the stand-in wallet of the local server.

## Setting it up

1. Four accounts, in this order. Everything here was free on testnet in December 2026, except the Redis store.
   - **Sui:** publish the contract from `../move` with `sui client publish` on testnet. Note the package ID. The address that publishes gets the `UpgradeCap` and the `AdminCap`, so keep its recovery phrase. Delete or change `Published.toml` first, because it holds our IDs. The hall comes last, in step 4, because it has to know the server's key.
   - **Google Cloud:** an OAuth client of the type "Web application", audience External. JavaScript origins: your site and `http://localhost:3000`. Redirect addresses: the same two with `/auth.html`. No scopes. The client secret is not used. Keep the client ID for good: players' addresses are made from it. Then publish the app, which needs a homepage and a privacy page.
   - **Enoki:** an app with that Google client ID and the same two origins. A public key with zkLogin for testnet. A private key with sponsored transactions for testnet, and in its settings switch off "Request allowed addresses" and "Request allowed Move call targets". Under Sponsored Transactions allow exactly these five, with the ID of the newest version of the package: `<package ID>::runs::open`, `::runs::mark`, `::runs::close`, `::runs::claim` and `::runs::remove`.
   - **Vercel:** a project for the site, with an Upstash Redis store connected to it.
2. Fill in `CONFIG` at the top of `sui_bridge.js` and the package in `lib/ids.js`. All of it is public.
3. The server functions read these from Vercel's settings. If one is missing or malformed they refuse everything.

| Name | Type in Vercel | Value |
|---|---|---|
| `ENOKI_PRIVATE_KEY` | **Secret** | from the Enoki Portal, pasted straight into Vercel |
| `KV_REST_API_URL`, `KV_REST_API_TOKEN` | set by the Upstash Redis integration | the counters. The referee's key and all tickets are made from the token |
| `LOFI_STATS_PASSWORD` | **Secret** | for `numbers.html`, 12 letters or more, your choice |

4. Make the hall. `GET /api/run` on the deployed site (a preview is enough) says the referee's public key. Then `sui client call --package <package> --module runs --function create_hall --args <AdminCap> 0x<key>`, and put the hall's ID and the version it was shared at into `lib/ids.js`. Then `npm ci --ignore-scripts`, `npm run build`, `npm test`. Commit `package-lock.json`.
5. `node make_site.js ../build/web ../build/site_sui` puts the whole site in one folder: the exported game in `public/`, our two page scripts written into its `index.html`, the functions, and `vercel.json` with the security policy. It leaves folders alone that it did not make, and stops if a secret or a stand-in file would get in. It deploys nothing.
6. Check it at http://localhost:3000 with `node tests/local_server.js ../build/site_sui site`. This serves it with the same headers, and a stand-in for Sui.
7. `make_site.js` empties the folder, so put `.vercel/project.json` back: copy it from `build/site/.vercel/` into `build/site_sui/.vercel/`. Then, from `build/site_sui`: `vercel deploy --yes` for a private preview, and `vercel deploy --prod --yes` for the live site. The live site is only updated by hand, after the tests and a round in the browser.
8. Deploy only the folder that `make_site.js` made: the plain export has no sign-in and no leaderboard. Check first that no export is running (`build/web/*.tmp`), and compare the live `index.pck` with the one you tested afterwards.

Live now: the build of 31 December, 15:30, `index.pck` 7164b421e82b0497, live since 15:43.

The policy must be made anew for every export, because it holds the fingerprint of the script in Godot's page. `make_site.js` does that. Don't copy a new `index.html` in by hand.

## Calling it from Godot

Use `SuiLink`, not the page directly: `var answer := await SuiLink.board("canyon")`. A run is told with `RunNews` (`scripts/modes/run_news.gd`). To open the leaderboard from a menu: `ScoreScreens.open_board(get_tree())`.

The page's names are `signIn` and `signOut`, not `connect` and `disconnect`: every Godot object already has functions with those two names, so the page's would never be called.

| Call | Gives back |
|---|---|
| `listWallets()` | JSON text straight away: `[{id, name, google}]` |
| `address()` | the address straight away, `""` for a guest |
| `signIn(id, callback)` | `{address, short, wallet}` |
| `signOut(callback)` | `{}` |
| `runBegins(mode, level)` | nothing: the page has a run opened by itself, and nobody waits for it. `mode` = `canyon` or `hunt` |
| `runWave(fallen, slams, ms, over)` | nothing. `fallen` = JSON text, how many of each kind, in the order of `KINDS` in `lib/run_types.js`. `over` = Lofi fell in this wave |
| `runState()` | JSON text straight away: `{number, id, waves, told, closed, lost}`. `id` = where the run is on Sui, for `proof.html#<id>`. `lost` = why this run can't be ranked, `""` = it can |
| `rankRun(pressed, callback)` | `{rank, best, run, number}`: the last run takes its place. `pressed` = the player has just asked for this, so a wallet may open. Without a better run nothing is signed |
| `readBoard(mode, callback)` | `{entries, you}`, works for guests: rows with `rank`, `name`, `face`, `yeti`, `address`, `short`, `you`, `score`, `wave`, `kills`, `ms`, `level`, `run`. `you` = the player's own row, however far down |
| `myProfile(callback)` | `{name, face, yeti}`, name `""` when there is none yet. No `yeti` = none chosen |
| `saveProfile(name, face, yeti, callback)` | the same, as saved. `yeti` here is its number, 0 = none |
| `myYetis(callback)` | `{yetis: [{n, key}], frozen, more}`: the Mystic Yetis in the player's wallet |
| `yetiPicture(key, callback)` | `{picture}`: a WebP as base64. Three tries, because the first time it can take a while |
| `keepGame(callback)` | `{}`: the saved game goes with this profile from now on. A wallet asks the player, Google doesn't |

Errors worth their own words on screen: `cancelled`, `popup_blocked`, `not_signed_in`, `offline`, `slow_down`, `daily_limit`, `game_daily_limit`, `run_refused`, `expired`, `bad_name`, `name_refused`, `profile_limit`, `wallet_cannot_sign`, `not_your_yeti`, `yeti_frozen`, `yeti_unknown`, `sign_in`, `prove` (a wallet has to sign), `no_ticket` (Sui never heard of this run), `old_ticket`. Anything else: "That didn't work, try again."

## Things to know

- **Nobody can send a score.** Sui adds it up from the waves, and times them. What is left is a program that pretends to play, live ([Runs on Sui](#runs-on-sui)). If one gets onto a leaderboard, `numbers.html` takes it off.
- **The count began anew on 24 Dec 2026, 17:15** (`BOOK` in `lib/players.js`). What was counted before that were test browsers. Those counts are still in the store, under the old names, and nothing reads them. The tests in `tools/web_probe.mjs` never tell the counter.
- **The counters cost money, within limits.** Upstash store `lofi-counters`, $0.20 per 100,000 commands. Measured: starting to play costs 13 commands, counting a survival run 16, a refused request about 3; the run on Sui comes on top (above). `COMMANDS_PER_MONTH` in `lib/server.js` stops everything at 1,000,000 a month ($2); Upstash itself stops at $20. At the limit counting and new runs on Sui stop until the next month, and the game goes on.
- **Names are not on the chain.** They are in the same store for 400 days after the last change. Two players can take the same name, so the board shows the short address beside it. A few insults and names like "Admin" are refused; the rest can be taken off on `numbers.html`, and that player can't set a name again. Showing the board costs about 5 commands, saving a profile about 12 (counted in the code, not measured).
- **Saved games use the same store.** One game sent costs 11 commands, a visit 6, somebody's first visit nothing. An hour of play is about 150, so the month's limit would be reached at roughly 6,000 hours. Then no more games are sent until the next month, and the copies in the browsers go on.
- **Controllers can't open Google's window.** Browsers only open one after a click, a tap or a key. The game says so and opens it at the next click or Enter.
- **Unique players** means browsers, not people, and is right to about 1%.

## Known open points

- **Mystic Yetis:** the lookup is tried with real holders, choosing one is only tried with the stand-in wallet. What is missing is somebody who holds one and picks it on the live site.
- **iPhones:** Google's window and the wallet's app are not tried on a real one yet. In Safari's engine, and by its rule about windows, the window opens by touch, key and mouse, comes back and is closed by the game (`node tools/web_probe.mjs window --safari --iphone`).
- **Slush's app:** the link opens the game inside it, by Slush's own description. Whether the app turns with the phone, and how the game plays in there, nobody has seen yet.
- **Content Security Policy:** made by `make_site.js`, checked in Chromium on localhost: the game, survival and the board work, an injected script and an outside address are blocked. It has to allow `unsafe-eval`, because the game itself uses `JavaScriptBridge.eval`. The Google window works with it on the live site. It also names Sui's public index, for `proof.html`.
- **SuiNS names** are not shown yet, only short addresses.
- **A Google sign-in is remembered** after a refresh until it runs out, after a day or two. Wallets have to be connected again.
