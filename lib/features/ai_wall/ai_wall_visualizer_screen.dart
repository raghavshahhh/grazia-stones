import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:grazia_stones/core/models/stone.dart';
import 'package:grazia_stones/core/providers/ai_usage_provider.dart';
import 'package:grazia_stones/core/providers/stone_providers.dart' show allStonesProvider;
import 'package:grazia_stones/core/services/ai_consent.dart';
import 'package:grazia_stones/core/services/ai_endpoint_client.dart';
import 'package:grazia_stones/core/services/billing_service.dart';
import 'package:grazia_stones/features/ai_viz/services/ai_studio_render.dart';
import 'package:grazia_stones/features/ai_wall/ai_wall_math.dart';
import 'package:grazia_stones/features/ai_wall/wall_layout.dart';
import 'package:grazia_stones/features/ai_viz/services/ai_history.dart';
import 'package:grazia_stones/shared/widgets/grazia_image_mark.dart';
import 'package:grazia_stones/shared/widgets/ai_image_actions.dart';
import 'package:grazia_stones/core/di.dart' show authRiverpodProvider;
import 'package:grazia_stones/shared/theme/colors.dart';
import 'package:grazia_stones/shared/theme/theme_provider.dart';
import 'package:grazia_stones/shared/widgets/category_design_picker.dart';
import 'package:grazia_stones/shared/widgets/grazia_logo_loader.dart';
import 'package:grazia_stones/shared/widgets/smart_stone_image.dart';

/// AI Wall Visualizer (replaces the drawn 3D wall, client Dec 2026): pick a design or upload one, type the wall
/// like you would to Gemini ("20 by 20 ft wall in a lobby"), get a real picture of that wall with the design at
/// its true piece size, plus how many pieces it takes.
class AiWallVisualizerScreen extends ConsumerStatefulWidget {
  final String? initialStoneId;
  final String? initialPrompt;
  const AiWallVisualizerScreen({super.key, this.initialStoneId, this.initialPrompt});

  @override
  ConsumerState<AiWallVisualizerScreen> createState() => _AiWallVisualizerScreenState();
}

class _Turn {
  final String text;
  final String designName;
  final String info;
  final DateTime startedAt = DateTime.now();
  Uint8List? image;
  /// The wall face the app laid out at true scale (panels only): shown under the image as the exact layout.
  Uint8List? layout;
  String? error;
  _Turn(this.text, this.designName, this.info);
  bool get loading => image == null && error == null;
}

const _examples = [
  '10 by 10 ft living room feature wall',
  '20 by 20 ft wall in a hotel lobby',
  '12 by 9 ft TV wall with warm lights',
];

class _AiWallVisualizerScreenState extends ConsumerState<AiWallVisualizerScreen> {
  late final _text = TextEditingController(text: widget.initialPrompt ?? '');
  final _scroll = ScrollController();
  final _turns = <_Turn>[];

  Stone? _stone;
  Uint8List? _designBytes; // the picked design's photo, or the user's upload
  String? _uploadName;
  bool _loadingDesign = false;
  bool _busy = false;
  int _etaMs = RenderEta.defaultMs;
  Timer? _tick; // refreshes the countdown while an image is made

  @override
  void initState() {
    super.initState();
    final id = widget.initialStoneId;
    if (id != null) {
      ref.read(allStonesProvider.future).then((all) {
        final s = all.where((s) => s.id == id).firstOrNull;
        if (s != null && mounted) _useStone(s);
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _designName => _stone?.name ?? _uploadName ?? '';

  Future<void> _useStone(Stone s) async {
    setState(() {
      _stone = s;
      _uploadName = null;
      _loadingDesign = true;
    });
    try {
      final url = s.arTexture ?? s.mainImageUrl ?? (s.images.isNotEmpty ? s.images.first : null);
      if (url == null) throw StateError('no image');
      final bytes = url.startsWith('http')
          ? Uint8List.fromList((await Dio().get<List<int>>(url, options: Options(responseType: ResponseType.bytes))).data!)
          : (await rootBundle.load(url)).buffer.asUint8List();
      if (mounted && _stone == s) setState(() => _designBytes = bytes);
    } catch (_) {
      if (mounted) _snack('Could not load this design. Try another one.');
    } finally {
      if (mounted) setState(() => _loadingDesign = false);
    }
  }

  Future<void> _upload() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _stone = null;
      _designBytes = bytes;
      _uploadName = 'Your photo';
    });
  }

  void _pickDesign(LuxuryPalette palette) {
    final stones = ref.read(allStonesProvider).valueOrNull ?? const <Stone>[];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (_, scroll) => SingleChildScrollView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Choose a design', style: GoogleFonts.playfairDisplay(fontSize: 20, fontWeight: FontWeight.w700, color: palette.textPrimary)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _upload();
                },
                icon: Icon(Icons.photo_library_outlined, color: palette.primary),
                label: Text('Upload from gallery', style: GoogleFonts.inter(color: palette.textPrimary)),
              ),
              const SizedBox(height: 16),
              CategoryDesignPicker(
                stones: stones,
                selectedId: _stone?.id,
                text: palette.textPrimary,
                subtext: palette.textSecondary,
                tile: palette.surfaceDark,
                accent: palette.primary,
                onPick: (s) {
                  Navigator.pop(ctx);
                  _useStone(s);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));

