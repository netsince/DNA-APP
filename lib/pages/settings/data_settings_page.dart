import 'settings_anchor.dart';

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dna/theme/tokens.dart';
import 'package:dna/widgets/app_content_frame.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/conversation.dart';
import '../../services/conversation_export_import_service.dart';
import '../../services/data_backup_service.dart';
import '../../services/ta_export_import_service.dart';
import '../../state/app_controller.dart';
import '../../utils/dialogs.dart';
import '../../utils/ui_feedback.dart';
import '../../widgets/conversation_export_import_dialogs.dart';

import 'package:dna/widgets/fit_text.dart';
import 'package:dna/widgets/setting_section.dart';

class DataSettingsPage extends StatefulWidget {
  const DataSettingsPage({
    super.key,
    required this.controller,
    this.focusItemId,
  });
  final String? focusItemId;
  final AppController controller;

  @override
  State<DataSettingsPage> createState() => _DataSettingsPageState();
}

class _DataSettingsPageState extends State<DataSettingsPage> {
  bool _exporting = false;
  bool _importing = false;
  bool _exportingConv = false;
  bool _importingConv = false;
  bool _autoBackup = true;

  String _ts() {
    final d = DateTime.now();
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}${p(d.month)}${p(d.day)}_${p(d.hour)}${p(d.minute)}${p(d.second)}';
  }

  /// `saveFile` 返回 Uri：本地文件取路径，其它形式（Web 的 blob）保留原样。
  String _displayPath(Uri uri) =>
      uri.scheme == 'file' ? uri.toFilePath() : uri.toString();

  // ---- All data export ----

  Future<void> _exportAll() async {
    setState(() => _exporting = true);
    try {
      if (kIsWeb) {
        // Web 无文件系统：保持整体字节，由浏览器触发下载
        final r = await widget.controller.exportAllData();
        if (!mounted) return;
        if (!r.success || r.data == null) {
          showSnack(context, r.message ?? '导出失败');
          return;
        }
        final out = await FilePicker.saveFile(
          dialogTitle: '导出全部数据为 ZIP',
          fileName: 'DNA_${_ts()}.zip',
          bytes: r.data!,
        );
        if (!mounted) return;
        showSnack(context, out == null ? '已取消导出' : '已导出：${_displayPath(out)}');
        return;
      }
      // IO 平台：流式写临时 ZIP（内存峰值仅单文件，避免 Android OOM）
      final tmp = File(
        path.join((await getTemporaryDirectory()).path, 'DNA_${_ts()}.zip'),
      );
      final r = await widget.controller.exportAllDataToFile(tmp.path);
      if (!mounted) return;
      if (!r.success || r.data == null) {
        showSnack(context, r.message ?? '导出失败');
        return;
      }
      // 移动端：分享临时文件；桌面：选保存路径后系统级复制
      if (Platform.isAndroid || Platform.isIOS) {
        await SharePlus.instance.share(
          ShareParams(files: <XFile>[XFile(tmp.path)], subject: 'DNA 全部数据导出'),
        );
        return;
      }
      // file_picker 13 取消了「只给保存路径」的形式，saveFile 必须收 bytes。
      // 整份备份可能有几百 MB，读回内存正是当初流式写盘要避开的，所以桌面端
      // 改为「选目录 + 复制临时文件」：File.copy 是系统级流式复制，不走 Dart 内存。
      final Uri? dir = await FilePicker.pickDirectory(dialogTitle: '选择导出目录');
      if (dir == null) return;
      // 这段只在桌面端执行（移动端上面已经分享走人），本地目录取路径没问题。
      final String target = path.join(dir.toFilePath(), 'DNA_${_ts()}.zip');
      await File(tmp.path).copy(target);
      if (!mounted) return;
      showSnack(context, '已导出到：$target');
    } catch (e) {
      if (mounted) showSnack(context, '导出出错：$e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ---- All data import ----

  Future<bool?> _pickMode({
    bool conversations = false,
  }) async {
    final replace = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: FitText(conversations ? '导入对话' : '恢复全部数据'),
        // 主操作是**安全**的那个（仅追加）；「全部替换」会清空现有数据，
        // 用 error 语义而不是抢主按钮位置（审计 4.1）。
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: FitText(conversations ? '清空现有对话并导入' : '清空现有数据并恢复'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: FitText(conversations ? '保留现有对话并导入' : '保留现有数据并追加'),
          ),
        ],
      ),
    );

    if (!mounted) return null;
    if (replace != true) return replace;
    final scope = conversations ? '所有对话' : '所有数据';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('确认替换$scope？'),
        content: Text('导入将覆盖$scope。替换前将自动备份。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              '确认替换',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    return confirmed == true && mounted ? true : null;
  }

  Future<void> _showReport(DataImportReport r, {bool onlyConv = false}) async {
    final sb = StringBuffer();
    if (!onlyConv) {
      sb.writeln('角色：${r.tasCount}');
      sb.writeln('世界：${r.worldsCount}');
    }
    sb.writeln('对话：${r.conversationsCount}');
    if (r.replaced) {
      if (r.backupPath != null) {
        sb.writeln('\n替换前的数据已自动备份至：\n${r.backupPath}');
      } else if (r.backupError != null) {
        sb.writeln('\n⚠️ 自动备份失败：${r.backupError}');
      }
    }
    if (!mounted) return;
    await showInfoDialog(
      context: context,
      title: '导入完成',
      content: FitText(sb.toString()),
    );
  }

  Future<void> _importAll() async {
    final f = await FilePicker.pickFile(
      dialogTitle: '选择备份 ZIP',
      type: FileType.custom,
      allowedExtensions: <String>['zip'],
    );
    if (f == null) return;
    final replaceAll = await _pickMode();
    if (replaceAll == null) return;
    setState(() => _importing = true);
    try {
      final ExportImportResult<DataImportReport> r;
      if (kIsWeb) {
        // Web 无文件路径，只能读取字节；内部同样走流式解码
        final bytes = await f.readAsBytes();
        if (bytes.isEmpty) {
          if (mounted) showSnack(context, '无法读取文件内容。');
          return;
        }
        r = await widget.controller.importData(bytes, replaceAll: replaceAll);
      } else {
        // IO 平台：直接用文件路径流式导入，避免大 ZIP 整体载入内存（修复 Android OOM）
        final path = f.path;
        if (path == null) {
          if (mounted) showSnack(context, '无法读取文件内容。');
          return;
        }
        r = await widget.controller.importDataFromPath(
          path,
          replaceAll: replaceAll,
        );
      }
      if (!mounted) return;
      if (!r.success || r.data == null) {
        showSnack(context, r.message ?? '导入失败');
        return;
      }
      await _showReport(r.data!);
    } catch (e) {
      if (mounted) showSnack(context, '导入出错：$e');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  // ---- Conversation export ----

  String _convName(Conversation c) {
    if (c.isGroup) {
      return c.groupName.trim().isNotEmpty ? c.groupName.trim() : '群聊';
    }
    final n = widget.controller.getTaById(c.taId)?.name;
    return (n != null && n.isNotEmpty) ? n : '未命名对话';
  }

  Future<void> _exportConv() async {
    setState(() => _exportingConv = true);
    try {
      final convs = widget.controller.allConversations;
      final nameById = <String, String>{
        for (final c in convs) c.id: _convName(c),
      };
      final sel = await showConversationPickerDialog(
        context: context,
        conversations: convs,
        nameById: nameById,
      );
      if (!mounted || sel == null || sel.isEmpty) return;
      final opts = await showExportOptionsDialog(context: context);
      if (opts == null) return;
      final r = await widget.controller.exportConversationsById(
        sel,
        includeCharacterCards: opts.includeCharacterCards,
        format: opts.format,
      );
      if (!mounted) return;
      if (!r.success || r.data == null) {
        showSnack(context, r.message ?? '导出失败');
        return;
      }
      await handleExportResult(context, r.data!);
    } catch (e) {
      if (mounted) showSnack(context, '导出出错：$e');
    } finally {
      if (mounted) setState(() => _exportingConv = false);
    }
  }

  // ---- Conversation import ----

  List<NeededCharacter> _buildNeeded(ConversationImportData data) {
    final list = <NeededCharacter>[];
    for (final taId in data.collectTaIds()) {
      final pkg = data.embeddedPackages[taId];
      String? cardName;
      if (pkg != null && pkg['character'] is Map) {
        final n = (pkg['character'] as Map)['name'];
        if (n is String && n.isNotEmpty) cardName = n;
      }
      list.add(
        NeededCharacter(
          originalTaId: taId,
          hasCard: pkg != null,
          cardName: cardName,
        ),
      );
    }
    return list;
  }

  Future<void> _importConv() async {
    final f = await FilePicker.pickFile(
      dialogTitle: '选择对话 JSON',
      type: FileType.custom,
      allowedExtensions: <String>['json'],
    );
    if (f == null) return;
    // JSON 解析必须整体读入（jsonDecode 需要完整字符串），但 IO 平台直接
    // readAsString 避免 readAsBytes + utf8.decode 的两次字节拷贝。
    final String? json = kIsWeb
        ? utf8.decode(await f.readAsBytes())
        : (f.path != null ? await File(f.path!).readAsString() : null);
    if (json == null) {
      if (mounted) showSnack(context, '无法读取文件内容。');
      return;
    }
    final parsed = widget.controller.parseConversationImportJson(json);
    if (!mounted) return;
    if (!parsed.success || parsed.data == null) {
      showSnack(context, parsed.message ?? '导入失败');
      return;
    }
    final data = parsed.data!;
    final decisions = await showCharacterResolutionDialog(
      context: context,
      needed: _buildNeeded(data),
      existingTas: widget.controller.tas,
    );
    if (decisions == null) return;
    final replaceAll = await _pickMode(conversations: true);
    if (replaceAll == null) return;
    setState(() => _importingConv = true);
    try {
      final r = await widget.controller.applyConversationImport(
        data,
        decisions,
        replaceAll: replaceAll,
      );
      if (!mounted) return;
      if (!r.success || r.data == null) {
        showSnack(context, r.message ?? '导入失败');
        return;
      }
      await _showReport(r.data!, onlyConv: true);
    } catch (e) {
      if (mounted) showSnack(context, '导入出错：$e');
    } finally {
      if (mounted) setState(() => _importingConv = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _autoBackup = widget.controller.settings.autoBackup;
  }

  Future<void> _saveAutoBackup(bool v) => widget.controller.saveAutoBackup(v);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const FitText('备份与恢复')),
      body: AppContentFrame(
        maxWidth: AppSize.pageMaxWidth,
        child: settingsList(
          target: widget.focusItemId,
          padding: AppInsets.page,
          children: <Widget>[
            // ===== 1. 自动备份 =====
            anchorSetting(
              widget.focusItemId,
              'auto',
              SettingSection(
                icon: Icons.backup_outlined,
                title: '自动备份',
                children: <Widget>[
                  SettingSwitch(
                    title: '每日自动备份',
                    subtitle: kIsWeb
                        ? '当前平台不支持'
                        : Platform.isIOS
                        ? '「文件」App · 保留最近 5 天的备份'
                        : Platform.isAndroid
                        ? '下载/DNA · 保留最近 5 天的备份'
                        : '下载目录 · 保留最近 5 天的备份',
                    value: _autoBackup,
                    enabled: !kIsWeb,
                    onChanged: (bool v) {
                      setState(() => _autoBackup = v);
                      _saveAutoBackup(v);
                    },
                  ),
                ],
              ),
            ),

            // ===== 2. 全量备份 =====
            anchorSetting(
              widget.focusItemId,
              'all',
              SettingSection(
                icon: Icons.archive_outlined,
                title: '全部数据',
                children: <Widget>[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _exporting || _importing ? null : _exportAll,
                      icon: _exporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_outlined),
                      label: FitText(_exporting ? '导出中…' : '导出全部数据'),
                    ),
                  ),
                  AppSpacing.hSm,
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _exporting || _importing ? null : _importAll,
                      icon: _importing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_file_outlined),
                      label: FitText(_importing ? '导入中…' : '从备份恢复'),
                    ),
                  ),
                ],
              ),
            ),

            // ===== 3. 单场对话 =====
            anchorSetting(
              widget.focusItemId,
              'single',
              SettingSection(
                icon: Icons.forum_outlined,
                title: '单场对话',
                children: <Widget>[
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.md,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: _exportingConv || _importingConv
                            ? null
                            : _exportConv,
                        icon: _exportingConv
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.download_outlined),
                        label: FitText(_exportingConv ? '导出中…' : '导出指定对话'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _exportingConv || _importingConv
                            ? null
                            : _importConv,
                        icon: _importingConv
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.upload_file_outlined),
                        label: FitText(_importingConv ? '导入中…' : '导入对话'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
