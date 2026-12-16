import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/core/base/user_fields.dart';
import 'package:general/src/core/widgets/identity/identity_chip.dart';
import 'package:general/src/core/widgets/identity/identity_slots.dart';
import 'package:general/src/features/special_id/special_id_look.dart';

/// The ID of the Me page in the one identity chip (core/widgets/identity): a tap copies what is drawn (the special ID, else the UID) and says so.
/// [prefix] is the text before the ID in the looks that write it ("UID:"); [textKey] is the key of the text itself.
/// With a worn special ID in [extras] the chip draws it as the store does (SVGA plate and running number) instead of the plain text.
class MeIdChip extends StatelessWidget {
  const MeIdChip({super.key, required this.id, this.prefix = '', this.textKey, this.surface = IdentitySurface.surface, this.extras});

  final String id;
  final String prefix;
  final Key? textKey;
  final IdentitySurface surface;
  final UserExtras? extras;

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: id));
    AppToast.success(context, StringManager.theTextHasBeenCopied.tr());
  }

  @override
  Widget build(BuildContext context) {
    final look = SpecialIdLook.fromExtras(extras);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _copy(context),
      child: look != null
          ? SpecialIdLookLine(key: textKey, look: look)
          : IdentityChip(
              surface: surface,
              content: IdentityChipContent(
                ltr: true,
                leading: const Icon(Icons.copy),
                child: Text('$prefix$id', key: textKey, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
    );
  }
}
