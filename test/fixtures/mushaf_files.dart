import 'dart:convert';
import 'dart:io';

import 'package:mushaf_two_page/models/mushaf_edition.dart';

// One valid lossless WebP pixel keeps full installation tests small.
final webpPixel = base64Decode(
  'UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==',
);

Directory writeTestMushaf(Directory documents, String id) {
  final folder = Directory('${documents.path}/$id')..createSync();
  final count = MushafEdition.of(id).fileCount;
  for (var i = 1; i <= count; i++) {
    File('${folder.path}/$i.webp').writeAsBytesSync(webpPixel);
  }
  return folder;
}
