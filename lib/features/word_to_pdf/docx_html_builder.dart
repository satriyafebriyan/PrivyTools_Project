import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Structured HTML5 output built from a DOCX archive for WebView PDF rendering.
class DocxHtmlDocument {
  const DocxHtmlDocument({
    required this.html,
    required this.pageWidthPt,
    required this.pageHeightPt,
    required this.paragraphCount,
    required this.tableCount,
    required this.renderedImageCount,
    required this.skippedMediaCount,
    required this.warnings,
  });

  final String html;
  final double pageWidthPt;
  final double pageHeightPt;
  final int paragraphCount;
  final int tableCount;
  final int renderedImageCount;
  final int skippedMediaCount;
  final List<String> warnings;
}

/// Converts an unencrypted DOCX archive into rich self-contained HTML5 + CSS
/// supporting merged tables (`colspan`/`rowspan`), borders, shading, embedded
/// images, Unicode text, alignment, lists, and original page margins/size.
class DocxHtmlBuilder {
  const DocxHtmlBuilder._();

  static DocxHtmlDocument build({
    required Uint8List docxBytes,
    required double fallbackPageWidthPt,
    required double fallbackPageHeightPt,
  }) {
    final archive = ZipDecoder().decodeBytes(docxBytes);
    final entries = <String, Uint8List>{};
    for (final file in archive.files) {
      if (!file.isFile) continue;
      entries[_normalizePath(file.name)] = file.content;
    }

    final docBytes = entries['word/document.xml'];
    if (docBytes == null || docBytes.isEmpty) {
      throw const FormatException(
        'Missing word/document.xml. The file is not a valid Word (.docx) document.',
      );
    }

    final documentXml = XmlDocument.parse(
      utf8.decode(docBytes, allowMalformed: false),
    );
    final body = _firstChild(documentXml.rootElement, 'body');
    if (body == null) {
      throw const FormatException(
        'The DOCX document does not contain a readable body.',
      );
    }

    final styles = _parseStyles(entries['word/styles.xml']);
    final numbering = _parseNumbering(entries['word/numbering.xml']);
    final rels = _parseRels(entries['word/_rels/document.xml.rels']);
    final pageSetup = _parsePageSetup(
      body,
      fallbackWidthPt: fallbackPageWidthPt,
      fallbackHeightPt: fallbackPageHeightPt,
    );

    final ctx = _HtmlContext(
      styles: styles,
      numbering: numbering,
      relationships: rels,
      entries: entries,
      contentWidthPt: math.max(
        200,
        pageSetup.widthPt - pageSetup.marginLeftPt - pageSetup.marginRightPt,
      ),
    );

    final bodyHtml = StringBuffer();
    int paragraphCount = 0;
    int tableCount = 0;

    for (final child in body.childElements) {
      final local = child.name.local;
      if (local == 'p') {
        paragraphCount++;
        bodyHtml.write(_renderParagraph(child, ctx));
      } else if (local == 'tbl') {
        tableCount++;
        bodyHtml.write(_renderTable(child, ctx));
      }
    }

    if (bodyHtml.isEmpty) {
      bodyHtml.write(
        '<p style="color:#64748b;font-style:italic;">Dokumen DOCX kosong.</p>',
      );
    }

    final warnings = <String>[];
    if (entries.keys.any(
      (k) =>
          (k.startsWith('word/header') || k.startsWith('word/footer')) &&
          k.endsWith('.xml'),
    )) {
      warnings.add(
        'Header/footer multi-halaman disederhanakan pada mode lokal offline.',
      );
    }
    if (ctx.skippedMediaCount > 0) {
      warnings.add(
        '${ctx.skippedMediaCount} media tidak didukung (mis. EMF/WMF) dilewati pada mode lokal.',
      );
    }
    if (ctx.hasEquationsOrCharts) {
      warnings.add(
        'Equation atau chart Word belum didukung penuh pada mode lokal; gunakan Ultra HD (ConvertAPI) untuk hasil presisi.',
      );
    }

    final css = '''
* { box-sizing: border-box; }
html, body {
  margin: 0;
  padding: 0;
  background: #ffffff;
  color: #111827;
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Noto Sans", Arial, sans-serif;
  font-size: 11pt;
  line-height: 1.42;
  -webkit-font-smoothing: antialiased;
}
.page-content {
  width: ${pageSetup.widthPt.toStringAsFixed(1)}pt;
  padding: ${pageSetup.marginTopPt.toStringAsFixed(1)}pt ${pageSetup.marginRightPt.toStringAsFixed(1)}pt ${pageSetup.marginBottomPt.toStringAsFixed(1)}pt ${pageSetup.marginLeftPt.toStringAsFixed(1)}pt;
}
p {
  margin: 0 0 6pt 0;
  word-wrap: break-word;
  overflow-wrap: break-word;
}
.list-row {
  display: flex;
  align-items: flex-start;
  margin-bottom: 4pt;
}
.list-marker {
  flex: 0 0 18pt;
  font-weight: 500;
}
.list-body {
  flex: 1 1 auto;
  min-width: 0;
}
table {
  border-collapse: collapse;
  width: 100%;
  margin: 6pt 0 10pt 0;
  table-layout: fixed;
}
td, th {
  padding: 4.5pt 6pt;
  vertical-align: top;
  word-wrap: break-word;
  overflow-wrap: break-word;
}
td p:last-child, th p:last-child {
  margin-bottom: 0;
}
img {
  max-width: 100%;
  height: auto;
  display: inline-block;
  vertical-align: middle;
}
a {
  color: #1d4ed8;
  text-decoration: underline;
}
.page-break {
  page-break-before: always;
  break-before: page;
  height: 0;
}
''';

    final html = '''<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<style>$css</style>
</head>
<body>
<div class="page-content">
$bodyHtml
</div>
</body>
</html>''';

    return DocxHtmlDocument(
      html: html,
      pageWidthPt: pageSetup.widthPt,
      pageHeightPt: pageSetup.heightPt,
      paragraphCount: paragraphCount,
      tableCount: tableCount,
      renderedImageCount: ctx.renderedImageCount,
      skippedMediaCount: ctx.skippedMediaCount,
      warnings: warnings,
    );
  }

