import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/note_models.dart';

/// Lightweight local offline cache for read-only notebooks & opened notes.
/// Works identically across Android & Web without extra native codegen.
class NotesOfflineCache {
  static const _kCachedSourceIds = 'shiyi_notes_cached_source_ids';
  static String _sourceKey(String sourceId) =>
      'shiyi_notes_offline_bundle_$sourceId';
  static String _noteKey(String noteId) => 'shiyi_notes_cached_note_$noteId';

  Future<Set<String>> getCachedSourceIds() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_kCachedSourceIds) ?? const [];
    return list.toSet();
  }

  Future<void> saveSourceBundle(
    String sourceId,
    Map<String, dynamic> bundleJson,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sourceKey(sourceId), jsonEncode(bundleJson));
    final ids = (prefs.getStringList(_kCachedSourceIds) ?? const []).toSet()
      ..add(sourceId);
    await prefs.setStringList(_kCachedSourceIds, ids.toList());
  }

  Future<void> removeSourceBundle(String sourceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sourceKey(sourceId));
    final ids = (prefs.getStringList(_kCachedSourceIds) ?? const []).toSet()
      ..remove(sourceId);
    await prefs.setStringList(_kCachedSourceIds, ids.toList());
  }

  Future<List<NoteSourceModel>> loadCachedSources() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_kCachedSourceIds) ?? const [];
    final sources = <NoteSourceModel>[];
    for (final id in ids) {
      final raw = prefs.getString(_sourceKey(id));
      if (raw == null) continue;
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        if (map['source'] is Map<String, dynamic>) {
          sources.add(
            NoteSourceModel.fromJson(map['source'] as Map<String, dynamic>),
          );
        }
      } catch (_) {}
    }
    return sources;
  }

  Future<(List<NoteTreeItemModel>, List<String>)?> loadCachedTree(
    String sourceId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sourceKey(sourceId));
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final rawNotes = (map['notes'] as List<dynamic>?) ?? const [];
      final tags = <String>{};
      final items = <NoteTreeItemModel>[];
      for (final n in rawNotes.whereType<Map<String, dynamic>>()) {
        final item = NoteTreeItemModel.fromJson(n);
        items.add(item);
        tags.addAll(item.tags);
      }
      return (items, tags.toList()..sort());
    } catch (_) {
      return null;
    }
  }

  Future<NoteDetailModel?> loadCachedNote(
    String noteId, {
    String? sourceId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (sourceId != null) {
      final rawBundle = prefs.getString(_sourceKey(sourceId));
      if (rawBundle != null) {
        try {
          final map = jsonDecode(rawBundle) as Map<String, dynamic>;
          final rawNotes = (map['notes'] as List<dynamic>?) ?? const [];
          for (final n in rawNotes.whereType<Map<String, dynamic>>()) {
            if (n['id'] == noteId) {
              return NoteDetailModel.fromJson(
                n,
                fallbackSourceId: sourceId,
                fromOfflineCache: true,
              );
            }
          }
        } catch (_) {}
      }
    }

    final rawSingle = prefs.getString(_noteKey(noteId));
    if (rawSingle == null) return null;
    try {
      return NoteDetailModel.fromJson(
        jsonDecode(rawSingle) as Map<String, dynamic>,
        fromOfflineCache: true,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> cacheSingleNote(NoteDetailModel note) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_noteKey(note.id), jsonEncode(note.toOfflineJson()));
  }
}
