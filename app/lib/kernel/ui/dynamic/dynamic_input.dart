// Every input in the app, one file: how each kind of field is TYPED.
//
// Every input reads and writes through the FormController, shows the field's help text,
// and shows errors in words under the field (never colour alone).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../theme/recipes.dart';
import '../../contract/meta.dart';
import '../../contract/records.dart';
import '../../media/photos.dart';
import '../../state/providers.dart';
import '../../sync/query.dart';
import '../format.dart';
import '../fields/form_controller.dart';
import 'dynamic_button.dart';
import 'dynamic_value.dart';

typedef FieldInputBuilder = Widget Function(FieldMeta field, FormController form);

// 2. VARIANTS  one line for each widget word in the contract
final Map<String, FieldInputBuilder> _variants = {
  'plate': (f, form) => _TextInput(f, form, plate: true),
  'text': (f, form) => _TextInput(f, form),
  'email': (f, form) => _TextInput(f, form, keyboard: TextInputType.emailAddress),
  'phone': (f, form) => _TextInput(f, form, keyboard: TextInputType.phone),
  'textarea': (f, form) => _TextInput(f, form, lines: 3),
  'currency': (f, form) => _TextInput(f, form, keyboard: const TextInputType.numberWithOptions(decimal: true), money: true),
  'quantity': (f, form) => _TextInput(f, form, keyboard: TextInputType.number, digits: true),
  'number': (f, form) => _TextInput(f, form, keyboard: TextInputType.number, digits: true),
  'select': _ChoiceInput.new,
  'status': _ChoiceInput.new,
  'relation': _RelationInput.new,
  'image': _ImageInput.new,
  'relative-time': _DateTimeInput.new,
  'datetime': _DateTimeInput.new,
  'status-boolean': _SwitchInput.new,
};

class DynamicInput extends StatelessWidget {
  const DynamicInput({super.key, required this.field, required this.form});

  final FieldMeta field;
  final FormController form;

  static void register(String widget, FieldInputBuilder builder) => _variants[widget] = builder;

  @override
  Widget build(BuildContext context) =>
      _variants[field.widget]?.call(field, form) ?? _TextInput(field, form);
}

// 3. STATES  what is happening to the field now. Focused and pressed are not in the list:
// Flutter knows them already, and the theme draws them.
enum InputState { idle, error }

/// 1. SKELETON  label above, help or errors below: the same frame for every variant.
class FieldFrame extends StatelessWidget {
  const FieldFrame({super.key, required this.field, required this.errors, required this.child, this.showLabel = true});

  final FieldMeta field;
  final List<String> errors;
  final Widget child;
  final bool showLabel;

  InputState get state => errors.isEmpty ? InputState.idle : InputState.error;

  @override
  Widget build(BuildContext context) {
    final r = context.recipe;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (showLabel) ...[
        Text.rich(TextSpan(text: field.label, children: [
          if (field.required) TextSpan(text: '  required', style: r.label.copyWith(fontWeight: FontWeight.w500)),
        ]), style: r.body(size: 14, weight: FontWeight.w700)),
        const SizedBox(height: 8),
      ],
      child,
      if (state == InputState.error)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Semantics(
            liveRegion: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.error_rounded, size: 16, color: context.tokens.danger),
              const SizedBox(width: 6),
              Expanded(child: Text(errors.join(' '), style: r.body(size: 13, weight: FontWeight.w600, color: context.tokens.danger))),
            ]),
          ),
        )
      else if (field.help != null)
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(field.help!, style: r.meta)),
    ]);
  }
}

// ---------------------------------------------------------------------------------- text

class _TextInput extends StatefulWidget {
  const _TextInput(this.field, this.form,
      {this.keyboard, this.lines = 1, this.plate = false, this.money = false, this.digits = false});

  final FieldMeta field;
  final FormController form;
  final TextInputType? keyboard;
  final int lines;
  final bool plate;
  final bool money;
  final bool digits;

  @override
  State<_TextInput> createState() => _TextInputState();
}

