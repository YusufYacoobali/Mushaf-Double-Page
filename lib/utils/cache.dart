import 'dart:io';

import 'package:flutter/material.dart';

class QuranPageCache {
  static final Map<String, Image> _cache = {};

  static Image getPage(String path) {
    if (!_cache.containsKey(path)) {
      _cache[path] = Image.file(File(path), fit: BoxFit.contain);
    }
    return _cache[path]!;
  }

  static void evictDirectory(Directory directory) {
    final prefix = '${directory.path}/';
    final paths = _cache.keys.where((path) => path.startsWith(prefix)).toList();
    for (final path in paths) {
      _cache.remove(path)?.image.evict();
    }
  }
}
