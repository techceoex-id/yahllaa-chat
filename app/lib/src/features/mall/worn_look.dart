import 'package:general/src/core/base/places.dart';
import 'package:general/src/core/base/user_fields.dart';

/// The places the profile reads (keys and values in lib/src/features/profile/FEATURE.md); the bag fills them from what the user wears.
const String wornFrameOverlayPlace = 'profile.avatar_overlay';
const String wornNameLookPlace = 'profile.name_look';

/// The frame worn over the avatar: `url` and `type` ('' = still image, else the animation kind). Nothing worn: null.
final PlaceEntry wornFrameEntry = PlaceEntry(id: 'worn_frame', feature: 'mall', data: {
  'read': (UserExtras extras) {
    final url = extras.text('frame');
    if (url.trim().isEmpty) return null;
    return <String, Object?>{'url': url, 'type': extras.text('frame_type')};
  },
});

/// The coloured name worn: `nameColor` (`#RRGGBB`). The emblem and the grade belong to whoever sells grades, so they stay empty. Nothing worn: null.
final PlaceEntry wornNameLookEntry = PlaceEntry(id: 'worn_name', feature: 'mall', data: {
  'read': (UserExtras extras) {
    // the server names the colour `colored_name` (Mall's worn_pack); older answers and the session attribute use the other two spellings
    var color = extras.text('colored_name');
    if (color.trim().isEmpty) color = extras.text('color_name');
    if (color.trim().isEmpty) color = extras.text('ncolor');
    // the flag is not always sent with it: a value that starts with '#' is the colour itself
    if (!color.startsWith('#')) return null;
    if (!extras.flag('has_color_name') && !color.startsWith('#')) return null;
    return <String, Object?>{'emblem': '', 'nameColor': color, 'grade': 0};
  },
});

/// The same worn colour, read through the `user.look` place: the room's user card (the profile sheet, the seat card and the
/// chat name) asks there, while the profile tab asks `profile.name_look`. Without this entry that place stays empty, so the
/// sheet drew a plain white name while the profile tab drew the VIP colour.
final PlaceEntry wornUserNameLookEntry = PlaceEntry(id: 'worn_name_look', feature: 'mall', data: {
  'nameColorOf': (UserExtras extras) {
    final color = _wornColorOf(extras);
    return color.startsWith('#') ? color : '';
  },
  'hasColoredName': (UserExtras extras) => _wornColorOf(extras).startsWith('#'),
});

/// The colour the server sent for this user's name: `colored_name` (Mall's worn_pack), then the older spellings.
String _wornColorOf(UserExtras extras) {
  var color = extras.text('colored_name');
  if (color.trim().isEmpty) color = extras.text('color_name');
  if (color.trim().isEmpty) color = extras.text('ncolor');
  return color.trim();
}
