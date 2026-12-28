import 'package:general/src/components/idempotency_key/idempotency_key.dart';

/// Permintaan kirim Lucky Box: satu instance = satu tap, jadi kunci idempotensinya dibuat di konstruktor
/// dan dipakai ulang kalau request yang sama di-retry.
class LuckyBoxParam {
  LuckyBoxParam({
    required this.boxId,
    this.quantity = '1',
    this.venueId,
    this.fromVenueId,
    String? idempotencyKey,
  }) : idempotencyKey = idempotencyKey ?? IdempotencyKey.generate();

  final String boxId;
  final String quantity;
  final String? venueId;
  final String? fromVenueId;
  final String idempotencyKey;
}
