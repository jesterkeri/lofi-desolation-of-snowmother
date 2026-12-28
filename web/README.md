# Sign-in and the leaderboard, web side

The Sui part of the game that is not Godot. The contract is in `../move`. This folder is meant to be the Vercel project's root folder.

| File | What it is |
|---|---|
| `sui_bridge.js` | Puts `window.LofiSui` on the page: wallets, Google sign-in, submit a run, read the board |
| `api/sponsor.js`, `api/execute.js` | The two server functions that let us pay a player's gas |
| `api/profile.js`, `lib/profiles.js` | The players' names and pictures: read, save (signed by the player), take away (password) |
| `lib/profile_text.js` | The text a player signs for that. The page and the server both build it from here |
| `lib/verify.js` | Asks a Sui node whether that signature is real |
| `api/yetis.js`, `api/yeti.js`, `lib/yetis.js` | Mystic Yetis as players' pictures: which ones an address holds, and the small picture of one |
| `lib/yeti_picture.js` | Makes that small round picture out of the big one. Only this needs the package `sharp` |
| `api/save.js`, `lib/saves.js` | The players' saved games: a guest's under a random number in a cookie, a profile's under its address |
| `lib/save_text.js` | The text a player signs once in a browser, so that the saved game goes with the profile |
| `api/save/hunt.js`, `lib/hunts.js` | The hunt's ranking: the ticket when one begins, the end, the list. On our own server, not on the chain |
| `../tools/web/index.save.js` | The page's part of that: which copy of a saved game counts. It belongs to the game's export and works without a server too |
| `session.js` | Is a remembered Google sign-in still good? |
| `tools/make_faces.py` | Cuts `art/ui/faces/faces.png` from the game's character sheets |
| `lib/call.js` | The one call we pay for: `submit_score` on our board |
| `lib/server.js` | The rules of those two: caps, checks, "missing setting = no sponsoring" |
| `public/privacy.html` | What the game keeps about a player. Google wants it. Change it when that changes |
| `public/auth.html` | The empty page Google's window comes back to |
| `api/play.js`, `api/stats.js`, `lib/players.js` | Counting players and runs, guests too |
| `public/play_count.js` | The part of that on the page: a random number per browser, nothing else |
| `public/challenge.js` | "Beat my score": makes and reads the link a player sends to a friend. Survival opens after the story, and a friend who hasn't finished it is told so. `/?survival=open` opens it at once and is remembered in that browser: for reviewers |
| `public/numbers.html` | The page with the numbers, behind a password |
| `tests/*.test.js` | The rules, each shown refusing the bad case |
| `tests/local_server.js` | The site on this computer, at http://localhost:3000, with counters in memory |
| `tests/fake_chain.js` | A pretend Sui with kiosks and yetis in them, for the tests and for that local server |
| `tests/signin.html`, `signin.js` | The real sign-in without a survival run first. Local only |
| `tests/slush.html`, `slush_page.js` | Shows the contract to a wallet, to flag it for review. Local only |
| `tests/pretend_page.js` | A stand-in wallet for that local server only. Never copy it into `public/` |

