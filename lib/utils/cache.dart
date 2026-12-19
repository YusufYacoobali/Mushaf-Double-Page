import 'dart:io';

import 'package:flutter/material.dart';

/// Dispatched only for an explicit tap. Preloaded neighbours can also fail
/// to decode and must never interrupt the page currently being read.
class PageRepairRequested extends Notification {
  const PageRepairRequested();
}

class QuranPageCache {
  static final Map<String, Image> _cache = {};

  static Image getPage(String path) {
    if (!_cache.containsKey(path)) {
      _cache[path] = Image.file(
        File(path),
        // Stable until this file is replaced. A new key discards a failed
        // image stream even if Settings repaired the copy at the same path.
        key: UniqueKey(),
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => ColoredBox(
          color: const Color(0xfffaf7f0),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: 260,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.broken_image_outlined,
                      color: Color(0xff80643b),
                      size: 34,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'This page could not open',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: Color(0xff302b26)),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: () =>
                          const PageRepairRequested().dispatch(context),
                      child: const Text(
                        'Repair or switch Mushaf',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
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
