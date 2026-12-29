import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_provider.dart';
import '../data/notes_offline_cache.dart';
import '../data/notes_repository.dart';
import '../models/note_models.dart';

final notesRepositoryProvider = Provider<NotesRepository>((ref) {
  return NotesRepository(ref.watch(apiClientProvider));
});

final notesOfflineCacheProvider = Provider<NotesOfflineCache>((ref) {
  return NotesOfflineCache();
});

@immutable
class NotesState {
  const NotesState({
    this.sources = const [],
    this.selectedSourceId,
    this.treeItems = const [],
    this.allTags = const [],
    this.selectedTag,
    this.searchQuery = '',
    this.searchHits = const [],
    this.activeNote,
    this.pendingScrollSlug,
    this.historyIds = const [],
    this.historyIndex = -1,
    this.cachedSourceIds = const {},
    this.fontSize = 16.0,
    this.lineHeight = 1.75,
    this.loading = false,
    this.loadingNote = false,
    this.syncing = false,
    this.errorMessage,
    this.statusBanner,
  });

  final List<NoteSourceModel> sources;
  final String? selectedSourceId;
  final List<NoteTreeItemModel> treeItems;
  final List<String> allTags;
  final String? selectedTag;
  final String searchQuery;
  final List<NoteSearchHitModel> searchHits;
  final NoteDetailModel? activeNote;
  final String? pendingScrollSlug;
  final List<String> historyIds;
  final int historyIndex;
  final Set<String> cachedSourceIds;
  final double fontSize;
  final double lineHeight;
  final bool loading;
  final bool loadingNote;
  final bool syncing;
  final String? errorMessage;
  final String? statusBanner;

  NoteSourceModel? get selectedSource {
    if (selectedSourceId == null) return null;
    for (final s in sources) {
      if (s.id == selectedSourceId) return s;
    }
    return null;
  }

  bool get canGoBack => historyIndex > 0;
  bool get canGoForward =>
      historyIndex >= 0 && historyIndex < historyIds.length - 1;
  bool get isSearching => searchQuery.trim().isNotEmpty;

  NotesState copyWith({
    List<NoteSourceModel>? sources,
    String? selectedSourceId,
    bool clearSelectedSource = false,
    List<NoteTreeItemModel>? treeItems,
    List<String>? allTags,
    String? selectedTag,
    bool clearSelectedTag = false,
    String? searchQuery,
    List<NoteSearchHitModel>? searchHits,
    NoteDetailModel? activeNote,
    bool clearActiveNote = false,
    String? pendingScrollSlug,
    bool clearScrollSlug = false,
    List<String>? historyIds,
    int? historyIndex,
    Set<String>? cachedSourceIds,
    double? fontSize,
    double? lineHeight,
    bool? loading,
    bool? loadingNote,
    bool? syncing,
    String? errorMessage,
    bool clearError = false,
    String? statusBanner,
    bool clearBanner = false,
  }) {
    return NotesState(
      sources: sources ?? this.sources,
      selectedSourceId: clearSelectedSource
          ? null
          : (selectedSourceId ?? this.selectedSourceId),
      treeItems: treeItems ?? this.treeItems,
      allTags: allTags ?? this.allTags,
      selectedTag:
          clearSelectedTag ? null : (selectedTag ?? this.selectedTag),
      searchQuery: searchQuery ?? this.searchQuery,
      searchHits: searchHits ?? this.searchHits,
      activeNote: clearActiveNote ? null : (activeNote ?? this.activeNote),
      pendingScrollSlug: clearScrollSlug
          ? null
          : (pendingScrollSlug ?? this.pendingScrollSlug),
      historyIds: historyIds ?? this.historyIds,
      historyIndex: historyIndex ?? this.historyIndex,
      cachedSourceIds: cachedSourceIds ?? this.cachedSourceIds,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      loading: loading ?? this.loading,
      loadingNote: loadingNote ?? this.loadingNote,
      syncing: syncing ?? this.syncing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusBanner: clearBanner ? null : (statusBanner ?? this.statusBanner),
    );
  }
}

