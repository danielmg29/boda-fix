// Small pieces with one look each: a number plate, money, the bar at the top. They have no
// variants and no states, so they are not dynamic components. They know nothing about garages.
import 'package:flutter/material.dart';

import '../../../theme/recipes.dart';
import '../textures.dart';

/// A Kenyan number plate: yellow, black, double border, "KE" down the side.
/// The plate is how a mechanic recognises a job, so it is the headline of every card.
class NumberPlate extends StatelessWidget {
  const NumberPlate(this.text, {super.key, this.size = 21});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.plateInk;
    return Semantics(
      label: 'Number plate ${text.split('').join(' ')}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.all(size * 0.09),
        decoration: BoxDecoration(
          color: t.plate,
          border: Border.all(color: ink, width: 2),
          borderRadius: BorderRadius.circular(size * 0.25),
        ),
        child: Container(
          padding: EdgeInsets.fromLTRB(size * 0.22, size * 0.2, size * 0.34, size * 0.14),
          decoration: BoxDecoration(
            border: Border.all(color: ink, width: 1),
            borderRadius: BorderRadius.circular(size * 0.16),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            RotatedBox(
              quarterTurns: 3,
              child: Text('KE', style: context.recipe.body(size: size * 0.36, weight: FontWeight.w700, color: ink)),
            ),
            SizedBox(width: size * 0.25),
            Text(text, style: context.recipe.figure(size, color: ink).copyWith(letterSpacing: size * 0.07)),
          ]),
        ),
      ),
    );
  }
}

/// Money in the plate face, so shillings read like a receipt: "KES 1,050".
class Money extends StatelessWidget {
  const Money(this.amount, {super.key, this.currency = 'KES', this.size = 17, this.showCurrency = true});

  final String? amount;
  final String currency;
  final double size;
  final bool showCurrency;

  @override
  Widget build(BuildContext context) {
    final text = formatMoney(amount);
    return Semantics(
      label: '$text $currency',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic, children: [
        if (showCurrency) Text('$currency ', style: context.recipe.body(size: size * .62, weight: FontWeight.w600)),
        Text(text, style: context.recipe.figure(size)),
      ]),
    );
  }
}

/// "1050.00" -> "1,050". Money is a string from the server and never becomes a double.
String formatMoney(String? raw) {
  if (raw == null || raw.isEmpty) return '0';
  final parts = raw.split('.');
  final whole = parts.first.replaceAll(RegExp(r'[^0-9-]'), '');
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0 && whole[i - 1] != '-') buf.write(',');
    buf.write(whole[i]);
  }
  final cents = parts.length > 1 ? parts[1].padRight(2, '0').substring(0, 2) : '00';
  return cents == '00' ? buf.toString() : '$buf.$cents';
}

/// The bar at the top of every screen: checker plate, a small subtitle, a stencil title,
/// and the tyre tread underneath.
class GarageBar extends StatelessWidget {
  const GarageBar({super.key, required this.title, this.subtitle, this.leading, this.trailing, this.bottom});

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final fg = context.recipe.onBar;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      CheckerPlate(
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (leading != null) ...[leading!, const SizedBox(width: 8)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (subtitle != null)
                    Text(subtitle!, style: context.recipe.body(size: 14, weight: FontWeight.w500, color: fg.withValues(alpha: .86))),
                  const SizedBox(height: 4),
                  Semantics(header: true, child: Text(title.toUpperCase(), style: context.recipe.title)),
                ]),
              ),
              ?trailing,
            ]),
          ),
        ),
      ),
      const TreadBand(),
      ?bottom,
    ]);
  }
}
