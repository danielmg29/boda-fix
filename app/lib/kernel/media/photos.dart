// Photos are part of the outbox, like every other change.
//
// When the mechanic takes a photo of a cracked brake disc in a workshop with no signal:
//   1. the photo is COPIED into the app's own folder (the camera's file may be cleaned up);
//   2. the form saves the record at once. On the phone the field holds the local file path;
//      for the server it holds the key the file WILL have: "uploads/<garage>/<key>.jpg";
//   3. an "upload" intent goes into the outbox BEFORE the record's own intent, so the sync
//      loop normally sends the photo first. The key is chosen by the phone, so a retried
//      upload overwrites the same file instead of making a second one.
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../concurrency/ids.dart';
import '../result.dart';
import '../sync/outbox.dart';

class LocalPhoto {
  const LocalPhoto(this.key, this.path, this.ext);
  final String key; // a UUIDv7 chosen on the phone
  final String path; // absolute path inside the app's folder
  final String ext; // jpg | png | webp, read from the bytes like the server does

  /// What the record holds on the server once the upload has landed.
  String serverKey(String tenant) => 'uploads/$tenant/$key.$ext';

  /// "/data/user/0/.../photos/0199....jpg" -> a LocalPhoto, or null for any other value.
  static LocalPhoto? fromPath(Object? value) {
    if (value is! String || !value.startsWith('/')) return null;
    final name = value.split('/').last;
    final dot = name.lastIndexOf('.');
    if (dot < 0) return null;
    return LocalPhoto(name.substring(0, dot), value, name.substring(dot + 1));
  }
}

class Photos {
  Photos._();

  /// The same check the server makes: trust the bytes, not the file name.
  static String? kindOf(List<int> head) {
    bool starts(List<int> magic) => head.length >= magic.length && [
          for (var i = 0; i < magic.length; i++) head[i] == magic[i],
        ].every((ok) => ok);
    if (starts(const [0xFF, 0xD8, 0xFF])) return 'jpg';
    if (starts(const [0x89, 0x50, 0x4E, 0x47])) return 'png';
    if (starts(const [0x52, 0x49, 0x46, 0x46])) return 'webp';
    return null;
  }

  /// Copies a picked photo into the app's folder. Returns null if it is not an image.
  static Future<LocalPhoto?> keep(List<int> bytes) async {
    final ext = kindOf(bytes.take(12).toList());
    if (ext == null) return null;
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/photos');
    await dir.create(recursive: true);
    final key = newId();
    final file = File('${dir.path}/$key.$ext');
    await file.writeAsBytes(bytes, flush: true);
    return LocalPhoto(key, file.path, ext);
  }

  /// Queues the upload. Called by the form BEFORE it queues the record itself.
  static Future<Result<String>> enqueue(Outbox outbox, LocalPhoto photo) => outbox.enqueue(
        model: mediaModel,
        recordId: photo.key,
        action: 'upload',
        changes: {'path': photo.path, 'filename': '${photo.key}.${photo.ext}'},
        baseVersion: null,
        optimistic: false,
      );

  /// Not a contract model: the outbox's name for "a file waiting to be sent".
  static const mediaModel = '_media';
}
