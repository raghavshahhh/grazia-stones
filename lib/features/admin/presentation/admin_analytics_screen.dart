import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timeago/timeago.dart' as timeago;

import 'package:grazia_stones/core/services/supabase_service.dart';
import 'package:grazia_stones/features/admin/presentation/admin_ai_usage_screen.dart' show isMissingRpcError;
import 'package:grazia_stones/shared/theme/colors.dart';
import 'package:grazia_stones/shared/theme/theme_provider.dart';

/// Loads `admin_app_analytics(p_since)` (supabase/migrations/20261122000000_app_events.sql). Tests pass a fake.
typedef AdminAnalyticsLoader = Future<Map<String, dynamic>> Function(DateTime? since);

Future<Map<String, dynamic>> _loadFromSupabase(DateTime? since) async {
  final db = SupabaseService.instance.clientOrNull;
  if (db == null) throw StateError('Not connected to the server.');
  final data = await db.rpc('admin_app_analytics', params: {'p_since': since?.toUtc().toIso8601String()});
  return data is Map ? Map<String, dynamic>.from(data) : const {};
}

const featureLabels = {
  'stone_view': 'Stone pages',
  'catalogue': 'Catalogue & search',
  'wall_3d': '3D Wall',
  'live_ar': 'Live AR',
  'ai_studio': 'AI Studio',
  'aarna': 'Aarna chat',
  'measure': 'Measure',
  'quote_form': 'Quote form opened',
  'sample_form': 'Sample form opened',
  'dealers': 'Dealer finder',
};

/// Admin: who uses the app and which features, from first-party app events.
class AdminAnalyticsScreen extends ConsumerStatefulWidget {
  const AdminAnalyticsScreen({super.key, this.load = _loadFromSupabase});

  final AdminAnalyticsLoader load;

  @override
  ConsumerState<AdminAnalyticsScreen> createState() => _AdminAnalyticsScreenState();
}

class _AdminAnalyticsScreenState extends ConsumerState<AdminAnalyticsScreen> {
  static const _periods = {'today': 'Today', '7d': '7 days', '30d': '30 days', 'all': 'All time'};
  final _num = NumberFormat.decimalPattern('en_IN');

