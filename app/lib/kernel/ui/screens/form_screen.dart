// The derived form: new or edit, any model. Saving never waits for the network: the change
// goes into the outbox, shows on screen at once, and syncs when it can.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/recipes.dart';
import '../../concurrency/ids.dart';
import '../../contract/meta.dart';
import '../../media/photos.dart';
import '../../result.dart';
import '../../session/session.dart';
import '../../state/providers.dart';
import '../dynamic/dynamic_button.dart';
import '../dynamic/dynamic_feedback.dart';
import '../dynamic/dynamic_input.dart';
import '../fields/form_controller.dart';
import '../primitives/primitives.dart';

class FormScreen extends ConsumerStatefulWidget {
  const FormScreen({super.key, required this.modelKey, this.id, this.preset = const {}});

  final String modelKey;
  final String? id;

  /// Values fixed by where the form was opened from ("/m/jobpart/new?job=..."). They are
  /// saved but not shown: you add a part TO a job, you do not choose the job again.
  final Map<String, String> preset;

  @override
  ConsumerState<FormScreen> createState() => _FormScreenState();
}

class _FormScreenState extends ConsumerState<FormScreen> {
  FormController? _form;
  bool _saving = false;

  ModelMeta get model => metaOf(widget.modelKey);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rt = ref.read(runtimeProvider);
    final session = ref.read(sessionProvider);
    bool can(String p) => session is SignedIn && session.can(p);
    final initial = widget.id == null ? null : await rt.store.readRecord(model.key, widget.id!);
    final fields = model.formFields(can).where((f) => !widget.preset.containsKey(f.name)).toList();
    if (!mounted) return;
    setState(() => _form = FormController(model, initial: initial, fields: fields));
  }

  @override
  void dispose() {
    _form?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final form = _form!;
    if (!form.validate()) {
      showNote(context, 'Check the fields marked in red.', kind: NoteKind.problem);
      return;
    }
    if (!form.isNew && !form.dirty) {
      context.pop();
      return;
    }
    setState(() => _saving = true);
    final rt = ref.read(runtimeProvider);
    final recordId = widget.id ?? newId();
    final preset = {for (final e in widget.preset.entries) e.key: e.value};
    // Photos first: each one waiting on the phone becomes an upload intent, queued BEFORE the
    // record, and the record tells the server the key the file will have.
    final changes = {...form.changes};
    final photoShown = <String, Object?>{};
    for (final e in form.changes.entries) {
      final photo = LocalPhoto.fromPath(e.value);
      if (photo == null) continue;
      final queued = await Photos.enqueue(rt.outbox, photo);
      if (queued is Err<String>) {
        if (mounted) setState(() => _saving = false);
        if (mounted) showNote(context, failureText(queued.failure), kind: NoteKind.problem);
        return;
      }
      changes[e.key] = photo.serverKey(rt.api.tenant ?? '');
      photoShown[e.key] = photo.path;
    }
    final result = await rt.outbox.enqueue(
      model: model.key,
      recordId: recordId,
      action: form.isNew ? 'create' : 'update',
      // An offline model accepts the phone's own ID, so the record keeps it for life.
      changes: {if (form.isNew && model.offline) 'id': recordId, ...preset, ...changes},
      shown: {
        ...form.shown,
        ...photoShown,
        for (final e in preset.entries)
          if (model.field(e.key)?.type == 'relation') e.key: {'id': e.value, 'display': ''},
      },
      baseVersion: form.isNew ? null : (await rt.store.readRecord(model.key, recordId))?['version'] as int?,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Ok():
        final online = rt.network.value;
        showNote(context, online ? 'Saved.' : 'Saved on this phone, will sync.',
            kind: online ? NoteKind.done : NoteKind.savedOffline);
        if (form.isNew && widget.preset.isEmpty) {
          context.pushReplacement('/m/${model.key}/$recordId');
        } else {
          context.pop();
        }
      case Err(:final failure):
        form.showServerErrors(failure);
        showNote(context, failureText(failure), kind: NoteKind.problem);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = _form;
    final title = widget.id == null ? (model.action('create')?.label ?? 'New ${model.label}') : 'Edit ${model.label}';
    return Scaffold(
      body: Column(children: [
        GarageBar(title: title, leading: BackButton(color: context.recipe.onBar)),
        Expanded(
          child: form == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 120),
                  children: [
                    for (final group in _groups(form.fields).entries) ...[
                      if (group.key.isNotEmpty) ...[
                        Text(group.key.toUpperCase(), style: context.recipe.figure(18, color: context.tokens.mutedForeground)),
                        const SizedBox(height: 12),
                      ],
                      for (final f in group.value) ...[DynamicInput(field: f, form: form), const SizedBox(height: 20)],
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
        ),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: form == null
          ? null
          : DynamicButton(
              label: 'Save', icon: Icons.save_rounded, busy: _saving, busyLabel: 'Saving...', onPressed: _save),
    );
  }

  /// Fields grouped by the contract's `group`, groups in order of their first field.
  Map<String, List<FieldMeta>> _groups(List<FieldMeta> fields) {
    final out = <String, List<FieldMeta>>{};
    for (final f in fields) {
      (out[f.group ?? ''] ??= []).add(f);
    }
    return out;
  }
}
