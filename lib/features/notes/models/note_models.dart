class NoteSourceModel {
  const NoteSourceModel({
    required this.id,
    required this.sourceType,
    required this.name,
    required this.noteCount,
    required this.syncStatus,
    this.syncError,
    this.lastSyncedAt,
    this.couchdbUrlHint,
    this.databaseHint,
    this.e2eeEnabled = false,
  });

  final String id;
  final String sourceType; // uploaded_bundle | livesync_couchdb
  final String name;
  final int noteCount;
  final String syncStatus;
  final String? syncError;
  final DateTime? lastSyncedAt;
  final String? couchdbUrlHint;
  final String? databaseHint;
  final bool e2eeEnabled;

  bool get isLiveSync => sourceType == 'livesync_couchdb';

  factory NoteSourceModel.fromJson(Map<String, dynamic> json) {
    return NoteSourceModel(
      id: json['id'] as String,
      sourceType: (json['source_type'] as String?) ?? 'uploaded_bundle',
      name: (json['name'] as String?) ?? '未命名笔记本',
      noteCount: (json['note_count'] as int?) ?? 0,
      syncStatus: (json['sync_status'] as String?) ?? 'idle',
      syncError: json['sync_error'] as String?,
      lastSyncedAt: json['last_synced_at'] is String
          ? DateTime.tryParse(json['last_synced_at'] as String)
          : null,
      couchdbUrlHint: json['couchdb_url_hint'] as String?,
      databaseHint: json['database_hint'] as String?,
      e2eeEnabled: (json['e2ee_enabled'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'source_type': sourceType,
        'name': name,
        'note_count': noteCount,
        'sync_status': syncStatus,
        'sync_error': syncError,
        'last_synced_at': lastSyncedAt?.toIso8601String(),
        'couchdb_url_hint': couchdbUrlHint,
        'database_hint': databaseHint,
        'e2ee_enabled': e2eeEnabled,
      };
}

class NoteTreeItemModel {
  const NoteTreeItemModel({
    required this.id,
    required this.relPath,
    required this.title,
    required this.tags,
    required this.updatedAt,
  });

  final String id;
  final String relPath;
  final String title;
  final List<String> tags;
  final DateTime updatedAt;

  String get folderPath {
    final idx = relPath.lastIndexOf('/');
    return idx < 0 ? '' : relPath.substring(0, idx);
  }

  factory NoteTreeItemModel.fromJson(Map<String, dynamic> json) {
    return NoteTreeItemModel(
      id: json['id'] as String,
      relPath: (json['rel_path'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      tags: ((json['tags'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      updatedAt: DateTime.tryParse((json['updated_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

class TocHeadingModel {
  const TocHeadingModel({
    required this.level,
    required this.text,
    required this.slug,
  });

  final int level;
  final String text;
  final String slug;

  factory TocHeadingModel.fromJson(Map<String, dynamic> json) {
    return TocHeadingModel(
      level: (json['level'] as int?) ?? 1,
      text: (json['text'] as String?) ?? '',
      slug: (json['slug'] as String?) ?? 'section',
    );
  }

  Map<String, dynamic> toJson() => {
        'level': level,
        'text': text,
        'slug': slug,
      };
}

class NoteBacklinkModel {
  const NoteBacklinkModel({
    required this.noteId,
    required this.title,
    required this.relPath,
  });

  final String noteId;
  final String title;
  final String relPath;

  factory NoteBacklinkModel.fromJson(Map<String, dynamic> json) {
    return NoteBacklinkModel(
      noteId: json['note_id'] as String,
      title: (json['title'] as String?) ?? '',
      relPath: (json['rel_path'] as String?) ?? '',
    );
  }
}

class NoteDetailModel {
  const NoteDetailModel({
    required this.id,
    required this.sourceId,
    required this.relPath,
    required this.title,
    required this.contentMd,
    required this.frontmatter,
    required this.tags,
    required this.toc,
    required this.resolvedLinks,
    required this.backlinks,
    required this.assetUrls,
    required this.updatedAt,
    this.fromOfflineCache = false,
  });

  final String id;
  final String sourceId;
  final String relPath;
  final String title;
  final String contentMd;
  final Map<String, dynamic> frontmatter;
  final List<String> tags;
  final List<TocHeadingModel> toc;
  final Map<String, String> resolvedLinks;
  final List<NoteBacklinkModel> backlinks;
  final Map<String, String> assetUrls;
  final DateTime updatedAt;
  final bool fromOfflineCache;

  factory NoteDetailModel.fromJson(
    Map<String, dynamic> json, {
    String? fallbackSourceId,
    bool fromOfflineCache = false,
  }) {
    final rawLinks =
        (json['resolved_links'] as Map<String, dynamic>?) ?? const {};
    final rawAssets = (json['asset_urls'] as Map<String, dynamic>?) ?? const {};
    return NoteDetailModel(
      id: json['id'] as String,
      sourceId: (json['source_id'] as String?) ?? fallbackSourceId ?? '',
      relPath: (json['rel_path'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      contentMd: (json['content_md'] as String?) ?? '',
      frontmatter: (json['frontmatter'] as Map<String, dynamic>?) ?? const {},
      tags: ((json['tags'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      toc: ((json['toc'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TocHeadingModel.fromJson)
          .toList(),
      resolvedLinks: rawLinks.map((k, v) => MapEntry(k, v.toString())),
      backlinks: ((json['backlinks'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(NoteBacklinkModel.fromJson)
          .toList(),
      assetUrls: rawAssets.map((k, v) => MapEntry(k, v.toString())),
      updatedAt: DateTime.tryParse((json['updated_at'] as String?) ?? '') ??
          DateTime.now(),
      fromOfflineCache: fromOfflineCache,
    );
  }

  Map<String, dynamic> toOfflineJson() => {
        'id': id,
        'source_id': sourceId,
        'rel_path': relPath,
        'title': title,
        'content_md': contentMd,
        'frontmatter': frontmatter,
        'tags': tags,
        'toc': toc.map((h) => h.toJson()).toList(),
        'resolved_links': resolvedLinks,
        'updated_at': updatedAt.toIso8601String(),
      };
}

class NoteSearchHitModel {
  const NoteSearchHitModel({
    required this.noteId,
    required this.sourceId,
    required this.sourceName,
    required this.relPath,
    required this.title,
    required this.tags,
    required this.snippet,
  });

  final String noteId;
  final String sourceId;
  final String sourceName;
  final String relPath;
  final String title;
  final List<String> tags;
  final String snippet;

  factory NoteSearchHitModel.fromJson(Map<String, dynamic> json) {
    return NoteSearchHitModel(
      noteId: json['note_id'] as String,
      sourceId: (json['source_id'] as String?) ?? '',
      sourceName: (json['source_name'] as String?) ?? '',
      relPath: (json['rel_path'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      tags: ((json['tags'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      snippet: (json['snippet'] as String?) ?? '',
    );
  }
}

class SyncSummaryModel {
  const SyncSummaryModel({
    required this.sourceId,
    required this.notesUpserted,
    required this.notesUnchanged,
    required this.notesDeleted,
    required this.assetsUpserted,
    required this.totalNotes,
  });

  final String sourceId;
  final int notesUpserted;
  final int notesUnchanged;
  final int notesDeleted;
  final int assetsUpserted;
  final int totalNotes;

  factory SyncSummaryModel.fromJson(Map<String, dynamic> json) {
    return SyncSummaryModel(
      sourceId: json['source_id'] as String,
      notesUpserted: (json['notes_upserted'] as int?) ?? 0,
      notesUnchanged: (json['notes_unchanged'] as int?) ?? 0,
      notesDeleted: (json['notes_deleted'] as int?) ?? 0,
      assetsUpserted: (json['assets_upserted'] as int?) ?? 0,
      totalNotes: (json['total_notes'] as int?) ?? 0,
    );
  }
}

class NoteFolderGroup {
  const NoteFolderGroup({required this.folder, required this.items});

  final String folder;
  final List<NoteTreeItemModel> items;
}

List<NoteFolderGroup> groupNotesByFolder(List<NoteTreeItemModel> notes) {
  final map = <String, List<NoteTreeItemModel>>{};
  for (final item in notes) {
    final folder = item.folderPath.isEmpty ? '根目录' : item.folderPath;
    map.putIfAbsent(folder, () => []).add(item);
  }
  final folders = map.keys.toList()..sort();
  return [
    for (final f in folders) NoteFolderGroup(folder: f, items: map[f]!),
  ];
}
