import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../models/exam_models.dart';
import '../widgets/ai_live_progress_card.dart';

class ExamsRepository {
  ExamsRepository(this._api);

  final ShiyiApiClient _api;

  // ============================ AI Providers (BYOK) ============================

  Future<List<AiProviderModel>> listAiProviders() async {
    try {
      final resp = await _api.dio.get<List<dynamic>>('/ai-providers');
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AiProviderModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<({bool ok, String message, List<String> models, String endpointUsed})>
      probeAiProvider({
    required String protocol,
    required String baseUrl,
    String apiKey = '',
    String? providerId,
  }) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/ai-providers/probe',
        data: {
          'protocol': protocol,
          'base_url': baseUrl,
          'api_key': apiKey,
          if (providerId != null && providerId.isNotEmpty)
            'provider_id': providerId,
        },
        options: Options(receiveTimeout: const Duration(seconds: 40)),
      );
      final data = resp.data ?? const {};
      return (
        ok: data['ok'] as bool? ?? false,
        message: data['message'] as String? ?? '',
        models: (data['models'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList(),
        endpointUsed: data['endpoint_used'] as String? ?? '',
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<AiProviderModel> createAiProvider({
    required String name,
    required String protocol,
    required String baseUrl,
    required String apiKey,
    Map<String, String> modelRouting = const {},
    List<String> availableModels = const [],
    bool isDefault = true,
    bool isShared = false,
  }) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/ai-providers',
        data: {
          'name': name,
          'protocol': protocol,
          'base_url': baseUrl,
          'api_key': apiKey,
          'model_routing': {
            'crop': modelRouting['crop'] ?? '',
            'grade': modelRouting['grade'] ?? '',
            'flashcard': modelRouting['flashcard'] ?? '',
          },
          'available_models': availableModels,
          'is_default': isDefault,
          'is_shared': isShared,
        },
      );
      return AiProviderModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<AiProviderModel> updateAiProvider(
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
    try {
      final body = <String, dynamic>{
        'name': ?name,
        'protocol': ?protocol,
        'base_url': ?baseUrl,
        if (apiKey != null && apiKey.trim().isNotEmpty) 'api_key': apiKey.trim(),
        if (modelRouting != null)
          'model_routing': {
            'crop': modelRouting['crop'] ?? '',
            'grade': modelRouting['grade'] ?? '',
            'flashcard': modelRouting['flashcard'] ?? '',
          },
        'available_models': ?availableModels,
        'is_default': ?isDefault,
        'is_shared': ?isShared,
      };
      final resp = await _api.dio.patch<Map<String, dynamic>>(
        '/ai-providers/$id',
        data: body,
      );
      return AiProviderModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> deleteAiProvider(String id) async {
    try {
      await _api.dio.delete<void>('/ai-providers/$id');
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<({bool ok, String message, List<String> models, String endpointUsed})>
      refreshAiProviderModels(String id) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/ai-providers/$id/models',
        options: Options(receiveTimeout: const Duration(seconds: 40)),
      );
      final data = resp.data ?? const {};
      return (
        ok: data['ok'] as bool? ?? false,
        message: data['message'] as String? ?? '',
        models: (data['models'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList(),
        endpointUsed: data['endpoint_used'] as String? ?? '',
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<({bool ok, String message, String modelTested, List<String> models})>
      testAiProvider(
    String id,
  ) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/ai-providers/$id/test',
        options: Options(receiveTimeout: const Duration(seconds: 60)),
      );
      final data = resp.data ?? const {};
      return (
        ok: data['ok'] as bool? ?? false,
        message: data['message'] as String? ?? '',
        modelTested: data['model_tested'] as String? ?? '',
        models: (data['models'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList(),
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<AiSelfTestResultModel> selfTestAiProvider(String id) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/ai-providers/$id/self-test',
        options: Options(receiveTimeout: const Duration(seconds: 120)),
      );
      return AiSelfTestResultModel.fromJson(id, resp.data ?? const {});
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<DetectVisionModelsResultModel> detectVisionModels(
    String id, {
    bool applyRecommended = true,
  }) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/ai-providers/$id/detect-vision-models',
        queryParameters: {'apply_recommended': applyRecommended},
        options: Options(receiveTimeout: const Duration(seconds: 90)),
      );
      return DetectVisionModelsResultModel.fromJson(id, resp.data ?? const {});
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  // ============================ Exam Papers & Crops ============================

  Future<List<ExamPaperSummaryModel>> listPapers({String? subject}) async {
    try {
      final resp = await _api.dio.get<List<dynamic>>(
        '/exams/papers',
        queryParameters: {'subject': ?subject},
      );
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ExamPaperSummaryModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamPaperDetailModel> uploadPaper({
    required String title,
    required String subject,
    required String answerKeyText,
    required List<(String filename, Uint8List bytes)> files,
    void Function(int sent, int total)? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    try {
      final form = FormData();
      for (final (name, bytes) in files) {
        form.files.add(
          MapEntry('files', MultipartFile.fromBytes(bytes, filename: name)),
        );
      }
      form.fields.addAll([
        MapEntry('title', title),
        MapEntry('subject', subject),
        MapEntry('answer_key_text', answerKeyText),
      ]);
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/papers',
        data: form,
        onSendProgress: onSendProgress,
        cancelToken: cancelToken,
        options: Options(
          sendTimeout: const Duration(seconds: 240),
          receiveTimeout: const Duration(seconds: 300),
        ),
      );
      return ExamPaperDetailModel.fromJson(resp.data!);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        throw const ApiException('已取消上传');
      }
      throw ShiyiApiClient.mapDioError(e);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamPaperDetailModel> getPaperDetail(String paperId) async {
    try {
      final resp = await _api.dio.get<Map<String, dynamic>>(
        '/exams/papers/$paperId',
      );
      return ExamPaperDetailModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamPaperDetailModel> updatePaper(
    String paperId, {
    String? title,
    String? subject,
    String? answerKeyText,
  }) async {
    try {
      final resp = await _api.dio.patch<Map<String, dynamic>>(
        '/exams/papers/$paperId',
        data: {
          'title': ?title,
          'subject': ?subject,
          'answer_key_text': ?answerKeyText,
        },
      );
      return ExamPaperDetailModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> deletePaper(String paperId) async {
    try {
      await _api.dio.delete<void>('/exams/papers/$paperId');
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<AiLiveStageSnapshot?> fetchAiProgress(String jobId) async {
    if (jobId.isEmpty) return null;
    try {
      final resp = await _api.dio.get<Map<String, dynamic>>(
        '/exams/ai-progress/$jobId',
        options: Options(receiveTimeout: const Duration(seconds: 6)),
      );
      final data = resp.data ?? const {};
      if (data['found'] != true) return null;
      return AiLiveStageSnapshot(
        phase: data['phase'] as String? ?? 'preparing',
        stage: data['stage'] as String? ?? '',
        model: data['model'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  Future<
      ({
        bool usedAi,
        String modelUsed,
        List<ExamPageModel> pages,
        String pageRole,
        int skippedKnowledgePages,
        int answerPagesProcessed,
        int answersExtracted,
        int answersMatched,
        String detectedSection,
        String message,
      })> autoCropPaper(
    String paperId, {
    String? providerId,
    String? pageId,
    String? previousSection,
    String? jobId,
  }) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/papers/$paperId/auto-crop',
        queryParameters: {
          'provider_id': ?providerId,
          'page_id': ?pageId,
          if (previousSection != null && previousSection.trim().isNotEmpty)
            'previous_section': previousSection.trim(),
        },
        options: Options(
          receiveTimeout: const Duration(seconds: 120),
          headers: {
            if (jobId != null && jobId.isNotEmpty) 'X-Shiyi-Job-Id': jobId,
          },
        ),
      );
      final data = resp.data ?? const {};
      return (
        usedAi: data['used_ai'] as bool? ?? false,
        modelUsed: data['model_used'] as String? ?? '',
        pages: (data['pages'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ExamPageModel.fromJson)
            .toList(),
        pageRole: data['page_role'] as String? ?? 'questions',
        skippedKnowledgePages:
            (data['skipped_knowledge_pages'] as num?)?.toInt() ?? 0,
        answerPagesProcessed:
            (data['answer_pages_processed'] as num?)?.toInt() ?? 0,
        answersExtracted: (data['answers_extracted'] as num?)?.toInt() ?? 0,
        answersMatched: (data['answers_matched'] as num?)?.toInt() ?? 0,
        detectedSection: data['detected_section'] as String? ?? '',
        message: data['message'] as String? ?? '',
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<
      ({
        ExamPaperDetailModel paper,
        int imagesAdded,
        int answersExtracted,
        int answersMatched,
        String message,
      })> uploadPaperAnswerKeyFiles(
    String paperId, {
    required List<(String filename, Uint8List bytes)> files,
    bool autoExtract = true,
    String sectionName = '',
    String? jobId,
  }) async {
    try {
      final form = FormData();
      for (final (name, bytes) in files) {
        form.files.add(
          MapEntry('files', MultipartFile.fromBytes(bytes, filename: name)),
        );
      }
      form.fields.addAll([
        MapEntry('auto_extract', autoExtract ? 'true' : 'false'),
        MapEntry('section_name', sectionName),
      ]);
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/papers/$paperId/answer-key/upload',
        data: form,
        options: Options(
          sendTimeout: const Duration(seconds: 180),
          receiveTimeout: const Duration(seconds: 240),
          headers: {
            if (jobId != null && jobId.isNotEmpty) 'X-Shiyi-Job-Id': jobId,
          },
        ),
      );
      final data = resp.data ?? const {};
      return (
        paper: ExamPaperDetailModel.fromJson(
          (data['paper'] as Map<String, dynamic>?) ?? const {},
        ),
        imagesAdded: (data['images_added'] as num?)?.toInt() ?? 0,
        answersExtracted: (data['answers_extracted'] as num?)?.toInt() ?? 0,
        answersMatched: (data['answers_matched'] as num?)?.toInt() ?? 0,
        message: data['message'] as String? ?? '已上传参考答案图片',
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamPaperDetailModel> deletePaperAnswerKeyImage(
    String paperId,
    int index,
  ) async {
    try {
      final resp = await _api.dio.delete<Map<String, dynamic>>(
        '/exams/papers/$paperId/answer-key/images/$index',
      );
      return ExamPaperDetailModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamPaperDetailModel> confirmCrops(
    String paperId,
    Map<String, List<DraftCropBoxModel>> boxesByPageId,
  ) async {
    try {
      final pagesPayload = boxesByPageId.entries
          .map(
            (e) => {
              'page_id': e.key,
              'boxes': e.value.map((b) => b.toJson()).toList(),
            },
          )
          .toList();
      final resp = await _api.dio.put<Map<String, dynamic>>(
        '/exams/papers/$paperId/crops',
        data: {'pages': pagesPayload},
        options: Options(receiveTimeout: const Duration(seconds: 120)),
      );
      return ExamPaperDetailModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamPaperDetailModel> seedDemoExam() async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/seed-demo',
      );
      return ExamPaperDetailModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  // ============================ Questions, Grading & Mistakes ============================

  Future<ExamQuestionModel> getQuestionDetail(String questionId) async {
    try {
      final resp = await _api.dio.get<Map<String, dynamic>>(
        '/exams/questions/$questionId',
      );
      return ExamQuestionModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamQuestionModel> updateQuestion(
    String questionId, {
    String? referenceAnswer,
    bool? isWrongBook,
    String? masteryStatus,
    List<String>? mistakeTags,
  }) async {
    try {
      final resp = await _api.dio.patch<Map<String, dynamic>>(
        '/exams/questions/$questionId',
        data: {
          'reference_answer': ?referenceAnswer,
          'is_wrong_book': ?isWrongBook,
          'mastery_status': ?masteryStatus,
          'mistake_tags': ?mistakeTags,
        },
      );
      return ExamQuestionModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamAttemptModel> gradeQuestion({
    required String questionId,
    String answerText = '',
    String referenceAnswer = '',
    String correctedTranscription = '',
    double maxScore = 0.0,
    String? providerId,
    String? jobId,
    List<(String filename, Uint8List bytes)> answerImages = const [],
  }) async {
    try {
      final form = FormData();
      for (final (name, bytes) in answerImages) {
        form.files.add(
          MapEntry(
            'answer_images',
            MultipartFile.fromBytes(bytes, filename: name),
          ),
        );
      }
      form.fields.addAll([
        MapEntry('answer_text', answerText),
        MapEntry('reference_answer', referenceAnswer),
        MapEntry('corrected_transcription', correctedTranscription),
        MapEntry('max_score', maxScore.toString()),
        if (providerId != null && providerId.isNotEmpty)
          MapEntry('provider_id', providerId),
      ]);
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/questions/$questionId/grade',
        data: form,
        options: Options(
          sendTimeout: const Duration(seconds: 120),
          receiveTimeout: const Duration(seconds: 180),
          headers: {
            if (jobId != null && jobId.isNotEmpty) 'X-Shiyi-Job-Id': jobId,
          },
        ),
      );
      return ExamAttemptModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamAttemptModel> solveQuestion({
    required String questionId,
    String userPrompt = '',
    String referenceAnswer = '',
    String? providerId,
    String? jobId,
  }) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/questions/$questionId/solve',
        data: {
          'user_prompt': userPrompt,
          'reference_answer': referenceAnswer,
          if (providerId != null && providerId.isNotEmpty)
            'provider_id': providerId,
        },
        options: Options(
          receiveTimeout: const Duration(seconds: 180),
          headers: {
            if (jobId != null && jobId.isNotEmpty) 'X-Shiyi-Job-Id': jobId,
          },
        ),
      );
      return ExamAttemptModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ExamAttemptModel> sendFollowup({
    required String attemptId,
    required String message,
    String? providerId,
    String? jobId,
  }) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/attempts/$attemptId/followup',
        data: {
          'message': message,
          'provider_id': ?providerId,
        },
        options: Options(
          receiveTimeout: const Duration(seconds: 120),
          headers: {
            if (jobId != null && jobId.isNotEmpty) 'X-Shiyi-Job-Id': jobId,
          },
        ),
      );
      return ExamAttemptModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<ExamQuestionModel>> listMistakes({
    String? subject,
    String? masteryStatus,
  }) async {
    try {
      final resp = await _api.dio.get<List<dynamic>>(
        '/exams/mistakes',
        queryParameters: {
          'subject': ?subject,
          'mastery_status': ?masteryStatus,
        },
      );
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ExamQuestionModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<FlashcardDraftModel> fetchFlashcardDraft(String questionId) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/questions/$questionId/flashcard-draft',
      );
      return FlashcardDraftModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<int> convertQuestionToFlashcard({
    required String questionId,
    required String deckName,
    required String kind,
    required String front,
    required String back,
    String extra = '',
    List<String> tags = const [],
    bool attachQuestionImage = true,
  }) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/questions/$questionId/to-flashcard',
        data: {
          'deck_name': deckName,
          'kind': kind,
          'front': front,
          'back': back,
          'extra': extra,
          'tags': tags,
          'attach_question_image': attachQuestionImage,
        },
      );
      return (resp.data?['cards_created'] as num?)?.toInt() ?? 1;
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  // ============================ Low-Token Notebook Lookup (Notein / Offline) ============================

  Future<List<QuestionCatalogItemModel>> listQuestionCatalog() async {
    try {
      final resp = await _api.dio.get<List<dynamic>>('/exams/catalog');
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QuestionCatalogItemModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<NotebookLookupResultModel> notebookLookup({
    String query = '',
    String mode = 'grade',
    bool includeNotes = true,
    double maxScore = 0.0,
    String? providerId,
    String? jobId,
    List<(String filename, Uint8List bytes)> noteinImages = const [],
  }) async {
    try {
      final form = FormData();
      for (final (name, bytes) in noteinImages) {
        form.files.add(
          MapEntry(
            'notein_images',
            MultipartFile.fromBytes(bytes, filename: name),
          ),
        );
      }
      form.fields.addAll([
        MapEntry('query', query),
        MapEntry('mode', mode),
        MapEntry('include_notes', includeNotes ? 'true' : 'false'),
        MapEntry('max_score', maxScore.toString()),
        if (providerId != null && providerId.isNotEmpty)
          MapEntry('provider_id', providerId),
      ]);
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/exams/notebook-lookup',
        data: form,
        options: Options(
          sendTimeout: const Duration(seconds: 120),
          receiveTimeout: const Duration(seconds: 180),
          headers: {
            if (jobId != null && jobId.isNotEmpty) 'X-Shiyi-Job-Id': jobId,
          },
        ),
      );
      return NotebookLookupResultModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }
}