In the game: `scripts/net/save_link.gd` (hands the saved game to the page and takes a newer one in), `scripts/ui/saves_page.gd` (two games: which one?), `scripts/net/sui_link.gd` (asks the page, checks every answer), `scripts/net/pretend_sui.gd` (stand-in for the editor and tests, never used in a web build), `scripts/net/play_count.gd`, `scripts/ui/score_screens.gd` (end of a run, sign-in list, profile, leaderboard), and `scripts/ui/yeti_faces.gd` (the pictures of players' yetis).

## What has been run, and what has not

Last changed on 27 December 2026. Times are Lagos time (UTC+1).

**On the live site, https://lofi-snowmother.vercel.app:**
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
- `npm test`: 149 pass (server, players, player count, packages, session, profiles, challenge, saved games, the hunt's ranking, Mystic Yetis). `tests/test_sui.gd`: 260 pass. `sui move test`: 28 pass.
- The hunt's ranking, 25 Dec: from the ticket to a place in it, in hidden Chrome with the whole site, its security policy and a real signature (`tests/test_wallet.js`), and with the connection cut in between. The same from a small exported game that only uses `SuiLink`. Vercel's own build, without deploying anything, makes `/api/save` and `/api/save/hunt` side by side.
- Mystic Yetis, 27 Dec: 36 real holders looked up through this code, 34 of them complete; the other two belong to one collector with more than 80 kiosks, who still gets 93 yetis. Choosing one, with a real signature and the site's own security policy, and seen by a second visitor (`node tools/save_probe.mjs yeti`). The picture tool also ran on Linux, and Vercel's own build packs it into `/api/yeti`.
- **In Safari's engine, 27 Dec** (Playwright's WebKit, `tools/safari.mjs`; any check of `web_probe.mjs` and `save_probe.mjs` with `--safari`), as an iPhone, an iPad and a Mac: the first tap, menus by touch, keys and controller, signing in, taking a yeti with a real signature, both leaderboards, talks, running and striking with two thumbs, the canyon's first wave, the mammoth's scene and fight, and a saved game after the tab was closed, the browser killed and everything forgotten. That engine has no sound here and says nothing about a phone's memory.
- The exported game with the stand-in wallet: a profile made and saved with mouse and keyboard, as a phone (the browser's own name box) and with a pretend controller.
- The remembered sign-in with Enoki's real code and made-up data: comes back after a refresh, is cleared when it has run out or on signing out.
- A real testnet node accepts a profile signed with an ordinary key and refuses a changed text and another address.

**Contract, published 23 Dec:** package `0x5e9f8a1f83d9af140a7a0b82c9487fba22af47e6fa156057441c46327b9fbd14`, board `0x4bbf4e7ba93fe11a2979052853370e99842de143e5eb6a278e7e29214fe8aa49` (first version 1). First score: 100 points from a Slush wallet, on localhost, paid by that wallet (`8YBW9CuCZ4woFamxhRviBZGL7ZUEanLRigYbf9W3x198`).

**NOT run:** a hunt sent to the live site by a signed-in player, another person's Google account (sign-in is open to everyone since 23 Dec, 16:30), a wallet (Slush) on the live site, `numbers.html` with its password, taking a name away on the live site. **iPhones:** players had it running on an iPhone 16 Pro Max and a 13 Pro Max on 24 December, and on another iPhone Safari closed the page while loading. The lighter version made for that is measured in Safari's engine on a computer, but we have not heard yet whether that phone plays it.

## Saved games

Since 25 December 2026. Three copies: the game's own file in the browser's database, one in localStorage that is written at once, and one here. Safari deletes the first two after seven days without a visit, but not a cookie that comes from the server.

- **Who owns a game:** the cookie `lofi_game` (HttpOnly, only sent to `/api/save`, 400 days, sealed with the store's own token, so there is no new setting in Vercel). A guest gets one with the first saved game. A profile gets it by signing a text once; after that it works even when the Google sign-in has run out.
- **Which one counts:** every game sent has a tag, and the browser says which tags its game has grown out of (`over`). A game never lands on one it doesn't know. Then the page takes the other one, if nothing has happened here since, or the player is asked in the main menu. What is given up stays under `game-before:` for 400 days.
- **When it is sent:** at most every five minutes while someone plays, and once more as they leave the page.
- **Taking a game back for a player** who writes to us: `game-before:p<address without 0x>` in the store holds the one they gave up.
- **Tests:** `tests/saves.test.js` (the rules here), `tests/page_save.test.js` (the page against these rules, with several devices, lost connections and random play), and in real browsers `node tools/save_probe.mjs update|restart|forget|devices|offline` from the game's folder.

## The hunt's ranking

Since 25 December 2026. How long a player has held out in the hunt. It is on our own server and not on the chain, so there is no transaction and no gas. Each player has one place with their best hunt. The best 500 are kept and the first 20 are shown. Everybody can read it.

| Request to `/api/save/hunt` | Answer |
|---|---|
| `POST { begin: true }` | `{ ticket }` |
| `PUT { ticket, ms, kills, level }` | `{ rank, best, entries, you }`: the player's place with their best hunt (0 = not among the best 500), and whether this one is their best |
| `GET` | `{ entries, you }`: rows of `{ rank, address, name, face, ms, wave, kills, level }`. `you` is the row of whoever asks, however far down it is, or null |
| `DELETE { address }`, with the password of `numbers.html` | `{}` |

- **The ticket:** it says when the hunt began, by our clock, and it is sealed with the store's own token, so there is no new setting in Vercel. No hunt can be longer than the time that has passed since then (2 seconds are let go, because two clocks are never quite the same). A ticket is good for one hunt and for seven hours. The numbers are still what the player's browser says, but whoever makes up half an hour has to wait half an hour first.
- **Whose hunt it is:** the cookie of the saved games says so. That is why the address lies under `/api/save`. Only a player who has signed once has a place. Somebody who has signed in but not for the saved game in this browser does that on the way: with Google they notice nothing, and a wallet only opens when they have just pressed something. Until then the game gets the error `prove`. A sign-in that has run out is no problem, the cookie goes on for 400 days.
- **What is refused:** `sign_in` (a guest), `bad_ticket`, `old_ticket`, `used_ticket`, `bad_run` (no whole numbers), `impossible_run` (longer than it can be, over 6 hours, under a second, more beaten enemies than the hunt can send, a level that doesn't exist), `slow_down`, `daily_limit`. The wave isn't sent: the server works it out from the time.
- **The numbers of the game** that these rules need stand at the top of `lib/hunts.js`. `tests/hunt.test.js` reads them in `scripts/modes/hunt.gd` and fails when somebody changes only one side.
- **A bad connection:** without one at the beginning the page asks for the ticket twice more in the next seconds. If it never comes, that hunt has no place (`no_ticket`). If it came late, the page waits as long before it sends the hunt. The same hunt may be sent again: it counts once, and the answer is the same.
- **Limits:** from one network 60 hunts a minute, 2,000 a day and 60 looks at the ranking a minute. One player: 60 hunts a day.
- **What it costs:** a ticket no store command, a hunt 18 (19 from further down than 20), a look at the ranking 6 for a guest and 7 or 8 for a player with a place.
- **Taking one off:** on `numbers.html`, with the player's full address. `/api/save/hunt` in a browser shows the addresses. They can send another hunt afterwards.
- **In the store:** `hunt:board` (address and ms), `hunt:of:<address>` (what belongs to that hunt, and when it was; 400 days after the last hunt it is gone, and the place with it) and `hunt-ticket:<number>` for seven hours. Names and pictures come from the profiles, so a name that is taken away is gone here too.
- **Tests:** `tests/hunt.test.js` (the rules), `tests/page_hunt.test.js` (the page against these rules: Google, wallets, a bad connection), and in a real browser `node tools/save_probe.mjs hunt` from the game's folder, with the site that `make_site.js` has made.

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
   - **Sui:** publish the contract from `../move` with `sui client publish` on testnet. Note the package ID, the ID of the shared `Leaderboard` object and the version it was shared at. The address that publishes gets the `UpgradeCap` and the `AdminCap`, so keep its recovery phrase. Delete or change `Published.toml` first, because it holds our IDs.
   - **Google Cloud:** an OAuth client of the type "Web application", audience External. JavaScript origins: your site and `http://localhost:3000`. Redirect addresses: the same two with `/auth.html`. No scopes. The client secret is not used. Keep the client ID for good: players' addresses are made from it. Then publish the app, which needs a homepage and a privacy page.
   - **Enoki:** an app with that Google client ID and the same two origins. A public key with zkLogin for testnet. A private key with sponsored transactions for testnet, and in its settings switch off "Request allowed addresses" and "Request allowed Move call targets". Under Sponsored Transactions allow exactly `<package ID>::leaderboard::submit_score`.
   - **Vercel:** a project for the site, with an Upstash Redis store connected to it.
2. Fill in `CONFIG` at the top of `sui_bridge.js`. Those five values are public.
3. The server functions read these from Vercel's settings. If one is missing or malformed they refuse everything.

| Name | Type in Vercel | Value |
|---|---|---|
| `ENOKI_PRIVATE_KEY` | **Secret** | from the Enoki Portal, pasted straight into Vercel |
| `SUI_NETWORK` | Config | `testnet` |
| `LOFI_PACKAGE_ID` | Config | from publishing, full length |
| `LOFI_BOARD_ID` | Config | from publishing, full length |
| `LOFI_BOARD_INITIAL_VERSION` | Config | the version the board was shared at |
| `KV_REST_API_URL`, `KV_REST_API_TOKEN` | set by the Upstash Redis integration | the counters |
| `LOFI_STATS_PASSWORD` | **Secret** | for `numbers.html`, 12 letters or more, your choice |

4. `npm ci --ignore-scripts`, `npm run build`, `npm test`. Commit `package-lock.json`.
5. `node make_site.js ../build/web ../build/site_sui` puts the whole site in one folder: the exported game in `public/`, our two page scripts written into its `index.html`, the functions, and `vercel.json` with the security policy. It leaves folders alone that it did not make, and stops if a secret or a stand-in file would get in. It deploys nothing.
6. Check it at http://localhost:3000 with `node tests/local_server.js ../build/site_sui site`. This serves it with the same headers, but without `/api/sponsor` and `/api/execute`.
7. `make_site.js` empties the folder, so put `.vercel/project.json` back: copy it from `build/site/.vercel/` into `build/site_sui/.vercel/`. Then, from `build/site_sui`: `vercel deploy --yes` for a private preview, and `vercel deploy --prod --yes` for the live site. The live site is only updated by hand, after the tests and a round in the browser.
8. Deploy only the folder that `make_site.js` made: the plain export has no sign-in and no leaderboard. Check first that no export is running (`build/web/*.tmp`), and compare the live `index.pck` with the one you tested afterwards.

Live now: the build of 28 Dec 2026, 06:50 (`index.pck` `1cbc3fbf763685f0`), the story told straight: in the opening and in the chief's talk Lofi wants the gem to save the village only, while Ullr wants the whole world to stay frozen

The policy must be made anew for every export, because it holds the fingerprint of the script in Godot's page. `make_site.js` does that. Don't copy a new `index.html` in by hand.

## Calling it from Godot

Use `SuiLink`, not the page directly: `var answer := await SuiLink.submit(run)`. To open the leaderboard from a menu: `ScoreScreens.open_board(get_tree())`.

The page's names are `signIn` and `signOut`, not `connect` and `disconnect`: every Godot object already has functions with those two names, so the page's would never be called.

| Call | Gives back |
|---|---|
| `listWallets()` | JSON text straight away: `[{id, name, google}]` |
| `address()` | the address straight away, `""` for a guest |
| `signIn(id, callback)` | `{address, short, wallet}` |
| `signOut(callback)` | `{}` |
| `submitScore(score, wavesCleared, kills, timeMs, callback)` | `{digest, rank}` |
| `readLeaderboard(callback)` | `{entries: [...]}` with `name`, `face` and `yeti` (the key to its picture, `""` = none), works for guests. `waves` = cleared; the game shows the wave he fell in, one more |
| `myProfile(callback)` | `{name, face, yeti}`, name `""` when there is none yet. No `yeti` = none chosen |
| `saveProfile(name, face, yeti, callback)` | the same, as saved. `yeti` here is its number, 0 = none |
| `myYetis(callback)` | `{yetis: [{n, key}], frozen, more}`: the Mystic Yetis in the player's wallet |
| `yetiPicture(key, callback)` | `{picture}`: a WebP as base64. Three tries, because the first time it can take a while |
| `keepGame(callback)` | `{}`: the saved game goes with this profile from now on. A wallet asks the player, Google doesn't |
| `huntBegins()` | nothing: the page gets a ticket by itself, and nobody waits for it |
| `sendHunt(ms, kills, level, pressed, callback)` | `{rank, best, entries, you}`. `pressed` = the player has just asked for this, so a wallet may open |
| `readHunts(callback)` | `{entries, you}`, works for guests. As the server's, and each row has `short` and `you` as well |

Errors worth their own words on screen: `cancelled`, `popup_blocked`, `not_signed_in`, `offline`, `slow_down`, `daily_limit`, `game_daily_limit`, `impossible_run`, `expired`, `bad_name`, `name_refused`, `profile_limit`, `wallet_cannot_sign`, `not_your_yeti`, `yeti_frozen`, `yeti_unknown`, and for the hunt `sign_in`, `prove`, `no_ticket`, `old_ticket`. Anything else: "That didn't work, try again."

The time counts from the first 1.2 s wait, which the contract's fastest times count too, but not while the drawings are still loading.

## Things to know

- **Made-up scores are possible.** The numbers come from the player's browser. The contract only refuses impossible runs. If someone fills the board with made-up ones, the holder of the `AdminCap` (the address that publishes) can take them off with `remove_entry`. Nobody can write or change a score for someone else.
- **The count began anew on 24 Dec 2026, 17:15** (`BOOK` in `lib/players.js`). What was counted before that were test browsers. Those counts are still in the store, under the old names, and nothing reads them. The tests in `tools/web_probe.mjs` never tell the counter.
- **The counters cost money, within limits.** Upstash store `lofi-counters`, $0.20 per 100,000 commands. Measured: starting to play costs 13 commands, a survival run 16, a sent score 22, a refused request about 3. `COMMANDS_PER_MONTH` in `lib/server.js` stops everything at 1,000,000 a month ($2); Upstash itself stops at $20. At the limit counting AND submitting stop until the next month, and the game goes on.
- **Names are not on the chain.** The contract has no room for them, so they are in the same store for 400 days after the last change. Two players can take the same name, so the board shows the short address beside it. A few insults and names like "Admin" are refused; the rest can be taken off on `numbers.html`, and that player can't set a name again. Showing the board costs about 5 commands, saving a profile about 12 (counted in the code, not measured).
- **Saved games use the same store.** One game sent costs 11 commands, a visit 6, somebody's first visit nothing. An hour of play is about 150, so the month's limit would be reached at roughly 6,000 hours. Then no more games are sent until the next month, and the copies in the browsers go on.
- **Controllers can't open Google's window.** Browsers only open one after a click, a tap or a key. The game says so and opens it at the next click or Enter.
- **Unique players** means browsers, not people, and is right to about 1%.

## Known open points

- **Mystic Yetis:** the lookup is tried with real holders, choosing one is only tried with the stand-in wallet. What is missing is somebody who holds one and picks it on the live site.
- **iPhones:** Google's window and the wallet's app are not tried on a real one yet. In Safari's engine, and by its rule about windows, the window opens by touch, key and mouse, comes back and is closed by the game (`node tools/web_probe.mjs window --safari --iphone`).
- **Slush's app:** the link opens the game inside it, by Slush's own description. Whether the app turns with the phone, and how the game plays in there, nobody has seen yet.
- **Content Security Policy:** made by `make_site.js`, checked in Chromium on localhost: the game, survival and the board work, an injected script and an outside address are blocked. It has to allow `unsafe-eval`, because the game itself uses `JavaScriptBridge.eval`. The Google window works with it on the live site.
- **SuiNS names** are not shown yet, only short addresses.
- **A Google sign-in is remembered** after a refresh until it runs out, after a day or two. Wallets have to be connected again.
