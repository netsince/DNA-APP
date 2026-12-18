import 'dart:convert';

import 'package:flutter/material.dart';

import '../island_app/api/client.dart';
import '../island_app/auth_session.dart';
import '../island_app/card_detail_page.dart';
import '../island_app/server_config.dart';
import '../island_app/server_settings_body.dart';
import '../models/conversation.dart';
import '../models/ta.dart';
import '../services/ta_export_import_service.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import '../utils/id_utils.dart';
import 'package:dna/widgets/fit_text.dart';
import 'chat_page.dart';

/// 推荐角色卡（星野式）：打开就是一片卡，点一下装上并直接开聊。
///
/// 数据来自社区后端的随机推荐接口（`/api/v1/cards/featured`，公开只读），
/// 装卡走的是社区详情页同一个导出接口（`/api/v1/cards/<id>/export`，需登录），
/// 所以第一次装卡会就地弹一个登录框，不再要求用户先跑去「社区」登录。
///
/// 装完立刻建一条会话并进聊天页 —— 用户不用再去「新建会话」里挑 TA。
class RecommendPage extends StatefulWidget {
  const RecommendPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<RecommendPage> createState() => _RecommendPageState();
}

class _RecommendPageState extends State<RecommendPage> {
  final List<Map<String, dynamic>> _cards = <Map<String, dynamic>>[];
  final Set<String> _seen = <String>{};
  bool _loading = true;
  bool _loadingMore = false;
  bool _noMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _noMore = false;
    });
    try {
      final String base = await ServerConfig.getBaseUrl();
      if (base.isEmpty) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = '还没设置社区服务器地址';
        });
        return;
      }
      final List<Map<String, dynamic>> cards =
          await ApiClient.instance.getFeaturedCards();
      if (!mounted) return;
      setState(() {
        _cards
          ..clear()
          ..addAll(cards);
        _seen
          ..clear()
          ..addAll(cards.map((Map<String, dynamic> c) =>
              (c['id'] ?? '').toString()));
        _loading = false;
        if (cards.isEmpty) _noMore = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '拉取推荐失败：$e';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _noMore) return;
    setState(() => _loadingMore = true);
    try {
      final List<Map<String, dynamic>> cards = await ApiClient.instance
          .getFeaturedCards(excludeIds: _seen.toList());
      if (!mounted) return;
      setState(() {
        _cards.addAll(cards);
        for (final Map<String, dynamic> c in cards) {
          _seen.add((c['id'] ?? '').toString());
        }
        _loadingMore = false;
        if (cards.isEmpty) _noMore = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _openSheet(Map<String, dynamic> card) async {
    final String id = (card['id'] ?? '').toString();
    if (id.isEmpty) return;
    final String? conversationId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) => _CardSheet(
        card: card,
        controller: widget.controller,
      ),
    );
    if (!mounted || conversationId == null || conversationId.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ChatPage(
          controller: widget.controller,
          conversationId: conversationId,
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const FitText('推荐角色卡'),
        actions: <Widget>[
          IconButton(
            tooltip: '换一批',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.casino_outlined),
          ),
        ],
      ),
      body: _body(context, dark),
    );
  }

  Widget _body(BuildContext context, bool dark) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      final bool noServer = _error == '还没设置社区服务器地址';
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.cloud_off_outlined,
                  size: AppSize.iconEmpty,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(height: AppSpacing.md),
              FitText(_error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: AppFontSize.body,
                      height: AppLineHeight.body)),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                children: <Widget>[
                  FilledButton.tonal(
                    onPressed: _load,
                    child: const Text('重试'),
                  ),
                  if (noServer)
                    FilledButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext context) => Scaffold(
                            appBar:
                                AppBar(title: const Text('社区服务器')),
                            body: const ServerSettingsBody(),
                          ),
                        ),
                      ),
                      child: const Text('去设置'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification n) {
        if (n.metrics.pixels >=
            n.metrics.maxScrollExtent - 400) {
          _loadMore();
        }
        return false;
      },
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xl),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 220,
          mainAxisSpacing: AppSpacing.md,
          crossAxisSpacing: AppSpacing.md,
          childAspectRatio: 0.58,
        ),
        itemCount: _cards.length + (_loadingMore ? 1 : 0),
        itemBuilder: (BuildContext context, int index) {
          if (index >= _cards.length) {
            return const Center(child: CircularProgressIndicator());
          }
          final Map<String, dynamic> card = _cards[index];
          return _CardCell(
            card: card,
            dark: dark,
            onTap: () => _openSheet(card),
          );
        },
      ),
    );
  }
}

