import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../../auth/providers/auth_provider.dart';
import '../../notes/models/note_models.dart';
import '../../notes/presentation/add_note_source_sheet.dart';
import '../../notes/providers/notes_provider.dart';
import '../../notes/widgets/note_content_renderer.dart';
import '../../notes/widgets/note_pdf_viewer_screen.dart';

class NotesPage extends ConsumerStatefulWidget {
  const NotesPage({super.key});

  @override
  ConsumerState<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends ConsumerState<NotesPage> {
  final _searchCtrl = TextEditingController();
  final _rendererCtrl = NoteRendererController();
  final Set<String> _collapsedFolders = {};
  bool _showSidebar = true;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _rendererCtrl.detach();
    super.dispose();
  }

  Future<void> _openAddSourceDialog() async {
    final auth = ref.read(authProvider);
    if (auth.isPreviewMode) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('离线预览模式已内置演示笔记；登录自建服务器后可接入 LiveSync 或上传笔记包')),
      );
      return;
    }
    await showDialog<bool>(
      context: context,
      builder: (_) => const AddNoteSourceDialog(),
    );
  }

  Future<void> _handleWikiLink(String target) async {
    final err = await ref.read(notesProvider.notifier).followWikiLink(target);
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  void _openPdfViewer(String url, String filename, int page) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => NotePdfViewerScreen(
          pdfUrl: url,
          filename: filename,
          initialPage: page,
        ),
      ),
    );
  }

  void _showImageZoom(String src) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.5,
              maxScale: 5.0,
              child: Center(
                child: Image.network(
                  src,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      '图片加载失败',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showTypographySheet() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final st = ref.watch(notesProvider);
          final notifier = ref.read(notesProvider.notifier);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '阅读排版调节',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('正文字号'),
                      Text('${st.fontSize.round()} px'),
                    ],
                  ),
                  Slider(
                    value: st.fontSize,
                    min: 13,
                    max: 24,
                    divisions: 11,
                    onChanged: (v) => notifier.setTypography(fontSize: v),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('行距'),
                      Text(st.lineHeight.toStringAsFixed(2)),
                    ],
                  ),
                  Slider(
                    value: st.lineHeight,
                    min: 1.4,
                    max: 2.1,
                    divisions: 14,
                    onChanged: (v) => notifier.setTypography(lineHeight: v),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showTocBottomSheet(List<TocHeadingModel> toc) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '文章大纲（TOC）',
              style: Theme.of(ctx)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            if (toc.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('当前笔记暂无章节标题'),
              )
            else
              for (final h in toc)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.only(
                    left: (h.level - 1) * 14.0 + 4,
                    right: 8,
                  ),
                  title: Text(h.text),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _rendererCtrl.scrollToHeading(h.slug);
                  },
                ),
          ],
        ),
      ),
    );
  }

  void _openPhoneNoteReader() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => _FullScreenPhoneNoteReader(
          onWikiLinkTap: _handleWikiLink,
          onImageTap: _showImageZoom,
          onPdfTap: _openPdfViewer,
          onTypographyTap: _showTypographySheet,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(notesProvider);
    final auth = ref.watch(authProvider);
    final layout = AdaptiveLayoutInfo.of(context);
    final scheme = Theme.of(context).colorScheme;

    ref.listen<String?>(
      notesProvider.select((s) => s.statusBanner),
      (_, next) {
        if (next != null && mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(next)));
          ref.read(notesProvider.notifier).clearBanner();
        }
      },
    );

    if (st.sources.isEmpty && !st.loading) {
      return _buildEmptyState(context, scheme);
    }

    final directoryPanel = _buildDirectoryPanel(
      context,
      st: st,
      scheme: scheme,
      onSelectNote: (noteId) async {
        await ref.read(notesProvider.notifier).openNote(noteId);
        if (layout.isCompact && mounted) {
          _openPhoneNoteReader();
        }
      },
    );

    // 1. Compact Phone (<600dp): Focused Directory + Search list; tapping opens full-screen reader
    if (layout.isCompact) {
      return directoryPanel;
    }

    // 2. Medium Android Tablet Portrait / Split (600~839dp):
    // Comfortable single reading pane + slide-out sheet for directory (never cramped two-column!)
    if (layout.isMedium) {
      return _buildReadingWorkspace(
        context,
        st: st,
        serverUrl: auth.serverUrl,
        layout: layout,
        scheme: scheme,
        leadingButton: FilledButton.tonalIcon(
          onPressed: () {
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (ctx) => SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.78,
                child: SafeArea(
                  child: _buildDirectoryPanel(
                    ctx,
                    st: ref.watch(notesProvider),
                    scheme: scheme,
                    onSelectNote: (noteId) async {
                      Navigator.of(ctx).pop();
                      await ref.read(notesProvider.notifier).openNote(noteId);
                    },
                  ),
                ),
              ),
            );
          },
          icon: const Icon(Icons.account_tree_outlined, size: 18),
          label: const Text('目录与搜索'),
        ),
      );
    }

    // 3. Expanded (840~1199dp) & Large (>=1200dp) Android Tablet Landscape / Desktop:
    // Collapsible left directory + centered reading surface + right TOC on Large!
    final activeToc = st.activeNote?.toc ?? const <TocHeadingModel>[];
    return Row(
      children: [
        if (_showSidebar) ...[
          SizedBox(width: 286, child: directoryPanel),
          const VerticalDivider(width: 1),
        ],
        Expanded(
          child: _buildReadingWorkspace(
            context,
            st: st,
            serverUrl: auth.serverUrl,
            layout: layout,
            scheme: scheme,
            leadingButton: IconButton.outlined(
              tooltip: _showSidebar ? '收起目录树专注阅读' : '展开目录树',
              onPressed: () => setState(() => _showSidebar = !_showSidebar),
              icon: Icon(
                _showSidebar ? Icons.menu_open_rounded : Icons.menu_rounded,
              ),
            ),
          ),
        ),
        if (layout.isLarge) ...[
          const VerticalDivider(width: 1),
          SizedBox(
            width: 220,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                Text(
                  '文章大纲（TOC）',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                if (activeToc.isEmpty)
                  Text(
                    '暂无章节标题',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else
                  for (final h in activeToc)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _rendererCtrl.scrollToHeading(h.slug),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          (h.level - 1) * 10.0 + 6,
                          6,
                          6,
                          6,
                        ),
                        child: Text(
                          h.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: h.level <= 2 ? 13 : 12.5,
                            fontWeight: h.level == 1
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context, ColorScheme scheme) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ShiyiSurfaceCard(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.menu_book_rounded, size: 44, color: scheme.primary),
                const SizedBox(height: 14),
                Text(
                  '尚未接入任何只读笔记源',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  '支持同机内网直连你的 Obsidian LiveSync（CouchDB 严格只读），也支持上传 Markdown 压缩包，或一键导入演示笔记体验 KaTeX 公式与双链跳转。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: scheme.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: _openAddSourceDialog,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('接入笔记源'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          ref.read(notesProvider.notifier).seedDemoNotebook(),
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text('导入演示笔记'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDirectoryPanel(
    BuildContext context, {
    required NotesState st,
    required ColorScheme scheme,
    required ValueChanged<String> onSelectNote,
  }) {
    final notifier = ref.read(notesProvider.notifier);
    final selectedSrc = st.selectedSource;
    final isCached = selectedSrc != null &&
        st.cachedSourceIds.contains(selectedSrc.id);
    final folderGroups = groupNotesByFolder(st.treeItems);

    return Column(
      children: [
        // Source selector + action toolbar
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: st.selectedSourceId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: [
                    for (final src in st.sources)
                      DropdownMenuItem(
                        value: src.id,
                        child: Text(
                          '${src.name} (${src.noteCount})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) {
                    if (id != null) notifier.loadSourceTree(id);
                  },
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                tooltip: '添加笔记源',
                onPressed: _openAddSourceDialog,
                icon: const Icon(Icons.add_rounded, size: 20),
              ),
              PopupMenuButton<String>(
                tooltip: '笔记源操作',
                onSelected: (action) {
                  if (action == 'sync') {
                    notifier.syncSelectedLiveSync();
                  } else if (action == 'cache') {
                    notifier.cacheSelectedSourceOffline();
                  } else if (action == 'refresh') {
                    notifier.loadInitial();
                  } else if (action == 'delete') {
                    notifier.deleteSelectedSource();
                  }
                },
                itemBuilder: (_) => [
                  if (selectedSrc?.isLiveSync == true)
                    const PopupMenuItem(
                      value: 'sync',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.sync_rounded),
                        title: Text('立即只读同步 CouchDB'),
                      ),
                    ),
                  PopupMenuItem(
                    value: 'cache',
                    child: ListTile(
                      dense: true,
                      leading: Icon(
                        isCached
                            ? Icons.offline_pin_rounded
                            : Icons.download_for_offline_outlined,
                      ),
                      title: Text(isCached ? '更新离线缓存' : '离线缓存整本笔记'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'refresh',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.refresh_rounded),
                      title: Text('刷新目录'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.delete_outline_rounded),
                      title: Text('移除只读镜像'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Full-text search box
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              isDense: true,
              hintText: '全文搜索标题、正文或标签...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: st.isSearching
                  ? IconButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        notifier.search('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    )
                  : null,
            ),
            onChanged: notifier.search,
          ),
        ),

        // Tag filter chips
        if (st.allTags.isNotEmpty)
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              children: [
                FilterChip(
                  label: const Text('全部'),
                  selected: st.selectedTag == null,
                  onSelected: (_) {
                    if (st.selectedSourceId != null) {
                      notifier.loadSourceTree(st.selectedSourceId!, tag: null);
                    }
                  },
                ),
                const SizedBox(width: 6),
                for (final tag in st.allTags) ...[
                  FilterChip(
                    label: Text('#$tag'),
                    selected: st.selectedTag == tag,
                    onSelected: (_) {
                      if (st.selectedSourceId != null) {
                        notifier.loadSourceTree(
                          st.selectedSourceId!,
                          tag: st.selectedTag == tag ? null : tag,
                        );
                      }
                    },
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),

        if (st.loading || st.syncing) const LinearProgressIndicator(minHeight: 2),

        if (st.errorMessage != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Text(
              st.errorMessage!,
              style: TextStyle(color: scheme.error, fontSize: 12.5),
            ),
          ),

        // Search results OR hierarchical folder tree
        Expanded(
          child: st.isSearching
              ? _buildSearchHitList(st.searchHits, scheme, onSelectNote)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 104),
                  children: [
                    for (final group in folderGroups) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          setState(() {
                            if (_collapsedFolders.contains(group.folder)) {
                              _collapsedFolders.remove(group.folder);
                            } else {
                              _collapsedFolders.add(group.folder);
                            }
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _collapsedFolders.contains(group.folder)
                                    ? Icons.keyboard_arrow_right_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.folder_outlined,
                                size: 16,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  group.folder,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!_collapsedFolders.contains(group.folder))
                        for (final item in group.items)
                          ListTile(
                            dense: true,
                            selected: st.activeNote?.id == item.id,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            contentPadding:
                                const EdgeInsets.only(left: 26, right: 10),
                            leading:
                                const Icon(Icons.description_outlined, size: 17),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13.5),
                            ),
                            onTap: () => onSelectNote(item.id),
                          ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildSearchHitList(
    List<NoteSearchHitModel> hits,
    ColorScheme scheme,
    ValueChanged<String> onSelectNote,
  ) {
    if (hits.isEmpty) {
      return Center(
        child: Text(
          '未搜索到匹配笔记',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 104),
      itemCount: hits.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final hit = hits[idx];
        return ShiyiSurfaceCard(
          onTap: () => onSelectNote(hit.noteId),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hit.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                hit.snippet,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReadingWorkspace(
    BuildContext context, {
    required NotesState st,
    required String serverUrl,
    required AdaptiveLayoutInfo layout,
    required ColorScheme scheme,
    required Widget leadingButton,
  }) {
    final note = st.activeNote;
    final notifier = ref.read(notesProvider.notifier);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AdaptiveLayoutInfo.maxNoteReadingWidth + 48,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            layout.horizontalPadding,
            6,
            layout.horizontalPadding,
            16,
          ),
          child: Column(
            children: [
              // Reader toolbar
              Row(
                children: [
                  leadingButton,
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: '上一篇（双链历史）',
                    onPressed: st.canGoBack ? notifier.goBack : null,
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: '下一篇',
                    onPressed: st.canGoForward ? notifier.goForward : null,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      note?.relPath ?? '请选择左侧笔记',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (note != null && !layout.isLarge)
                    IconButton(
                      tooltip: '文章大纲',
                      onPressed: () => _showTocBottomSheet(note.toc),
                      icon: const Icon(Icons.toc_rounded),
                    ),
                  IconButton(
                    tooltip: '排版与字号',
                    onPressed: _showTypographySheet,
                    icon: const Icon(Icons.format_size_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: note == null
                    ? Center(
                        child: Text(
                          '在左侧选择一篇笔记即可开始只读查阅',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    : ShiyiSurfaceCard(
                        isReadingSurface: true,
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Tags & offline badge strip
                            if (note.tags.isNotEmpty || note.fromOfflineCache)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    if (note.fromOfflineCache)
                                      Chip(
                                        label: const Text('离线缓存'),
                                        visualDensity: VisualDensity.compact,
                                        backgroundColor:
                                            scheme.tertiaryContainer,
                                      ),
                                    for (final t in note.tags)
                                      Chip(
                                        label: Text('#$t'),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                  ],
                                ),
                              ),
                            // Local KaTeX + Obsidian WebView/iframe body
                            Expanded(
                              child: st.loadingNote
                                  ? const Center(
                                      child: CircularProgressIndicator(),
                                    )
                                  : NoteContentRenderer(
                                      key: ValueKey(note.id),
                                      note: note,
                                      serverBaseUrl: serverUrl,
                                      fontSize: st.fontSize,
                                      lineHeight: st.lineHeight,
                                      controller: _rendererCtrl,
                                      initialScrollSlug: st.pendingScrollSlug,
                                      onWikiLinkTap: _handleWikiLink,
                                      onImageTap: _showImageZoom,
                                      onPdfTap: _openPdfViewer,
                                    ),
                            ),
                            // Backlinks footer
                            if (note.backlinks.isNotEmpty) ...[
                              const Divider(height: 18),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '反向链接：',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  for (final bl in note.backlinks)
                                    ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: const Icon(
                                        Icons.link_rounded,
                                        size: 15,
                                      ),
                                      label: Text(bl.title),
                                      onPressed: () =>
                                          notifier.openNote(bl.noteId),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Focused full-screen reader pushed on Compact Android phones when tapping a note.
class _FullScreenPhoneNoteReader extends ConsumerStatefulWidget {
  const _FullScreenPhoneNoteReader({
    required this.onWikiLinkTap,
    required this.onImageTap,
    required this.onPdfTap,
    required this.onTypographyTap,
  });

  final ValueChanged<String> onWikiLinkTap;
  final ValueChanged<String> onImageTap;
  final NotePdfTapCallback onPdfTap;
  final VoidCallback onTypographyTap;

  @override
  ConsumerState<_FullScreenPhoneNoteReader> createState() =>
      _FullScreenPhoneNoteReaderState();
}

class _FullScreenPhoneNoteReaderState
    extends ConsumerState<_FullScreenPhoneNoteReader> {
  final _ctrl = NoteRendererController();

  @override
  void dispose() {
    _ctrl.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(notesProvider);
    final auth = ref.watch(authProvider);
    final note = st.activeNote;
    final notifier = ref.read(notesProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ShiyiWallpaperBackdrop(
      isDark: isDark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(note?.title ?? '笔记阅读', overflow: TextOverflow.ellipsis),
          actions: [
            if (st.canGoBack)
              IconButton(
                tooltip: '上一篇双链',
                onPressed: notifier.goBack,
                icon: const Icon(Icons.history_rounded),
              ),
            if (note != null && note.toc.isNotEmpty)
              IconButton(
                tooltip: '文章大纲',
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    builder: (ctx) => SafeArea(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(16),
                        children: [
                          for (final h in note.toc)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.only(
                                left: (h.level - 1) * 14.0 + 4,
                              ),
                              title: Text(h.text),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                _ctrl.scrollToHeading(h.slug);
                              },
                            ),
                        ],
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.toc_rounded),
              ),
            IconButton(
              tooltip: '字号与行距',
              onPressed: widget.onTypographyTap,
              icon: const Icon(Icons.format_size_rounded),
            ),
          ],
        ),
        body: note == null
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: ShiyiSurfaceCard(
                  isReadingSurface: true,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Expanded(
                        child: NoteContentRenderer(
                          key: ValueKey(note.id),
                          note: note,
                          serverBaseUrl: auth.serverUrl,
                          fontSize: st.fontSize,
                          lineHeight: st.lineHeight,
                          controller: _ctrl,
                          initialScrollSlug: st.pendingScrollSlug,
                          onWikiLinkTap: widget.onWikiLinkTap,
                          onImageTap: widget.onImageTap,
                          onPdfTap: widget.onPdfTap,
                        ),
                      ),
                      if (note.backlinks.isNotEmpty) ...[
                        const Divider(height: 16),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final bl in note.backlinks)
                                ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text('← ${bl.title}'),
                                  onPressed: () => notifier.openNote(bl.noteId),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
