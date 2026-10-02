import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// UUIDv7: random enough to be unique, and sorted by time, so intents replay in order.
String newId() => _uuid.v7();
