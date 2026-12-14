# Store

The shop where users buy frames, bubbles, entrances and wabbles with coins, and the bag where they keep, wear and gift them.

Slug `mall` · server `Modules/Mall` · app `lib/src/features/mall` · needs the base and `animated_media` · works better with `wallet` and `rewards`

## What it does
- The user opens the store, previews a product, then buys it for himself or as a gift for another user.
- Everything bought goes to the bag. From the bag he wears it, takes it off, or gives an unopened item to another user.
- An item lasts a number of days. The time starts at the first use, not at the purchase. Buying the same item again adds days.
- A product can ask for a VIP level. The level is checked on the one who receives it.
- The admin adds the products, orders the tabs of the store, closes any kind, and gifts a product to a user.
- Other features use the same products as prizes, and can sell a kind of their own in the store.

A new store is empty: add your products first. Payment is in coins, so it needs the Wallet feature. Without it the products show with no price and nothing can be bought.

| Kind | Number |
|---|---|
| Photo frame | 4 |
| Chat bubble | 5 |
| Entrance | 6 |
| Wabble | 12 |
| Profile frame | 28 |

## Settings
**Open or close it:** panel > App Features > Store, or `php artisan feature:open mall` / `feature:close mall`. While it is closed the store's routes answer 404, its menu rows and app screens disappear, and its data stays.

| Panel page | Address | Permission | What you do there |
|---|---|---|---|
| Store > Products | `wares` | `browse-wares` (`create-`, `edit-`, `delete-`) | add, edit, switch off or delete a product. One form: it shows the fields the chosen kind reads |
| Store > Store Types | `store-types` | `browse-store`, `edit-store` to save | the order of the tabs, and which kinds are open |
| Store > Ware Dedicate | `wares_dedicate` | `browse-gift-from-the-store`, `create-gift-from-the-store` to give | gift a product by the number people see on the user's name |

- **A product** has a kind, a name, a title, a picture, an animation (SVGA, MP4, VAP, PAG, alpha or WebP), a price in coins, a number of days and an optional VIP level. The price field shows only to platform admins and to an admin with `add_ware_price`.
- **A closed kind** is not shown, sold or gifted in the store. What users already own stays in their bag.
- **A product switched off** is hidden from buyers. It can still be a prize or an admin's gift.
- **A deleted product** takes its own pictures with it. A product a feature still gives as a prize cannot be deleted: the panel says where it is used.

| Setting | What it is |
|---|---|
| `mall_types` | written by the Store Types page: the kinds, their order and which are open |
| `WEAR_RECONCILE_SCHEDULE=true` in `.env` | lets the hourly check fix what users wear after an item ended. Off by default. Read `php artisan wear:reconcile --csv=<file>` first: it writes nothing |

## Server
**API** (under `api/`, for a signed-in user)

| Route | What it does |
|---|---|
| `GET mall/wares?type=<kind>` | the products of one kind |
| `POST mall/buy` | buy for himself |
| `POST mall/send` | buy as a gift |
| `GET mall/wabbleAll`, `GET profile-frame-wares`, `GET image-intro/{id}` | catalogues the app draws from |
| `GET user_info/my_pack`, `user_info/bag_sections` | the bag |
| `POST user_info/use_pack_item`, `user_info/takeOff` | wear, take off |
| `POST send_pack` | give an unopened item. The receiver goes by his small id in `to_user_id` |
| `GET my-store` | the user's balances shown on his page |

A purchase is refused before any coin moves when the product has no duration, the quantity is not a whole number, the VIP level is missing, the kind is closed, the coins are short, or the user owns the item for good.

**Tables:** `wares` (products), `packs` (what users own), `pack_logs`, `backgrounds`, and three backup tables `f_mall__*_backup_*`.
**Schedules:** `packs:delete-expired` every 5 minutes, `wear:reconcile` every hour (does nothing while its setting is off).
**Commands:** the same two. `wear:reconcile` is a dry run until you add `--apply`.
**Notifications:** a message to the user who receives a gift.

## App
| Screen | Route | File |
|---|---|---|
| Store | `/mall_screen` | `presentation/mall/view/mall_page.dart` |
| Bag | `/bag_screen` | `presentation/bag/view/bag_page.dart` |
| Send a product | a sheet, no route | `presentation/component/mall_send_sheet.dart` |

**Shows inside other screens:** the Store and My bag rows of the profile menu, the frame over the avatar, the colour of the name, the chat bubble, and the list of entrances on a user's page.
**Places others can fill:**