final notesProvider = NotifierProvider<NotesNotifier, NotesState>(
  NotesNotifier.new,
);

class NotesNotifier extends Notifier<NotesState> {
  @override
  NotesState build() {
    final (authStatus, isPreview) =
        ref.watch(authProvider.select((a) => (a.status, a.isPreviewMode)));
    if (isPreview) {
      return _buildPreviewSampleState();
    }
    if (authStatus == AuthStatus.authenticated) {
      Future.microtask(loadInitial);
    }
    return const NotesState();
  }

  NotesRepository get _repo => ref.read(notesRepositoryProvider);
  NotesOfflineCache get _cache => ref.read(notesOfflineCacheProvider);

  bool get _isPreview => ref.read(authProvider).isPreviewMode;

  Future<void> loadInitial() async {
    if (_isPreview) {
      _loadPreviewSample();
      return;
    }
    if (ref.read(authProvider).status != AuthStatus.authenticated) return;

    state = state.copyWith(loading: true, clearError: true);
    final cachedIds = await _cache.getCachedSourceIds();

    try {
      final sources = await _repo.listSources();
      if (sources.isEmpty) {
        state = state.copyWith(
          sources: const [],
          treeItems: const [],
          cachedSourceIds: cachedIds,
          clearSelectedSource: true,
          clearActiveNote: true,
          loading: false,
        );
        return;
      }
      final activeSourceId =
          sources.any((s) => s.id == state.selectedSourceId)
              ? state.selectedSourceId!
              : sources.first.id;
      state = state.copyWith(
        sources: sources,
        selectedSourceId: activeSourceId,
        cachedSourceIds: cachedIds,
      );
      await loadSourceTree(activeSourceId);
    } catch (e) {
      // Offline fallback to cached notebooks
      final cachedSources = await _cache.loadCachedSources();
      if (cachedSources.isNotEmpty) {
        final firstId = cachedSources.first.id;
        state = state.copyWith(
          sources: cachedSources,
          selectedSourceId: firstId,
          cachedSourceIds: cachedIds,
          statusBanner: '当前处于离线模式，正在浏览本地缓存笔记',
          loading: false,
        );
        await loadSourceTree(firstId);
      } else {
        state = state.copyWith(loading: false, errorMessage: e.toString());
      }
    }
  }

  Future<void> loadSourceTree(String sourceId, {String? tag}) async {
    if (_isPreview) return;
    state = state.copyWith(
      selectedSourceId: sourceId,
      selectedTag: tag,
      clearSelectedTag: tag == null,
      loading: true,
      clearError: true,
    );
    try {
      final (_, notes, tags) = await _repo.getSourceTree(sourceId, tag: tag);
      state = state.copyWith(
        treeItems: notes,
        allTags: tags,
        loading: false,
      );
      if (state.activeNote == null && notes.isNotEmpty) {
        await openNote(notes.first.id, pushHistory: true);
      }
    } catch (e) {
      final cached = await _cache.loadCachedTree(sourceId);
      if (cached != null) {
        final (items, tags) = cached;
        final filtered = tag == null
            ? items
            : items.where((n) => n.tags.contains(tag)).toList();
        state = state.copyWith(
          treeItems: filtered,
          allTags: tags,
          loading: false,
          statusBanner: '已切换到本地离线缓存',
        );
        if (state.activeNote == null && filtered.isNotEmpty) {
          await openNote(filtered.first.id, pushHistory: true);
        }
      } else {
        state = state.copyWith(loading: false, errorMessage: e.toString());
      }
    }
  }

