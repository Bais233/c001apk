import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../utils/app_font.dart';
import '../../utils/storage_util.dart';
import '../expressive_list_section.dart';

/// Custom font rendering: apply any imported TTF/OTF font app-wide and
/// import new ones. Fonts are copied into the app's private directory, so
/// removing the original file does not break the selection.
class AppFontSettings extends StatefulWidget {
  const AppFontSettings({super.key});

  @override
  State<AppFontSettings> createState() => _AppFontSettingsState();
}

class _AppFontSettingsState extends State<AppFontSettings> {
  bool _importing = false;

  Future<void> _import() async {
    if (_importing) return;
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: '导入字体',
      type: FileType.custom,
      allowedExtensions: AppFont.allowedExtensions,
      lockParentWindow: Platform.isWindows,
    );
    final path = result == null || result.files.isEmpty
        ? null
        : result.files.single.path;
    if (path == null || !mounted) return;
    setState(() => _importing = true);
    try {
      final stored = await AppFont.importFontFile(path);
      if (!await AppFont.select(stored)) {
        SmartDialog.showToast('字体文件无法解析，已保持原字体');
      } else {
        SmartDialog.showToast('已应用字体');
      }
    } on FormatException catch (error) {
      SmartDialog.showToast(error.message);
    } catch (_) {
      // Copying the file can fail (disk full, permissions); keep the app
      // font unchanged and let the user retry.
      SmartDialog.showToast('字体导入失败');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _showFontPicker() async {
    final fonts = await AppFont.importedFonts();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: _FontSheet(
          fonts: fonts,
          onImport: () {
            Navigator.of(sheetContext).pop();
            _import();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable:
          GStorage.settings.listenable(keys: [SettingsBoxKey.customFont]),
      builder: (context, _, __) => ExpressiveListSection(
        children: [
          ListTile(
            leading: const Icon(Icons.font_download_outlined),
            title: const Text('应用字体'),
            subtitle: Text(GStorage.customFont.isEmpty
                ? '系统默认'
                : AppFont.displayNameOf(GStorage.customFont)),
            onTap: _showFontPicker,
          ),
          ListTile(
            leading: const Icon(Icons.upload_file_outlined),
            title: const Text('导入字体文件'),
            subtitle: const Text('支持 TTF / OTF，导入后可全应用使用'),
            enabled: !_importing,
            onTap: _import,
          ),
        ],
      ),
    );
  }
}

/// Chooses among the system default and the imported fonts. The sheet stays
/// open while switching, so the change is visible immediately.
class _FontSheet extends StatefulWidget {
  const _FontSheet({required this.fonts, required this.onImport});

  final List<String> fonts;
  final VoidCallback onImport;

  @override
  State<_FontSheet> createState() => _FontSheetState();
}

class _FontSheetState extends State<_FontSheet> {
  late List<String> _fonts = List.of(widget.fonts);

  Future<void> _select(String stored) async {
    if (!await AppFont.select(stored)) {
      SmartDialog.showToast('字体无法加载，已保持原字体');
    }
  }

  Future<void> _delete(String stored) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除字体'),
        content: Text('删除 ${AppFont.displayNameOf(stored)}？'
            '若正在使用，将恢复系统默认字体。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await AppFont.remove(stored);
    setState(() => _fonts.remove(stored));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable:
          GStorage.settings.listenable(keys: [SettingsBoxKey.customFont]),
      builder: (context, _, __) {
        final selected = GStorage.customFont;
        return ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.font_download_outlined),
              title: const Text('系统默认'),
              subtitle: const Text('使用系统字体渲染'),
              trailing: selected.isEmpty ? const Icon(Icons.check) : null,
              onTap: () => _select(''),
            ),
            for (final stored in _fonts)
              ListTile(
                leading: const Icon(Icons.text_fields_outlined),
                title: Text(AppFont.displayNameOf(stored)),
                subtitle: Text(selected == stored ? '$stored（使用中）' : stored),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected == stored) const Icon(Icons.check),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: '删除',
                      onPressed: () => _delete(stored),
                    ),
                  ],
                ),
                onTap: () => _select(stored),
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('导入字体文件'),
              subtitle: const Text('支持 TTF / OTF'),
              onTap: widget.onImport,
            ),
          ],
        );
      },
    );
  }
}