  static _PageSetup _parsePageSetup(
    XmlElement body, {
    required double fallbackWidthPt,
    required double fallbackHeightPt,
  }) {
    final sectPr = _firstChild(body, 'sectPr');
    double widthPt = fallbackWidthPt;
    double heightPt = fallbackHeightPt;
    double topPt = 54;
    double rightPt = 54;
    double bottomPt = 54;
    double leftPt = 54;

    if (sectPr != null) {
      final pgSz = _firstChild(sectPr, 'pgSz');
      if (pgSz != null) {
        final wTwips = double.tryParse(_attr(pgSz, 'w') ?? '');
        final hTwips = double.tryParse(_attr(pgSz, 'h') ?? '');
        final orient = _attr(pgSz, 'orient')?.toLowerCase();
        if (wTwips != null && wTwips > 2000 && hTwips != null && hTwips > 2000) {
          widthPt = (wTwips / 20.0).clamp(250.0, 1400.0);
          heightPt = (hTwips / 20.0).clamp(250.0, 1800.0);
          if (orient == 'landscape' && heightPt > widthPt) {
            final tmp = widthPt;
            widthPt = heightPt;
            heightPt = tmp;
          }
        }
      }
      final pgMar = _firstChild(sectPr, 'pgMar');
      if (pgMar != null) {
        topPt = _twipsToPt(_attr(pgMar, 'top'), fallback: 54, max: 144);
        rightPt = _twipsToPt(_attr(pgMar, 'right'), fallback: 54, max: 144);
        bottomPt = _twipsToPt(_attr(pgMar, 'bottom'), fallback: 54, max: 144);
        leftPt = _twipsToPt(_attr(pgMar, 'left'), fallback: 54, max: 144);
      }
    }

    return _PageSetup(
      widthPt: widthPt,
      heightPt: heightPt,
      marginTopPt: topPt,
      marginRightPt: rightPt,
      marginBottomPt: bottomPt,
      marginLeftPt: leftPt,
    );
  }