  Future<void> openNote(
    String noteId, {
    bool pushHistory = true,
    String? scrollToSlug,
  }) async {
    if (_isPreview) {
      final target = _previewNotes.firstWhere(
        (n) => n.id == noteId,
        orElse: () => _previewNotes.first,
      );
      _setActiveNote(target, pushHistory: pushHistory, scrollToSlug: scrollToSlug);
      return;
    }

    state = state.copyWith(loadingNote: true, clearError: true);
    try {
      final detail = await _repo.getNoteDetail(noteId);
      await _cache.cacheSingleNote(detail);
      _setActiveNote(detail, pushHistory: pushHistory, scrollToSlug: scrollToSlug);
    } catch (e) {
      final cached = await _cache.loadCachedNote(
        noteId,
        sourceId: state.selectedSourceId,
      );
      if (cached != null) {
        _setActiveNote(cached, pushHistory: pushHistory, scrollToSlug: scrollToSlug);
      } else {
        state = state.copyWith(loadingNote: false, errorMessage: e.toString());
      }
    }
  }

  void _setActiveNote(
    NoteDetailModel note, {
    required bool pushHistory,
    String? scrollToSlug,
  }) {
    var ids = List<String>.from(state.historyIds);
    var idx = state.historyIndex;
    if (pushHistory) {
      if (idx >= 0 && idx < ids.length - 1) {
        ids = ids.sublist(0, idx + 1);
      }
      if (ids.isEmpty || ids.last != note.id) {
        ids.add(note.id);
        idx = ids.length - 1;
      }
    }
    state = state.copyWith(
      activeNote: note,
      pendingScrollSlug: scrollToSlug,
      clearScrollSlug: scrollToSlug == null,
      historyIds: ids,
      historyIndex: idx,
      loadingNote: false,
    );
  }

  Future<void> goBack() async {
    if (!state.canGoBack) return;
    final nextIdx = state.historyIndex - 1;
    state = state.copyWith(historyIndex: nextIdx);
    await openNote(state.historyIds[nextIdx], pushHistory: false);
  }

  Future<void> goForward() async {
    if (!state.canGoForward) return;
    final nextIdx = state.historyIndex + 1;
    state = state.copyWith(historyIndex: nextIdx);
    await openNote(state.historyIds[nextIdx], pushHistory: false);
  }

