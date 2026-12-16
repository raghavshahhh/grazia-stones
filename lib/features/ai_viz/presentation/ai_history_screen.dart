import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:grazia_stones/features/ai_viz/services/ai_history.dart';
import 'package:grazia_stones/features/ai_viz/services/branded_render.dart';
import 'package:grazia_stones/shared/theme/theme_provider.dart';
import 'package:grazia_stones/shared/widgets/grazia_image_mark.dart';

/// Past AI images of one tool (AI Wall Visualizer or AI Room Studio), newest first. Tap one to see it full
/// screen, save it or share it.
class AiHistoryScreen extends ConsumerStatefulWidget {
  final AiHistoryKind kind;
  const AiHistoryScreen({super.key, required this.kind});

  @override
  ConsumerState<AiHistoryScreen> createState() => _AiHistoryScreenState();
}

class _AiHistoryScreenState extends ConsumerState<AiHistoryScreen> {
  late Future<List<AiHistoryItem>> _items = AiHistory.list(widget.kind);

  String get _title => widget.kind == AiHistoryKind.wall ? 'My wall images' : 'My room images';

  void _open(AiHistoryItem item) {
    final bytes = item.file.readAsBytesSync();
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Column(children: [
            Row(children: [
              const CloseButton(color: Colors.white),
              Expanded(
                child: Text(item.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.inter(color: Colors.white70, fontSize: 13)),
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline_rounded, color: Colors.white70),
                onPressed: () async {
                  await AiHistory.delete(item);
                  if (ctx.mounted) Navigator.pop(ctx);
                  setState(() => _items = AiHistory.list(widget.kind));
                },
              ),
            ]),
            Expanded(child: InteractiveViewer(child: Center(child: GraziaImageMark(child: Image.memory(bytes))))),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => saveRenderToGallery(ctx, bytes),
                    icon: const Icon(Icons.download_rounded, color: Colors.white),
                    label: const Text('Save', style: TextStyle(color: Colors.white)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => shareRender(ctx, bytes),
                    icon: const Icon(Icons.ios_share_rounded),
                    label: const Text('Share'),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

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
        title: Text(_title, style: GoogleFonts.playfairDisplay(fontSize: 20, fontWeight: FontWeight.w700, color: palette.textPrimary)),
      ),
      body: FutureBuilder<List<AiHistoryItem>>(
        future: _items,
        builder: (context, snap) {
          if (!snap.hasData) return Center(child: CircularProgressIndicator(color: palette.primary));
          final items = snap.data!;
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text('Images you create will appear here.',
                    textAlign: TextAlign.center, style: GoogleFonts.inter(fontSize: 14, color: palette.textSecondary)),
              ),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.82),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final it = items[i];
              return GestureDetector(
                onTap: () => _open(it),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: GraziaImageMark(
                        logoWidth: 44,
                        child: Image.file(it.file, fit: BoxFit.cover, width: double.infinity, cacheWidth: 600),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(it.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: palette.textPrimary)),
                  Text('${it.at.day}/${it.at.month}/${it.at.year}',
                      style: GoogleFonts.inter(fontSize: 11, color: palette.textTertiary)),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}