  static String _renderParagraph(
    XmlElement p,
    _HtmlContext ctx, {
    bool inTableCell = false,
  }) {
    final sb = StringBuffer();
    final pPr = _firstChild(p, 'pPr');

    if (!inTableCell &&
        pPr != null &&
        _firstChild(pPr, 'pageBreakBefore') != null) {
      sb.write('<div class="page-break"></div>');
    }

    final pStyleEl = pPr != null ? _firstChild(pPr, 'pStyle') : null;
    final styleId = pStyleEl != null ? _attr(pStyleEl, 'val') : null;
    final headingLevel = _resolveHeadingLevel(styleId, ctx.styles);
    final baseStyle = _resolveStyleRun(styleId, ctx.styles, headingLevel);

    final jcVal = pPr != null ? _attr(_firstChild(pPr, 'jc'), 'val') : null;
    final textAlign = switch (jcVal?.toLowerCase()) {
      'center' => 'center',
      'right' || 'end' => 'right',
      'both' || 'distribute' => 'justify',
      _ => 'left',
    };

    final spacingEl = pPr != null ? _firstChild(pPr, 'spacing') : null;
    final spaceBefore = _twipsToPt(_attr(spacingEl, 'before'), max: 36);
    final spaceAfter = _twipsToPt(
      _attr(spacingEl, 'after'),
      fallback: headingLevel != null ? 6.0 : (inTableCell ? 2.0 : 5.0),
      max: 36,
    );

    final indEl = pPr != null ? _firstChild(pPr, 'ind') : null;
    double leftIndent = _twipsToPt(
      _attr(indEl, 'left') ?? _attr(indEl, 'start'),
      max: inTableCell ? 28 : 140,
    );

    String? listMarker;
    final numPr = pPr != null ? _firstChild(pPr, 'numPr') : null;
    if (numPr != null) {
      final ilvl = int.tryParse(_attr(_firstChild(numPr, 'ilvl'), 'val') ?? '0') ?? 0;
      final numId = _attr(_firstChild(numPr, 'numId'), 'val');
      if (numId != null && numId != '0') {
        listMarker = ctx.nextListMarker(numId: numId, ilvl: ilvl);
        leftIndent = math.max(leftIndent, (ilvl + 1) * (inTableCell ? 10.0 : 16.0));
      }
    }

    final shdFill = _parseHexColor(_attr(_firstChild(pPr, 'shd'), 'fill'));

    final inner = StringBuffer();
    void renderRun(XmlElement r, {bool isHyperlink = false}) {
      final rPr = _firstChild(r, 'rPr');
      var runStyle = baseStyle.merge(
        rPr != null ? _parseRunStyle(rPr) : const _RunCss(),
      );
      if (isHyperlink) {
        runStyle = runStyle.copyWith(underline: true, color: '#1d4ed8');
      }

      for (final node in r.childElements) {
        final name = node.name.local;
        if (name == 't' || name == 'delText') {
          final text = node.innerText;
          if (text.isNotEmpty) {
            final css = runStyle.toCss();
            final escaped = _escapeHtml(text);
            if (runStyle.vertAlign == 'superscript') {
              inner.write('<sup style="$css">$escaped</sup>');
            } else if (runStyle.vertAlign == 'subscript') {
              inner.write('<sub style="$css">$escaped</sub>');
            } else if (css.isNotEmpty) {
              inner.write('<span style="$css">$escaped</span>');
            } else {
              inner.write(escaped);
            }
          }
        } else if (name == 'tab') {
          inner.write('&nbsp;&nbsp;&nbsp;&nbsp;');
        } else if (name == 'br' || name == 'cr') {
          final brType = _attr(node, 'type');
          if (!inTableCell && brType == 'page') {
            inner.write('<div class="page-break"></div>');
          } else {
            inner.write('<br/>');
          }
        } else if (name == 'drawing' || name == 'pict') {
          final imgTag = _renderImage(node, ctx, inTableCell: inTableCell);
          if (imgTag != null) inner.write(imgTag);
        }
      }
    }

    for (final child in p.childElements) {
      final local = child.name.local;
      if (local == 'r') {
        renderRun(child);
      } else if (local == 'hyperlink') {
        for (final sub in child.childElements) {
          if (sub.name.local == 'r') {
            renderRun(sub, isHyperlink: true);
          }
        }
      } else if (local == 'oMath' || local == 'oMathPara') {
        ctx.hasEquationsOrCharts = true;
      }
    }

    final contentStr = inner.toString();
    if (contentStr.isEmpty && listMarker == null) {
      return inTableCell ? '' : '<p style="height:8pt;margin:0;"></p>';
    }

    final pCss = StringBuffer()
      ..write('text-align:$textAlign;')
      ..write('margin-top:${spaceBefore.toStringAsFixed(1)}pt;')
      ..write('margin-bottom:${spaceAfter.toStringAsFixed(1)}pt;');
    if (leftIndent > 0 && listMarker == null) {
      pCss.write('margin-left:${leftIndent.toStringAsFixed(1)}pt;');
    }
    if (shdFill != null) {
      pCss.write('background-color:$shdFill;padding:2pt 4pt;');
    }
    final baseCss = baseStyle.toCss();
    if (baseCss.isNotEmpty) pCss.write(baseCss);

    if (listMarker != null) {
      sb.write(
        '<div class="list-row" style="margin-left:${leftIndent.toStringAsFixed(1)}pt;margin-top:${spaceBefore.toStringAsFixed(1)}pt;margin-bottom:${spaceAfter.toStringAsFixed(1)}pt;$baseCss">'
        '<div class="list-marker">${_escapeHtml(listMarker)}</div>'
        '<div class="list-body" style="text-align:$textAlign;">$contentStr</div>'
        '</div>',
      );
    } else {
      sb.write('<p style="$pCss">$contentStr</p>');
    }
    return sb.toString();
  }

