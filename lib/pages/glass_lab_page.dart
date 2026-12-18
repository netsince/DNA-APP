import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// 内置对照页：同一套「液态玻璃」用 CSS 做一遍，放进 WebView 里真机看手感。
///
/// 为什么要有这一页：Flutter 侧（[LiquidGlass] / [ShaderGlass]）拿不到后台缓冲，
/// 玻璃只能靠「模糊 + 几何高光」近似；WebView 的 `backdrop-filter` 是浏览器合成
/// 器直接吃后景纹理，模糊/饱和度/亮度一次性完成，边缘光用 1px 渐变描边叠内壁高光
/// 和颗粒。这一页就是把这个差异摆到手边，滑杆可现场调参。
///
/// 平台：
/// * Android / iOS —— 内嵌 WebView 加载 `assets/web/glass_demo.html`；
/// * 其他（Windows / Linux / macOS / Web）—— webview_flutter 没有这些实现，
///   于是落成临时文件交给系统浏览器打开（观感等价，只是不在应用内）。
class GlassLabPage extends StatefulWidget {
  const GlassLabPage({
    super.key,
    this.assetPath = 'assets/web/glass_demo.html',
    this.title = '玻璃观感对照',
  });

  /// 内置页面资源路径（换演示内容时改这里即可）。
  final String assetPath;

  /// 页面标题：多个预览页并存时用来区分，避免都叫「玻璃观感对照」。
  final String title;

  @override
  State<GlassLabPage> createState() => _GlassLabPageState();
}

class _GlassLabPageState extends State<GlassLabPage> {
  WebViewController? _controller;
  String? _error;
  bool _opening = false;

  static bool get _webViewSupported {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  @override
  void initState() {
    super.initState();
    if (!_webViewSupported) return;
    try {
      final WebViewController c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF070A14))
        ..setNavigationDelegate(NavigationDelegate(
          onWebResourceError: (WebResourceError e) {
            if (mounted) setState(() => _error = e.description);
          },
        ));
      c.loadFlutterAsset(widget.assetPath);
      _controller = c;
    } catch (e) {
      _error = '$e';
    }
  }

  /// 桌面/Web：把资源落成临时文件，用系统浏览器打开。
  Future<void> _openExternal() async {
    setState(() => _opening = true);
    try {
      final ByteData data = await rootBundle.load(widget.assetPath);
      final Directory dir = await getTemporaryDirectory();
      final String name = widget.assetPath.split('/').last;
      final File f = File('${dir.path}/dna_$name');
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      final Uri uri = Uri.file(f.path);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw Exception('没有可用的浏览器');
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final WebViewController? c = _controller;

    if (c != null) {
      return Scaffold(
        backgroundColor: const Color(0xFF070A14),
        appBar: AppBar(
          title: Text(widget.title),
          actions: <Widget>[
            IconButton(
              tooltip: '重新加载',
              onPressed: () => c.loadFlutterAsset(widget.assetPath),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            if (_error != null)
              Container(
                width: double.infinity,
                color: theme.colorScheme.errorContainer,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  '渲染提示：$_error',
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            Expanded(child: WebViewWidget(controller: c)),
          ],
        ),
      );
    }

    // 桌面回退：说清楚这是什么，再给一个按钮。
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.blur_on_outlined,
                    size: 56, color: theme.colorScheme.primary),
                const SizedBox(height: 16),
                Text('这个平台没有内嵌 WebView',
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  '对照页会用系统浏览器打开。想比的是同一块玻璃在 '
                  'CSS backdrop-filter 下的手感：模糊、饱和、边缘光、颗粒。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _opening ? null : _openExternal,
                  icon: const Icon(Icons.open_in_new),
                  label: Text(_opening ? '正在打开…' : '用浏览器打开'),
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 14),
                  Text('打开失败：$_error',
                      style: TextStyle(color: theme.colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
