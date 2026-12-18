import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/tokens.dart';

/// 导出聊天记录时的一条消息。
class ChatExportLine {
  const ChatExportLine(this.speaker, this.text, {this.isUser = false});

  final String speaker;
  final String text;
  final bool isUser;
}

/// 把一段对话画成长图 PNG，或包成图片型 PDF（不依赖第三方库）。
///
/// 用 dart:ui 的 ParagraphBuilder 直接排版到画布：导出图是固定尺寸的位图，
/// 不跟随界面字号档位（字号档位只作用于屏幕上可缩放的文字）。
class ChatExportService {
  ChatExportService._();

  static const double _width = 750;
  static const double _pad = 30;
  static const double _bubblePad = 12;
  static const double _nameHeight = 22;
  static const double _maxBubble = _width - _pad * 2;

  static ui.Paragraph _para(
    String text,
    ui.TextStyle style,
    double maxWidth, {
    int? maxLines,
  }) {
    final ui.ParagraphBuilder pb = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        maxLines: maxLines,
        ellipsis: maxLines == null ? null : '…',
        textAlign: ui.TextAlign.left,
        fontFamily: AppFont.family,
      ),
    )..pushStyle(style);
    pb.addText(text);
    final ui.Paragraph p = pb.build();
    p.layout(ui.ParagraphConstraints(width: maxWidth));
    return p;
  }

  static Future<ui.Image> _renderImage(
    String title,
    List<ChatExportLine> lines,
  ) async {
    final ui.Paragraph titleP = _para(
      title,
      ui.TextStyle(
        fontFamily: AppFont.family,
        fontSize: AppFontSize.title,
        fontWeight: AppWeight.medium,
        color: Color(0xFF1F2328),
        height: AppLineHeight.title,
      ),
      _maxBubble,
      maxLines: 2,
    );
    final ui.TextStyle bodyStyle = ui.TextStyle(
      fontFamily: AppFont.family,
      fontSize: AppFontSize.body,
      color: Color(0xFF1F2328),
      height: AppLineHeight.body,
    );
    final ui.TextStyle nameStyle = ui.TextStyle(
      fontFamily: AppFont.family,
      fontSize: AppFontSize.caption,
      fontWeight: AppWeight.medium,
      color: Color(0xFF6B7280),
      height: AppLineHeight.title,
    );
    final List<ui.Paragraph> pars = <ui.Paragraph>[];
    final List<ui.Paragraph> names = <ui.Paragraph>[];
    double y = _pad + titleP.height + _pad;
    for (final ChatExportLine line in lines) {
      final ui.Paragraph np = _para(line.speaker, nameStyle, _maxBubble);
      final ui.Paragraph tp =
          _para(line.text, bodyStyle, _maxBubble - _bubblePad * 2);
      names.add(np);
      pars.add(tp);
      y += _nameHeight + tp.height + _bubblePad * 2 + AppSpacing.md;
    }
    final double totalHeight = y + _pad;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, _width, totalHeight),
      Paint()..color = const Color(0xFFF7F8FA),
    );
    canvas.drawParagraph(titleP, const Offset(_pad, _pad));
    double cy = _pad + titleP.height + _pad;
    for (int i = 0; i < lines.length; i++) {
      final ChatExportLine line = lines[i];
      canvas.drawParagraph(names[i], Offset(_pad, cy));
      final double bubbleTop = cy + _nameHeight;
      final double bh = pars[i].height + _bubblePad * 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(_pad, bubbleTop, _maxBubble, bh),
          const Radius.circular(12),
        ),
        Paint()
          ..color =
              line.isUser ? const Color(0xFFDCEDE2) : const Color(0xFFFFFFFF),
      );
      canvas.drawParagraph(pars[i], Offset(_pad + _bubblePad, bubbleTop + _bubblePad));
      cy = bubbleTop + bh + AppSpacing.md;
    }
    final ui.Picture picture = recorder.endRecording();
    return picture.toImage((_width + 1).toInt(), (totalHeight + 1).ceil());
  }

  /// 画一张长图，返回 PNG 字节。
  static Future<Uint8List> renderPng(
    String title,
    List<ChatExportLine> lines,
  ) async {
    final ui.Image image = await _renderImage(title, lines);
    final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) {
      throw StateError('图片编码失败');
    }
    return data.buffer.asUint8List();
  }

  /// 生成 PDF：每 1500px 一页，内嵌 Flate 压缩的 RGB 图。
  static Future<Uint8List> renderPdf(
    String title,
    List<ChatExportLine> lines,
  ) async {
    final ui.Image image = await _renderImage(title, lines);
    final int w = image.width;
    final int h = image.height;
    final ByteData? raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (raw == null) {
      throw StateError('图片编码失败');
    }
    final Uint8List rgba = raw.buffer.asUint8List();
    const int pagePx = 1500;
    final int pageCount = (h + pagePx - 1) ~/ pagePx;
    final double ptW = w * 0.75;
    final double ptH = pagePx * 0.75;
    final List<Uint8List> streams = <Uint8List>[];
    final List<int> pageHeights = <int>[];
    for (int p = 0; p < pageCount; p++) {
      final int y0 = p * pagePx;
      final int ph = (h - y0) < pagePx ? (h - y0) : pagePx;
      pageHeights.add(ph);
      final Uint8List rgb = Uint8List(w * ph * 3);
      for (int row = 0; row < ph; row++) {
        final int src = ((y0 + row) * w) * 4;
        final int dst = row * w * 3;
        for (int x = 0; x < w; x++) {
          rgb[dst + x * 3] = rgba[src + x * 4];
          rgb[dst + x * 3 + 1] = rgba[src + x * 4 + 1];
          rgb[dst + x * 3 + 2] = rgba[src + x * 4 + 2];
        }
      }
      streams.add(Uint8List.fromList(ZLibCodec(level: 6).encode(rgb)));
    }
    final List<int> outBytes = <int>[];
    final Map<int, int> offsets = <int, int>{};
    void emit(String s) => outBytes.addAll(latin1.encode(s));
    emit('%PDF-1.4\n');
    outBytes.addAll(<int>[0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
    offsets[1] = outBytes.length;
    emit('1 0 obj<< /Type /Catalog /Pages 2 0 R >>endobj\n');
    final String kids = List<String>.generate(
      pageCount,
      (int i) => '${3 + i * 3} 0 R',
    ).join(' ');
    offsets[2] = outBytes.length;
    emit('2 0 obj<< /Type /Pages /Kids [$kids] /Count $pageCount >>endobj\n');
    for (int i = 0; i < pageCount; i++) {
      final int pageId = 3 + i * 3;
      final int contentId = pageId + 1;
      final int imageId = pageId + 2;
      final double thisH = pageHeights[i] * 0.75;
      offsets[pageId] = outBytes.length;
      emit('$pageId 0 obj<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${ptW.toStringAsFixed(2)} ${ptH.toStringAsFixed(2)}] /Resources << /XObject << /Im0 $imageId 0 R >> >> /Contents $contentId 0 R >>endobj\n');
      final String content = 'q ${ptW.toStringAsFixed(2)} 0 0 ${ptH.toStringAsFixed(2)} 0 ${(ptH - thisH).toStringAsFixed(2)} cm /Im0 Do Q';
      offsets[contentId] = outBytes.length;
      emit('$contentId 0 obj<< /Length ${content.length} >>stream\n$content\nendstream endobj\n');
      offsets[imageId] = outBytes.length;
      emit('$imageId 0 obj<< /Type /XObject /Subtype /Image /Width $w /Height ${pageHeights[i]} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length ${streams[i].length} >>stream\n');
      outBytes.addAll(streams[i]);
      emit('\nendstream endobj\n');
    }
    final int totalObjs = 2 + pageCount * 3;
    final int xrefPos = outBytes.length;
    emit('xref\n0 ${totalObjs + 1}\n');
    emit('0000000000 65535 f \n');
    for (int id = 1; id <= totalObjs; id++) {
      final int off = offsets[id] ?? 0;
      final String o = off.toString().padLeft(10, '0');
      emit('$o 00000 n \n');
    }
    emit('trailer<< /Size ${totalObjs + 1} /Root 1 0 R >>\nstartxref\n$xrefPos\n%%EOF\n');
    return Uint8List.fromList(outBytes);
  }

  /// 写到临时目录并拉起系统分享。返回文件路径；失败返回 null。
  static Future<String?> exportAndShare(
    String title,
    List<ChatExportLine> lines, {
    required bool pdf,
  }) async {
    try {
      final Uint8List bytes =
          pdf ? await renderPdf(title, lines) : await renderPng(title, lines);
      final Directory dir = await getTemporaryDirectory();
      final String name =
          'dna_chat_${DateTime.now().millisecondsSinceEpoch}.${pdf ? 'pdf' : 'png'}';
      final File f = File('${dir.path}$name');
      await f.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(<XFile>[XFile(f.path)], subject: title);
      return f.path;
    } catch (_) {
      return null;
    }
  }
}