  static String? _renderImage(
    XmlElement drawingOrPict,
    _HtmlContext ctx, {
    required bool inTableCell,
  }) {
    String? relId;
    for (final el in drawingOrPict.descendants.whereType<XmlElement>()) {
      if (el.name.local == 'blip') {
        relId = _attr(el, 'embed') ?? _attr(el, 'link');
        if (relId != null) break;
      } else if (el.name.local == 'imagedata') {
        relId = _attr(el, 'id');
        if (relId != null) break;
      } else if (el.name.local == 'chart') {
        ctx.hasEquationsOrCharts = true;
      }
    }
    if (relId == null) return null;
    final targetPath = ctx.relationships[relId];
    if (targetPath == null) return null;
    final bytes = ctx.entries[targetPath];
    if (bytes == null || bytes.isEmpty) return null;

    final mime = _imageMimeForPath(targetPath);
    if (mime == null) {
      ctx.skippedMediaCount++;
      return null;
    }

    double? widthPt;
    double? heightPt;
    for (final el in drawingOrPict.descendants.whereType<XmlElement>()) {
      if (el.name.local == 'extent' || el.name.local == 'ext') {
        final cx = double.tryParse(el.getAttribute('cx') ?? '');
        final cy = double.tryParse(el.getAttribute('cy') ?? '');
        if (cx != null && cx > 0) widthPt = cx / 12700.0;
        if (cy != null && cy > 0) heightPt = cy / 12700.0;
        if (widthPt != null) break;
      }
    }

    final maxW = inTableCell ? ctx.contentWidthPt * 0.85 : ctx.contentWidthPt;
    final styleBuf = StringBuffer('max-width:100%;height:auto;');
    if (widthPt != null && widthPt > 0) {
      final clampedW = math.min(widthPt, maxW);
      styleBuf.write('width:${clampedW.toStringAsFixed(1)}pt;');
      if (heightPt != null && heightPt > 0 && widthPt <= maxW) {
        styleBuf.write('height:${heightPt.toStringAsFixed(1)}pt;');
      }
    }

    ctx.renderedImageCount++;
    final b64 = base64Encode(bytes);
    return '<img src="data:$mime;base64,$b64" style="$styleBuf" alt="" />';
  }

  static String _renderTable(XmlElement tbl, _HtmlContext ctx) {
    final rowEls = tbl.childElements.where((e) => e.name.local == 'tr').toList();
    if (rowEls.isEmpty) return '';

    final tblPr = _firstChild(tbl, 'tblPr');
    final tblBorders = tblPr != null ? _parseBorders(_firstChild(tblPr, 'tblBorders')) : const _BorderSet();

    // Read tblGrid column widths
    final gridWidths = <double>[];
    final tblGrid = _firstChild(tbl, 'tblGrid');
    if (tblGrid != null) {
      for (final col in tblGrid.childElements.where((e) => e.name.local == 'gridCol')) {
        final w = double.tryParse(_attr(col, 'w') ?? '');
        if (w != null && w > 0) gridWidths.add(w);
      }
    }

    // Build grid of cells resolving colspan (gridSpan) and rowspan (vMerge)
    final gridRows = <List<_TableCellModel?>>[];
    int maxCols = gridWidths.length;

    for (int rIdx = 0; rIdx < rowEls.length; rIdx++) {
      final tr = rowEls[rIdx];
      final trPr = _firstChild(tr, 'trPr');
      final isHeader = trPr != null && _firstChild(trPr, 'tblHeader') != null;
      final rowCells = <_TableCellModel?>[];
      int colCursor = 0;

      for (final tc in tr.childElements.where((e) => e.name.local == 'tc')) {
        final tcPr = _firstChild(tc, 'tcPr');
        final gridSpan = int.tryParse(
              _attr(_firstChild(tcPr, 'gridSpan'), 'val') ?? '1',
            ) ??
            1;
        final span = math.max(1, gridSpan);
        final vMergeEl = _firstChild(tcPr, 'vMerge');
        final vMergeVal = vMergeEl != null ? (_attr(vMergeEl, 'val') ?? '') : null;
        final isVMergeContinue =
            vMergeEl != null && (vMergeVal?.toLowerCase() != 'restart');

        if (isVMergeContinue && rIdx > 0) {
          // Extend rowspan of the cell directly above at colCursor
          for (int up = rIdx - 1; up >= 0; up--) {
            if (colCursor < gridRows[up].length && gridRows[up][colCursor] != null) {
              gridRows[up][colCursor]!.rowspan += 1;
              break;
            }
          }
          for (int s = 0; s < span; s++) {
            rowCells.add(null);
            colCursor++;
          }
          continue;
        }

        final cellBg = _parseHexColor(_attr(_firstChild(tcPr, 'shd'), 'fill')) ??
            (isHeader ? '#f1f5f9' : null);
        final vAlignRaw = _attr(_firstChild(tcPr, 'vAlign'), 'val')?.toLowerCase();
        final vAlign = switch (vAlignRaw) {
          'center' => 'middle',
          'bottom' => 'bottom',
          _ => 'top',
        };
        final tcBorders = tcPr != null
            ? _parseBorders(_firstChild(tcPr, 'tcBorders'))
            : const _BorderSet();

        final cellContent = StringBuffer();
        for (final node in tc.childElements) {
          if (node.name.local == 'p') {
            cellContent.write(_renderParagraph(node, ctx, inTableCell: true));
          } else if (node.name.local == 'tbl') {
            cellContent.write(_renderTable(node, ctx));
          }
        }

        final cellModel = _TableCellModel(
          html: cellContent.toString(),
          colspan: span,
          rowspan: 1,
          isHeader: isHeader,
          bgColor: cellBg,
          vAlign: vAlign,
          borders: tcBorders,
        );
        rowCells.add(cellModel);
        for (int s = 1; s < span; s++) {
          rowCells.add(null);
        }
        colCursor += span;
      }

      if (colCursor > maxCols) maxCols = colCursor;
      gridRows.add(rowCells);
    }

    final sb = StringBuffer('<table>');
    if (gridWidths.isNotEmpty && gridWidths.length == maxCols) {
      final totalW = gridWidths.fold<double>(0, (a, b) => a + b);
      if (totalW > 0) {
        sb.write('<colgroup>');
        for (final w in gridWidths) {
          final pct = (w / totalW * 100.0).clamp(3.0, 100.0);
          sb.write('<col style="width:${pct.toStringAsFixed(2)}%;"/>');
        }
        sb.write('</colgroup>');
      }
    }

    final defaultBorder = '0.7pt solid #cbd5e1';
    for (int r = 0; r < gridRows.length; r++) {
      sb.write('<tr>');
      final row = gridRows[r];
      for (int c = 0; c < row.length; c++) {
        final cell = row[c];
        if (cell == null) continue;
        final tag = cell.isHeader ? 'th' : 'td';

        final isTop = r == 0;
        final isBottom = r + cell.rowspan >= gridRows.length;
        final isLeft = c == 0;
        final isRight = c + cell.colspan >= maxCols;

        final topB = cell.borders.top ??
            (isTop ? tblBorders.top : tblBorders.insideH) ??
            (tblBorders.explicitlyNone ? 'none' : defaultBorder);
        final bottomB = cell.borders.bottom ??
            (isBottom ? tblBorders.bottom : tblBorders.insideH) ??
            (tblBorders.explicitlyNone ? 'none' : defaultBorder);
        final leftB = cell.borders.left ??
            (isLeft ? tblBorders.left : tblBorders.insideV) ??
            (tblBorders.explicitlyNone ? 'none' : defaultBorder);
        final rightB = cell.borders.right ??
            (isRight ? tblBorders.right : tblBorders.insideV) ??
            (tblBorders.explicitlyNone ? 'none' : defaultBorder);

        final cellCss = StringBuffer()
          ..write('border-top:$topB;')
          ..write('border-bottom:$bottomB;')
          ..write('border-left:$leftB;')
          ..write('border-right:$rightB;')
          ..write('vertical-align:${cell.vAlign};');
        if (cell.bgColor != null) {
          cellCss.write('background-color:${cell.bgColor};');
        }
        if (cell.isHeader) {
          cellCss.write('text-align:left;');
        }

        sb.write('<$tag');
        if (cell.colspan > 1) sb.write(' colspan="${cell.colspan}"');
        if (cell.rowspan > 1) sb.write(' rowspan="${cell.rowspan}"');
        sb.write(' style="$cellCss">');
        sb.write(cell.html.isEmpty ? '&nbsp;' : cell.html);
        sb.write('</$tag>');
      }
      sb.write('</tr>');
    }

    sb.write('</table>');
    return sb.toString();
  }

