// The four textures of Boda Fix, painted from tokens. Each one MEANS something:
//
//   CheckerPlate  - steel floor plate: the app bars, the "garage" around the content
//   TreadBand     - tyre tread: the edge where the bar meets the work
//   HazardTape    - yellow and black stripes: ONLY when there is no network
//   Perforation   - punched holes: a job card torn from a duplicate book
//
// They are CustomPainters, so they cost no image files and scale to any screen.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/recipes.dart';

/// Steel checker plate: short raised bars that alternate direction, with a highlight and
/// a shadow edge, over a solid base colour.
class CheckerPlate extends StatelessWidget {
  const CheckerPlate({super.key, required this.child, this.color});

  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return CustomPaint(
      painter: _CheckerPainter(
        base: color ?? (context.recipe.dark ? t.primaryDeep : t.primary),
        size: t.textureCheckerSize,
        light: t.textureCheckerLight,
        dark: t.textureCheckerDark,
      ),
      child: child,
    );
  }
}

class _CheckerPainter extends CustomPainter {
  _CheckerPainter({required this.base, required this.size, required this.light, required this.dark});

  final Color base;
  final double size;
  final double light;
  final double dark;

  @override
  void paint(Canvas canvas, Size area) {
    canvas.drawRect(Offset.zero & area, Paint()..color = base);
    final hi = Paint()
      ..color = Colors.white.withValues(alpha: light)
      ..strokeWidth = size * 0.2
      ..strokeCap = StrokeCap.round;
    final lo = Paint()
      ..color = Colors.black.withValues(alpha: dark)
      ..strokeWidth = size * 0.2
      ..strokeCap = StrokeCap.round;
    final shift = size * 0.09;
    for (var y = 0.0, row = 0; y < area.height + size; y += size, row++) {
      for (var x = 0.0, col = 0; x < area.width + size; x += size, col++) {
        final a = (row + col).isEven
            ? (Offset(x + size * .25, y + size * .75), Offset(x + size * .75, y + size * .25))
            : (Offset(x + size * .25, y + size * .25), Offset(x + size * .75, y + size * .75));
        canvas.drawLine(a.$1.translate(shift, shift), a.$2.translate(shift, shift), lo);
        canvas.drawLine(a.$1, a.$2, hi);
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerPainter old) =>
      old.base != base || old.size != size || old.light != light || old.dark != dark;
}

/// A band of tyre tread: dark teeth on plate yellow.
class TreadBand extends StatelessWidget {
  const TreadBand({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ExcludeSemantics(
      child: SizedBox(
        height: t.textureTreadHeight,
        width: double.infinity,
        child: CustomPaint(painter: _TreadPainter(band: t.plate, teeth: t.plateInk)),
      ),
    );
  }
}

class _TreadPainter extends CustomPainter {
  _TreadPainter({required this.band, required this.teeth});

  final Color band;
  final Color teeth;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = band);
    final step = size.height;
    final paint = Paint()..color = teeth;
    for (var x = -step; x < size.width + step; x += step) {
      final path = Path()
        ..moveTo(x, 0)
        ..lineTo(x + step, 0)
        ..lineTo(x + step / 2, size.height * 0.62)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_TreadPainter old) => old.band != band || old.teeth != teeth;
}

/// Hazard tape. Reserved for one meaning: "no network, your work is safe on this phone".
class HazardTape extends StatelessWidget {
  const HazardTape({super.key, this.height = 8});

  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _HazardPainter(a: t.plate, b: t.plateInk, stripe: t.textureHazardStripe)),
      ),
    );
  }
}

class _HazardPainter extends CustomPainter {
  _HazardPainter({required this.a, required this.b, required this.stripe});

  final Color a;
  final Color b;
  final double stripe;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = a);
    final paint = Paint()..color = b;
    final reach = size.height;
    for (var x = -reach; x < size.width + reach; x += stripe * 2) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + stripe, size.height)
        ..lineTo(x + stripe + reach, 0)
        ..lineTo(x + reach, 0)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_HazardPainter old) => old.a != a || old.b != b || old.stripe != stripe;
}

/// The punched holes down the left edge of a job card. The holes show the colour BEHIND
/// the card, so the card really looks torn out of a book.
class Perforation extends StatelessWidget {
  const Perforation({super.key, required this.hole});

  final Color hole;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: 8,
        child: CustomPaint(painter: _PerforationPainter(hole: hole, gap: context.tokens.texturePerforationGap)),
      ),
    );
  }
}

class _PerforationPainter extends CustomPainter {
  _PerforationPainter({required this.hole, required this.gap});

  final Color hole;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = hole;
    final r = math.min(size.width / 2, 2.8);
    for (var y = gap / 2 + 4; y < size.height - 4; y += gap) {
      canvas.drawCircle(Offset(size.width / 2, y), r, paint);
    }
  }

  @override
  bool shouldRepaint(_PerforationPainter old) => old.hole != hole || old.gap != gap;
}
