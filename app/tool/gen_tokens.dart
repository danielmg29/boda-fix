// Turns design/tokens/tokens.json (exported from Figma) into lib/theme/tokens.g.dart.
//
//   dart run tool/gen_tokens.dart
//
// Colours are stored as OKLCH in the JSON, exactly as on the web (Book 1). Flutter needs
// sRGB, so this script converts them: OKLCH -> OKLab -> linear sRGB -> gamma-encoded sRGB.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

void main() {
  final file = File('../design/tokens/tokens.json');
  final tokens = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final color = tokens['color'] as Map<String, dynamic>;
  final light = (color['light'] as Map<String, dynamic>).cast<String, String>();
  final dark = (color['dark'] as Map<String, dynamic>).cast<String, String>();
  final names = light.keys.toList()..sort();
  final missing = names.where((n) => !dark.containsKey(n)).toList();
  if (missing.isNotEmpty) {
    stderr.writeln('dark mode is missing: ${missing.join(', ')}');
    exit(1);
  }
  final radius = (tokens['radius'] as Map<String, dynamic>).cast<String, num>();
  final density = (tokens['density'] as Map<String, dynamic>)
      .map((k, v) => MapEntry(k, (v as Map<String, dynamic>).cast<String, num>()));
  final texture = (tokens['texture'] as Map<String, dynamic>).cast<String, num>();
  final font = (tokens['font'] as Map<String, dynamic>).cast<String, String>();

  // Every number token becomes a double field: radius-sm -> radiusSm, density compact pad -> densityCompactPad.
  final numbers = <String, num>{
    for (final e in radius.entries) camel('radius-${e.key}'): e.value,
    for (final d in density.entries)
      for (final e in d.value.entries) camel('density-${d.key}-${e.key}'): e.value,
    for (final e in texture.entries) camel('texture-${e.key}'): e.value,
  };

  final out = StringBuffer()
    ..writeln('// AUTO-GENERATED from design/tokens/tokens.json by tool/gen_tokens.dart - do not edit.')
    ..writeln('// ignore_for_file: type=lint')
    ..writeln("import 'dart:ui' show Color, lerpDouble;")
    ..writeln()
    ..writeln('class AcFonts {')
    ..writeln('  AcFonts._();');
  for (final e in font.entries) {
    out.writeln("  static const ${camel(e.key)} = '${e.value}';");
  }
  out
    ..writeln('}')
    ..writeln()
    ..writeln('class AcTokens {')
    ..writeln('  const AcTokens({');
  for (final n in names) {
    out.writeln('    required this.${camel(n)},');
  }
  for (final n in numbers.keys) {
    out.writeln('    required this.$n,');
  }
  out.writeln('  });');
  for (final n in names) {
    out.writeln('  final Color ${camel(n)};');
  }
  for (final n in numbers.keys) {
    out.writeln('  final double $n;');
  }
  out
    ..writeln()
    ..writeln('  static const light = ${instance(light, names, numbers)};')
    ..writeln()
    ..writeln('  static const dark = ${instance(dark, names, numbers)};')
    ..writeln()
    ..writeln('  static AcTokens lerp(AcTokens a, AcTokens b, double t) => AcTokens(');
  for (final n in names) {
    out.writeln('        ${camel(n)}: Color.lerp(a.${camel(n)}, b.${camel(n)}, t)!,');
  }
  for (final n in numbers.keys) {
    out.writeln('        $n: lerpDouble(a.$n, b.$n, t)!,');
  }
  out
    ..writeln('      );')
    ..writeln('}');
  File('lib/theme/tokens.g.dart').writeAsStringSync(out.toString());
  stdout.writeln('wrote lib/theme/tokens.g.dart (${names.length} colours, ${numbers.length} numbers)');
}

String instance(Map<String, String> colors, List<String> names, Map<String, num> numbers) {
  final parts = <String>[
    for (final n in names) '${camel(n)}: Color(0x${argbHex(colors[n]!)})',
    for (final e in numbers.entries) '${e.key}: ${e.value.toDouble()}',
  ];
  return 'AcTokens(\n    ${parts.join(',\n    ')},\n  )';
}

/// `oklch(L C H)` -> opaque ARGB hex, for example FF1E3F8C.
String argbHex(String css) {
  final m = RegExp(r'oklch\(\s*([\d.]+)\s+([\d.]+)\s+([\d.]+)').firstMatch(css);
  if (m == null) throw FormatException('not an oklch() colour: $css');
  final l = double.parse(m[1]!), c = double.parse(m[2]!), h = double.parse(m[3]!) * math.pi / 180;
  final a = c * math.cos(h), b = c * math.sin(h);
  final lm = math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3);
  final mm = math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3);
  final sm = math.pow(l - 0.0894841775 * a - 1.2914855480 * b, 3);
  final r = 4.0767416621 * lm - 3.3077115913 * mm + 0.2309699292 * sm;
  final g = -1.2684380046 * lm + 2.6097574011 * mm - 0.3413193965 * sm;
  final bl = -0.0041960863 * lm - 0.7034186147 * mm + 1.7076147010 * sm;
  int channel(num v) {
    final x = v <= 0.0031308 ? 12.92 * v : 1.055 * math.pow(v, 1 / 2.4) - 0.055;
    return (x.clamp(0, 1) * 255).round();
  }
  return [255, channel(r), channel(g), channel(bl)]
      .map((v) => v.toRadixString(16).padLeft(2, '0'))
      .join()
      .toUpperCase();
}

String camel(String s) {
  final parts = s.split(RegExp(r'[-_/ ]'));
  return parts.first + parts.skip(1).map((p) => p.isEmpty ? '' : p[0].toUpperCase() + p.substring(1)).join();
}