  static _BorderSet _parseBorders(XmlElement? bordersEl) {
    if (bordersEl == null) return const _BorderSet();
    String? parseSide(String local) {
      final el = _firstChild(bordersEl, local);
      if (el == null) return null;
      final val = (_attr(el, 'val') ?? '').toLowerCase();
      if (val == 'none' || val == 'nil') return 'none';
      final szRaw = double.tryParse(_attr(el, 'sz') ?? '');
      // OOXML sz is in 1/8 pt
      final widthPt = szRaw != null && szRaw > 0
          ? (szRaw / 8.0).clamp(0.5, 4.0)
          : 0.75;
      final color = _parseHexColor(_attr(el, 'color')) ?? '#94a3b8';
      final style = (val.contains('dash'))
          ? 'dashed'
          : (val.contains('dot') ? 'dotted' : 'solid');
      return '${widthPt.toStringAsFixed(2)}pt $style $color';
    }

    final top = parseSide('top');
    final bottom = parseSide('bottom');
    final left = parseSide('left') ?? parseSide('start');
    final right = parseSide('right') ?? parseSide('end');
    final insideH = parseSide('insideH');
    final insideV = parseSide('insideV');

    final allNone = top == 'none' &&
        bottom == 'none' &&
        left == 'none' &&
        right == 'none';

    return _BorderSet(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      insideH: insideH,
      insideV: insideV,
      explicitlyNone: allNone,
    );
  }

