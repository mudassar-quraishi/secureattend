import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

/// Saves exported Excel/CSV bytes to the device Downloads or Documents directory.
Future<String> saveFileBytes(Uint8List bytes, String filename, String mimeType) async {
  Directory? dir;
  try {
    dir = await getDownloadsDirectory();
  } catch (_) {}
  dir ??= await getApplicationDocumentsDirectory();
  final file = File('${dir.path}${Platform.pathSeparator}$filename');
  await file.writeAsBytes(bytes, flush: true);
  return 'Saved to ${file.path}';
}
