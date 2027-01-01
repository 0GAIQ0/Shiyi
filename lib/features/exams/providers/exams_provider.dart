import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_provider.dart';
import '../../cards/providers/cards_provider.dart';
import '../data/exams_repository.dart';
import '../models/exam_models.dart';
import '../widgets/ai_live_progress_card.dart';

final examsRepositoryProvider = Provider<ExamsRepository>((ref) {
  return ExamsRepository(ref.watch(apiClientProvider));
});

// ============================ AI Providers State ============================

@immutable
class AiProvidersState {
  const AiProvidersState({
    this.providers = const [],
    this.loading = false,
    this.testingId,
    this.selfTestingId,
    this.detectingVisionId,
    this.lastSelfTest,
    this.lastVisionDetect,
    this.errorMessage,
    this.testResultMessage,
  });

  final List<AiProviderModel> providers;
  final bool loading;
  final String? testingId;
  final String? selfTestingId;
  final String? detectingVisionId;
  final AiSelfTestResultModel? lastSelfTest;
  final DetectVisionModelsResultModel? lastVisionDetect;
  final String? errorMessage;
  final String? testResultMessage;

  AiProviderModel? get defaultProvider {
    for (final p in providers) {
      if (p.isDefault) return p;
    }
    return providers.firstOrNull;
  }

  AiProvidersState copyWith({
    List<AiProviderModel>? providers,
    bool? loading,
    String? testingId,
    bool clearTesting = false,
    String? selfTestingId,
    bool clearSelfTesting = false,
    String? detectingVisionId,
    bool clearDetectingVision = false,
    AiSelfTestResultModel? lastSelfTest,
    bool clearSelfTest = false,
    DetectVisionModelsResultModel? lastVisionDetect,
    bool clearVisionDetect = false,
    String? errorMessage,
    bool clearError = false,
    String? testResultMessage,
    bool clearTestMsg = false,
  }) {
    return AiProvidersState(
      providers: providers ?? this.providers,
      loading: loading ?? this.loading,
      testingId: clearTesting ? null : (testingId ?? this.testingId),
      selfTestingId:
          clearSelfTesting ? null : (selfTestingId ?? this.selfTestingId),
      detectingVisionId: clearDetectingVision
          ? null
          : (detectingVisionId ?? this.detectingVisionId),
      lastSelfTest:
          clearSelfTest ? null : (lastSelfTest ?? this.lastSelfTest),
      lastVisionDetect: clearVisionDetect
          ? null
          : (lastVisionDetect ?? this.lastVisionDetect),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      testResultMessage:
          clearTestMsg ? null : (testResultMessage ?? this.testResultMessage),
    );
  }
}

final aiProvidersProvider =
    NotifierProvider<AiProvidersNotifier, AiProvidersState>(
  AiProvidersNotifier.new,
);

class AiProvidersNotifier extends Notifier<AiProvidersState> {
  @override
  AiProvidersState build() {
    final (authStatus, isPreview) =
        ref.watch(authProvider.select((a) => (a.status, a.isPreviewMode)));
    if (isPreview) {
      return const AiProvidersState(
        providers: [
          AiProviderModel(
            id: 'preview-ai',
            name: 'Gemini 2.5（预览示例）',
            protocol: 'gemini',
            baseUrl: 'https://generativelanguage.googleapis.com',
            apiKeyHint: 'AIza...demo',
            modelRouting: {
              'crop': 'gemini-2.5-flash',
              'grade': 'gemini-2.5-pro',
              'flashcard': 'gemini-2.5-flash',
            },
            availableModels: ['gemini-2.5-flash', 'gemini-2.5-pro'],
            isDefault: true,
            isShared: false,
            isOwner: true,
          ),
        ],
      );
    }
    if (authStatus == AuthStatus.authenticated) {
      Future.microtask(load);
    }
    return const AiProvidersState();
  }

  ExamsRepository get _repo => ref.read(examsRepositoryProvider);

