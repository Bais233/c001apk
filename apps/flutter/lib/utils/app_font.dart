import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'storage_util.dart';

/// User-imported font rendering. A picked TTF/OTF file is copied into the
/// app's private font directory and registered with the text engine through
/// [FontLoader], so the whole app renders with it without repackaging. The
/// engine family is derived from the file's content hash, which keeps the
/// registration stable across restarts and de-duplicates repeated imports.
class AppFont {
  AppFont._();

  /// Prefix of the engine family for imported fonts.
  static const String familyPrefix = 'UserFont';

  /// File types the engine can render through [FontLoader].
  static const List<String> allowedExtensions = ['ttf', 'otf'];

  /// Families already registered with the engine in this session. A family
  /// stays loaded for the whole process lifetime, so re-registering one is
  /// a no-op.
  static final Set<String> _registeredFamilies = <String>{};

  static Directory? _fontDir;

  /// Stored file names are `<content hash>-<display name>.<ext>`: the hash
  /// keeps the engine family stable, the display name keeps pickers
  /// readable.

  static String _hashPart(String storedFileName) =>
      storedFileName.split('-').first;

  /// Engine family for a stored file name.
  static String familyFor(String storedFileName) =>
      '$familyPrefix_${_hashPart(storedFileName)}';

  /// Human-readable font name for a stored file name.
  static String displayNameOf(String storedFileName) {
    final separator = storedFileName.indexOf('-');
    final name =
        separator < 0 ? storedFileName : storedFileName.substring(separator + 1);
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  /// Builds the stored file name for an imported font.
  static String _storedFileName(
      String sourcePath, String ext, List<int> bytes) {
    final hash = md5.convert(bytes).toString().substring(0, 12);
    var name = _baseName(sourcePath);
    final dot = name.lastIndexOf('.');
    if (dot > 0) name = name.substring(0, dot);
    name = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (name.length > 60) name = name.substring(0, 60);
    return '$hash-$name.$ext';
  }

  static String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    return normalized.substring(normalized.lastIndexOf('/') + 1);
  }

  /// Directory holding imported font files.
  static Future<Directory> fontDirectory() async {
    final cached = _fontDir;
    if (cached != null) return cached;
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}${Platform.pathSeparator}fonts');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return _fontDir = dir;
  }

  /// Loads the font selected in settings before the first frame, so the
  /// initial typography already renders with it. Falls back to the system
  /// default when the file is gone.
  static Future<void> init() async {
    final selected = GStorage.customFont;
    if (selected.isEmpty) return;
    final dir = await fontDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$selected');
    if (!file.existsSync()) {
      await GStorage.setCustomFont('');
      return;
    }
    await _register(file);
  }

  /// Family of the font selected in settings, or null for the default.
  static String? get activeFamily {
    final selected = GStorage.customFont;
    return selected.isEmpty ? null : familyFor(selected);
  }

  /// Imported font file names for pickers, sorted by name.
  static Future<List<String>> importedFonts() async {
    final dir = await fontDirectory();
    final names = <String>[
      for (final entity in dir.listSync())
        if (entity is File) _baseName(entity.path),
    ]..sort();
    return names;
  }

  /// Copies a picked font file into the private font directory and returns
  /// its stored file name. Throws [FormatException] for unsupported or
  /// empty files and [FileSystemException] when copying fails.
  static Future<String> importFontFile(String sourcePath) async {
    final ext = sourcePath.contains('.')
        ? sourcePath.split('.').last.toLowerCase()
        : '';
    if (!allowedExtensions.contains(ext)) {
      throw FormatException('仅支持 ${allowedExtensions.join(' / ')} 字体文件');
    }
    final bytes = await File(sourcePath).readAsBytes();
    if (bytes.isEmpty) {
      throw FormatException('字体文件为空');
    }
    final dir = await fontDirectory();
    final stored = _storedFileName(sourcePath, ext, bytes);
    final target = File('${dir.path}${Platform.pathSeparator}$stored');
    // The same file was imported before; reuse it instead of duplicating.
    if (!target.existsSync()) {
      await target.writeAsBytes(bytes, flush: true);
    }
    return stored;
  }

  /// Renders with the stored font named [storedFileName], or with the
  /// system default when empty. Returns false and keeps the previous
  /// selection when the file is missing or the engine rejects it.
  static Future<bool> select(String storedFileName) async {
    if (storedFileName.isEmpty) {
      await GStorage.setCustomFont('');
      return true;
    }
    final dir = await fontDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$storedFileName');
    if (!file.existsSync()) return false;
    if (!await _register(file)) return false;
    await GStorage.setCustomFont(storedFileName);
    return true;
  }

  /// Deletes an imported font file, clearing the selection when it was the
  /// active font.
  static Future<void> remove(String storedFileName) async {
    final dir = await fontDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$storedFileName');
    if (file.existsSync()) {
      await file.delete();
    }
    if (GStorage.customFont == storedFileName) {
      await GStorage.setCustomFont('');
    }
  }

  /// Registers [file] with the text engine under its content-hash family.
  static Future<bool> _register(File file) async {
    final family = familyFor(_baseName(file.path));
    if (_registeredFamilies.contains(family)) return true;
    try {
      final bytes = await file.readAsBytes();
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      _registeredFamilies.add(family);
      return true;
    } catch (_) {
      // Malformed or unsupported font data; keep the previous family.
      return false;
    }
  }
}