  String _period = '7d';
  bool _loading = true;
  String? _error;
  bool _notEnabled = false;
  Map<String, dynamic> _d = const {};

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  DateTime? _since() {
    final now = DateTime.now();
    return switch (_period) {
      'today' => DateTime(now.year, now.month, now.day),
      '7d' => now.subtract(const Duration(days: 7)),
      '30d' => now.subtract(const Duration(days: 30)),
      _ => null,
    };
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
      _notEnabled = false;
    });
    try {
      final d = await widget.load(_since());
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _d = const {};
        if (isMissingRpcError(e)) {
          _notEnabled = true;
        } else {
          _error = e is PostgrestException ? e.message : (e is StateError ? e.message : 'Could not load analytics: $e');
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
  List<Map<String, dynamic>> _list(String key) => [
        for (final r in (_d[key] is List ? _d[key] as List : const [])) if (r is Map) Map<String, dynamic>.from(r),
      ];

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(themePaletteProvider);
    final totals = _d['totals'] is Map ? Map<String, dynamic>.from(_d['totals'] as Map) : const <String, dynamic>{};
    final users = _list('users');
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => context.canPop() ? context.pop() : context.go('/admin/dashboard'),
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: palette.textPrimary, size: 18),
        ),
        title: Text('Analytics',
            style: GoogleFonts.playfairDisplay(fontSize: 20, fontWeight: FontWeight.w700, color: palette.textPrimary)),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: Icon(Icons.refresh_rounded, color: palette.textPrimary),
            onPressed: _loading ? null : _fetch,
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: _fetch,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in _periods.entries)
                      ChoiceChip(
                        label: Text(p.value),
                        selected: _period == p.key,
                        onSelected: _loading
                            ? null
                            : (_) {
                                setState(() => _period = p.key);
                                _fetch();
                              },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_loading) const LinearProgressIndicator(),
                if (_notEnabled)
                  _message(palette, Icons.cloud_off_rounded, 'Analytics is not enabled on the server yet.',
                      'The app_events migration has not been applied.')
                else if (_error != null)
                  _message(palette, Icons.error_outline_rounded, 'Could not load analytics', _error!, isError: true)
                else if (!_loading) ...[
                  _stats(palette, [
                    ('Devices', _int(totals['devices'])),
                    ('Signed in', _int(totals['signed_in'])),
                    ('App opens', _int(totals['opens'])),
                    ('New sign-ups', _int(totals['signups'])),
                  ]),
                  const SizedBox(height: 6),
                  _stats(palette, [
                    ('Quotes', _int(totals['quotes'])),
                    ('Samples', _int(totals['samples'])),
                    ('AI renders', _int(totals['renders'])),
                  ]),
                  _heading(palette, 'Feature use', 'times opened · people'),
                  _bars(palette, [
                    for (final f in _list('features'))
                      (featureLabels[f['feature']] ?? '${f['feature']}', _int(f['uses']), _n(_int(f['people']), 'person', 'people')),
                  ]),
                  _heading(palette, 'Daily active people', null),
                  _bars(palette, [
                    for (final d in _list('daily').reversed.take(30))
                      (_day(d['day']), _int(d['people']), _n(_int(d['opens']), 'open', 'opens')),
                  ]),
                  _heading(palette, 'Devices by platform', null),
                  _bars(palette, [
                    for (final p in _list('platforms')) (_platform('${p['platform']}'), _int(p['devices']), ''),
                  ]),
                  _heading(palette, 'Most viewed stones', 'views · people'),
                  _bars(palette, [
                    for (final s in _list('top_stones'))
                      ('${s['name'] ?? 'Removed stone'}', _int(s['views']), _n(_int(s['people']), 'person', 'people')),
                  ]),
                  _heading(palette, 'People', 'latest first'),
                  if (users.isEmpty) _empty(palette),
                  for (final u in users) _userTile(palette, u),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _day(Object? v) {
    final d = DateTime.tryParse('$v');
    return d == null ? '$v' : DateFormat('EEE d MMM').format(d);
  }

  String _platform(String p) => switch (p.toLowerCase()) { 'ios' => 'iPhone', 'android' => 'Android', 'web' => 'Web', _ => p };

  String _n(int n, String one, String many) => '${_num.format(n)} ${n == 1 ? one : many}';

  Widget _heading(LuxuryPalette palette, String title, String? hint) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: palette.textPrimary)),
            ),
            if (hint != null) Text(hint, style: GoogleFonts.inter(fontSize: 11, color: palette.textSecondary)),
          ],
        ),
      );

  Widget _empty(LuxuryPalette palette) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text('Nothing in this period yet.', style: GoogleFonts.inter(fontSize: 13, color: palette.textSecondary)),
      );

  Widget _bars(LuxuryPalette palette, List<(String, int, String)> rows) {
    if (rows.isEmpty) return _empty(palette);
    final max = rows.map((r) => r.$2).fold(1, (a, b) => b > a ? b : a);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          for (final (label, value, extra) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(fontSize: 13, color: palette.textPrimary)),
                      ),
                      Text('${_num.format(value)}${extra.isEmpty ? '' : ' · $extra'}',
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: palette.textSecondary)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: value / max,
                      minHeight: 6,
                      backgroundColor: palette.background,
                      color: palette.primary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _message(LuxuryPalette palette, IconData icon, String title, String body, {bool isError = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: Column(
        children: [
          Icon(icon, size: 40, color: isError ? palette.error : palette.textSecondary),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: palette.textPrimary)),
          const SizedBox(height: 6),
          Text(body, textAlign: TextAlign.center, style: GoogleFonts.inter(fontSize: 13, color: palette.textSecondary)),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: _fetch, child: const Text('Try again')),
        ],
      ),
    );
  }

  Widget _stats(LuxuryPalette palette, List<(String, int)> stats) {
    return Row(
      children: [
        for (final (label, value) in stats)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                children: [
                  FittedBox(
                    child: Text(_num.format(value),
                        style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: palette.textPrimary)),
                  ),
                  const SizedBox(height: 2),
                  Text(label,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(fontSize: 11, color: palette.textSecondary)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _userTile(LuxuryPalette palette, Map<String, dynamic> u) {
    final guest = u['user_id'] == null;
    final name = u['full_name'] as String?;
    final email = u['email'] as String?;
    final title = guest ? 'Signed-out ${_platform('${u['platform'] ?? ''}')} device' : (name ?? email ?? 'Account');
    final seen = DateTime.tryParse('${u['last_seen']}');
    final uses = [
      if (_int(u['stone_views']) > 0) '${_int(u['stone_views'])} stones',
      if (_int(u['wall_3d']) > 0) '${_int(u['wall_3d'])} 3D Wall',
      if (_int(u['live_ar']) > 0) '${_int(u['live_ar'])} Live AR',
      if (_int(u['ai_studio']) > 0) '${_int(u['ai_studio'])} AI Studio',
      if (_int(u['aarna']) > 0) '${_int(u['aarna'])} Aarna',
    ];
    final line = GoogleFonts.inter(fontSize: 13, color: palette.textSecondary, height: 1.5);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: palette.textPrimary)),
          if (!guest && name != null && email != null)
            Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: line),
          const SizedBox(height: 6),
          Text(uses.isEmpty ? 'Browsed ${_int(u['screens'])} screens' : uses.join(' · '), style: line),
          Text(
            '${_int(u['opens'])} opens · ${_int(u['screens'])} screens'
            '${seen != null ? ' · last seen ${timeago.format(seen)}' : ''}',
            style: line,
          ),
        ],
      ),
    );
  }
}