  Future<void> load() async {
    if (ref.read(authProvider).isPreviewMode) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final list = await _repo.listAiProviders();
      state = state.copyWith(providers: list, loading: false);
    } catch (e) {
      state = state.copyWith(loading: false, errorMessage: e.toString());
    }
  }

  Future<({bool ok, String message, List<String> models})> probeProvider({
    required String protocol,
    required String baseUrl,
    String apiKey = '',
    String? providerId,
  }) async {
    try {
      final res = await _repo.probeAiProvider(
        protocol: protocol,
        baseUrl: baseUrl,
        apiKey: apiKey,
        providerId: providerId,
      );
      return (ok: res.ok, message: res.message, models: res.models);
    } catch (e) {
      return (ok: false, message: '探测失败：$e', models: const <String>[]);
    }
  }

  Future<bool> addProvider({
    required String name,
    required String protocol,
    required String baseUrl,
    required String apiKey,
    Map<String, String> modelRouting = const {},
    List<String> availableModels = const [],
    bool isDefault = true,
    bool isShared = false,
  }) async {
    state = state.copyWith(loading: true, clearError: true, clearTestMsg: true);
    try {
      await _repo.createAiProvider(
        name: name,
        protocol: protocol,
        baseUrl: baseUrl,
        apiKey: apiKey,
        modelRouting: modelRouting,
        availableModels: availableModels,
        isDefault: isDefault,
        isShared: isShared,
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(loading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> updateProvider(
    String id, {
    String? name,
    String? protocol,
    String? baseUrl,
    String? apiKey,
    Map<String, String>? modelRouting,
    List<String>? availableModels,
    bool? isDefault,
    bool? isShared,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _repo.updateAiProvider(
        id,
        name: name,
        protocol: protocol,
        baseUrl: baseUrl,
        apiKey: apiKey,
        modelRouting: modelRouting,
        availableModels: availableModels,
        isDefault: isDefault,
        isShared: isShared,
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(loading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<({bool ok, String message, List<String> models})>
      refreshProviderModels(String id) async {
    state = state.copyWith(testingId: id, clearError: true);
    try {
      final res = await _repo.refreshAiProviderModels(id);
      if (res.ok) {
        await load();
      }
      state = state.copyWith(
        clearTesting: true,
        testResultMessage: res.ok ? '✅ ${res.message}' : '❌ ${res.message}',
      );
      return (ok: res.ok, message: res.message, models: res.models);
    } catch (e) {
      state = state.copyWith(
        clearTesting: true,
        testResultMessage: '❌ 拉取模型失败：$e',
      );
      return (ok: false, message: '拉取模型失败：$e', models: const <String>[]);
    }
  }

  Future<void> deleteProvider(String id) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _repo.deleteAiProvider(id);
      await load();
    } catch (e) {
      state = state.copyWith(loading: false, errorMessage: e.toString());
    }
  }

  Future<void> testProvider(String id) async {
    state = state.copyWith(
      testingId: id,
      clearError: true,
      clearTestMsg: true,
    );
    try {
      final res = await _repo.testAiProvider(id);
      if (res.ok && res.models.isNotEmpty) {
        await load();
      }
      state = state.copyWith(
        clearTesting: true,
        testResultMessage: res.ok ? '✅ ${res.message}' : '❌ ${res.message}',
      );
    } catch (e) {
      state = state.copyWith(
        clearTesting: true,
        testResultMessage: '❌ 测试失败：$e',
      );
    }
  }

  Future<AiSelfTestResultModel?> selfTestProvider(String id) async {
    state = state.copyWith(
      selfTestingId: id,
      clearError: true,
      clearSelfTest: true,
    );
    try {
      final res = await _repo.selfTestAiProvider(id);
      state = state.copyWith(
        clearSelfTesting: true,
        lastSelfTest: res,
      );
      return res;
    } catch (e) {
      final fallback = AiSelfTestResultModel(
        providerId: id,
        ok: false,
        visionSupported: false,
        gradingJsonOk: false,
        modelTested: '',
        latencyMs: 0,
        summary: '识图与判卷自测请求失败：$e',
      );
      state = state.copyWith(
        clearSelfTesting: true,
        lastSelfTest: fallback,
      );
      return fallback;
    }
  }

  Future<DetectVisionModelsResultModel?> detectVisionModels(
    String id, {
    bool applyRecommended = true,
  }) async {
    state = state.copyWith(
      detectingVisionId: id,
      clearError: true,
      clearVisionDetect: true,
    );
    try {
      final res = await _repo.detectVisionModels(
        id,
        applyRecommended: applyRecommended,
      );
      if (res.ok) {
        await load();
      }
      state = state.copyWith(
        clearDetectingVision: true,
        lastVisionDetect: res,
      );
      return res;
    } catch (e) {
      final fallback = DetectVisionModelsResultModel(
        providerId: id,
        ok: false,
        message: '筛选视觉切题模型失败：$e',
      );
      state = state.copyWith(
        clearDetectingVision: true,
        lastVisionDetect: fallback,
      );
      return fallback;
    }
  }
}

// ============================ Exams & Wrong Book State ============================

@immutable
class ExamsState {
  const ExamsState({
    this.papers = const [],
    this.activePaper,
    this.activeQuestion,
    this.mistakes = const [],
    this.catalog = const [],
    this.lastLookup,
    this.loading = false,
    this.grading = false,
    this.lookupLoading = false,
    this.followupLoading = false,
    this.gradingJobId,
    this.lookupJobId,
    this.followupJobId,
    this.errorMessage,
    this.statusBanner,
  });

  final List<ExamPaperSummaryModel> papers;
  final ExamPaperDetailModel? activePaper;
  final ExamQuestionModel? activeQuestion;
  final List<ExamQuestionModel> mistakes;
  final List<QuestionCatalogItemModel> catalog;
  final NotebookLookupResultModel? lastLookup;
  final bool loading;
  final bool grading;
  final bool lookupLoading;
  final bool followupLoading;
  final String? gradingJobId;
  final String? lookupJobId;
  final String? followupJobId;
  final String? errorMessage;
  final String? statusBanner;

  ExamsState copyWith({
    List<ExamPaperSummaryModel>? papers,
    ExamPaperDetailModel? activePaper,
    bool clearActivePaper = false,
    ExamQuestionModel? activeQuestion,
    bool clearActiveQuestion = false,
    List<ExamQuestionModel>? mistakes,
    List<QuestionCatalogItemModel>? catalog,
    NotebookLookupResultModel? lastLookup,
    bool clearLookup = false,
    bool? loading,
    bool? grading,
    bool? lookupLoading,
    bool? followupLoading,
    String? gradingJobId,
    bool clearGradingJobId = false,
    String? lookupJobId,
    bool clearLookupJobId = false,
    String? followupJobId,
    bool clearFollowupJobId = false,
    String? errorMessage,
    bool clearError = false,
    String? statusBanner,
    bool clearBanner = false,
  }) {
    return ExamsState(
      papers: papers ?? this.papers,
      activePaper:
          clearActivePaper ? null : (activePaper ?? this.activePaper),
      activeQuestion: clearActiveQuestion
          ? null
          : (activeQuestion ?? this.activeQuestion),
      mistakes: mistakes ?? this.mistakes,
      catalog: catalog ?? this.catalog,
      lastLookup: clearLookup ? null : (lastLookup ?? this.lastLookup),
      loading: loading ?? this.loading,
      grading: grading ?? this.grading,
      lookupLoading: lookupLoading ?? this.lookupLoading,
      followupLoading: followupLoading ?? this.followupLoading,
      gradingJobId: clearGradingJobId
          ? null
          : (gradingJobId ?? this.gradingJobId),
      lookupJobId:
          clearLookupJobId ? null : (lookupJobId ?? this.lookupJobId),
      followupJobId: clearFollowupJobId
          ? null
          : (followupJobId ?? this.followupJobId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusBanner: clearBanner ? null : (statusBanner ?? this.statusBanner),
    );
  }
}

final examsProvider = NotifierProvider<ExamsNotifier, ExamsState>(
  ExamsNotifier.new,
);

class ExamsNotifier extends Notifier<ExamsState> {
  @override
  ExamsState build() {
    final (authStatus, isPreview) =
        ref.watch(authProvider.select((a) => (a.status, a.isPreviewMode)));
    if (isPreview) {
      return _buildPreviewState();
    }
    if (authStatus == AuthStatus.authenticated) {
      Future.microtask(loadInitial);
    }
    return const ExamsState();
  }

  ExamsRepository get _repo => ref.read(examsRepositoryProvider);
  bool get _isPreview => ref.read(authProvider).isPreviewMode;

  Future<void> loadInitial() async {
    if (_isPreview) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final papers = await _repo.listPapers();
      final mistakes = await _repo.listMistakes();
      List<QuestionCatalogItemModel> catalog = const [];
      try {
        catalog = await _repo.listQuestionCatalog();
      } catch (_) {}
      state = state.copyWith(
        papers: papers,
        mistakes: mistakes,
        catalog: catalog,
        loading: false,
      );
      if (papers.isNotEmpty) {
        final targetId = papers.any((p) => p.id == state.activePaper?.id)
            ? state.activePaper!.id
            : papers.first.id;
        await openPaper(targetId);
      } else {
        state = state.copyWith(
          clearActivePaper: true,
          clearActiveQuestion: true,
        );
      }
    } catch (e) {
      state = state.copyWith(loading: false, errorMessage: e.toString());
    }
  }

  Future<void> openPaper(String paperId) async {
    if (_isPreview) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final detail = await _repo.getPaperDetail(paperId);
      state = state.copyWith(activePaper: detail, loading: false);
      if (detail.questions.isNotEmpty) {
        final qId = detail.questions.any((q) => q.id == state.activeQuestion?.id)
            ? state.activeQuestion!.id
            : detail.questions.first.id;
        await selectQuestion(qId);
      } else {
        state = state.copyWith(clearActiveQuestion: true);
      }
    } catch (e) {
      state = state.copyWith(loading: false, errorMessage: e.toString());
    }
  }

  Future<void> selectQuestion(String questionId) async {
    if (_isPreview) {
      final q = state.activePaper?.questions
          .where((e) => e.id == questionId)
          .firstOrNull;
      if (q != null) state = state.copyWith(activeQuestion: q);
      return;
    }
    try {
      final detail = await _repo.getQuestionDetail(questionId);
      state = state.copyWith(activeQuestion: detail);
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<ExamPaperDetailModel?> uploadPaper({
    required String title,
    required String subject,
    required String answerKeyText,
    required List<(String filename, Uint8List bytes)> files,
    List<(String filename, Uint8List bytes)> answerKeyFiles = const [],
    void Function(int sent, int total)? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      var created = await _repo.uploadPaper(
        title: title,
        subject: subject,
        answerKeyText: answerKeyText,
        files: files,
        onSendProgress: onSendProgress,
        cancelToken: cancelToken,
      );
      var banner = '已上传 ${created.pageCount} 页扫描件并完成去阴影增强，请确认切题框';
      if (answerKeyFiles.isNotEmpty) {
        try {
          final akRes = await _repo.uploadPaperAnswerKeyFiles(
            created.id,
            files: answerKeyFiles,
            autoExtract: true,
          );
          created = akRes.paper;
          banner = '已上传 ${created.pageCount} 页试卷 · ${akRes.message}';
        } catch (_) {
          // Keep created paper even if answer key OCR fails
        }
      }
      final papers = await _repo.listPapers();
      state = state.copyWith(
        papers: papers,
        activePaper: created,
        clearActiveQuestion: true,
        loading: false,
        statusBanner: banner,
      );
      return created;
    } catch (e) {
      state = state.copyWith(loading: false, errorMessage: e.toString());
      return null;
    }
  }

  Future<void> seedDemoExam() async {
    if (_isPreview) {
      state = _buildPreviewState();
      return;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      final demo = await _repo.seedDemoExam();
      await loadInitial();
      await openPaper(demo.id);
      state = state.copyWith(
        statusBanner: '已导入演示试卷（含去阴影扫描图、切题结果与分步 AI 批改示例）',
      );
    } catch (e) {
      state = state.copyWith(loading: false, errorMessage: e.toString());
    }
  }

  Future<void> deletePaper(String paperId) async {
    if (_isPreview) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _repo.deletePaper(paperId);
      state = state.copyWith(
        clearActivePaper: true,
        clearActiveQuestion: true,
        statusBanner: '已删除试卷',
      );
      await loadInitial();
    } catch (e) {
      state = state.copyWith(loading: false, errorMessage: e.toString());
    }
  }

  Future<void> savePaperAnswerKey(String paperId, String answerKeyText) async {
    if (_isPreview) return;
    try {
      final updated =
          await _repo.updatePaper(paperId, answerKeyText: answerKeyText);
      state = state.copyWith(
        activePaper: updated,
        statusBanner: '已保存整卷参考答案',
      );
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<({ExamPaperDetailModel paper, String message})?>
      uploadPaperAnswerKeyFiles(
    String paperId, {
    required List<(String filename, Uint8List bytes)> files,
    bool autoExtract = true,
    String sectionName = '',
    String? jobId,
  }) async {
    if (_isPreview || files.isEmpty) return null;
    try {
      final res = await _repo.uploadPaperAnswerKeyFiles(
        paperId,
        files: files,
        autoExtract: autoExtract,
        sectionName: sectionName,
        jobId: jobId,
      );
      final papers = await _repo.listPapers();
      ExamQuestionModel? refreshedActiveQ = state.activeQuestion;
      if (refreshedActiveQ != null && refreshedActiveQ.paperId == paperId) {
        try {
          refreshedActiveQ =
              await _repo.getQuestionDetail(refreshedActiveQ.id);
        } catch (_) {}
      }
      state = state.copyWith(
        papers: papers,
        activePaper: res.paper,
        activeQuestion: refreshedActiveQ,
        statusBanner: res.message,
        clearError: true,
      );
      return (paper: res.paper, message: res.message);
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return null;
    }
  }

  Future<ExamPaperDetailModel?> deletePaperAnswerKeyImage(
    String paperId,
    int index,
  ) async {
    if (_isPreview) return null;
    try {
      final updated = await _repo.deletePaperAnswerKeyImage(paperId, index);
      state = state.copyWith(
        activePaper: updated,
        statusBanner: '已删除该张参考答案图片',
      );
      return updated;
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return null;
    }
  }

  Future<void> saveQuestionReferenceAnswer(
    String questionId,
    String refAnswer,
  ) async {
    if (_isPreview) return;
    try {
      final updated =
          await _repo.updateQuestion(questionId, referenceAnswer: refAnswer);
      state = state.copyWith(
        activeQuestion: updated,
        statusBanner: '已更新本题参考答案',
      );
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<void> updateQuestionMastery(
    String questionId, {
    bool? isWrongBook,
    String? masteryStatus,
  }) async {
    if (_isPreview) return;
    try {
      final updated = await _repo.updateQuestion(
        questionId,
        isWrongBook: isWrongBook,
        masteryStatus: masteryStatus,
      );
      final mistakes = await _repo.listMistakes();
      state = state.copyWith(
        activeQuestion: state.activeQuestion?.id == questionId
            ? updated
            : state.activeQuestion,
        mistakes: mistakes,
        statusBanner: '已更新错题状态',
      );
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  String _newJobId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}';

  Future<AiLiveStageSnapshot?> pollAiProgress(String jobId) {
    if (_isPreview) return Future.value(null);
    return _repo.fetchAiProgress(jobId);
  }

  Future<bool> submitForGrading({
    required String questionId,
    String answerText = '',
    String referenceAnswer = '',
    String correctedTranscription = '',
    double maxScore = 0.0,
    List<(String filename, Uint8List bytes)> answerImages = const [],
  }) async {
    if (_isPreview) {
      state = state.copyWith(statusBanner: '离线预览模式下无法调用外部 AI 接口，请登录后在设置中配置 BYOK Key');
      return false;
    }
    final jobId = _newJobId('grade');
    state = state.copyWith(
      grading: true,
      gradingJobId: jobId,
      clearError: true,
    );
    try {
      await _repo.gradeQuestion(
        questionId: questionId,
        answerText: answerText,
        referenceAnswer: referenceAnswer,
        correctedTranscription: correctedTranscription,
        maxScore: maxScore,
        jobId: jobId,
        answerImages: answerImages,
      );
      final refreshedQ = await _repo.getQuestionDetail(questionId);
      final mistakes = await _repo.listMistakes();
      final papers = await _repo.listPapers();
      state = state.copyWith(
        activeQuestion: refreshedQ,
        mistakes: mistakes,
        papers: papers,
        grading: false,
        clearGradingJobId: true,
        statusBanner: 'AI 分步批改完成！如发现转写有误可点击「纠偏重判」',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        grading: false,
        clearGradingJobId: true,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<bool> solveQuestionDirectly({
    required String questionId,
    String userPrompt = '',
    String referenceAnswer = '',
  }) async {
    if (_isPreview) {
      state = state.copyWith(statusBanner: '离线预览模式下无法调用外部 AI 接口，请登录后在设置中配置 BYOK Key');
      return false;
    }
    final jobId = _newJobId('solve');
    state = state.copyWith(
      grading: true,
      gradingJobId: jobId,
      clearError: true,
    );
    try {
      await _repo.solveQuestion(
        questionId: questionId,
        userPrompt: userPrompt,
        referenceAnswer: referenceAnswer,
        jobId: jobId,
      );
      final refreshedQ = await _repo.getQuestionDetail(questionId);
      final papers = await _repo.listPapers();
      state = state.copyWith(
        activeQuestion: refreshedQ,
        papers: papers,
        grading: false,
        clearGradingJobId: true,
        statusBanner: 'AI 详细解答已生成！你可以继续在下方追问或一键转为 FSRS 闪卡',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        grading: false,
        clearGradingJobId: true,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<bool> runNotebookLookup({
    String query = '',
    String mode = 'grade',
    bool includeNotes = true,
    double maxScore = 0.0,
    List<(String filename, Uint8List bytes)> noteinImages = const [],
  }) async {
    if (_isPreview) {
      state = state.copyWith(
        statusBanner: '离线预览模式下无法调用外部 AI 接口，请登录后在设置中配置 BYOK Key',
      );
      return false;
    }
    final jobId = _newJobId('lookup');
    state = state.copyWith(
      lookupLoading: true,
      lookupJobId: jobId,
      clearError: true,
    );
    try {
      final res = await _repo.notebookLookup(
        query: query,
        mode: mode,
        includeNotes: includeNotes,
        maxScore: maxScore,
        jobId: jobId,
        noteinImages: noteinImages,
      );
      final mistakes = await _repo.listMistakes();
      final papers = await _repo.listPapers();
      final catalog = await _repo.listQuestionCatalog();
      state = state.copyWith(
        lastLookup: res,
        activeQuestion: res.matchedQuestion,
        mistakes: mistakes,
        papers: papers,
        catalog: catalog,
        lookupLoading: false,
        clearLookupJobId: true,
        statusBanner: res.tokenSavingsNote,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        lookupLoading: false,
        clearLookupJobId: true,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<void> sendFollowup(String attemptId, String message) async {
    if (_isPreview || message.trim().isEmpty) return;
    final jobId = _newJobId('followup');
    state = state.copyWith(
      followupLoading: true,
      followupJobId: jobId,
      clearError: true,
    );
    try {
      await _repo.sendFollowup(
        attemptId: attemptId,
        message: message.trim(),
        jobId: jobId,
      );
      if (state.activeQuestion != null) {
        final refreshedQ =
            await _repo.getQuestionDetail(state.activeQuestion!.id);
        state = state.copyWith(
          activeQuestion: refreshedQ,
          followupLoading: false,
          clearFollowupJobId: true,
        );
      } else {
        state = state.copyWith(
          followupLoading: false,
          clearFollowupJobId: true,
        );
      }
    } catch (e) {
      state = state.copyWith(
        followupLoading: false,
        clearFollowupJobId: true,
        errorMessage: e.toString(),
      );
    }
  }

  Future<bool> convertToFlashcard({
    required String questionId,
    required String deckName,
    required String kind,
    required String front,
    required String back,
    required String extra,
    required List<String> tags,
    bool attachQuestionImage = true,
  }) async {
    if (_isPreview) {
      state = state.copyWith(statusBanner: '预览模式：已模拟生成拾遗闪卡');
      return true;
    }
    try {
      final count = await _repo.convertQuestionToFlashcard(
        questionId: questionId,
        deckName: deckName,
        kind: kind,
        front: front,
        back: back,
        extra: extra,
        tags: tags,
        attachQuestionImage: attachQuestionImage,
      );
      // Refresh both Exams state AND Phase 2 Cards state so the new card appears immediately!
      final refreshedQ = await _repo.getQuestionDetail(questionId);
      final mistakes = await _repo.listMistakes();
      await ref.read(cardsProvider.notifier).syncNow(silent: true);
      state = state.copyWith(
        activeQuestion: state.activeQuestion?.id == questionId
            ? refreshedQ
            : state.activeQuestion,
        mistakes: mistakes,
        statusBanner: '已生成 $count 张拾遗 FSRS 闪卡并加入「$deckName」',
      );
      return true;
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return false;
    }
  }

  void clearBanner() => state = state.copyWith(clearBanner: true);

  ExamsState _buildPreviewState() {
    final demoAttempt = ExamAttemptModel(
      id: 'preview-att-1',
      questionId: 'preview-q-1',
      answerText: r'分部积分 -> (1/2)e^2 - (1/4)e^2 = (1/4)e^2',
      answerImageUrls: const [],
      aiTranscribedAnswer:
          r'设 u = x, dv = e^{2x}dx，得 (1/2)x e^{2x}|_0^1 - (1/2)\int_0^1 e^{2x}dx = (1/4)e^2',
      verdict: 'partial',
      score: 6.0,
      maxScore: 10.0,
      summary: '分部积分思路正确，但在最后代入下限 x=0 时漏掉了 e^0 = 1。',
      stepsAnalysis: const [
        StepAnalysisModel(
          step: '步骤 1：选取分部积分 u 与 dv',
          status: 'correct',
          studentWork: 'u = x, dv = e^{2x}dx => v = (1/2)e^{2x}',
          comment: '凑微分准确无误。',
        ),
        StepAnalysisModel(
          step: '步骤 2：代入上下限求值',
          status: 'error',
          studentWork: '-(1/4)e^{2x}|_0^1 = -(1/4)e^2',
          comment: '遗漏了下限 x=0 处的非零项 e^0 = 1，正确应为 -(1/4)(e^2 - 1)。',
        ),
      ],
      standardSolutionMd:
          r'I = (1/2)e^2 - (1/4)(e^2 - 1) = (e^2 + 1) / 4',
      mistakeTags: const ['符号错误', '边界代入失误'],
      suggestedFlashcard: const FlashcardDraftModel(
        kind: 'basic',
        front: r'分部积分计算定积分 \(\int_0^1 x e^{2x}\,dx\) 时最易漏掉的边界陷阱是什么？',
        back: r'下限 \(x=0\) 时 \(e^0 = 1 \neq 0\)，正确结果为 \(\frac{e^2+1}{4}\)。',
        extra: '指数与余弦函数在 0 点均为 1。',
        tags: ['高等数学', '定积分', '错题提炼'],
      ),
      aiModelUsed: 'preview-demo',
      createdAt: DateTime(2026, 12, 29),
    );

    final q1 = ExamQuestionModel(
      id: 'preview-q-1',
      paperId: 'preview-paper-1',
      questionCode: 'PRE-1',
      paperTitle: '高等数学期末模拟卷（离线预览）',
      subject: '高等数学',
      questionNo: '1',
      sortOrder: 1,
      questionType: 'calculation',
      ocrMarkdown: r'计算定积分：\[I = \int_0^1 x e^{2x}\,dx\]',
      referenceAnswer: r'\(\frac{e^2 + 1}{4}\)',
      isWrongBook: true,
      mistakeTags: const ['符号错误', '边界代入失误'],
      masteryStatus: 'wrong',
      attemptCount: 1,
      latestVerdict: 'partial',
      latestScore: 6.0,
      latestMaxScore: 10.0,
      attempts: [demoAttempt],
    );

    final q2 = const ExamQuestionModel(
      id: 'preview-q-2',
      paperId: 'preview-paper-1',
      questionCode: 'PRE-2',
      paperTitle: '高等数学期末模拟卷（离线预览）',
      subject: '高等数学',
      questionNo: '2',
      sortOrder: 2,
      questionType: 'calculation',
      ocrMarkdown:
          r'\(2\,\text{mol}\) 单原子理想气体在 \(T = 300\,\text{K}\) 下由 \(2.0\,\text{L}\) 等温膨胀至 \(6.0\,\text{L}\)，求功 \(A\) 与吸热 \(Q\)。',
      referenceAnswer: r'\(A = Q = \nu RT \ln(V_2/V_1) \approx 5480\,\text{J}, \Delta E = 0\)',
      masteryStatus: 'unattempted',
    );

    final paperSummary = const ExamPaperSummaryModel(
      id: 'preview-paper-1',
      paperCode: 'PRE',
      title: '高等数学期末模拟卷（离线预览）',
      subject: '高等数学',
      status: 'ready',
      pageCount: 1,
      questionCount: 2,
      wrongCount: 1,
      hasAnswerKey: true,
    );

    final paperDetail = ExamPaperDetailModel(
      id: 'preview-paper-1',
      paperCode: 'PRE',
      title: '高等数学期末模拟卷（离线预览）',
      subject: '高等数学',
      status: 'ready',
      answerKeyText: '第1题：(e^2+1)/4；第2题：5480 J',
      pageCount: 1,
      questionCount: 2,
      pages: const [],
      questions: [q1, q2],
    );

    return ExamsState(
      papers: [paperSummary],
      activePaper: paperDetail,
      activeQuestion: q1,
      mistakes: [q1],
      catalog: const [
        QuestionCatalogItemModel(
          questionId: 'preview-q-1',
          questionCode: 'PRE-1',
          paperId: 'preview-paper-1',
          paperCode: 'PRE',
          paperTitle: '高等数学期末模拟卷（离线预览）',
          subject: '高等数学',
          questionNo: '1',
          ocrSnippet: '计算定积分 I = ∫₀¹ x e^(2x) dx',
          hasReferenceAnswer: true,
        ),
        QuestionCatalogItemModel(
          questionId: 'preview-q-2',
          questionCode: 'PRE-2',
          paperId: 'preview-paper-1',
          paperCode: 'PRE',
          paperTitle: '高等数学期末模拟卷（离线预览）',
          subject: '高等数学',
          questionNo: '2',
          ocrSnippet: '2 mol 单原子理想气体等温膨胀求功与吸热',
          hasReferenceAnswer: true,
        ),
      ],
    );
  }
}