  Future<void> _send() async {
    final text = _text.text.trim();
    if (_busy) return;
    if (_designBytes == null) return _snack('Choose a design or upload a photo first.');
    if (text.isEmpty) return _snack('Type the wall you want, e.g. "20 by 20 ft wall in a lobby".');
    if (!ref.read(authRiverpodProvider).isLoggedIn) {
      _snack('Log in to create AI images (free credits included).');
      context.push('/login?redirect=${Uri.encodeComponent('/measure/tile-visualizer')}');
      return;
    }
    if (!await AiConsent.ensure()) return _snack(AiConsentDeclined.message);

    final sizes = parseSizes(text);
    final wall = sizes.wall ?? (w: 3048.0, h: 3048.0); // 10 x 10 ft when no size is typed
    var piece = sizes.piece ?? (_stone == null ? null : pieceOf(_stone!));
    // Panels: the photo is one whole piece, so the app lays the wall out itself at true scale and Gemini only
    // builds the room around it. Bricks and ledgers (photo = a patch of many) are laid out by Gemini from the numbers.
    final photoSize = await imageSize(_designBytes!);
    final panel = piece != null && isPanel(piece);
    if (panel) piece = orientLike(piece, photoSize.w, photoSize.h);
    final count = piece == null ? null : piecesFor(wall, piece);
    final info = [
      'Wall ${sizeLabel(wall)}',
      if (piece != null) 'piece ${sizeLabel(piece)}',
      if (count != null) '${count.total} pieces (${count.across} across x ${count.up} up)',
      if (count != null) '${count.sqft.toStringAsFixed(0)} sq ft',
    ].join(' • ');
    final turn = _Turn(text, _designName, info);
    _etaMs = await RenderEta.estimateMs();
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _turns.add(turn);
      _busy = true;
      _text.clear();
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
    _toBottom();

    try {
      if (panel) turn.layout = await layoutWall(_designBytes!, wall, piece!);
      final design = await compute(renderJpegDataUrl, (turn.layout ?? _designBytes!, panel ? 1536 : designMaxSide));
      final data = await AIEndpointClient.post('/api/generate-visualization', {
        'scene': text,
        'designImage': design,
        if (panel) 'wallLayout': true,
        if (_stone != null) 'stoneName': _stone!.name,
        if (piece != null) 'designSpec': 'size ${piece.w.round()} x ${piece.h.round()} mm',
        'wallSize': {'width': wall.w / 304.8, 'height': wall.h / 304.8, 'unit': 'ft'},
      });
      final img = data['resultImage'] as String?;
      if (img == null || img.isEmpty) throw StateError('empty');
      turn.image = base64Decode(img.split(',').last);
      RenderEta.record(DateTime.now().difference(turn.startedAt).inMilliseconds);
      AiHistory.add(AiHistoryKind.wall, turn.image!, '${turn.designName} • ${turn.text}');
      ref.invalidate(aiUsageProvider);
    } on DioException catch (e) {
      final body = e.response?.data;
      final server = body is Map && body['error'] is String ? body['error'] as String : null;
      turn.error = switch (e.response?.statusCode) {
        402 => limitReachedMessage(body, canUpgrade: BillingService.sellsPlans),
        401 => 'Please log in again to create AI images.',
        _ => server ?? 'Could not create the image. Check your connection and try again.',
      };
    } catch (_) {
      turn.error = 'Could not create the image. Please try again.';
    }
    _tick?.cancel();
    if (!mounted) return;
    setState(() => _busy = false);
    _toBottom();
  }

