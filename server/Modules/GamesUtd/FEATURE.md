# UTD Games

Web games inside your app, played with the user's coins. The admin picks the games, decides who sees them and follows every bet and win.

Slug `games_utd` · server `Modules/GamesUtd` · app `lib/src/features/games`, `lib/src/features/games_utd`, `lib/src/components/payload_flag` · needs `wallet@^1`, `profile@^2`, the app feature `animated_media`, and Pusher · works better with `ranking`, `ranking_rewards`, `payment_gateways`

## What it does
- A games page with the catalogue you fill from the panel, opened from the bottom bar, the home screen and the Me menu.
- A game opens in a web view: on a full page, or in a small sheet over the screen that asked for it.
- Bets and wins move the user's coins through the wallet. An order the provider sends again is paid once.
- A big win shows a banner to everyone in the app.
- The admin decides who sees the games: always, never, or by rules such as a VIP level.
- Reports for each player, game and round, and a list of wins that have no matching bet.
- Two game studios, each with its own switch. The second one plays only with a check of where its calls come from, and has limits on wins: a win above a limit is held until an admin decides.

## Settings
**Open or close it:** panel > App Features, or `php artisan feature:open games_utd` / `feature:close games_utd`. While it is closed its routes answer 404, its menu rows and app screens disappear, its jobs and schedules do not run, and its data stays. The provider's calls are refused too, so close it only when no round is running.

The inner switch `games` closes the games tab only: the app stops showing the games and a new bet is refused, but a win of a round that already started is still paid.

| Panel page | Address | Permission | What you do there |
|---|---|---|---|
| Games > All Games | `all-games` | `browse-games`, `create-games`, `edit-games`, `delete-games` | add, edit, import (JSON) and switch off games |
| Games > Player Reports | `coin-game-users-reports` | `browse-coin-game-users-report` | bets and wins by player, game and round |
| Games > Visibility Rules | `games-access-settings` | `browse-games-access-settings`, `edit-games-access-settings` | which conditions open the games for a user |
| Games > Games Settings | `game-settings` | `browse-game-settings`, `edit-game-settings` | the smallest win of the banner, the alert limit of unmatched wins |
| Games > Wins with no matching bet | `unmatched-game-wins` | `games_utd.browse-unmatched-wins` | wins with no bet of the same player in the same round |
| Games > Held studio wins | `game-studio-held` | `edit-games` | pay or leave unpaid a held win, and lift a full hold |
| Third Party Settings > Games | `third-party-settings` | `edit-games` | first studio: switch, app key, the base address to hand over |
| Third Party Settings > Games studio | `third-party-settings` | `edit-games` | second studio: switch, environment, keys, limits, allowed addresses |

**Each game:** `custom_id` is the game id at the provider. The display mode picks the link the app loads: Half Screen, Full Screen or HD Half Screen.
**Each user:** the can-play field of the user form is always, never, or by the rules. Once a user meets a rule the games stay open for that user.

**The second studio:** its provider sends no transaction id, so these protect the coins: every call must come from the studio (its addresses, or a signature of its calls), a win needs a bet behind it, an equal win with no new bet is held for you to review, the limits of the card hold what is above them, and the admins get an alert.

### Set it up (once)
1. Third Party Settings > Games: paste the app key the provider gave you and switch the studio on.
2. Copy the base address from the same card and give it to the provider. It is the address of the server only, with no path.
3. Games > All Games: add the games, or import the provider's JSON. Each item needs `gameId`, `name` and `full_url`; `half_url` and `hd_url` are optional.
4. Games > Visibility Rules: choose who sees the games.
5. If your server is behind a proxy with a public address, set `TRUSTED_PROXIES` in `.env` before the next step.
6. Only for the second studio: before you open it, get the addresses of its servers or a signing secret from the provider. Save one of them in Third Party Settings > Games studio, then switch the studio on. If it was open before 2.3.1 without one of them, its games stop after the update until you add it. Save only the addresses of the studio: the card refuses a list that contains your own address.

## Server
**API** (under `api/`, for a signed-in user)

| Route | What it does |
|---|---|
| `GET all-games1/v2/catalogue` | the enabled games of the open studios |
| `POST all-games1/update-game` | `game_id`: marks the game the user is playing |
| `GET users/play` | who is playing now, by page |
| `GET users/stop-play` | the user left the game |
| `GET games-utd/studios` | the open studios and the ids of their games |
| `POST games-utd/studios/launch` | `game_id`, `embed` (`full` or `half`): the launch link of a game of the second studio |
| `GET games-utd/studios/held` | the user's own held wins |

The provider's calls (`leader-cc-game/*` and `wave/game/*`) are described in `API-INVENTORY.md`. They answer both under `/api` and on the bare path, and have no rate limit by address.

**Tables:** games and play log: `all_games`, `coin_game_users`, `coin_game_users_archive`, `coin_game_users_daily_aggregated`, `f_games__unlocks`. Studios and orders: `game_provider_settings`, `game_processed_orders`, `percentage_games`, `percentage_game_users`, `f_games_utd__studios`, `f_games_utd__wave_sessions`, `f_games_utd__wave_flows`, `f_games_utd__game_win_marks`, `f_games_utd__world_launch_tokens`, `f_games_utd__world_purchases`. Old data only: `questions`, `f_games__names_backup_20261108`, `f_games__screen_flag_backup_20261106`.
**Schedules, queues, commands:** every day at 07:00 `coin_game:archive` moves old rounds to the archive and `coin-game:aggregate` builds the daily totals. The banner goes out from the queue, so a queue worker must run. By hand: `aggregate:old-coin-game-users`, `games:unlock-backfill` (add `--dry-run` to see the count first).
**Notifications:** the panel bell tells the admins about a held win, a full hold and refused calls of the second studio. The app gets the realtime event `game.win.event`.

