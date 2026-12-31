import 'package:flutter/foundation.dart';

enum ModelVisionSupport { vision, textOnly, nonChat, unknown }

const _kNonChatPatterns = [
  'embedding',
  'embed',
  'rerank',
  'tts',
  'whisper',
  'asr',
  'paraformer',
  'cosyvoice',
  'sambert',
  'dall-e',
  'wanx',
  'flux',
  'stable-diffusion',
  'sdxl',
  'moderation',
  'bge-',
  'gte-',
];

const _kVisionPatterns = [
  'gemini',
  '-vl',
  '_vl',
  'vl-',
  'qvq',
  'omni',
  'vision',
  'gpt-4o',
  'gpt-4.1',
  'gpt-4.5',
  'gpt-5',
  'chatgpt-4o',
  'claude-3',
  'claude-sonnet',
  'claude-opus',
  'claude-haiku',
  'glm-4v',
  'glm-4.5v',
  'internvl',
  'pixtral',
  'llama-3.2-11b',
  'llama-3.2-90b',
  'llama-4',
  'doubao-1-5-vision',
  'doubao-vision',
  'step-1v',
  'minicpm-v',
  'grok-2-vision',
  'grok-3',
  'grok-4',
  'kimi-vl',
  'o1',
  'o3',
  'o4-mini',
];

const _kTextOnlyPatterns = [
  'deepseek-chat',
  'deepseek-reasoner',
  'deepseek-r1',
  'deepseek-v',
  'qwq',
  'qwen-turbo',
  'qwen-plus',
  'qwen-max',
  'qwen-long',
  'qwen2.5-',
  'qwen3-',
  'gpt-3.5',
  'text-davinci',
];

ModelVisionSupport classifyModelVision(
  String modelId, {
  String protocol = 'openai',
}) {
  final low = modelId.trim().toLowerCase();
  if (low.isEmpty) return ModelVisionSupport.unknown;
  if (_kNonChatPatterns.any(low.contains)) return ModelVisionSupport.nonChat;
  if (protocol == 'gemini') return ModelVisionSupport.vision;
  if (_kVisionPatterns.any(low.contains)) return ModelVisionSupport.vision;
  if (_kTextOnlyPatterns.any(low.contains)) return ModelVisionSupport.textOnly;
  return ModelVisionSupport.unknown;
}

String pickPreferredVisionModel(
  List<String> models, {
  String protocol = 'openai',
}) {
  final clean = models.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  if (clean.isEmpty) return '';
  final vision = clean
      .where((m) => classifyModelVision(m, protocol: protocol) == ModelVisionSupport.vision)
      .toList();
  if (vision.isNotEmpty) {
    int rank(String m) {
      final low = m.toLowerCase();
      if (low.contains('qvq') ||
          low.contains('omni') ||
          low.contains('thinking') ||
          low.contains('-ocr') ||
          low.contains('_ocr') ||
          low.contains('o1') ||
          low.contains('o3')) {
        return 4;
      }
      if (low.contains('qwen-vl-max') ||
          low.contains('qwen3-vl-plus') ||
          low.contains('qwen3-vl-max') ||
          low.contains('qwen2.5-vl-72b') ||
          low.contains('2.5-pro') ||
          low.contains('2.5-flash') ||
          low == 'gpt-4o' ||
          low.contains('gpt-4.1')) {
        return 0;
      }
      if (low.contains('vl-max') ||
          low.contains('vl-plus') ||
          low.contains('qwen2.5-vl') ||
          low.contains('qwen3-vl') ||
          low.contains('2.0-flash')) {
        return 1;
      }
      if (low.contains('vl') || low.contains('gemini') || low.contains('vision')) {
        return 2;
      }
      return 3;
    }

    vision.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.compareTo(b);
    });
    return vision.first;
  }
  final chat = clean
      .where((m) => classifyModelVision(m, protocol: protocol) != ModelVisionSupport.nonChat)
      .toList();
  return chat.isNotEmpty ? chat.first : clean.first;
}