class _TextInputState extends State<_TextInput> {
  late final _text = TextEditingController(text: '${widget.form.value(widget.field.name) ?? ''}');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.field;
    final r = context.recipe;
    return ListenableBuilder(
      listenable: widget.form,
      builder: (context, _) {
        final errors = widget.form.errorsFor(f.name);
        return FieldFrame(
          field: f,
          errors: errors,
          child: TextField(
            controller: _text,
            keyboardType: widget.keyboard,
            minLines: widget.lines,
            maxLines: widget.lines == 1 ? 1 : 6,
            maxLength: widget.plate ? null : f.maxLength,
            textCapitalization: widget.plate ? TextCapitalization.characters : TextCapitalization.sentences,
            inputFormatters: [
              if (widget.plate) const PlateFormatter(),
              if (widget.digits) FilteringTextInputFormatter.digitsOnly,
              if (widget.money) FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            style: widget.plate
                ? r.figure(26, color: context.tokens.plateInk).copyWith(letterSpacing: 2)
                : widget.money || widget.digits
                    ? r.figure(20)
                    : r.body(size: 16),
            decoration: InputDecoration(
              hintText: widget.plate ? 'KMFA 123B' : null,
              prefixText: widget.money ? '${f.currency ?? 'KES'}  ' : null,
              prefixStyle: r.body(size: 14, weight: FontWeight.w700, color: context.tokens.mutedForeground),
              suffixText: f.unit,
              filled: true,
              fillColor: widget.plate ? context.tokens.plate : null,
              errorText: errors.isEmpty ? null : '', // the frame shows the words
              errorStyle: const TextStyle(height: 0, fontSize: 0),
              counterText: '',
            ),
            onChanged: (v) => widget.form.set(f.name, v),
          ),
        );
      },
    );
  }
}

/// Types "kmfa123b" as "KMFA 123B": upper case, one space after the four letters.
class PlateFormatter extends TextInputFormatter {
  const PlateFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var raw = newValue.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (raw.length > 8) raw = raw.substring(0, 8);
    final text = raw.length > 4 ? '${raw.substring(0, 4)} ${raw.substring(4)}' : raw;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

// ---------------------------------------------------------------------------------- choices

class _ChoiceInput extends StatelessWidget {
  const _ChoiceInput(this.field, this.form);

  final FieldMeta field;
  final FormController form;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: form,
        builder: (context, _) {
          final current = '${form.value(field.name) ?? ''}';
          return FieldFrame(
            field: field,
            errors: form.errorsFor(field.name),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in field.choices)
                ChoiceChip(
                  label: Text(c.label),
                  avatar: c.tone == Tone.neutral || c.value == current
                      ? null
                      : Icon(Icons.circle, size: 10, color: context.recipe.tone(c.tone)),
                  selected: c.value == current,
                  onSelected: (_) => form.set(field.name, c.value),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
            ]),
          );
        },
      );
}

class _SwitchInput extends StatelessWidget {
  const _SwitchInput(this.field, this.form);

  final FieldMeta field;
  final FormController form;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: form,
        builder: (context, _) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(field.label, style: context.recipe.body(weight: FontWeight.w700)),
          value: form.value(field.name) == true,
          onChanged: (v) => form.set(field.name, v),
        ),
      );
}

// ---------------------------------------------------------------------------------- time

class _DateTimeInput extends StatelessWidget {
  const _DateTimeInput(this.field, this.form);

  final FieldMeta field;
  final FormController form;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final current = DateTime.tryParse('${form.value(field.name) ?? ''}')?.toLocal() ?? now;
    final day = await showDatePicker(
        context: context, initialDate: current, firstDate: now.subtract(const Duration(days: 365)), lastDate: now);
    if (day == null || !context.mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(current));
    if (time == null) return;
    form.set(field.name, DateTime(day.year, day.month, day.day, time.hour, time.minute).toUtc().toIso8601String());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: form,
        builder: (context, _) {
          final at = DateTime.tryParse('${form.value(field.name) ?? ''}');
          return FieldFrame(
            field: field,
            errors: form.errorsFor(field.name),
            child: OutlinedButton.icon(
              onPressed: () => _pick(context),
              icon: const Icon(Icons.schedule_rounded),
              label: Text(at == null ? 'Now' : dateTime(at)),
            ),
          );
        },
      );
}

// ---------------------------------------------------------------------------------- relation

/// Pick a related record (a mechanic for a job, a part for a part used). The choices come
/// from the LOCAL store, so picking works offline with whatever the phone last saw.
class _RelationInput extends ConsumerWidget {
  const _RelationInput(this.field, this.form);