  static Map<String, _StyleDef> _parseStyles(Uint8List? bytes) {
    final map = <String, _StyleDef>{};
    if (bytes == null || bytes.isEmpty) return map;
    try {
      final doc = XmlDocument.parse(utf8.decode(bytes, allowMalformed: true));
      for (final el in doc.findAllElements('*')) {
        if (el.name.local != 'style') continue;
        final id = _attr(el, 'styleId');
        if (id == null || id.isEmpty) continue;
        final name = _attr(_firstChild(el, 'name'), 'val');
        final basedOn = _attr(_firstChild(el, 'basedOn'), 'val');
        final pPr = _firstChild(el, 'pPr');
        final outlineRaw = _attr(_firstChild(pPr, 'outlineLvl'), 'val');
        final outlineLvl = outlineRaw != null ? int.tryParse(outlineRaw) : null;
        final rPr = _firstChild(el, 'rPr');
        map[id] = _StyleDef(
          id: id,
          name: name,
          basedOn: basedOn,
          outlineLevel: outlineLvl,
          runCss: rPr != null ? _parseRunStyle(rPr) : const _RunCss(),
        );
      }
    } catch (_) {
      // Ignore malformed styles.xml
    }
    return map;
  }

  static _NumberingDef _parseNumbering(Uint8List? bytes) {
    final abstractFormats = <String, Map<int, String>>{};
    final numToAbstract = <String, String>{};
    if (bytes == null || bytes.isEmpty) {
      return _NumberingDef(
        abstractFormats: abstractFormats,
        numToAbstract: numToAbstract,
      );
    }
    try {
      final doc = XmlDocument.parse(utf8.decode(bytes, allowMalformed: true));
      for (final el in doc.rootElement.childElements) {
        if (el.name.local == 'abstractNum') {
          final absId = _attr(el, 'abstractNumId');
          if (absId == null) continue;
          final levels = <int, String>{};
          for (final lvl in el.childElements.where((e) => e.name.local == 'lvl')) {
            final ilvl = int.tryParse(_attr(lvl, 'ilvl') ?? '0') ?? 0;
            final fmt = _attr(_firstChild(lvl, 'numFmt'), 'val') ?? 'bullet';
            levels[ilvl] = fmt;
          }
          abstractFormats[absId] = levels;
        } else if (el.name.local == 'num') {
          final numId = _attr(el, 'numId');
          final absId = _attr(_firstChild(el, 'abstractNumId'), 'val');
          if (numId != null && absId != null) {
            numToAbstract[numId] = absId;
          }
        }
      }
    } catch (_) {
      // Ignore malformed numbering.xml
    }
    return _NumberingDef(
      abstractFormats: abstractFormats,
      numToAbstract: numToAbstract,
    );
  }

  static Map<String, String> _parseRels(Uint8List? bytes) {
    final map = <String, String>{};
    if (bytes == null || bytes.isEmpty) return map;
    try {
      final doc = XmlDocument.parse(utf8.decode(bytes, allowMalformed: true));
      for (final rel in doc.rootElement.childElements) {
        if (rel.name.local != 'Relationship') continue;
        final id = rel.getAttribute('Id');
        final target = rel.getAttribute('Target');
        if (id != null && target != null && target.isNotEmpty) {
          map[id] = _resolveWordTarget(target);
        }
      }
    } catch (_) {
      // Ignore malformed rels
    }
    return map;
  }

  static int? _resolveHeadingLevel(String? styleId, Map<String, _StyleDef> styles) {
    if (styleId == null || styleId.isEmpty) return null;
    String? cur = styleId;
    final visited = <String>{};
    while (cur != null && visited.add(cur)) {
      final lower = cur.toLowerCase();
      if (lower == 'title') return 1;
      if (lower == 'subtitle') return 2;
      final m = RegExp(r'^heading\s*([1-6])$').firstMatch(lower);
      if (m != null) return int.tryParse(m.group(1)!);

      final def = styles[cur];
      if (def == null) break;
      final nLower = def.name?.toLowerCase() ?? '';
      if (nLower == 'title') return 1;
      if (nLower == 'subtitle') return 2;
      final nm = RegExp(r'^heading\s*([1-6])$').firstMatch(nLower);
      if (nm != null) return int.tryParse(nm.group(1)!);
      if (def.outlineLevel != null &&
          def.outlineLevel! >= 0 &&
          def.outlineLevel! <= 5) {
        return def.outlineLevel! + 1;
      }
      cur = def.basedOn;
    }
    return null;
  }

  static _RunCss _resolveStyleRun(
    String? styleId,
    Map<String, _StyleDef> styles,
    int? headingLevel,
  ) {
    var result = const _RunCss();
    if (styleId != null && styles.containsKey(styleId)) {
      final chain = <_StyleDef>[];
      String? cur = styleId;
      final visited = <String>{};
      while (cur != null && visited.add(cur)) {
        final s = styles[cur];
        if (s == null) break;
        chain.add(s);
        cur = s.basedOn;
      }
      for (final s in chain.reversed) {
        result = result.merge(s.runCss);
      }
    }
    if (headingLevel != null) {
      const sizes = {1: 20.0, 2: 16.0, 3: 13.5, 4: 12.0, 5: 11.5, 6: 11.0};
      result = result.copyWith(
        bold: true,
        fontSizePt: result.fontSizePt ?? sizes[headingLevel],
      );
    }
    return result;
  }

