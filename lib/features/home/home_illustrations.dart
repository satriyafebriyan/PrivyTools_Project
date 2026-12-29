import 'package:flutter/material.dart';

/// Custom vector illustration of a blue C-clamp compressing an image card,
/// used inside the Home hero banner.
class HeroClampIllustration extends StatelessWidget {
  const HeroClampIllustration({
    super.key,
    this.width = 88,
    this.height = 96,
  });

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _HeroClampPainter(isDark: isDark),
      ),
    );
  }
}

class _HeroClampPainter extends CustomPainter {
  const _HeroClampPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final clampStroke = Paint()
      ..color = isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final clampFill = Paint()
      ..color = isDark ? const Color(0xFF1E3A8A) : const Color(0xFFBFDBFE)
      ..style = PaintingStyle.fill;

    final cardFill = Paint()
      ..color = isDark ? const Color(0xFF131C31) : const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill;

    // Outer C-clamp frame on right side
    final clampPath = Path()
      ..moveTo(w * 0.42, h * 0.17)
      ..lineTo(w * 0.80, h * 0.17)
      ..quadraticBezierTo(w * 0.90, h * 0.17, w * 0.90, h * 0.27)
      ..lineTo(w * 0.90, h * 0.73)
      ..quadraticBezierTo(w * 0.90, h * 0.83, w * 0.80, h * 0.83)
      ..lineTo(w * 0.42, h * 0.83)
      ..lineTo(w * 0.42, h * 0.74)
      ..lineTo(w * 0.76, h * 0.74)
      ..lineTo(w * 0.76, h * 0.26)
      ..lineTo(w * 0.42, h * 0.26)
      ..close();

    canvas.drawPath(clampPath, clampFill);
    canvas.drawPath(clampPath, clampStroke);

    // Top screw bar
    final topScrew = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.30, h * 0.06, w * 0.36, h * 0.08),
      const Radius.circular(4),
    );
    canvas.drawRRect(topScrew, clampFill);
    canvas.drawRRect(topScrew, clampStroke);
    canvas.drawLine(
      Offset(w * 0.48, h * 0.14),
      Offset(w * 0.48, h * 0.29),
      clampStroke,
    );

    // Bottom screw base
    final bottomPad = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.36, h * 0.85, w * 0.24, h * 0.07),
      const Radius.circular(3),
    );
    canvas.drawRRect(bottomPad, clampFill);
    canvas.drawRRect(bottomPad, clampStroke);

    // Inner photo card being compressed
    final photoRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.10, h * 0.30, w * 0.62, h * 0.40),
      const Radius.circular(6),
    );
    canvas.drawRRect(photoRect, cardFill);
    canvas.drawRRect(photoRect, clampStroke);

    // Sun inside photo
    canvas.drawCircle(
      Offset(w * 0.56, h * 0.41),
      w * 0.055,
      Paint()..color = const Color(0xFFF59E0B),
    );

    // Mountain inside photo
    final mountain = Path()
      ..moveTo(w * 0.14, h * 0.66)
      ..lineTo(w * 0.34, h * 0.44)
      ..lineTo(w * 0.48, h * 0.58)
      ..lineTo(w * 0.58, h * 0.50)
      ..lineTo(w * 0.68, h * 0.66)
      ..close();
    canvas.drawPath(
      mountain,
      Paint()
        ..color =
            isDark ? const Color(0xFF3B82F6) : const Color(0xFF60A5FA),
    );
  }

  @override
  bool shouldRepaint(covariant _HeroClampPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Top-left tool icon: blue photo frame with four inward compression arrows.
class CompressToolIcon extends StatelessWidget {
  const CompressToolIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: 56,
      height: 44,
      child: CustomPaint(
        painter: _CompressIconPainter(isDark: isDark),
      ),
    );
  }
}

