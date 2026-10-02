// The recipe gallery: every primitive in every tone, on one screen. It is how a designer
// and a developer check the theme together, before any real data exists (Chapter 5).
import 'package:flutter/material.dart';

import '../kernel/ui/primitives/primitives.dart';
import '../theme/recipes.dart';

class GalleryScreen extends StatelessWidget {
  const GalleryScreen({super.key, this.offline = false});

  final bool offline;

  @override
  Widget build(BuildContext context) {
    final r = context.recipe;
    final t = context.tokens;
    Widget ticket(String plate, String stamp, Tone tone, String fault, String meta,
            {bool urgent = false, bool pending = false}) =>
        TicketCard(
          urgent: urgent,
          onTap: () {},
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              NumberPlate(plate),
              StatusStamp(label: stamp, tone: tone),
            ]),
            const SizedBox(height: 10),
            Text(fault, style: r.body(size: 17, weight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(meta, style: r.meta),
            if (pending) ...[const SizedBox(height: 8), const PendingNote()],
          ]),
        );

    return Scaffold(
      body: Column(children: [
        GarageBar(
          subtitle: 'Otieno Motors, Kariobangi',
          title: 'Job board',
          bottom: offline ? const OfflineBanner(pending: 2) : null,
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 120), children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(label: const Text('Open 7'), selected: true, onSelected: (_) {}),
              ChoiceChip(label: const Text('Waiting parts 2'), selected: false, onSelected: (_) {}),
              ChoiceChip(label: const Text('Ready 3'), selected: false, onSelected: (_) {}),
            ]),
            const SizedBox(height: 14),
            ticket('KMFB 482L', 'Diagnosing', Tone.info, 'Front brake not holding',
                'Juma Kiprono, came in 12 min ago', urgent: true),
            const SizedBox(height: 12),
            ticket('KMDK 117C', 'Waiting parts', Tone.warning, 'Chain slipping, sprocket worn',
                'Achieng Were, waiting 1 h 05 min'),
            const SizedBox(height: 12),
            ticket('KMGA 905Q', 'Fixing', Tone.primary, "Won't start in the morning",
                'Brian Mutua, came in 40 min ago', pending: true),
            const SizedBox(height: 12),
            ticket('KMEZ 230A', 'Ready', Tone.success, 'Rear tyre puncture', 'Peter Njoroge, KES 350 to pay'),
            const SizedBox(height: 24),
            Text('Every tone', style: r.label),
            const SizedBox(height: 10),
            Wrap(spacing: 14, runSpacing: 14, children: [
              for (final tone in Tone.values) StatusStamp(label: tone.name, tone: tone),
            ]),
            const SizedBox(height: 24),
            const Row(children: [
              NumberPlate('KMFB 482L', size: 30),
              SizedBox(width: 16),
              Money('1050.00', size: 30),
            ]),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () {}, child: const Text('Add part'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: () {}, child: const Text('Mark fixed'))),
            ]),
            const SizedBox(height: 16),
            const TextField(decoration: InputDecoration(labelText: 'Number plate', helperText: 'As written on the bike, for example KMFB 482L.')),
            const SizedBox(height: 8),
            Text('Tokens: ${r.dark ? 'dark' : 'light'} mode, card ${t.card}', style: r.meta),
          ]),
        ),
      ]),
      floatingActionButton: PlateButton(label: 'New job', icon: Icons.add, onPressed: () {}),
    );
  }
}
