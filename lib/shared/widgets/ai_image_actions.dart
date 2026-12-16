import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:grazia_stones/features/ai_viz/services/branded_render.dart';

/// Save to Photos / Gallery and Share (WhatsApp, Instagram, ...) for an AI image. Both burn the Grazia
/// logo into the file. [dark] = white text for a black full-screen viewer.
class AiImageActions extends StatelessWidget {
  final Uint8List image;
  final Color accent;
  final bool dark;
  const AiImageActions({super.key, required this.image, required this.accent, this.dark = false});

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : accent;
    return Row(children: [
      Expanded(
        child: OutlinedButton.icon(
          onPressed: () => saveRenderToGallery(context, image),
          icon: Icon(Icons.download_rounded, color: fg, size: 18),
          label: Text('Save', style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: fg.withValues(alpha: 0.6)),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: FilledButton.icon(
          onPressed: () => shareRender(context, image),
          icon: const Icon(Icons.ios_share_rounded, size: 18),
          label: const Text('Share', style: TextStyle(fontWeight: FontWeight.w600)),
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
    ]);
  }
}