## App
| Screen | Route | File |
|---|---|---|
| Games page | `/gamesPage` | `games/presentation/games/view/games_page.dart` |
| Games picker (bottom sheet) | opened by `games.picker` | `games/presentation/picker/games_picker.dart` |
| A game, full page | opened by `games.launch` | `games_utd/web_view/leader_cc_game_web_view_screen.dart` |
| A game, small sheet | opened by `games.launch` with `mini` | `games_utd/web_view/mini_game_sheet.dart` |
| Loading screen of a game | none | `games_utd/web_view/game_loading_screen.dart` |

**Shows inside other screens:** a button on the home screen, a tab in the bottom bar, a row in the Me menu, and the big-win banner (`games_utd/banner/normal_games_banner.dart`).
**Places others can fill:** `games.world_entry`, under the header of the games page, empty by default.
**Pictures and icons:** icon key `games_utd.menu.icon`; `games/assets/` (icons and the page background) and `games_utd/assets/images/banner_game_win_screen.svga` (the banner).
**Words:** `games/games_strings.dart` and `games_utd/games_utd_strings.dart`. The English text is the key; translations come from the server (`Modules/GamesUtd/Resources/i18n/app/ar.json`).

## Change the look
Files under `Modules/GamesUtd` are signed: if you edit one, the server stops loading the feature. You do not need to edit them.

| You want | Do this |
|---|---|
| Colours | Settings > App colors. The screens use colour roles, so they follow. The game itself is drawn by its provider |
| Icon | Settings > App icons, key `games_utd.menu.icon` (192 px, webp or png, up to 64 KB) |
| Words, any language | panel > Translations. Your edits survive updates |
| Name, picture and size of a game | Games > All Games > edit |
| Fewer or more banners | Games > Games Settings > "Games bar: the smallest win shown" |
| An entry of your own on the games page | register a widget in `games.world_entry` from your own app feature folder |
| A whole screen of your own | your own app feature folder with a `FeatureModule` that answers `/gamesPage` and an `order` lower than 260 in its `feature.yaml`. The first module that answers a route wins |

Keep your code in a folder of your own (`lib/src/features/<yours>/`), never inside this feature's folder: an update replaces it.

## Common problems
| What you see | Why, and what to do |
|---|---|
| No games in the app | the switch `games` is closed, the user meets no visibility rule, the user is set to never, or no game is enabled |
| The games of one studio are missing | the studio is switched off in Third Party Settings |
| A game opens and stops at loading | the provider cannot reach your server, or the base address it has is wrong. It must be the address only, with no path |
| The provider gets `errorCode` 4005 | a field is missing, the studio is off, or no app key is saved |
| The provider gets `errorCode` 10004 | the app key in the panel is not the key the provider signs with |
| The provider gets `errorCode` 4004 | the balance does not cover the bet, or the games are closed |
| A user won and got no coins | look in Games > Held studio wins: the win is above a limit, or has no bet left (a possible repeat) |
| Every win of the second studio is held | the studio is in full hold. Review the wins, then lift it on the same page |
| No banner after a big win | the queue worker or Pusher is not running, or the win is under the smallest win |
| The second studio does not open, or its games disappeared | no check of its calls is set. Save its addresses or its signing secret on its card |
| The card refuses the list: "the address you are connected from" | the list has your own address or the address of your proxy. Set `TRUSTED_PROXIES`, then save only the addresses of the studio |
| The second studio gets 403 | the address it calls from is not in the list, or the signature is wrong. The alert in the panel bell says which |

## For developers
**`FeatureCalls` it answers**

| Call | Answer |
|---|---|
| `games.top_gamers()` | rows of the top players, or `[]` |
| `games.bet_total(int $userId, $from, $to)` | coins the user bet in the period (the end is not included) |
| `games.bettors_over($from, $to, int $min, int $afterUserId, int $limit)` | `[userId => coins]`, by user id, one page |
| `games.enabled_icons(int $limit = 8)` | `[{id, name, icon, order}]`, up to 50, cached about 10 minutes |

**Open the games by a condition of yours,** from your service provider. It gets its own switch on the Visibility Rules page:

```php
\Modules\GamesUtd\Support\UnlockConditions::register('my_rule', 'my_feature', [
    'label' => 'Has my badge',
    'hint'  => 'A user who has the badge sees the games.',
    'check' => fn (int $userId, ?int $threshold): bool => MyBadge::has($userId),
]);
```

- **A field on Games Settings:** `Modules\GamesUtd\Support\SettingFields::register`.
- **Another provider:** a class that implements `Modules\GamesUtd\Support\Studios\Studio` and one line in `StudioRegistry`. Both are signed files, so this is done in a release of the feature.
- **Open the picker from your screen:** fire the app place `games.picker` with `context`. To open one game, fire `games.launch` with `context`, `url`, and optionally `gameId` and `mini`.
- **Daily tasks:** a bet raises the activity `games.match_played` once for each order.

## Install, update, remove
- Install: `php artisan feature:install games_utd` shows the plan, `--apply` installs it closed, then `feature:open games_utd`. The wallet and the profile must be installed first.
- Update: replace the module and the app folders, then `php artisan feature:upgrade games_utd` (shows the plan) and again with `--apply`. If the server has an old `Modules/Games`, the update switches it off and you can delete its folder after it. `feature:remove games` is refused: the coin history lives in this feature.
- Remove: switch the studios off, wait until running rounds end and settle the held wins, then `php artisan feature:remove games_utd --apply`. The tables and the coin history stay.
- App: run `python3 tools/apply_features.py` after adding or removing the app folders, then build a new version.