  final FieldMeta field;
  final FormController form;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListenableBuilder(
        listenable: form,
        builder: (context, _) {
          final current = RelationRef.maybe(form.value(field.name));
          return FieldFrame(
            field: field,
            errors: form.errorsFor(field.name),
            child: Material(
              color: context.tokens.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.tokens.radiusBase),
                side: BorderSide(color: context.tokens.input, width: 1.5),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(context.tokens.radiusBase),
                onTap: () async {
                  final picked = await pickRelation(context, field);
                  if (picked != null) form.set(field.name, {'id': picked.id, 'display': picked.display});
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    if (current != null) Initials(current.display, size: 30) else Icon(Icons.person_search_rounded, color: context.tokens.mutedForeground),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(current?.display ?? 'Choose ${field.label.toLowerCase()}',
                            style: context.recipe.body(size: 16, weight: current == null ? FontWeight.w400 : FontWeight.w700,
                                color: current == null ? context.tokens.mutedForeground : null))),
                    Icon(Icons.unfold_more_rounded, color: context.tokens.mutedForeground),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}

/// A bottom sheet listing the records a relation may point at.
Future<RelationRef?> pickRelation(BuildContext context, FieldMeta field) {
  final model = metaOf(field.relationModel!);
  final query = canonicalQuery(field.relationFilter.map((k, v) => MapEntry(k, '$v')));
  return showModalBottomSheet<RelationRef>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .6,
      maxChildSize: .92,
      builder: (context, scroll) => Consumer(builder: (context, ref, _) {
        final list = ref.watch(recordListProvider((model: model.key, query: query)));
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('CHOOSE ${field.label.toUpperCase()}', style: context.recipe.figure(22)),
            ),
          ),
          Expanded(
            child: list.ids.isEmpty
                ? Center(
                    child: list.status == ListStatus.loading
                        ? const CircularProgressIndicator()
                        : Text('Nothing to choose yet.', style: context.recipe.meta))
                : ListView.builder(
                    controller: scroll,
                    itemCount: list.ids.length,
                    itemBuilder: (context, i) => Consumer(builder: (context, ref, _) {
                      final row = ref.watch(recordProvider((model: model.key, id: list.ids[i]))).value;
                      if (row == null) return const SizedBox(height: 56);
                      final name = '${row[model.displayField] ?? ''}';
                      final secondField = model.listFields.skip(1).map(model.field).nonNulls.firstOrNull;
                      return ListTile(
                        minTileHeight: 60,
                        leading: Initials(name, size: 36),
                        title: Text(name, style: context.recipe.body(size: 16, weight: FontWeight.w700)),
                        subtitle: secondField == null ? null : Text(DynamicValue.text(secondField, row[secondField.name]), style: context.recipe.meta),
                        onTap: () => Navigator.pop(context, RelationRef(list.ids[i], name)),
                      );
                    }),
                  ),
          ),
        ]);
      }),
    ),
  );
}

// ---------------------------------------------------------------------------------- image

/// Take a photo of the bike. The photo is kept on the phone and goes through the outbox,
/// so it waits for the network like every other change (Chapter 22).
class _ImageInput extends ConsumerStatefulWidget {
  const _ImageInput(this.field, this.form);

  final FieldMeta field;
  final FormController form;

  @override
  ConsumerState<_ImageInput> createState() => _ImageInputState();
}

class _ImageInputState extends ConsumerState<_ImageInput> {
  bool _busy = false;
  String? _problem;

  Future<void> _take(ImageSource source) async {
    final shot = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 78);
    if (shot == null) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final bytes = await shot.readAsBytes();
    if (bytes.length > Contract.current.maxUploadBytes) {
      setState(() {
        _busy = false;
        _problem = 'That photo is too large.';
      });
      return;
    }
    // Kept on the phone now; uploaded by the outbox when the record is saved (and online).
    final photo = await Photos.keep(bytes);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (photo == null) _problem = 'That file is not a photo. Use a JPEG, PNG or WebP picture.';
    });
    if (photo != null) widget.form.set(widget.field.name, photo.path);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.form,
        builder: (context, _) {
          final key = widget.form.value(widget.field.name);
          return FieldFrame(
            field: widget.field,
            errors: [...widget.form.errorsFor(widget.field.name), ?_problem],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (key != null && '$key'.isNotEmpty) ...[
                DynamicValue(field: widget.field, value: key, large: true),
                const SizedBox(height: 10),
              ],
              Wrap(spacing: 10, runSpacing: 10, children: [
                DynamicButton(
                  label: key == null ? 'Take photo' : 'Retake',
                  variant: ButtonVariant.outline,
                  icon: Icons.photo_camera_rounded,
                  busy: _busy,
                  onPressed: () => _take(ImageSource.camera),
                ),
                DynamicButton(
                  label: 'From gallery',
                  variant: ButtonVariant.quiet,
                  icon: Icons.photo_library_rounded,
                  onPressed: _busy ? null : () => _take(ImageSource.gallery),
                ),
              ]),
            ]),
          );
        },
      );
}

/// Used by forms to show a read-only value in the form's style (job number, totals).
class ReadOnlyField extends StatelessWidget {
  const ReadOnlyField({super.key, required this.field, required this.value});

  final FieldMeta field;
  final Object? value;

  @override
  Widget build(BuildContext context) => FieldFrame(
        field: field,
        errors: const [],
        child: DynamicValue(field: field, value: value),
      );
}
