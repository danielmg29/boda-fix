// Tier 0 and 1: the small parts every projected screen is built from. None of them knows
// what a job, a part or a garage is. They take text, tones and children.
import 'dart:math' as math;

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

/// A rubber stamp for a status. Always a word, never colour alone.
class StatusStamp extends StatelessWidget {
  const StatusStamp({super.key, required this.label, required this.tone, this.size = 13});

  final String label;
  final Tone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = context.recipe.tone(tone);
    return Semantics(
      label: 'Status: $label',
      excludeSemantics: true,
      child: Transform.rotate(
        angle: -4 * math.pi / 180,
        child: Container(
          padding: EdgeInsets.fromLTRB(size * .6, size * .45, size * .6, size * .35),
          decoration: BoxDecoration(
            border: Border.all(color: color, width: 2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(label.toUpperCase(),
              style: context.recipe.figure(size, color: color).copyWith(letterSpacing: size * 0.1)),
        ),
      ),
    );
  }
}

/// A job card torn from a duplicate book: perforated left edge, square-ish left corners,
/// round right corners. `urgent` adds a brake-red bar inside the edge.
class TicketCard extends StatelessWidget {
  const TicketCard({super.key, required this.child, this.urgent = false, this.onTap, this.padding});

  final Widget child;
  final bool urgent;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final shape = BorderRadius.only(
      topLeft: Radius.circular(t.radiusTicketNotch),
      bottomLeft: Radius.circular(t.radiusTicketNotch),
      topRight: Radius.circular(t.radiusLg),
      bottomRight: Radius.circular(t.radiusLg),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(color: t.border, offset: const Offset(0, 1.5)),
          BoxShadow(color: Colors.black.withValues(alpha: context.recipe.dark ? .35 : .12),
              blurRadius: 16, offset: const Offset(0, 8), spreadRadius: -10),
        ],
      ),
      child: Material(
        color: t.card,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(width: 6),
              Perforation(hole: t.background),
              if (urgent) Container(width: 4, color: t.danger) else const SizedBox(width: 4),
              Expanded(child: Padding(padding: padding ?? const EdgeInsets.fromLTRB(12, 14, 16, 14), child: child)),
            ]),
          ),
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

/// The yellow button with a hard ink shadow: one per screen, for the main action.
class PlateButton extends StatelessWidget {
  const PlateButton({super.key, required this.label, required this.onPressed, this.icon});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: t.plate,
            border: Border.all(color: t.plateInk, width: 2),
            borderRadius: BorderRadius.circular(t.radiusLg),
            boxShadow: [BoxShadow(color: t.plateInk, offset: const Offset(4, 4))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Icon(icon, color: t.plateInk, size: 20), const SizedBox(width: 8)],
            Text(label, style: context.recipe.body(size: 16, weight: FontWeight.w700, color: t.plateInk)),
          ]),
        ),
      ),
    );
  }
}

/// Shown under the bar while the phone has no network. Hazard tape means exactly this.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.pending, this.onDetails});

  final int pending;
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final saved = pending == 0
        ? 'No network. You can keep working.'
        : 'No network. $pending ${pending == 1 ? 'change' : 'changes'} saved on this phone.';
    return Semantics(
      liveRegion: true,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const HazardTape(),
        Container(
          width: double.infinity,
          color: t.plateInk,
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Row(children: [
            Expanded(child: Text(saved, style: context.recipe.body(size: 13.5, weight: FontWeight.w600, color: Colors.white))),
            if (onDetails != null)
              TextButton(onPressed: onDetails, child: Text('Details', style: context.recipe.body(size: 13.5, weight: FontWeight.w700, color: t.plate))),
          ]),
        ),
      ]),
    );
  }
}

/// The small "saved on this phone" note on a record that has not reached the server yet.
class PendingNote extends StatelessWidget {
  const PendingNote({super.key, this.text = 'Saved on this phone, will sync'});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = context.recipe.dark ? t.accent : t.primary;
    return Semantics(
      label: 'Waiting to sync',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 2, color: color)),
        const SizedBox(width: 6),
        Text(text, style: context.recipe.body(size: 12.5, weight: FontWeight.w600, color: color)),
      ]),
    );
  }
}
