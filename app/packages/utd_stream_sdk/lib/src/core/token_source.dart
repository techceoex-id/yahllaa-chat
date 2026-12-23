import 'dart:async';

/// Where a UI's room tokens come from: the app's own [provider] when it set one, otherwise the engine, replaying the arguments of the last
/// mint. It is what lets a session re-establish itself after a drop (or mint again after an expired user token) without asking the host
/// app to repeat itself.
///
/// [Req] is the UI's own request type (its arguments of a mint), [Res] the response it uses. The mint itself, with the facts only the UI
/// can resolve, is the caller's; this class owns the replay, the "can we mint at all" rule, and the refusal hook.
class UTDTokenSource<Req, Res> {
  UTDTokenSource({required this.provider, required this.adopt, required this.noteRefusal});

  /// The app's own minting function, if it set one (read each time: the app may set it late).
  final Future<Res> Function()? Function() provider;

  /// Applies a minted response (bearer, renewal schedule, prewarm).
  final void Function(Res res) adopt;

  /// A refusal the engine called final must stop the loops before it reaches the caller; otherwise the caller's own error handling is
  /// free to ask again, which is how a suspended project was knocked on 5,489 times.
  final void Function(Object error) noteRefusal;

  /// The arguments of the last [mint].
  Req? last;

  /// Whether a mint can happen on its own (a provider, or a previous [mint] to replay).
  bool get canMint => provider() != null || last != null;

  /// Records [req] as the one to replay, runs [call], hands a final refusal to [noteRefusal] and a response to [adopt].
  Future<Res> mint(Req req, Future<Res> Function() call) async {
    last = req;
    final Res res;
    try {
      res = await call();
    } catch (e) {
      noteRefusal(e);
      rethrow;
    }
    adopt(res);
    return res;
  }

  /// Mints a brand-new token. Always goes to the app's provider or the engine, never replays a stored token or URL: the engine assigns the
  /// media node per room, and a client that dialed its remembered node was observed landing on a different node than the one hosting its
  /// room. [replay] mints from the stored arguments (a UI passes its public mint so an override of it is still the one that mints).
  Future<Res> mintFresh({required Future<Res> Function(Req last) replay}) {
    final custom = provider();
    if (custom != null) return custom();
    final l = last;
    if (l == null) {
      throw StateError(
        'No token can be minted: no previous mint and no token provider. Set a token provider if your backend signs tokens.',
      );
    }
    return replay(l);
  }
}