  String _timeLeft(_Turn t) {
    final left = RenderEta.secondsLeft(DateTime.now().difference(t.startedAt).inMilliseconds, _etaMs);
    return left == null ? 'Almost there…' : 'About $left s left';
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(themePaletteProvider);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: palette.textPrimary),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text('AI Wall Visualizer',
            style: GoogleFonts.playfairDisplay(fontSize: 20, fontWeight: FontWeight.w700, color: palette.textPrimary)),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/ai-history/wall'),
            icon: Icon(Icons.history_rounded, size: 18, color: palette.primary),
            label: Text('My images', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: palette.primary)),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _turns.isEmpty
                ? _empty(palette)
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: _turns.length,
                    itemBuilder: (_, i) => _turnView(_turns[i], palette),
                  ),
          ),
          _composer(palette),
        ],
      ),
    );
  }

  Widget _empty(LuxuryPalette palette) => ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        children: [
          Icon(Icons.auto_awesome, color: palette.primary, size: 36),
          const SizedBox(height: 12),
          Text('See any design on any wall',
              style: GoogleFonts.playfairDisplay(fontSize: 24, fontWeight: FontWeight.w700, color: palette.textPrimary)),
          const SizedBox(height: 8),
          Text(
            'Choose a design below (or upload a photo), then type the wall size and room. '
            'AI makes a real picture at the true piece size and tells you how many pieces it takes.',
            style: GoogleFonts.inter(fontSize: 13.5, height: 1.45, color: palette.textSecondary),
          ),
          const SizedBox(height: 20),
          for (final e in _examples)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ActionChip(
                avatar: Icon(Icons.north_west_rounded, size: 14, color: palette.primary),
                label: Text(e, style: GoogleFonts.inter(fontSize: 12.5, color: palette.textPrimary)),
                backgroundColor: palette.surface,
                side: BorderSide(color: palette.border),
                onPressed: () => setState(() => _text.text = e),
              ),
            ),
        ],
      );

  Widget _turnView(_Turn t, LuxuryPalette palette) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 300),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: palette.surface, borderRadius: BorderRadius.circular(16)),
                child: Text('${t.text}\n${t.designName}',
                    style: GoogleFonts.inter(fontSize: 13, height: 1.4, color: palette.textPrimary)),
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: AspectRatio(
                // A taller stage while the image is made, the real 4:3 once it lands.
                aspectRatio: t.loading ? 3 / 4 : 4 / 3,
                child: t.image != null
                    ? GestureDetector(
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => Dialog.fullscreen(
                            backgroundColor: Colors.black,
                            child: SafeArea(
                              child: Column(children: [
                                const Align(alignment: Alignment.centerLeft, child: CloseButton(color: Colors.white)),
                                Expanded(child: InteractiveViewer(child: Center(child: GraziaImageMark(child: Image.memory(t.image!))))),
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: AiImageActions(image: t.image!, accent: palette.primary, dark: true),
                                ),
                              ]),
                            ),
                          ),
                        ),
                        child: GraziaImageMark(child: Image.memory(t.image!, fit: BoxFit.cover)),
                      )
                    : Container(
                        color: palette.surfaceDark,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(24),
                        child: t.loading
                            ? Column(mainAxisSize: MainAxisSize.min, children: [
                                const GraziaLogoLoader(size: 150),
                                const SizedBox(height: 20),
                                Text('Creating your wall…',
                                    style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600, color: palette.textPrimary)),
                                const SizedBox(height: 4),
                                Text(_timeLeft(t), style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: palette.primary)),
                                const SizedBox(height: 2),
                                Text('Placing your design at its real size', style: GoogleFonts.inter(fontSize: 12, color: palette.textSecondary)),
                              ])
                            : Text(t.error!, textAlign: TextAlign.center, style: GoogleFonts.inter(color: palette.textSecondary)),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Text(t.info, style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600, color: palette.primary)),
            if (t.layout != null && t.image != null) ...[
              const SizedBox(height: 10),
              Text('Exact layout at true size', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: palette.textPrimary)),
              const SizedBox(height: 6),
              ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(t.layout!, fit: BoxFit.contain)),
            ],
            if (t.image != null) ...[
              const SizedBox(height: 10),
              AiImageActions(image: t.image!, accent: palette.primary),
              const SizedBox(height: 6),
              Text(aiPreviewDisclaimer, style: GoogleFonts.inter(fontSize: 11, color: palette.textTertiary)),
            ],
          ],
        ),
      );

  Widget _composer(LuxuryPalette palette) => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          decoration: BoxDecoration(color: palette.background, border: Border(top: BorderSide(color: palette.border))),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The chosen design: tap to change.
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _pickDesign(palette),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: _designBytes != null
                            ? Image.memory(_designBytes!, fit: BoxFit.cover)
                            : _stone != null
                                ? SmartStoneImage(imageUrl: _stone!.imageUrl, fit: BoxFit.cover)
                                : ColoredBox(color: palette.surfaceDark, child: Icon(Icons.texture_rounded, color: palette.textTertiary)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _loadingDesign
                            ? 'Loading design…'
                            : _designName.isEmpty
                                ? 'Choose a design'
                                : [_designName, if (_stone != null && pieceOf(_stone!) != null) sizeLabel(pieceOf(_stone!)!)].join('  •  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: palette.textPrimary),
                      ),
                    ),
                    Text('Change', style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600, color: palette.primary)),
                  ]),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: palette.border),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  IconButton(
                    tooltip: 'Upload from gallery',
                    onPressed: _busy ? null : _upload,
                    icon: Icon(Icons.add_photo_alternate_outlined, color: palette.primary),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 300,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      style: GoogleFonts.inter(fontSize: 14, color: palette.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'e.g. 20 by 20 ft wall in a lobby',
                        hintStyle: GoogleFonts.inter(fontSize: 13.5, color: palette.textTertiary),
                        border: InputBorder.none,
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(5),
                    child: IconButton.filled(
                      tooltip: 'Create image',
                      onPressed: _busy || _loadingDesign ? null : _send,
                      style: IconButton.styleFrom(backgroundColor: palette.primary, foregroundColor: Colors.black),
                      icon: _busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                          : const Icon(Icons.arrow_upward_rounded),
                    ),
                  ),
                ]),
              ),
            ],
          ),
        ),
      );
}