  Future<String?> followWikiLink(String rawTarget) async {
    final active = state.activeNote;
    if (active == null) return null;

    final parts = rawTarget.split('#');
    final noteTarget = parts[0].trim();
    final heading = parts.length > 1 ? parts[1].trim() : null;

    if (_isPreview) {
      final match = _previewNotes.where(
        (n) =>
            n.title.contains(noteTarget) ||
            n.relPath.contains(noteTarget) ||
            active.resolvedLinks[noteTarget] == n.id,
      );
      if (match.isNotEmpty) {
        await openNote(match.first.id, scrollToSlug: heading);
        return null;
      }
      return '未找到目标笔记：$noteTarget';
    }

    final directId = active.resolvedLinks[noteTarget];
    if (directId != null) {
      await openNote(directId, scrollToSlug: heading);
      return null;
    }
    try {
      final (resolvedId, resolvedHeading) = await _repo.resolveWikiLink(
        sourceId: active.sourceId,
        target: rawTarget,
      );
      if (resolvedId != null) {
        await openNote(resolvedId, scrollToSlug: resolvedHeading ?? heading);
        return null;
      }
      return '当前笔记源中未找到「$noteTarget」';
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> search(String query) async {
    final q = query.trim();
    state = state.copyWith(searchQuery: query);
    if (q.isEmpty) {
      state = state.copyWith(searchHits: const []);
      return;
    }
    if (_isPreview) {
      final hits = _previewNotes
          .where(
            (n) =>
                n.title.toLowerCase().contains(q.toLowerCase()) ||
                n.contentMd.toLowerCase().contains(q.toLowerCase()),
          )
          .map(
            (n) => NoteSearchHitModel(
              noteId: n.id,
              sourceId: n.sourceId,
              sourceName: '本地预览笔记',
              relPath: n.relPath,
              title: n.title,
              tags: n.tags,
              snippet: n.contentMd.replaceAll('\n', ' ').substring(
                    0,
                    n.contentMd.length > 80 ? 80 : n.contentMd.length,
                  ),
            ),
          )
          .toList();
      state = state.copyWith(searchHits: hits);
      return;
    }

    try {
      final hits = await _repo.searchNotes(
        query: q,
        sourceId: state.selectedSourceId,
        tag: state.selectedTag,
      );
      state = state.copyWith(searchHits: hits);
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<void> seedDemoNotebook() async {
    if (_isPreview) {
      _loadPreviewSample();
      return;
    }
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final created = await _repo.seedDemoNotebook();
      state = state.copyWith(
        selectedSourceId: created.id,
        syncing: false,
        statusBanner: '已导入 3 篇理工科演示笔记（含 LaTeX 与双向链接）',
      );
      await loadInitial();
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
    }
  }

  Future<SyncSummaryModel?> uploadFiles({
    required String name,
    required List<(String filename, Uint8List bytes)> files,
  }) async {
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final summary = await _repo.uploadFiles(name: name, files: files);
      state = state.copyWith(
        selectedSourceId: summary.sourceId,
        syncing: false,
        statusBanner:
            '导入完成：新增/更新 ${summary.notesUpserted} 篇笔记，${summary.assetsUpserted} 个附件',
      );
      await loadInitial();
      return summary;
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
      return null;
    }
  }

  Future<NoteSourceModel?> createLiveSyncSource({
    required String name,
    required String couchdbUrl,
    required String database,
    required String username,
    required String password,
    required bool e2eeEnabled,
    required String e2eePassphrase,
    required bool obfuscatePaths,
  }) async {
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final created = await _repo.createLiveSyncSource(
        name: name,
        couchdbUrl: couchdbUrl,
        database: database,
        username: username,
        password: password,
        e2eeEnabled: e2eeEnabled,
        e2eePassphrase: e2eePassphrase,
        obfuscatePaths: obfuscatePaths,
      );
      state = state.copyWith(
        selectedSourceId: created.id,
        syncing: false,
        statusBanner: '已添加只读 LiveSync 笔记源「${created.name}」',
      );
      await loadInitial();
      return created;
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
      return null;
    }
  }

  Future<void> syncSelectedLiveSync({bool fullResync = false}) async {
    final src = state.selectedSource;
    if (src == null || !src.isLiveSync) return;
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final res =
          await _repo.syncLiveSync(src.id, fullResync: fullResync);
      state = state.copyWith(
        syncing: false,
        statusBanner:
            '只读同步完成：更新 ${res.notesUpserted} 篇，共 ${res.totalNotes} 篇笔记',
      );
      await loadInitial();
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
    }
  }

  Future<void> cacheSelectedSourceOffline() async {
    final src = state.selectedSource;
    if (src == null || _isPreview) return;
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final bundle = await _repo.downloadOfflineBundle(src.id);
      await _cache.saveSourceBundle(src.id, bundle);
      final ids = await _cache.getCachedSourceIds();
      state = state.copyWith(
        cachedSourceIds: ids,
        syncing: false,
        statusBanner: '已离线缓存「${src.name}」全部笔记，断网也可正常阅读',
      );
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
    }
  }

  Future<void> deleteSelectedSource() async {
    final src = state.selectedSource;
    if (src == null || _isPreview) return;
    state = state.copyWith(syncing: true, clearError: true);
    try {
      await _repo.deleteSource(src.id);
      await _cache.removeSourceBundle(src.id);
      state = state.copyWith(
        clearSelectedSource: true,
        clearActiveNote: true,
        syncing: false,
        statusBanner: '已移除拾遗内的只读镜像索引',
      );
      await loadInitial();
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
    }
  }

  void setTypography({double? fontSize, double? lineHeight}) {
    state = state.copyWith(
      fontSize: fontSize?.clamp(13.0, 24.0),
      lineHeight: lineHeight?.clamp(1.35, 2.2),
    );
  }

  void clearBanner() => state = state.copyWith(clearBanner: true);

  void _loadPreviewSample() {
    state = _buildPreviewSampleState();
  }

  NotesState _buildPreviewSampleState() {
    final now = DateTime.now();
    const previewSource = NoteSourceModel(
      id: 'preview-src',
      sourceType: 'uploaded_bundle',
      name: '本地预览 · 理工科 Obsidian 笔记',
      noteCount: 2,
      syncStatus: 'ok',
    );
    final items = [
      NoteTreeItemModel(
        id: 'preview-calc',
        relPath: '高等数学/定积分与牛顿-莱布尼茨.md',
        title: '定积分与牛顿-莱布尼茨公式',
        tags: const ['高等数学', '微积分'],
        updatedAt: now,
      ),
      NoteTreeItemModel(
        id: 'preview-thermo',
        relPath: '大学物理/热力学第一定律.md',
        title: '热力学第一定律与理想气体',
        tags: const ['大学物理', '热学'],
        updatedAt: now,
      ),
    ];
    return NotesState(
      sources: const [previewSource],
      selectedSourceId: previewSource.id,
      treeItems: items,
      allTags: const ['大学物理', '微积分', '热学', '高等数学'],
      activeNote: _previewNotes.first,
      historyIds: [_previewNotes.first.id],
      historyIndex: 0,
    );
  }
}

