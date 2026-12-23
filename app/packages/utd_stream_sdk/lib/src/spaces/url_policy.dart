/// Which addresses the kit opens when the SHARD sends one.
///
/// Two messages of the shard carry an address the kit connects to, with a token that is good for a short time: `TRAVEL_OK` (`ws_url`: the shard of the
/// city the user goes to) and `VOICE_PLAN` (`url`: the media server of the voice, with the token of a room). The shard is the owner's own server and is
/// trusted, but a message that is wrong, forged or changed on a connection that is not encrypted must not be able to send a token to somebody else's
/// address. So the kit opens such an address only when:
///  * the scheme is encrypted: `wss` (and `https` for the media server); never `ws` or `http` (except [allowInsecureLoopback], for development);
///  * there is no user name or password in it, and a host;
///  * the host is one of the owner's: the same host as the address the app's own server gave at the join (`CityJoin.wsUrl`), or a host under it, or one of [allowedHosts]
///    (`*.udt-stream.com` by default: the domain of UTD Stream).
///
/// An app that runs its shards and its media server under its own domain gives it in [allowedHosts] (to the client AND to the voice).
class CityUrlPolicy {
  const CityUrlPolicy({this.allowedHosts = const ['*.udt-stream.com'], this.allowInsecureLoopback = false});

  /// Hosts that are allowed whatever the join said: `example.com` (exactly that host) or `*.example.com` (any host under it, never `example.com` itself and never
  /// `evilexample.com`).
  final List<String> allowedHosts;

  /// For development: `ws`/`http` is accepted for `localhost`, `127.0.0.1`, `[::1]` and `10.0.2.2` (the host of the Android emulator). Never set it in a release build.
  final bool allowInsecureLoopback;

  static const _loopback = {'localhost', '127.0.0.1', '[::1]', '::1', '10.0.2.2'};

  /// Null when the address of a SHARD ([url], from `TRAVEL_OK`) may be opened; else the reason. [joinUrl] is the address the app's server gave at the join.
  String? checkShard(String url, {String? joinUrl}) => _check(url, joinUrl, const {'wss'});

  /// Null when the address of the MEDIA server ([url], from `VOICE_PLAN`) may be opened; else the reason.
  String? checkMedia(String url, {String? joinUrl}) => _check(url, joinUrl, const {'wss', 'https'});

  String? _check(String url, String? joinUrl, Set<String> schemes) {
    final Uri u;
    try {
      u = Uri.parse(url);
    } catch (_) {
      return 'not an address';
    }
    final host = u.host.toLowerCase();
    if (host.isEmpty) return 'no host';
    if (u.userInfo.isNotEmpty) return 'a user name or password in the address';
    final scheme = u.scheme.toLowerCase();
    if (_loopback.contains(host) && allowInsecureLoopback) {
      if (scheme != 'wss' && scheme != 'ws' && scheme != 'https' && scheme != 'http') return 'scheme $scheme';
      return null;
    }
    if (!schemes.contains(scheme)) return 'scheme $scheme is not encrypted (only ${schemes.join(' or ')})';
    if (_allowed(host)) return null;
    final base = joinUrl == null ? null : _hostOf(joinUrl);
    if (base != null && _sameDomain(host, base)) return null;
    return 'the host $host is not the owner\'s (not under the domain of the join address, and not in allowedHosts)';
  }

  bool _allowed(String host) {
    for (final raw in allowedHosts) {
      final p = raw.toLowerCase();
      if (p.startsWith('*.')) {
        if (host.endsWith(p.substring(1)) && host.length > p.length - 1) return true; // `.example.com` and something before it
      } else if (host == p) {
        return true;
      }
    }
    return false;
  }

  static String? _hostOf(String url) {
    try {
      final h = Uri.parse(url).host.toLowerCase();
      return h.isEmpty ? null : h;
    } catch (_) {
      return null;
    }
  }

  /// The same host, or a host UNDER it (`x.shard1.city.example.com` is of `shard1.city.example.com`). Never the parent domain: a join address on a shared hosting
  /// domain (`x.a.run.app`) must not make every `*.a.run.app` (or `*.co.uk`) the owner's. An address by number (an IP) is only itself.
  static bool _sameDomain(String host, String base) {
    if (host == base) return true;
    if (RegExp(r'^[0-9.]+$').hasMatch(base) || base.contains(':')) return false;
    return host.endsWith('.$base');
  }
}
