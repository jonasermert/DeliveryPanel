import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<File> _snapshotFile(String key) async {
  final support = await getApplicationSupportDirectory();
  final name = base64Url.encode(utf8.encode(key));
  return File('${support.path}/$name.json');
}

Future<String?> readSnapshot(String key) async {
  final file = await _snapshotFile(key);
  return await file.exists() ? file.readAsString() : null;
}

Future<void> writeSnapshot(String key, String data) async {
  final file = await _snapshotFile(key);
  await file.parent.create(recursive: true);
  final temporary = File('${file.path}.tmp');
  await temporary.writeAsString(data, flush: true);
  await temporary.rename(file.path);
}
