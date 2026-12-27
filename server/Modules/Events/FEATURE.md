# Events

The shared part of every event in the app: the weekly rounds, their prizes and winners, the rules pages, and the events tab on the home screen. Each kind of event is an add-on.

Slug `events` · server `Modules/Events` · app `lib/src/features/events` · needs `base:users@1`, `base:boundaries@1`, `mall`, `rewards` and `wallet` · works better with `gifts`, `cp` and `banners_splash`

## What it does
- The events tab of the home screen lists the events that run, the ones that come next, and the ones that ended in the last 7 days, each with a countdown. A tap opens the web page of the event.
- An event week runs from Sunday to Saturday, server time.
- A gift that an event counts wears the name of the event in the gifts box while the round runs.
- The panel shows who won and what was paid, and can take a prize back.

Without an add-on there is no event: the tab is empty.

| Add-on | The event |
|---|---|
| `weekly_star` | who sent the most and who received the most of the gifts of the week, up to the tenth place |
| `pk_event` | the official PK: the rooms and people with the best results |
| `charge_king` | levels of recharge, each with a prize |
| `event_weekly_cp` | the couples of the week (needs `cp`) |
| `game_welfare` | daily levels of play in the games |

## Settings
**Open or close it:** panel > App Features > Events, or `php artisan feature:open events` / `feature:close events`. While it is closed its routes answer 404, the events tab disappears, and its data stays. Each add-on has its own switch in the same page.

| Panel page (section Events) | Address | Permission | What you do there |
|---|---|---|---|
| Event Reports | `/admin/event-reports` | `browse-event_report` | the prizes that were paid, one tab for each event. The button that takes a prize back needs `return-switch-event_report` |
| Event Rules | `/admin/general-rols` | `browse-general-roles` | the text of the rules of each event in every language, and the address of its page |

There are no other settings. Each add-on adds its own page under the same section.

## Server
**API:** `GET api/events` answers the cards of the tab: the kind, the title, the start, the end and the address of the page.
**Tables:** `weekly_stars` (one row for a round; the column `type` names the event), `weekly_star_gifts`, `rewards`, `winners`, `winner_rewards`, `general_roles`.
**Schedules:** none of its own. Each add-on opens its rounds and pays its winners.
**Command:** `events:align-sunday-week --dry` prints the rounds that do not start on a Sunday, `--apply` moves them, `--to=` names the Sunday the running rounds end on. Needed once, on a server that ran events before version 1.4.21.

## App

| What | File |
|---|---|
| The tab | `presentation/events_hub_body.dart` |
| The countdown on a card | `presentation/event_countdown.dart` |
| What the tab asks the server | `data/events_hub_repository.dart`, `data/event_hub_item.dart` |
| The place of the tab in the strip | `events_module.dart` |

The pages of the events are web pages of the server: they need no new version of the app.
**Pictures:** `assets/icons`. **Words:** `events_strings.dart`. The English text is the key; translations come from the server.

## Change the look
Files under `Modules/Events` and the add-ons are signed: if you edit one, the server stops loading it. You do not need to edit them.

| You want | Do this |
|---|---|
| Words, any language | panel > Translations. Your edits survive updates |
| The rules of an event | panel > Event Rules |
| The picture of the coin on the pages | the wallet: one picture for the whole app |
| The colors of an event page | There is no setting for them. Each add-on has its own colors |
| Another page for an event | build your own page and put its address in Event Rules |

Keep your code in a folder of your own (`lib/src/features/<yours>/`), never inside this feature's folder: an update replaces it.

## Common problems
| What you see | Why, and what to do |
|---|---|
| The events tab is empty | No add-on is open, or none of them has a round |
| The card opens nothing | The event has no address in Event Rules |
| A round ended and no new one started | The scheduler of the server does not run |
| The top of an event is empty | The gifts feature is closed, or no gift of the round was sent |
| A kind of prize is missing in the form | The feature that owns this prize is not installed |
| `feature:remove events` is refused | An add-on is still installed: remove the add-ons first |

## For developers
**Ask the events.** These ports live in `Modules\Events\Ports` and answer empty when the events are not installed:

| Port | What it answers |
|---|---|
| `EventRewardReports` | `list()` the prizes that were paid, `reclaim()` takes one back, `userCoinReport()` the coins of one user |
| `EventSpotlight` | `previousWinnerCard()` the last winner of an event, for a banner |
| `EventMedalCatalogue` | `levels()` the medals the events give |
| `EventBadgePrizes` | `current()` the badges of the rounds that did not end |

```php
[$avatar, , $name] = app(\Modules\Events\Ports\EventSpotlight::class)->previousWinnerCard('weekly_star');
$rules = \App\Support\FeatureCalls::call('events.rule_text', '', 'weekly_star', 'en');
```

**Write a new kind of event.** It is an add-on: in its `feature.json` put `"kind": "addon"`, `"parent": "events"` and `"requires": ["events@^1"]`. Register it from `boot()` of your provider, with classes of `Modules\Events\Support`:

| Class | What you register |
|---|---|
| `EventHubCards::register()` | the card in the events tab, and when the round starts and ends |
| `GeneralRoleDefaults::seed()` | the rules page. It never writes over an edit of the admin |
| `EventReportTabs::register()` | a tab in Event Reports |
| `EventRewardKinds::registerList()`, `registerReclaim()` | the prizes of a table of yours, and how one is taken back |
| `EventSpotlightSources::register()` | the last winner |
| `EventMedalSources::register()`, `EventBadgePrizeSources::register()` | the medals and the badges you give |
| `EventGiftBadges::register()` | the name on the gifts your event counts |

```php
EventHubCards::register('my_event', 'my_event', 60, 'my_event_title', null, fn (): ?array => ['starts_at' => $from, 'ends_at' => $to]);
```

A key belongs to one owner: a second owner gets an exception.

- **Pay prizes through `EventPrizes`,** with a key for each payment: then the same prize is never paid twice. Do not write to the wallet.
- **Count gifts through `GiftBoards`,** and let the admin pick gifts with `GiftFields`. Without the gifts feature they answer empty.
- You can keep your rounds in `weekly_stars` with a `type` of your own. Never change the rows of another type.

## Install, update, remove
- Install: `php artisan feature:install events` shows the plan, `--apply` installs it closed, then `feature:open events`. Then each add-on the same way.
- Update: replace the module and the app folder, then `php artisan feature:upgrade events` (shows the plan) and again with `--apply`.
- Remove: the add-ons first, then `php artisan feature:remove events --apply`. The tables stay.
- App: run `python3 tools/apply_features.py` after adding or removing the app folder, then build a new version. Each add-on has an app folder of its own, for its card: add it too.
