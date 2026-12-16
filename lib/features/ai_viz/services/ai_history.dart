import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Where an AI image was made.
enum AiHistoryKind { wall, studio, ar }

class AiHistoryItem {
  final File file;
  final String title;
  final DateTime at;
  const AiHistoryItem(this.file, this.title, this.at);
}

/// The user's past AI images, kept on this phone (`ai_history/KIND/MILLIS.img` plus a `.txt` title), newest first.
/// ponytail: device-only, so a reinstall or a second phone starts empty; move to Supabase storage if
/// customers ask for history across devices.
class AiHistory {
  static const _keep = 60;

  static Future<Directory> _dir(AiHistoryKind kind) async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/ai_history/${kind.name}');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<void> add(AiHistoryKind kind, Uint8List image, String title) async {
    try {
      final d = await _dir(kind);
      final id = DateTime.now().millisecondsSinceEpoch;
      await File('${d.path}/$id.img').writeAsBytes(image, flush: true);
      await File('${d.path}/$id.txt').writeAsString(title);
      final items = await list(kind);
      for (final old in items.skip(_keep)) {
        await delete(old);
      }
    } catch (_) {
      // History is a convenience: a failed save never blocks showing the image.
    }
  }

  static Future<List<AiHistoryItem>> list(AiHistoryKind kind) async {
    final d = await _dir(kind);
    final items = <AiHistoryItem>[];
    await for (final f in d.list()) {
      if (f is! File || !f.path.endsWith('.img')) continue;
      final id = int.tryParse(f.uri.pathSegments.last.replaceAll('.img', ''));
      if (id == null) continue;
      final t = File(f.path.replaceAll('.img', '.txt'));
      items.add(AiHistoryItem(f, await t.exists() ? await t.readAsString() : '', DateTime.fromMillisecondsSinceEpoch(id)));
    }
    items.sort((a, b) => b.at.compareTo(a.at));
    return items;
  }

  static Future<void> delete(AiHistoryItem item) async {
    for (final f in [item.file, File(item.file.path.replaceAll('.img', '.txt'))]) {
      if (await f.exists()) await f.delete();
    }
  }
}
