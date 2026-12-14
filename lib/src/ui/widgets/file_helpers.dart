import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Lets the user pick one image and returns a local file path.
Future<String?> pickImagePath() async {
  final file = await FilePicker.pickFile(
    dialogTitle: '选择图片',
    type: FileType.image,
  );
  if (file == null) return null;
  final path = file.path;
  if (path != null) return path;

  // Some Android content providers only expose bytes, not a path.
  final bytes = await file.readAsBytes();
  final directory = await getTemporaryDirectory();
  final extension = p.extension(file.name);
  final target = File(
    p.join(
      directory.path,
      'picked-${DateTime.now().microsecondsSinceEpoch}'
      '${extension.isEmpty ? '.png' : extension}',
    ),
  );
  await target.writeAsBytes(bytes, flush: true);
  return target.path;
}