| Place | Data | Where it shows |
|---|---|---|
| `mall.look_preview` | `build`; the id is `profile_frame`, `entrance`, `backdrop` or `seat_shape` | the preview of a product, drawn by the feature that owns the look |
| `mall.bag_section` | `title`, optional `onTap`, `wareType` | one more tab in the bag |
| `bag.section_row` | `row` | how a row of that tab is drawn |

**Pictures and icons:** menu icons `mall.menu.icon` and `mall.menu.bag`, and the pictures in `assets/icons/` of this folder.
**Words:** `mall_strings.dart`. The English text is the key; translations come from the server (`Modules/Mall/Resources/i18n/app/ar.json`).

## Change the look
Files under `Modules/Mall` are signed: if you edit one, the server stops loading the feature. You do not need to edit them.

| You want | Do this |
|---|---|
| Colours | Settings > App colors. The screens use colour roles, so they follow |
| Icon of the Store row | Settings > App icons, key `mall.menu.icon` (192 px, webp or png, up to 64 KB) |
| Order of the tabs, or fewer tabs | Store > Store Types |
| Names and pictures of products | Store > Products. Translate the names in panel > Translations |
| Words, any language | panel > Translations. Your edits survive updates |
| Another preview of a product | register your own widget in `mall.look_preview`, from your own app feature folder |
| A whole store screen of your own | your own app feature folder with a `FeatureModule` that answers `/mall_screen` and an `order` lower than 460 in its `feature.yaml`. The first module that answers a route wins |

Keep your code in a folder of your own (`lib/src/features/<yours>/`), never inside this feature's folder: an update replaces it.

## Common problems
| What you see | Why, and what to do |
|---|---|
| The store is empty | no products yet, or every product of that kind is switched off |
| Products have no price and cannot be bought | the Wallet feature is not installed or is closed |
| A kind is missing from the store | it is closed in Store Types, or the feature that sells it is closed |
| A product cannot be deleted | a feature gives it as a prize. The message names the place: change the prize first |
| "Not for sale" for a product you see in the panel | it is switched off, or it belongs to a VIP level and is not sold |
| A gifted item is not worn | it waits in the bag, and its time starts when the user wears it |
| An ended item still shows | the app hides it at the next refresh. To fix old rows run `wear:reconcile` |

## For developers
**Sell a kind of your own.** In your provider:
```php
\Modules\Mall\Services\StoreTypes::offer(MY_TYPE, 'my_kind', 80);          // type, your switch, place of the tab
\Modules\Mall\Services\StoreKindHooks::register(MY_TYPE, 'maxQuantity', [1, 'One at a time']);
```
The kind is sold only while your feature is installed and open. Hooks: `listing`, `decorate`, `maxQuantity`, `taken`, `grantRefusal`, `gridColumns`, `formFields`, `normalize`, `deletePermission`, `ownDedicateScreen`, `listTitle`; each is described in `Services/StoreKindHooks.php`. In the app extend `StoreKind` (`store_kinds.dart`) and call `StoreKinds.register` when your kind needs its own cells or preview.

**Add a tab to the bag:** `Modules\Mall\Services\BagSections::offer('my_kind', 80, fn ($user) => $items)`, each item `id`, `name`, `image`, `expires_at`, then fill `mall.bag_section` in the app.

**Give a product as a prize:** tell the store, so that nobody deletes it. `$find` takes product ids and answers rows with `ware_id`, `reward` and an optional `url`.
```php
\Modules\Mall\Support\WareUsage::register('my_feature', fn (): string => __('my_feature::x.name'), $find);
```

| Call | Arguments | Answer |
|---|---|---|
| `wares.find` | product id | its plain values, or null |
| `wares.exists`, `wares.picker` | id; kind | bool; the panel's picker class |
| `wares.grant` | user id, product id, expire, sender id, receive type | bool |
| `mall.grant_ware` | user, product id, days, source | bool |
| `mall.has_in_pack` | user id, kind, worn only | bool |
| `mall.ware_used_by` | product ids | who uses them |

Never write `packs` yourself. Wrap calls to these classes in `class_exists`: your feature must work without the store.

## Install, update, remove
- Install: `php artisan feature:install mall` shows the plan, `--apply` installs it closed, then `feature:open mall`.
- Update: replace the module and the app folder, then `php artisan feature:upgrade mall` (shows the plan) and again with `--apply`.
- Remove: `php artisan feature:remove mall --cascade --apply`. The features that need it go with it. Products and bags stay in the database.
- App: run `python3 tools/apply_features.py` after adding or removing the app folder, then build a new version.
