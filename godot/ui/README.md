# Adoptar.io menus

Player-facing lobby and build shell for the Godot port. Instance `res://ui/menus.tscn`. The root script is `menus.gd` (`PlayerMenus`).

These scenes do not open a socket, spend Rescue Tokens, or run the match. Connect the signals below when the server is ready.

Colors follow the live page: navy `#1a1a2e`, mint `#7bed9f`, gold `#ffd93d`, with thick rounded borders.

## Scene tree

```
Menus (PlayerMenus)                menus.tscn
├── Landing                        landing.tscn
│   ├── Backdrop
│   └── Scroll / Body
│       ├── Logo                   "Adoptar.io"
│       └── Columns
│           ├── Left
│           │   ├── Profile        Guest, nickname, Save, Music
│           │   ├── EquipmentChest equipment_chest.tscn  (disabled)
│           │   ├── KarmaShop      karma_shop.tscn       (disabled)
│           │   └── DailyGift      daily_gift.tscn       (disabled)
│           ├── Center
│           │   ├── Play
│           │   ├── Sign in with Google (not wired)
│           │   ├── Sign in with Facebook (not wired)
│           │   └── HowToPlay      how_to_play.tscn
│           └── Right
│               └── LeaderboardPanel  leaderboard_panel.tscn  (disabled)
├── ModeSelect                     mode_select.tscn   (hidden until Play)
├── BuildMenu                      build_menu.tscn    (hidden; E in a match)
└── InMatchHelp                    in_match_help.tscn (hidden, same as the live page)
```

`Play` on the landing screen opens mode select. It does not emit a start signal. The mode screen highlights a mode (default Free-for-all, matching the HTML default) and its Play button emits the signal.

`set_in_match(true)` hides the lobby. `E` then toggles the build menu. `show_in_match_help(true)` shows the in-match card. The live page keeps that card hidden, and so does this scene until that call.

## Signals

Emitted on the `Menus` root:

| Signal | When | Argument |
| --- | --- | --- |
| `start_solo` | Play Solo | `nickname: String` |
| `start_ffa` | Play Free-for-all | `nickname: String` |
| `start_teams` | Play Teams | `nickname: String` |
| `build_requested` | A build-menu button | `item: String` |

`nickname` is the nickname field, trimmed. An empty field emits `Guest`.

`build_requested` item ids:

| Button | Item | Cost |
| --- | --- | --- |
| Build Shelter | `shelter` | 250 RT |
| Adoption Center | `adoption_center` | 250 RT |
| Gravity Pull | `gravity` | 300 RT |
| Advertising | `advertising` | 200 RT |
| Van Speed | `van_speed` | 150 RT |

Costs are read from `GameConstants` in `res://shared/constants.gd` (`SHELTER_BUILD_COST`, `ADOPTION_CENTER_COST`, `GRAVITY_COST`, `ADVERTISING_COST`, `VAN_SPEED_COST`). The menu does not check size or balance. Shelter still shows the live requirement line, "Need Size 50 & 250 RT".

Read these on the root when a start signal fires. They are not extra signals:

- `difficulty` — `easy`, `medium`, or `hard`. Solo shows the picker (default Medium). Free-for-all and Teams show the rotation note instead.
- `cpu_shutdown_breeders` — "CPUs help shut down breeders", default on. Used for Solo.
- `bots_enabled` — "Play with bots", default on. Used for Free-for-all and Teams.
- `selected_mode` — `solo`, `ffa`, or `teams`.
- `music_percent` on the Landing node — the Music slider, 0 to 100. It is not connected to audio.

Google and Facebook are disabled buttons. They have no `pressed` handler and no URL.

The HTML mode labels are "Solo / vs CPU", "FFA", and "Teams". These buttons say Solo, Free-for-all, and Teams. The Play button is "Play Solo", "Play Free-for-all", or "Play Teams".

## Copy

Landing How To Play, from the `.howto-section` block in `client/index.html`:

> Drive your **van** to rescue strays. Bring them to the **Adoption Center** (green zone) to adopt out, earn **5 RT each**. Rescue all the strays to win.
>
> Clearing the map (camps, mills, and outdoor strays) starts **Boss Mode** at PetMall.
>
> Drive out **Breeders** by better feeding their pets. **Don't let the breeders setup a Mill and release wandering strays**! If breeders reach 2,000 strays the match is over.
>
> Build a **shelter** (250 RT), then buy an **Adoption Center** (250 RT) to adopt at your shelter for only 2RT each. Add **Advertising and Gravity** (200 and 300 RT) to pull strays.
>
> Press **E** for build menu.
>
> Controls: **W A S D** Move, **E** Build.
>
> Power-ups: green +Size, blue Speed, purple Port.

