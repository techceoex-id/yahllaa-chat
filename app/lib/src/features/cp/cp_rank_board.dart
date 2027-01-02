import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/core/base/places.dart';
import 'package:general/src/features/cp/cp_remote.dart';

/// The CP (Couples) board of the rankings screen. It is an entry of the
/// `ranking.tab` place like the agency board, so it follows whatever look the
/// panel gives that slot (its stage picture and colours), and it ranks couples
/// by the points their relation holds. The two people of a couple are drawn side
/// by side in one ring, the way the profile badge draws them.
final PlaceEntry cpRankingTab = PlaceEntry(
  id: 'cp',
  order: 70,
  feature: 'cp',
  data: {
    'titleKey': 'CP',
    'builder': (BuildContext _, Map<String, Object?> scope) => CpRankBoard(scope: CpRankScope(scope)),
  },
);

/// What the rankings screen lends a board (its ink, stage picture, the
/// controller that swipes between boards, the notifier the inner period tabs
/// report to), read out of the values it hands to the `ranking.tab` builder.
class CpRankScope {
  CpRankScope(Map<String, Object?> values)
      : color = (values['color'] as Color?) ?? const Color(0xFFFFFFFF),
        imageRank = (values['imageRank'] as String?) ?? '',
        index = (values['index'] as int?) ?? 0,
        legacyIndex = (values['legacyIndex'] as int?) ?? -1,
        rankController = values['rankController'] as TabController,
        innerTabNotifier = values['innerTabNotifier'] as ValueNotifier<int>?,
        isOld = values['isOld'] == true,
        innerTabBar = values['innerTabBar'] as Widget Function(TabController)?;

  final Color color;
  final String imageRank;
  final int index;
  final int legacyIndex;
  final TabController rankController;
  final ValueNotifier<int>? innerTabNotifier;
  final bool isOld;
  final Widget Function(TabController controller)? innerTabBar;
}

/// One row of the board: the rank, the couple (two pictures in one ring), their
/// names, the level and the points.
class CpRankRow {
  CpRankRow(this.json);

  final Map<String, dynamic> json;

  int get rank => (json['rank'] as num?)?.toInt() ?? 0;
  int get score => (json['score'] as num?)?.toInt() ?? 0;
  String get scoreText => '${json['score_text'] ?? ''}';
  int get level => (json['level'] as num?)?.toInt() ?? 0;
  String get cardImage => '${json['card_image'] ?? ''}';
  String get cardTitle => '${json['card_title'] ?? ''}';
  String get ownerName => '${json['name'] ?? ''}';
  String get ownerAvatar => '${json['avatar'] ?? ''}';
  String get partnerName => '${json['partner_name'] ?? ''}';
  String get partnerAvatar => '${json['partner_avatar'] ?? ''}';
  bool get isMe => json['is_me'] == true;
}

/// The board itself: it fetches its own periods and draws them with the look the
/// screen lends it.
class CpRankBoard extends StatefulWidget {
  const CpRankBoard({super.key, required this.scope});

  final CpRankScope scope;

  @override
  State<CpRankBoard> createState() => _CpRankBoardState();
}

class _CpRankBoardState extends State<CpRankBoard> with SingleTickerProviderStateMixin {
  late final TabController _periods = TabController(length: 4, vsync: this);
  final List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic>? _me;
  bool _loading = false;
  bool _loaded = false;

  /// The server's periods, in the order the tabs show them.
  static const List<int> _types = [1, 2, 3, 4];

  CpRankScope get _scope => widget.scope;

  @override
  void initState() {
    super.initState();
    _scope.rankController.addListener(_loadWhenOpened);
    _periods.addListener(_onPeriod);
    _loadWhenOpened();
  }

  void _onPeriod() {
    if (_periods.indexIsChanging) return;
    _scope.innerTabNotifier?.value = _periods.index;
    _fetch();
  }

  /// The screen used to fetch when the user landed on the board; the board does
  /// the same on its own.
  void _loadWhenOpened() {
    if (_scope.rankController.index == _scope.index) _fetch();
  }

  @override
  void dispose() {
    _scope.rankController.removeListener(_loadWhenOpened);
    _periods.removeListener(_onPeriod);
    _periods.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final data = await di<CpRemote>().ranking(type: _types[_periods.index]);
      final top = (data['top'] as List?) ?? const [];
      final other = (data['other'] as List?) ?? const [];
      final rows = [...top, ...other].whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (!mounted) return;
      setState(() {
        _rows
          ..clear()
          ..addAll(rows);
        final me = data['user'];
        _me = me is Map ? Map<String, dynamic>.from(me) : null;
        _loaded = true;
      });
    } catch (_) {
      // A board that cannot be read stays as it is; the period can be asked again.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final innerBar = _scope.innerTabBar;
    final rows = _rows;
    final me = _me;
    final showMe = me != null && rows.every((r) => '${r['cp_id']}' != '${me['cp_id']}');

    return Column(
      children: [
        if (innerBar != null) innerBar(_periods),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: _loading
                      ? const CircularProgressIndicator()
                      : Text(
                          _loaded ? 'Belum ada pasangan CP' : '',
                          style: TextStyle(color: _scope.color, fontSize: 14),
                        ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: rows.length + (showMe ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (showMe && i == rows.length) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _row(CpRankRow(Map<String, dynamic>.from(me)), mine: true),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _row(CpRankRow(rows[i]), mine: rows[i]['is_me'] == true),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _row(CpRankRow row, {bool mine = false}) {
    const double avatar = 42;
    final color = _scope.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: mine ? 0.16 : 0.06),
        borderRadius: BorderRadius.circular(16),
        border: mine ? Border.all(color: color.withValues(alpha: 0.5)) : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              row.rank > 0 ? '${row.rank}' : '-',
              textAlign: TextAlign.center,
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: avatar * 1.55,
            height: avatar,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (row.cardImage.isNotEmpty)
                  Positioned(
                    left: 0,
                    child: UserImage(image: row.cardImage, imageSize: avatar, isAsset: false),
                  ),
                Positioned(
                  left: avatar * 0.12,
                  child: UserImage(image: row.ownerAvatar, imageSize: avatar * 0.66, displayName: row.ownerName),
                ),
                Positioned(
                  left: avatar * 0.78,
                  child: UserImage(image: row.partnerAvatar, imageSize: avatar * 0.66, displayName: row.partnerName),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  row.partnerName.isEmpty ? row.ownerName : '${row.ownerName} & ${row.partnerName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  row.cardTitle.isEmpty ? 'Lv ${row.level}' : 'Lv ${row.level} · ${row.cardTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color.withValues(alpha: 0.8), fontSize: 12),
                ),
              ],
            ),
          ),
          if (row.scoreText.isNotEmpty)
            Text(
              row.scoreText,
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 14),
            ),
        ],
      ),
    );
  }
}