  static _RunCss _parseRunStyle(XmlElement rPr) {
    bool? bold;
    bool? italic;
    bool? underline;
    bool? strike;
    double? fontSizePt;
    String? color;
    String? bgColor;
    String? vertAlign;

    for (final p in rPr.childElements) {
      switch (p.name.local) {
        case 'b':
          bold = _parseToggle(p);
        case 'i':
          italic = _parseToggle(p);
        case 'u':
          final v = _attr(p, 'val')?.toLowerCase();
          underline = v != 'none' && v != '0' && v != 'false';
        case 'strike':
        case 'dstrike':
          strike = _parseToggle(p);
        case 'sz':
          final half = double.tryParse(_attr(p, 'val') ?? '');
          if (half != null && half > 0) {
            fontSizePt = (half / 2.0).clamp(7.0, 48.0);
          }
        case 'color':
          color = _parseHexColor(_attr(p, 'val'));
        case 'shd':
          bgColor = _parseHexColor(_attr(p, 'fill'));
        case 'highlight':
          bgColor ??= _parseHighlight(_attr(p, 'val'));
        case 'vertAlign':
          vertAlign = _attr(p, 'val')?.toLowerCase();
      }
    }

    return _RunCss(
      bold: bold,
      italic: italic,
      underline: underline,
      strike: strike,
      fontSizePt: fontSizePt,
      color: color,
      bgColor: bgColor,
      vertAlign: vertAlign,
    );
  }

  static bool _parseToggle(XmlElement el) {
    final v = _attr(el, 'val')?.toLowerCase();
    if (v == null) return true;
    return v != '0' && v != 'false' && v != 'off';
  }

  static String? _parseHexColor(String? raw) {
    if (raw == null || raw.isEmpty || raw.toLowerCase() == 'auto') return null;
    final clean = raw.replaceAll('#', '').trim();
    if (clean.length != 6 || int.tryParse(clean, radix: 16) == null) return null;
    return '#$clean';
  }

  static String? _parseHighlight(String? name) {
    return switch (name?.toLowerCase()) {
      'yellow' => '#fef08a',
      'green' => '#bbf7d0',
      'cyan' => '#a5f3fc',
      'magenta' => '#f5d0fe',
      'lightgray' => '#e5e7eb',
      'red' => '#fecaca',
      'blue' => '#bfdbfe',
      _ => null,
    };
  }

  static String? _imageMimeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.svg')) return 'image/svg+xml';
    return null;
  }

  static double _twipsToPt(
    String? raw, {
    double fallback = 0.0,
    double max = 144.0,
  }) {
    if (raw == null || raw.isEmpty) return fallback;
    final v = double.tryParse(raw);
    if (v == null || v < 0) return fallback;
    return (v / 20.0).clamp(0.0, max);
  }

  static String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  static String _normalizePath(String raw) {
    var p = raw.replaceAll('\\', '/').trim();
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    return p.toLowerCase();
  }

  static String _resolveWordTarget(String target) {
    var clean = target.replaceAll('\\', '/').trim();
    if (clean.startsWith('/')) return _normalizePath(clean);
    if (clean.startsWith('../')) return _normalizePath(clean.substring(3));
    if (clean.startsWith('word/')) return _normalizePath(clean);
    return _normalizePath('word/$clean');
  }

  static XmlElement? _firstChild(XmlElement? parent, String localName) {
    if (parent == null) return null;
    for (final c in parent.childElements) {
      if (c.name.local == localName) return c;
    }
    return null;
  }

  static String? _attr(XmlElement? el, String localName) {
    if (el == null) return null;
    for (final a in el.attributes) {
      if (a.name.local == localName) return a.value;
    }
    return null;
  }
}

class _PageSetup {
  const _PageSetup({
    required this.widthPt,
    required this.heightPt,
    required this.marginTopPt,
    required this.marginRightPt,
    required this.marginBottomPt,
    required this.marginLeftPt,
  });

  final double widthPt;
  final double heightPt;
  final double marginTopPt;
  final double marginRightPt;
  final double marginBottomPt;
  final double marginLeftPt;
}

class _BorderSet {
  const _BorderSet({
    this.top,
    this.bottom,
    this.left,
    this.right,
    this.insideH,
    this.insideV,
    this.explicitlyNone = false,
  });

  final String? top;
  final String? bottom;
  final String? left;
  final String? right;
  final String? insideH;
  final String? insideV;
  final bool explicitlyNone;
}

class _TableCellModel {
  _TableCellModel({
    required this.html,
    required this.colspan,
    required this.rowspan,
    required this.isHeader,
    required this.vAlign,
    required this.borders,
    this.bgColor,
  });

  final String html;
  final int colspan;
  int rowspan;
  final bool isHeader;
  final String? bgColor;
  final String vAlign;
  final _BorderSet borders;
}

