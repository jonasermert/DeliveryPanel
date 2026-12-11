import 'package:shared_preferences/shared_preferences.dart';

Future<String?> readSnapshot(String key) =>
    SharedPreferencesAsync().getString(key);

Future<void> writeSnapshot(String key, String data) =>
    SharedPreferencesAsync().setString(key, data);