class _CompressIconPainter extends CustomPainter {
  const _CompressIconPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final blue = isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    final softBlue =
        isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE);

    final stroke = Paint()
      ..color = blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(13, 10, 30, 24),
      const Radius.circular(5),
    );
    canvas.drawRRect(box, Paint()..color = softBlue);
    canvas.drawRRect(box, stroke);

    // Mountain & sun inside box
    canvas.drawCircle(
      const Offset(35, 17),
      2.3,
      Paint()..color = blue,
    );
    final m = Path()
      ..moveTo(16, 31)
      ..lineTo(24, 21)
      ..lineTo(31, 27)
      ..lineTo(36, 23)
      ..lineTo(40, 31)
      ..close();
    canvas.drawPath(m, Paint()..color = blue.withValues(alpha: 0.75));

    // Four inward arrows
    // Top
    canvas.drawLine(const Offset(28, 1), const Offset(28, 8), stroke);
    canvas.drawLine(const Offset(25, 5), const Offset(28, 8), stroke);
    canvas.drawLine(const Offset(31, 5), const Offset(28, 8), stroke);
    // Bottom
    canvas.drawLine(const Offset(28, 43), const Offset(28, 36), stroke);
    canvas.drawLine(const Offset(25, 39), const Offset(28, 36), stroke);
    canvas.drawLine(const Offset(31, 39), const Offset(28, 36), stroke);
    // Left
    canvas.drawLine(const Offset(3, 22), const Offset(11, 22), stroke);
    canvas.drawLine(const Offset(7, 19), const Offset(11, 22), stroke);
    canvas.drawLine(const Offset(7, 25), const Offset(11, 22), stroke);
    // Right
    canvas.drawLine(const Offset(53, 22), const Offset(45, 22), stroke);
    canvas.drawLine(const Offset(49, 19), const Offset(45, 22), stroke);
    canvas.drawLine(const Offset(49, 25), const Offset(45, 22), stroke);
  }

  @override
  bool shouldRepaint(covariant _CompressIconPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Top-right tool icon: image stack -> red PDF badge.
class ImageToPdfToolIcon extends StatelessWidget {
  const ImageToPdfToolIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blue = isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    final softBlue =
        isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE);

    return SizedBox(
      height: 44,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 28,
            decoration: BoxDecoration(
              color: softBlue,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: blue, width: 1.8),
            ),
            child: Icon(Icons.landscape_rounded, size: 18, color: blue),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 16,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const _DocBadgeIcon(
            label: 'PDF',
            accent: Color(0xFFEF4444),
            tint: Color(0xFFFEE2E2),
          ),
        ],
      ),
    );
  }
}

/// Bottom-left tool icon: transparency checkerboard + magic wand.
class BackgroundToolIcon extends StatelessWidget {
  const BackgroundToolIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blue = isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);

    return SizedBox(
      width: 52,
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: 4,
            top: 4,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: CustomPaint(
                size: const Size(30, 30),
                painter: _CheckerboardPainter(isDark: isDark),
              ),
            ),
          ),
          Positioned(
            left: 2,
            bottom: 2,
            child: Icon(
              Icons.auto_fix_high_rounded,
              size: 30,
              color: blue,
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  const _CheckerboardPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const cells = 4;
    final cellSize = size.width / cells;
    final light = Paint()
      ..color = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final dark = Paint()
      ..color = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);

    for (int r = 0; r < cells; r++) {
      for (int c = 0; c < cells; c++) {
        canvas.drawRect(
          Rect.fromLTWH(c * cellSize, r * cellSize, cellSize, cellSize),
          (r + c).isEven ? light : dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckerboardPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Bottom-right tool icon: blue DOCX badge -> red PDF badge.
class WordToPdfToolIcon extends StatelessWidget {
  const WordToPdfToolIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blue = isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    final softBlue =
        isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE);

    return SizedBox(
      height: 44,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _DocBadgeIcon(
            label: 'DOCX',
            accent: blue,
            tint: softBlue,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 16,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const _DocBadgeIcon(
            label: 'PDF',
            accent: Color(0xFFEF4444),
            tint: Color(0xFFFEE2E2),
          ),
        ],
      ),
    );
  }
}

class _DocBadgeIcon extends StatelessWidget {
  const _DocBadgeIcon({
    required this.label,
    required this.accent,
    required this.tint,
  });

  final String label;
  final Color accent;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? accent.withValues(alpha: 0.16) : tint;

    return Container(
      width: 32,
      height: 38,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: accent, width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Container(
              height: 2,
              color: accent.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 2.5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Container(
              height: 2,
              color: accent.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 3),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: accent,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(4),
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 7.2,
                height: 1.1,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