String questionTypeLabel(String qtype) => switch (qtype) {
      'choice' => '选择题',
      'fill_blank' => '填空题',
      'proof' => '证明题',
      'short_answer' => '简答题',
      _ => '计算题',
    };

@immutable
class AiProviderModel {
  const AiProviderModel({
    required this.id,
    required this.name,
    required this.protocol,
    required this.baseUrl,
    required this.apiKeyHint,
    required this.modelRouting,
    this.availableModels = const [],
    required this.isDefault,
    required this.isShared,
    required this.isOwner,
  });

  final String id;
  final String name;
  final String protocol; // openai | gemini
  final String baseUrl;
  final String apiKeyHint;
  final Map<String, String> modelRouting;
  final List<String> availableModels;
  final bool isDefault;
  final bool isShared;
  final bool isOwner;

  String get gradeModel =>
      (modelRouting['grade'] ?? '').trim().isNotEmpty
          ? modelRouting['grade']!.trim()
          : (availableModels.isNotEmpty ? availableModels.first : '未选择模型');

  String get cropModel =>
      (modelRouting['crop'] ?? '').trim().isNotEmpty
          ? modelRouting['crop']!.trim()
          : gradeModel;

  String get flashcardModel =>
      (modelRouting['flashcard'] ?? '').trim().isNotEmpty
          ? modelRouting['flashcard']!.trim()
          : gradeModel;