class _StyleDef {
  const _StyleDef({
    required this.id,
    required this.runCss,
    this.name,
    this.basedOn,
    this.outlineLevel,
  });

  final String id;
  final String? name;
  final String? basedOn;
  final int? outlineLevel;
  final _RunCss runCss;
}

class _NumberingDef {
  const _NumberingDef({
    required this.abstractFormats,
    required this.numToAbstract,
  });

  final Map<String, Map<int, String>> abstractFormats;
  final Map<String, String> numToAbstract;

  String formatFor(String numId, int ilvl) {
    final absId = numToAbstract[numId];
    if (absId == null) return 'bullet';
    return abstractFormats[absId]?[ilvl] ?? 'bullet';
  }
}

class _HtmlContext {
  _HtmlContext({
    required this.styles,
    required this.numbering,
    required this.relationships,
    required this.entries,
    required this.contentWidthPt,
  });

  final Map<String, _StyleDef> styles;
  final _NumberingDef numbering;
  final Map<String, String> relationships;
  final Map<String, Uint8List> entries;
  final double contentWidthPt;
  final Map<String, Map<int, int>> listCounters = {};

  int renderedImageCount = 0;
  int skippedMediaCount = 0;
  bool hasEquationsOrCharts = false;

  String nextListMarker({required String numId, required int ilvl}) {
    final fmt = numbering.formatFor(numId, ilvl).toLowerCase();
    if (fmt == 'bullet' || fmt == 'none') {
      return ilvl == 0 ? '•' : '◦';
    }
    final levelMap = listCounters.putIfAbsent(numId, () => <int, int>{});
    final nextVal = (levelMap[ilvl] ?? 0) + 1;
    levelMap[ilvl] = nextVal;
    levelMap.removeWhere((level, _) => level > ilvl);

    switch (fmt) {
      case 'lowerletter':
        return '${_toAlpha(nextVal).toLowerCase()}.';
      case 'upperletter':
        return '${_toAlpha(nextVal).toUpperCase()}.';
      case 'lowerroman':
        return '${_toRoman(nextVal).toLowerCase()}.';
      case 'upperroman':
        return '${_toRoman(nextVal).toUpperCase()}.';
      default:
        return '$nextVal.';
    }
  }

  static String _toAlpha(int n) {
    var value = n;
    final chars = <int>[];
    while (value > 0) {
      value--;
      chars.add(65 + (value % 26));
      value ~/= 26;
    }
    return String.fromCharCodes(chars.reversed);
  }

  static String _toRoman(int n) {
    if (n <= 0 || n >= 4000) return '$n';
    const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
    const numerals = [
      'M', 'CM', 'D', 'CD', 'C', 'XC', 'L', 'XL', 'X', 'IX', 'V', 'IV', 'I',
    ];
    var rem = n;
    final sb = StringBuffer();
    for (int i = 0; i < values.length; i++) {
      while (rem >= values[i]) {
        sb.write(numerals[i]);
        rem -= values[i];
      }
    }
    return sb.toString();
  }
}

class _RunCss {
  const _RunCss({
    this.bold,
    this.italic,
    this.underline,
    this.strike,
    this.fontSizePt,
    this.color,
    this.bgColor,
    this.vertAlign,
  });

  final bool? bold;
  final bool? italic;
  final bool? underline;
  final bool? strike;
  final double? fontSizePt;
  final String? color;
  final String? bgColor;
  final String? vertAlign;

  _RunCss copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    double? fontSizePt,
    String? color,
    String? bgColor,
    String? vertAlign,
  }) {
    return _RunCss(
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      strike: strike ?? this.strike,
      fontSizePt: fontSizePt ?? this.fontSizePt,
      color: color ?? this.color,
      bgColor: bgColor ?? this.bgColor,
      vertAlign: vertAlign ?? this.vertAlign,
    );
  }

  _RunCss merge(_RunCss other) {
    return _RunCss(
      bold: other.bold ?? bold,
      italic: other.italic ?? italic,
      underline: other.underline ?? underline,
      strike: other.strike ?? strike,
      fontSizePt: other.fontSizePt ?? fontSizePt,
      color: other.color ?? color,
      bgColor: other.bgColor ?? bgColor,
      vertAlign: other.vertAlign ?? vertAlign,
    );
  }

  String toCss() {
    final sb = StringBuffer();
    if (bold == true) sb.write('font-weight:700;');
    if (italic == true) sb.write('font-style:italic;');
    final dec = <String>[];
    if (underline == true) dec.add('underline');
    if (strike == true) dec.add('line-through');
    if (dec.isNotEmpty) sb.write('text-decoration:${dec.join(' ')};');
    if (fontSizePt != null) {
      sb.write('font-size:${fontSizePt!.toStringAsFixed(1)}pt;');
    }
    if (color != null) sb.write('color:$color;');
    if (bgColor != null) sb.write('background-color:$bgColor;');
    return sb.toString();
  }
}