In-match card, from `#how-to-play` in the same file. It ships hidden there, and it ships hidden here:

> Drive your **van** to rescue strays. Bring them to the central **Adoption Center** or build your own shelter!
>
> Press **E** for Build Menu: shelter (250 RT), adoption center (250 RT), gravity (300 RT), and more!
>
> Deliver pets to your shelter, and if it has an adoption center, it will adopt them automatically.
>
> Rescue strays → adopt for **RT** → build a **shelter** to shut breeder camps before they become mills. Clear the map (camps, mills, outdoor strays) to start **Boss Mode** at PetMall. Lose if outdoor strays reach **2000**.
>
> Controls: Movement **W A S D** or tap/click. Build Menu: **E**.
>
> **Green orbs** = +size, **Blue orbs** = speed boost, **Purple orbs** = port charge.

Build menu descriptions, from `#action-menu`:

- Build Shelter — Need Size 50 & 250 RT
- Adoption Center — Enable adoptions at your shelter
- Gravity Pull — Attract strays to your shelter
- Advertising — Spawn more strays near shelter
- Van Speed — Permanent 20% speed boost
- Header: Build Menu [E]
- Hint: Press E again or click X to close

Disabled panels use the live names only. Nothing new is for sale.

- Equipment Chest: Rescue Tokens, Teleport Charges, Speed Boost, Size Bonus, Adopt Speed Boosts, all shown at 0. Note: "Sign in to save equipment".
- Karma Shop: "Karma: 0 KP", Van Lure, "Extended pet pickup radius (permanent)", button "5 KP".
- Daily Gift: "Sign in for daily gifts!" and "Claim Today's Gift". Day lines use `DAILY_GIFT_REWARDS` in `server/src/dailyGifts.ts`: Day 1 15 RT, Day 2 25 RT + Speed, Day 3 40 RT, Day 4 50 RT + +3 Size, Day 5 75 RT + Speed, Day 6 100 RT + Random Port, Day 7 150 RT + +5 Size + Speed.
- Leaderboard, with the landing subtitle "Live Leaderboard (Daily)". Tabs: All-Time, Today, Weekly, Season, Games, Match History. Sort by: Score, Wins, Losses, Games played. Body text is the landing placeholder "Connecting…".

Difficulty lines, from the live client:

- Easy: Fewer breeder camps, mills form slowly, and the boss and rival vans are weaker. Great for learning the game.
- Medium: Balanced camps, mill growth, boss, and rival skill. The standard challenge.
- Hard: More camps, mills form fast, an aggressive boss, and rival vans skilled enough to win. For experts.
- Free-for-all and Teams: Difficulty rotates each match (Easy / Medium / Hard) so no two games are the same.

Guest hint: "Play to earn Rescue Tokens. Boosts apply this match. Sign in to save progress."

## Where the HTML and the tick disagree

The menus keep the HTML wording.

- Landing says a shelter adoption is "only 2RT each". The tick charges 2 RT (`SHELTER_PET_UPKEEP`) to take a pet into the shelter, then pays 10 RT (`SHELTER_TOKENS_PER_ADOPTION`) when that shelter adopts it. The green-zone "5 RT each" matches `TOKENS_PER_ADOPTION`.
- Landing says "Rescue all the strays to win." Clearing camps, mills, and outdoor strays starts Boss Mode when the player already has a shelter. It does not end the match by itself.
- Landing says Advertising and Gravity "pull strays." Gravity pulls. Advertising is stored on the shelter and the tick never spawns or pulls strays from that flag. The build-menu line "Spawn more strays near shelter" is the HTML label, and the tick does not do that either.
- Landing says to drive breeders out "by better feeding their pets." The tick clears a breeder by spending RT through `complete_breeder_minigame`.
- The in-match card says you lose if outdoor strays "reach 2000". The tick ends the match when the outdoor count is greater than 2000.

The How To Play blocks do not mention van combat or a 5-minute match, so these menus do not either. A separate boss-timer widget in the HTML initializes its clock to 5:00. The tick's boss limit is 180 seconds before difficulty scaling. That 5:00 string is not in these scenes.