/// 单张推荐卡：封面 + 名字 + 标签 + 一句简介。
class _CardCell extends StatelessWidget {
  const _CardCell({
    required this.card,
    required this.dark,
    required this.onTap,
  });

  final Map<String, dynamic> card;
  final bool dark;
  final VoidCallback onTap;

  String get _name => (card['name'] ?? '').toString().trim();

  static String _coverOf(Map<String, dynamic> card) {
    final Object? covers = card['covers'];
    if (covers is Map && covers.isNotEmpty) {
      for (final Object? v in covers.values) {
        final String s = (v ?? '').toString();
        if (s.isNotEmpty) return s;
      }
    }
    final Object? images = card['images'];
    if (images is Map && images.isNotEmpty) {
      for (final Object? v in images.values) {
        final String s = (v ?? '').toString();
        if (s.isNotEmpty) return s;
      }
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final String cover = _coverOf(card);
    final List<String> tags = (card['tags'] is List)
        ? (card['tags'] as List).whereType<Object>().map((Object e) => e.toString()).take(2).toList()
        : const <String>[];
    final String intro = (card['intro'] ?? '').toString();
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: dark ? 0.5 : 0.65),
      borderRadius: BorderRadius.circular(AppRadius.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (cover.isEmpty)
                    _placeholder(cs)
                  else
                    Image.network(
                      ServerConfig.resolveUrl(cover),
                      fit: BoxFit.cover,
                      errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
                          _placeholder(cs),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(
                          AppSpacing.sm, AppSpacing.md, AppSpacing.sm, AppSpacing.sm),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[Colors.transparent, Colors.black87],
                        ),
                      ),
                      child: FitText(
                        _name.isEmpty ? '未命名' : _name,
                        maxLines: 1,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: AppFontSize.subtitle,
                          fontWeight: AppWeight.medium,
                          height: AppLineHeight.title,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (tags.isNotEmpty)
                    FitText(
                      tags.join(' · '),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: AppFontSize.tiny,
                        color: cs.primary,
                        height: AppLineHeight.title,
                      ),
                    ),
                  if (intro.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: FitText(
                        intro,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: cs.onSurfaceVariant,
                          height: AppLineHeight.body,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder(ColorScheme cs) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            cs.primary.withValues(alpha: 0.28),
            cs.surfaceContainerHighest,
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.person_outline,
          size: AppSize.iconEmpty, color: cs.onSurfaceVariant),
    );
  }
}

/// 卡片详情 + 一键装卡。装成功后 pop 出会话 id。
class _CardSheet extends StatefulWidget {
  const _CardSheet({required this.card, required this.controller});

  final Map<String, dynamic> card;
  final AppController controller;

  @override
  State<_CardSheet> createState() => _CardSheetState();
}

class _CardSheetState extends State<_CardSheet> {
  bool _busy = false;
  String? _error;
  CardDetail? _detail;

