// Small text helpers shared by every projected widget. Plain functions, no widgets.
import 'package:flutter/material.dart';

/// "just now", "12 min ago", "3 h ago", "yesterday", "4 Oct".
String relativeTime(DateTime? at, {DateTime? now}) {
  if (at == null) return '';
  final n = now ?? DateTime.now();
  final d = n.difference(at.toLocal());
  if (d.isNegative || d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24 && n.day == at.toLocal().day) return '${d.inHours} h ago';
  if (d.inDays < 2) return 'yesterday';
  if (d.inDays < 7) return '${d.inDays} days ago';
  return shortDate(at);
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String shortDate(DateTime at) {
  final l = at.toLocal();
  return '${l.day} ${_months[l.month - 1]}';
}

String dateTime(DateTime at) {
  final l = at.toLocal();
  final hh = l.hour.toString().padLeft(2, '0');
  final mm = l.minute.toString().padLeft(2, '0');
  return '${shortDate(l)} ${l.year}, $hh:$mm';
}

/// "0712345678" -> "0712 345 678", so a number can be read out over the phone.
String formatPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.startsWith('+254') && digits.length == 13) {
    return '+254 ${digits.substring(4, 7)} ${digits.substring(7, 10)} ${digits.substring(10)}';
  }
  if (digits.length == 10) return '${digits.substring(0, 4)} ${digits.substring(4, 7)} ${digits.substring(7)}';
  return raw;
}

/// The contract names icons with Lucide-style words ("wrench", "hand-coins"); the phone
/// maps them to Material icons. An unknown name falls back to a dot, never a crash.
IconData iconFor(String? name) => switch (name) {
      'wrench' => Icons.build_rounded,
      'package' => Icons.inventory_2_rounded,
      'users' => Icons.groups_rounded,
      'mail' => Icons.mail_rounded,
      'plus' => Icons.add_rounded,
      'pencil' => Icons.edit_rounded,
      'search' => Icons.manage_search_rounded,
      'check' => Icons.check_circle_rounded,
      'hand-coins' => Icons.payments_rounded,
      'x' => Icons.cancel_rounded,
      'message-square' => Icons.sms_rounded,
      'user-x' => Icons.person_off_rounded,
      'user-check' => Icons.how_to_reg_rounded,
      'play' => Icons.play_arrow_rounded,
      'gauge' => Icons.speed_rounded,
      _ => Icons.circle,
    };