final List<NoteDetailModel> _previewNotes = [
  NoteDetailModel(
    id: 'preview-calc',
    sourceId: 'preview-src',
    relPath: '高等数学/定积分与牛顿-莱布尼茨.md',
    title: '定积分与牛顿-莱布尼茨公式',
    contentMd: r'''
# 定积分与牛顿-莱布尼茨公式

> [!theorem] 微积分基本定理
> 若 $f(x)$ 在 $[a, b]$ 上连续，且 $F'(x) = f(x)$，则：
> $$\int_a^b f(x)\,dx = F(b) - F(a)$$

## 1. 对称区间性质

$$\int_{-a}^{a} f(x)\,dx = \begin{cases} 0, & f(x)\text{ 为奇函数} \\ 2\int_0^a f(x)\,dx, & f(x)\text{ 为偶函数} \end{cases}$$

> [!tip] 双向链接联动
> 变力做功与膨胀功应用请点击查看 [[热力学第一定律与理想气体]]。
''',
    frontmatter: const {'course': '高等数学'},
    tags: const ['高等数学', '微积分'],
    toc: const [
      TocHeadingModel(level: 1, text: '定积分与牛顿-莱布尼茨公式', slug: '定积分与牛顿-莱布尼茨公式'),
      TocHeadingModel(level: 2, text: '1. 对称区间性质', slug: '1-对称区间性质'),
    ],
    resolvedLinks: const {'热力学第一定律与理想气体': 'preview-thermo'},
    backlinks: const [
      NoteBacklinkModel(
        noteId: 'preview-thermo',
        title: '热力学第一定律与理想气体',
        relPath: '大学物理/热力学第一定律.md',
      ),
    ],
    assetUrls: const {},
    updatedAt: DateTime(2026, 12, 29),
    fromOfflineCache: true,
  ),
  NoteDetailModel(
    id: 'preview-thermo',
    sourceId: 'preview-src',
    relPath: '大学物理/热力学第一定律.md',
    title: '热力学第一定律与理想气体',
    contentMd: r'''
# 热力学第一定律与理想气体

状态方程：$pV = \nu RT$（适用条件 ==高温低压==）。

$$\Delta E = Q - A, \quad A = \int_{V_1}^{V_2} p\,dV$$

定积分计算技巧返回查看 [[定积分与牛顿-莱布尼茨公式]]。
''',
    frontmatter: const {'course': '大学物理'},
    tags: const ['大学物理', '热学'],
    toc: const [
      TocHeadingModel(level: 1, text: '热力学第一定律与理想气体', slug: '热力学第一定律与理想气体'),
    ],
    resolvedLinks: const {'定积分与牛顿-莱布尼茨公式': 'preview-calc'},
    backlinks: const [
      NoteBacklinkModel(
        noteId: 'preview-calc',
        title: '定积分与牛顿-莱布尼茨公式',
        relPath: '高等数学/定积分与牛顿-莱布尼茨.md',
      ),
    ],
    assetUrls: const {},
    updatedAt: DateTime(2026, 12, 29),
    fromOfflineCache: true,
  ),
];