  String get _cardId => (widget.card['id'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    if (_cardId.isEmpty) return;
    try {
      final Map<String, dynamic> raw =
          await ApiClient.instance.getCardDetail(_cardId);
      if (!mounted) return;
      setState(() => _detail = CardDetail.fromJson(raw));
    } catch (_) {
      // 详情拿不到不影响装卡（装卡走导出接口）。
    }
  }

  Future<bool> _ensureLogin() async {
    if (AuthSession.instance.isLoggedIn) return true;
    final bool ok = await showDialog<bool>(
          context: context,
          builder: (BuildContext context) => const _LoginDialog(),
        ) ??
        false;
    return ok;
  }

  Future<void> _install() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await _ensureLogin()) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final String pkg = await ApiClient.instance.exportCard(_cardId);
      final ExportImportResult<ImportResult> parsed =
          TaExportImportService.importCharacter(pkg);
      TA? ta = parsed.data?.ta;
      if (ta == null) {
        throw Exception(parsed.message ?? '无法识别这份角色卡');
      }
      final ExportImportResult<TA> restored =
          await TaExportImportService.restoreTaImages(
        ta,
        jsonDecode(pkg) as Map<String, dynamic>,
      );
      if (restored.success && restored.data != null) ta = restored.data;
      if (ta == null) throw Exception('导入失败，请重试');
      // 换 id：社区卡是后端 UUID，直接落库会撞掉本地同 id 的卡。
      final TA local = ta.copyWith(id: newId());
      await widget.controller.upsertTa(local);
      final Conversation conversation = Conversation(
        id: newId(),
        taId: local.id,
        worldId: null,
        note: '',
        messages: const <ConversationMessage>[],
        backgroundMode: 'none',
        summaries: const <ConversationSummary>[],
        archived: false,
        isGroup: false,
        groupName: '',
        groupPrompt: '',
        memberTaIds: <String>[local.id],
        activeTaId: local.id,
      );
      await widget.controller.upsertConversation(conversation);
      if (!mounted) return;
      Navigator.of(context).pop(conversation.id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '装卡失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final CardDetail? detail = _detail;
    final String name = detail?.name.isNotEmpty == true
        ? detail!.name
        : (widget.card['name'] ?? '').toString();
    final String intro = detail?.intro.isNotEmpty == true
        ? detail!.intro
        : (widget.card['intro'] ?? '').toString();
    final String opening = detail?.opening ?? '';
    final List<String> tags = detail?.tags ?? const <String>[];
    final int copies = detail?.copyCount ??
        ((widget.card['copy_count'] is num)
            ? (widget.card['copy_count'] as num).toInt()
            : 0);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              FitText(name.isEmpty ? '未命名角色' : name,
                  style: TextStyle(
                      fontSize: AppFontSize.title,
                      fontWeight: AppWeight.medium,
                      height: AppLineHeight.title)),
              if (tags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: FitText(tags.join(' · '),
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: cs.primary,
                          height: AppLineHeight.body)),
                ),
              if (intro.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: FitText(intro,
                      style: TextStyle(
                          fontSize: AppFontSize.body,
                          height: AppLineHeight.body)),
                ),
              if (opening.isNotEmpty) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: FitText('开场白',
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: cs.onSurfaceVariant,
                          height: AppLineHeight.body)),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: FitText(opening,
                        style: TextStyle(
                            fontSize: AppFontSize.body,
                            height: AppLineHeight.reading)),
                  ),
                ),
              ],
              if (copies > 0)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: FitText('已被装走 $copies 次',
                      style: TextStyle(
                          fontSize: AppFontSize.tiny,
                          color: cs.onSurfaceVariant)),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: FitText(_error!,
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: cs.error,
                          height: AppLineHeight.body)),
                ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _install,
                  icon: _busy
                      ? const SizedBox(
                          width: AppSize.iconInline,
                          height: AppSize.iconInline,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_rounded),
                  label: Text(_busy ? '装卡中…' : '装上并开始聊天'),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              FitText('装上就是本地角色，可以改人设、换声音，也能再发布回社区。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: AppFontSize.tiny,
                      color: cs.onSurfaceVariant,
                      height: AppLineHeight.body)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 就地登录社区账号（装卡需要登录态）。成功返回 true。
class _LoginDialog extends StatefulWidget {
  const _LoginDialog();

  @override
  State<_LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<_LoginDialog> {
  final TextEditingController _idCtrl = TextEditingController();
  final TextEditingController _pwdCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _idCtrl.dispose();
    _pwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final String id = _idCtrl.text.trim();
    final String pwd = _pwdCtrl.text;
    if (id.isEmpty || pwd.isEmpty) {
      setState(() => _error = '账号和密码都要填');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final String? err = await AuthSession.instance.login(id, pwd);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const FitText('登录社区账号'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          FitText('装卡会从社区取一次导出包，需要登录（浏览推荐不用）。',
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  height: AppLineHeight.body)),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _idCtrl,
            decoration: const InputDecoration(
              labelText: '账号 / 邮箱',
              border: OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _pwdCtrl,
            decoration: const InputDecoration(
              labelText: '密码',
              border: OutlineInputBorder(),
            ),
            obscureText: true,
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: FitText(_error!,
                  style: TextStyle(
                      fontSize: AppFontSize.caption,
                      color: Theme.of(context).colorScheme.error,
                      height: AppLineHeight.body)),
            ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? '登录中…' : '登录'),
        ),
      ],
    );
  }
}
