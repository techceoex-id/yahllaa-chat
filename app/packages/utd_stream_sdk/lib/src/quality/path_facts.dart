import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

/// What the transport's stats say about the path the media travels on: the kind of the two candidates of the selected pair, the
/// protocol, and the audio byte totals (the totals only grow while packets move, which is how "when did anything last arrive" is learned).
///
/// Every field is null when the stats do not say: a null is never a measured zero.
class UTDPathFacts {
  const UTDPathFacts({this.pairLocalType, this.pairRemoteType, this.protocol, this.audioBytesReceived, this.audioBytesSent});

  /// `host` | `srflx` | `prflx` | `relay` (the engine's vocabulary).
  final String? pairLocalType;
  final String? pairRemoteType;

  /// `udp` | `tcp` | `tls` (for a relayed path, the protocol to the relay).
  final String? protocol;

  /// Cumulative audio bytes received / sent over the transport.
  final int? audioBytesReceived;
  final int? audioBytesSent;
}

const _pairTypes = {'host', 'srflx', 'prflx', 'relay'};
const _protocols = {'udp', 'tcp', 'tls'};

String? _word(Object? v, Set<String> allowed) {
  if (v is! String) return null;
  final s = v.toLowerCase();
  return allowed.contains(s) ? s : null;
}

int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

/// Reads [UTDPathFacts] from a stats read of one transport (`getStats()` of a sender or a receiver). Never throws.
UTDPathFacts utdPathFactsFromStats(List<rtc.StatsReport> reports) {
  String? selectedPairId;
  final pairs = <String, Map<dynamic, dynamic>>{};
  final local = <String, Map<dynamic, dynamic>>{};
  final remote = <String, Map<dynamic, dynamic>>{};
  int? rx;
  int? tx;
  for (final r in reports) {
    try {
      switch (r.type) {
        case 'transport':
          final id = r.values['selectedCandidatePairId'];
          if (id is String && id.isNotEmpty) selectedPairId = id;
        case 'candidate-pair':
          pairs[r.id] = r.values;
        case 'local-candidate':
          local[r.id] = r.values;
        case 'remote-candidate':
          remote[r.id] = r.values;
        case 'inbound-rtp':
          if ((r.values['kind'] ?? r.values['mediaType']) == 'audio') rx = (rx ?? 0) + (_int(r.values['bytesReceived']) ?? 0);
        case 'outbound-rtp':
          if ((r.values['kind'] ?? r.values['mediaType']) == 'audio') tx = (tx ?? 0) + (_int(r.values['bytesSent']) ?? 0);
        default:
          break;
      }
    } catch (_) {
      /* one odd report must not cost the rest */
    }
  }
  var pair = selectedPairId == null ? null : pairs[selectedPairId];
  pair ??= pairs.values.where((v) => v['selected'] == true || v['nominated'] == true).firstOrNull;
  final l = pair == null ? null : local[pair['localCandidateId']];
  final rm = pair == null ? null : remote[pair['remoteCandidateId']];
  final lType = _word(l?['candidateType'], _pairTypes);
  // A relayed path says which protocol it speaks to the relay; any other path, its own.
  final protocol = _word(lType == 'relay' ? (l?['relayProtocol'] ?? l?['protocol']) : l?['protocol'], _protocols);
  return UTDPathFacts(
    pairLocalType: lType,
    pairRemoteType: _word(rm?['candidateType'], _pairTypes),
    protocol: protocol,
    audioBytesReceived: rx,
    audioBytesSent: tx,
  );
}