  factory AiProviderModel.fromJson(Map<String, dynamic> json) {
    final routing = (json['model_routing'] as Map<String, dynamic>?) ?? const {};
    final models = (json['available_models'] as List<dynamic>? ?? const [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return AiProviderModel(
      id: json['id'] as String,
      name: json['name'] as String,
      protocol: json['protocol'] as String? ?? 'openai',
      baseUrl: json['base_url'] as String? ?? '',
      apiKeyHint: json['api_key_hint'] as String? ?? '***',
      modelRouting: routing.map((k, v) => MapEntry(k, v.toString())),
      availableModels: models,
      isDefault: json['is_default'] as bool? ?? false,
      isShared: json['is_shared'] as bool? ?? false,
      isOwner: json['is_owner'] as bool? ?? true,
    );
  }
}

@immutable
class AiSelfTestResultModel {
  const AiSelfTestResultModel({
    required this.providerId,
    required this.ok,
    required this.visionSupported,
    required this.gradingJsonOk,
    required this.modelTested,
    required this.latencyMs,
    required this.summary,
    this.sampleVerdict = '',
    this.sampleScore,
    this.visionError = '',
  });

  final String providerId;
  final bool ok;
  final bool visionSupported;
  final bool gradingJsonOk;
  final String modelTested;
  final int latencyMs;
  final String summary;
  final String sampleVerdict;
  final double? sampleScore;
  final String visionError;

  factory AiSelfTestResultModel.fromJson(
    String providerId,
    Map<String, dynamic> json,
  ) {
    return AiSelfTestResultModel(
      providerId: providerId,
      ok: json['ok'] as bool? ?? false,
      visionSupported: json['vision_supported'] as bool? ?? false,
      gradingJsonOk: json['grading_json_ok'] as bool? ?? false,
      modelTested: json['model_tested'] as String? ?? '',
      latencyMs: (json['latency_ms'] as num?)?.toInt() ?? 0,
      summary: json['summary'] as String? ?? '',
      sampleVerdict: json['sample_verdict'] as String? ?? '',
      sampleScore: (json['sample_score'] as num?)?.toDouble(),
      visionError: json['vision_error'] as String? ?? '',
    );
  }
}

@immutable
class VisionProbeItemModel {
  const VisionProbeItemModel({
    required this.model,
    required this.visionSupported,
    this.latencyMs = 0,
    this.error = '',
  });

  final String model;
  final bool visionSupported;
  final int latencyMs;
  final String error;

  factory VisionProbeItemModel.fromJson(Map<String, dynamic> json) {
    return VisionProbeItemModel(
      model: json['model'] as String? ?? '',
      visionSupported: json['vision_supported'] as bool? ?? false,
      latencyMs: (json['latency_ms'] as num?)?.toInt() ?? 0,
      error: json['error'] as String? ?? '',
    );
  }
}

@immutable
class DetectVisionModelsResultModel {
  const DetectVisionModelsResultModel({
    required this.providerId,
    required this.ok,
    this.visionModels = const [],
    this.recommendedCropModel = '',
    this.recommendedGradeModel = '',
    this.probed = const [],
    this.message = '',
  });

  final String providerId;
  final bool ok;
  final List<String> visionModels;
  final String recommendedCropModel;
  final String recommendedGradeModel;
  final List<VisionProbeItemModel> probed;
  final String message;

  factory DetectVisionModelsResultModel.fromJson(
    String providerId,
    Map<String, dynamic> json,
  ) {
    return DetectVisionModelsResultModel(
      providerId: providerId,
      ok: json['ok'] as bool? ?? false,
      visionModels: (json['vision_models'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      recommendedCropModel: json['recommended_crop_model'] as String? ?? '',
      recommendedGradeModel: json['recommended_grade_model'] as String? ?? '',
      probed: (json['probed'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(VisionProbeItemModel.fromJson)
          .toList(),
      message: json['message'] as String? ?? '',
    );
  }
}

@immutable
class DraftCropBoxModel {
  const DraftCropBoxModel({
    required this.id,
    this.paperSection = '',
    required this.questionNo,
    this.questionType = 'calculation',
    this.maxScore = 0.0,
    required this.groupKey,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    this.label = '',
    this.referenceAnswer = '',
  });

  final String id;
  final String paperSection;
  final String questionNo;
  final String questionType;
  final double maxScore;
  final String groupKey;
  final int x1;
  final int y1;
  final int x2;
  final int y2;
  final String label;
  final String referenceAnswer;

  factory DraftCropBoxModel.fromJson(Map<String, dynamic> json) {
    return DraftCropBoxModel(
      id: json['id'] as String? ?? '',
      paperSection: json['paper_section'] as String? ?? '',
      questionNo: json['question_no']?.toString() ?? '1',
      questionType: json['question_type'] as String? ?? 'calculation',
      maxScore: (json['max_score'] as num?)?.toDouble() ?? 0.0,
      groupKey: json['group_key'] as String? ?? '',
      x1: (json['x1'] as num?)?.toInt() ?? 40,
      y1: (json['y1'] as num?)?.toInt() ?? 40,
      x2: (json['x2'] as num?)?.toInt() ?? 960,
      y2: (json['y2'] as num?)?.toInt() ?? 300,
      label: json['label'] as String? ?? '',
      referenceAnswer: json['reference_answer'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'paper_section': paperSection,
        'question_no': questionNo,
        'question_type': questionType,
        'max_score': maxScore,
        'group_key': groupKey,
        'x1': x1,
        'y1': y1,
        'x2': x2,
        'y2': y2,
        'label': label,
        'reference_answer': referenceAnswer,
      };

  DraftCropBoxModel copyWith({
    String? paperSection,
    String? questionNo,
    String? questionType,
    double? maxScore,
    String? groupKey,
    int? x1,
    int? y1,
    int? x2,
    int? y2,
    String? label,
    String? referenceAnswer,
  }) {
    return DraftCropBoxModel(
      id: id,
      paperSection: paperSection ?? this.paperSection,
      questionNo: questionNo ?? this.questionNo,
      questionType: questionType ?? this.questionType,
      maxScore: maxScore ?? this.maxScore,
      groupKey: groupKey ?? this.groupKey,
      x1: x1 ?? this.x1,
      y1: y1 ?? this.y1,
      x2: x2 ?? this.x2,
      y2: y2 ?? this.y2,
      label: label ?? this.label,
      referenceAnswer: referenceAnswer ?? this.referenceAnswer,
    );
  }
}

@immutable
class ExamPageModel {
  const ExamPageModel({
    required this.id,
    required this.pageNum,
    required this.width,
    required this.height,
    required this.rawUrl,
    required this.enhancedUrl,
    required this.previewUrl,
    required this.thumbUrl,
    this.draftBoxes = const [],
  });

  final String id;
  final int pageNum;
  final int width;
  final int height;
  final String rawUrl;
  final String enhancedUrl;
  final String previewUrl;
  final String thumbUrl;
  final List<DraftCropBoxModel> draftBoxes;

  factory ExamPageModel.fromJson(Map<String, dynamic> json) {
    return ExamPageModel(
      id: json['id'] as String,
      pageNum: (json['page_num'] as num?)?.toInt() ?? 1,
      width: (json['width'] as num?)?.toInt() ?? 1000,
      height: (json['height'] as num?)?.toInt() ?? 1400,
      rawUrl: json['raw_url'] as String? ?? '',
      enhancedUrl: json['enhanced_url'] as String? ?? '',
      previewUrl: json['preview_url'] as String? ?? '',
      thumbUrl: json['thumb_url'] as String? ?? '',
      draftBoxes: (json['draft_boxes'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DraftCropBoxModel.fromJson)
          .toList(),
    );
  }
}

@immutable
class ExamPaperSummaryModel {
  const ExamPaperSummaryModel({
    required this.id,
    this.paperCode = '',
    required this.title,
    required this.subject,
    required this.status,
    required this.pageCount,
    required this.questionCount,
    required this.wrongCount,
    required this.hasAnswerKey,
    this.coverThumbUrl,
  });

  final String id;
  final String paperCode;
  final String title;
  final String subject;
  final String status; // uploaded | reviewing_crops | ready
  final int pageCount;
  final int questionCount;
  final int wrongCount;
  final bool hasAnswerKey;
  final String? coverThumbUrl;

  String get displayCode {
    if (paperCode.isNotEmpty) return paperCode;
    final clean = id.replaceAll('-', '').toUpperCase();
    return clean.length >= 3 ? clean.substring(0, 3) : 'P00';
  }

  factory ExamPaperSummaryModel.fromJson(Map<String, dynamic> json) {
    return ExamPaperSummaryModel(
      id: json['id'] as String,
      paperCode: json['paper_code'] as String? ?? '',
      title: json['title'] as String,
      subject: json['subject'] as String? ?? '综合',
      status: json['status'] as String? ?? 'reviewing_crops',
      pageCount: (json['page_count'] as num?)?.toInt() ?? 0,
      questionCount: (json['question_count'] as num?)?.toInt() ?? 0,
      wrongCount: (json['wrong_count'] as num?)?.toInt() ?? 0,
      hasAnswerKey: json['has_answer_key'] as bool? ?? false,
      coverThumbUrl: json['cover_thumb_url'] as String?,
    );
  }
}

@immutable
class StepAnalysisModel {
  const StepAnalysisModel({
    required this.step,
    required this.status,
    this.studentWork = '',
    this.comment = '',
  });

  final String step;
  final String status; // correct | warning | error
  final String studentWork;
  final String comment;

  factory StepAnalysisModel.fromJson(Map<String, dynamic> json) {
    return StepAnalysisModel(
      step: json['step'] as String? ?? '',
      status: json['status'] as String? ?? 'correct',
      studentWork: json['student_work'] as String? ?? '',
      comment: json['comment'] as String? ?? '',
    );
  }
}

@immutable
class FollowupMessageModel {
  const FollowupMessageModel({
    required this.role,
    required this.content,
    required this.createdAt,
  });

  final String role; // user | assistant
  final String content;
  final String createdAt;

  factory FollowupMessageModel.fromJson(Map<String, dynamic> json) {
    return FollowupMessageModel(
      role: json['role'] as String? ?? 'assistant',
      content: json['content'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

@immutable
class FlashcardDraftModel {
  const FlashcardDraftModel({
    this.kind = 'basic',
    required this.front,
    this.back = '',
    this.extra = '',
    this.tags = const [],
  });

  final String kind;
  final String front;
  final String back;
  final String extra;
  final List<String> tags;

  factory FlashcardDraftModel.fromJson(Map<String, dynamic> json) {
    return FlashcardDraftModel(
      kind: json['kind'] as String? ?? 'basic',
      front: json['front'] as String? ?? '',
      back: json['back'] as String? ?? '',
      extra: json['extra'] as String? ?? '',
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

@immutable
class ExamAttemptModel {
  const ExamAttemptModel({
    required this.id,
    required this.questionId,
    required this.answerText,
    required this.answerImageUrls,
    required this.aiTranscribedAnswer,
    required this.verdict,
    required this.score,
    required this.maxScore,
    required this.summary,
    required this.stepsAnalysis,
    required this.standardSolutionMd,
    required this.mistakeTags,
    this.suggestedFlashcard,
    this.followups = const [],
    this.aiModelUsed = '',
    required this.createdAt,
  });

  final String id;
  final String questionId;
  final String answerText;
  final List<String> answerImageUrls;
  final String aiTranscribedAnswer;
  final String verdict; // correct | partial | wrong
  final double score;
  final double maxScore;
  final String summary;
  final List<StepAnalysisModel> stepsAnalysis;
  final String standardSolutionMd;
  final List<String> mistakeTags;
  final FlashcardDraftModel? suggestedFlashcard;
  final List<FollowupMessageModel> followups;
  final String aiModelUsed;
  final DateTime createdAt;

  factory ExamAttemptModel.fromJson(Map<String, dynamic> json) {
    return ExamAttemptModel(
      id: json['id'] as String,
      questionId: json['question_id'] as String,
      answerText: json['answer_text'] as String? ?? '',
      answerImageUrls: (json['answer_image_urls'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      aiTranscribedAnswer: json['ai_transcribed_answer'] as String? ?? '',
      verdict: json['verdict'] as String? ?? 'partial',
      score: (json['score'] as num?)?.toDouble() ?? 0.0,
      maxScore: (json['max_score'] as num?)?.toDouble() ?? 10.0,
      summary: json['summary'] as String? ?? '',
      stepsAnalysis: (json['steps_analysis'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(StepAnalysisModel.fromJson)
          .toList(),
      standardSolutionMd: json['standard_solution_md'] as String? ?? '',
      mistakeTags: (json['mistake_tags'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      suggestedFlashcard: json['suggested_flashcard'] is Map<String, dynamic>
          ? FlashcardDraftModel.fromJson(
              json['suggested_flashcard'] as Map<String, dynamic>,
            )
          : null,
      followups: (json['followups'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(FollowupMessageModel.fromJson)
          .toList(),
      aiModelUsed: json['ai_model_used'] as String? ?? '',
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

@immutable
class ExamQuestionModel {
  const ExamQuestionModel({
    required this.id,
    required this.paperId,
    this.questionCode = '',
    this.paperTitle = '',
    this.subject = '',
    this.sectionName = '',
    required this.questionNo,
    this.sortOrder = 0,
    this.questionType = 'calculation',
    this.maxScore = 0.0,
    this.croppedImageUrls = const [],
    this.ocrMarkdown = '',
    this.referenceAnswer = '',
    this.isWrongBook = false,
    this.mistakeTags = const [],
    this.masteryStatus = 'unattempted',
    this.linkedFlashcardNoteId,
    this.attemptCount = 0,
    this.latestVerdict,
    this.latestScore,
    this.latestMaxScore,
    this.attempts = const [],
  });

  final String id;
  final String paperId;
  final String questionCode;
  final String paperTitle;
  final String subject;
  final String sectionName;
  final String questionNo;
  final int sortOrder;
  final String questionType;
  final double maxScore;
  final List<String> croppedImageUrls;
  final String ocrMarkdown;
  final String referenceAnswer;
  final bool isWrongBook;
  final List<String> mistakeTags;
  final String masteryStatus;
  final String? linkedFlashcardNoteId;
  final int attemptCount;
  final String? latestVerdict;
  final double? latestScore;
  final double? latestMaxScore;
  final List<ExamAttemptModel> attempts;

  String get displayCode {
    if (questionCode.isNotEmpty) return questionCode;
    final clean = paperId.replaceAll('-', '').toUpperCase();
    final prefix = clean.length >= 3 ? clean.substring(0, 3) : 'Q00';
    return '$prefix-$questionNo';
  }

  String get questionTypeLabel => switch (questionType) {
        'choice' => '选择',
        'fill_blank' => '填空',
        'proof' => '证明',
        'short_answer' => '简答',
        _ => '计算',
      };

  String get maxScoreLabel {
    if (maxScore <= 0) return 'AI判分';
    final s = maxScore == maxScore.roundToDouble()
        ? maxScore.toInt().toString()
        : maxScore.toStringAsFixed(1);
    return '$s分';
  }

  factory ExamQuestionModel.fromJson(Map<String, dynamic> json) {
    return ExamQuestionModel(
      id: json['id'] as String,
      paperId: json['paper_id'] as String,
      questionCode: json['question_code'] as String? ?? '',
      paperTitle: json['paper_title'] as String? ?? '',
      subject: json['subject'] as String? ?? '',
      sectionName: json['section_name'] as String? ?? '',
      questionNo: json['question_no'] as String? ?? '1',
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      questionType: json['question_type'] as String? ?? 'calculation',
      maxScore: (json['max_score'] as num?)?.toDouble() ?? 0.0,
      croppedImageUrls: (json['cropped_image_urls'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      ocrMarkdown: json['ocr_markdown'] as String? ?? '',
      referenceAnswer: json['reference_answer'] as String? ?? '',
      isWrongBook: json['is_wrong_book'] as bool? ?? false,
      mistakeTags: (json['mistake_tags'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      masteryStatus: json['mastery_status'] as String? ?? 'unattempted',
      linkedFlashcardNoteId: json['linked_flashcard_note_id'] as String?,
      attemptCount: (json['attempt_count'] as num?)?.toInt() ?? 0,
      latestVerdict: json['latest_verdict'] as String?,
      latestScore: (json['latest_score'] as num?)?.toDouble(),
      latestMaxScore: (json['latest_max_score'] as num?)?.toDouble(),
      attempts: (json['attempts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ExamAttemptModel.fromJson)
          .toList(),
    );
  }
}

@immutable
class ExamPaperDetailModel {
  const ExamPaperDetailModel({
    required this.id,
    this.paperCode = '',
    required this.title,
    required this.subject,
    required this.status,
    required this.answerKeyText,
    this.answerKeyImageUrls = const [],
    required this.pageCount,
    required this.questionCount,
    required this.pages,
    required this.questions,
  });

  final String id;
  final String paperCode;
  final String title;
  final String subject;
  final String status;
  final String answerKeyText;
  final List<String> answerKeyImageUrls;
  final int pageCount;
  final int questionCount;
  final List<ExamPageModel> pages;
  final List<ExamQuestionModel> questions;

  String get displayCode {
    if (paperCode.isNotEmpty) return paperCode;
    final clean = id.replaceAll('-', '').toUpperCase();
    return clean.length >= 3 ? clean.substring(0, 3) : 'P00';
  }

  factory ExamPaperDetailModel.fromJson(Map<String, dynamic> json) {
    return ExamPaperDetailModel(
      id: json['id'] as String,
      paperCode: json['paper_code'] as String? ?? '',
      title: json['title'] as String,
      subject: json['subject'] as String? ?? '综合',
      status: json['status'] as String? ?? 'reviewing_crops',
      answerKeyText: json['answer_key_text'] as String? ?? '',
      answerKeyImageUrls:
          (json['answer_key_image_urls'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList(),
      pageCount: (json['page_count'] as num?)?.toInt() ?? 0,
      questionCount: (json['question_count'] as num?)?.toInt() ?? 0,
      pages: (json['pages'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ExamPageModel.fromJson)
          .toList(),
      questions: (json['questions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ExamQuestionModel.fromJson)
          .toList(),
    );
  }
}

@immutable
class QuestionCatalogItemModel {
  const QuestionCatalogItemModel({
    required this.questionId,
    required this.questionCode,
    required this.paperId,
    required this.paperCode,
    required this.paperTitle,
    required this.subject,
    this.sectionName = '',
    required this.questionNo,
    this.questionType = 'calculation',
    this.maxScore = 0.0,
    this.ocrSnippet = '',
    this.hasReferenceAnswer = false,
  });

  final String questionId;
  final String questionCode;
  final String paperId;
  final String paperCode;
  final String paperTitle;
  final String subject;
  final String sectionName;
  final String questionNo;
  final String questionType;
  final double maxScore;
  final String ocrSnippet;
  final bool hasReferenceAnswer;

  factory QuestionCatalogItemModel.fromJson(Map<String, dynamic> json) {
    return QuestionCatalogItemModel(
      questionId: json['question_id'] as String? ?? '',
      questionCode: json['question_code'] as String? ?? '',
      paperId: json['paper_id'] as String? ?? '',
      paperCode: json['paper_code'] as String? ?? '',
      paperTitle: json['paper_title'] as String? ?? '',
      subject: json['subject'] as String? ?? '综合',
      sectionName: json['section_name'] as String? ?? '',
      questionNo: json['question_no'] as String? ?? '1',
      questionType: json['question_type'] as String? ?? 'calculation',
      maxScore: (json['max_score'] as num?)?.toDouble() ?? 0.0,
      ocrSnippet: json['ocr_snippet'] as String? ?? '',
      hasReferenceAnswer: json['has_reference_answer'] as bool? ?? false,
    );
  }
}

@immutable
class NotebookLookupResultModel {
  const NotebookLookupResultModel({
    required this.matchedQuestion,
    required this.attempt,
    required this.matchMethod,
    required this.totalQuestionsInBank,
    this.referencedNotes = const [],
    this.tokenSavingsNote = '',
  });

  final ExamQuestionModel matchedQuestion;
  final ExamAttemptModel attempt;
  final String matchMethod;
  final int totalQuestionsInBank;
  final List<String> referencedNotes;
  final String tokenSavingsNote;

  factory NotebookLookupResultModel.fromJson(Map<String, dynamic> json) {
    return NotebookLookupResultModel(
      matchedQuestion: ExamQuestionModel.fromJson(
        json['matched_question'] as Map<String, dynamic>,
      ),
      attempt: ExamAttemptModel.fromJson(
        json['attempt'] as Map<String, dynamic>,
      ),
      matchMethod: json['match_method'] as String? ?? 'code_exact',
      totalQuestionsInBank:
          (json['total_questions_in_bank'] as num?)?.toInt() ?? 1,
      referencedNotes: (json['referenced_notes'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      tokenSavingsNote: json['token_savings_note'] as String? ?? '',
    );
  }
}

String resolveAbsoluteMediaUrl(String serverBaseUrl, String path) {
  if (path.isEmpty) return '';
  if (path.startsWith('http://') || path.startsWith('https://')) return path;
  final cleanBase = serverBaseUrl.replaceAll(RegExp(r'/+$'), '');
  return '$cleanBase$path';
}
