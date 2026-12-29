import 'package:flutter/foundation.dart';

@immutable
class FsrsConfigModel {
  const FsrsConfigModel({
    this.desiredRetention = 0.9,
    this.maximumInterval = 36500,
    this.dailyNewLimit = 20,
    this.dailyReviewLimit = 200,
    this.learningStepsMinutes = const [1, 10],
    this.relearningStepsMinutes = const [10],
  });

  final double desiredRetention;
  final int maximumInterval;
  final int dailyNewLimit;
  final int dailyReviewLimit;
  final List<int> learningStepsMinutes;
  final List<int> relearningStepsMinutes;

  factory FsrsConfigModel.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const FsrsConfigModel();
    return FsrsConfigModel(
      desiredRetention:
          (json['desired_retention'] as num?)?.toDouble() ?? 0.9,
      maximumInterval: (json['maximum_interval'] as num?)?.toInt() ?? 36500,
      dailyNewLimit: (json['daily_new_limit'] as num?)?.toInt() ?? 20,
      dailyReviewLimit: (json['daily_review_limit'] as num?)?.toInt() ?? 200,
      learningStepsMinutes:
          (json['learning_steps_minutes'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [1, 10],
      relearningStepsMinutes:
          (json['relearning_steps_minutes'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [10],
    );
  }

  Map<String, dynamic> toJson() => {
        'desired_retention': desiredRetention,
        'maximum_interval': maximumInterval,
        'daily_new_limit': dailyNewLimit,
        'daily_review_limit': dailyReviewLimit,
        'learning_steps_minutes': learningStepsMinutes,
        'relearning_steps_minutes': relearningStepsMinutes,
      };
}

@immutable
class DeckSummaryModel {
  const DeckSummaryModel({
    required this.id,
    required this.name,
    this.fsrsConfig = const FsrsConfigModel(),
    this.newCount = 0,
    this.learningCount = 0,
    this.reviewDueCount = 0,
    this.dueCount = 0,
    this.totalCount = 0,
    this.updatedSeq = 0,
  });

  final String id;
  final String name;
  final FsrsConfigModel fsrsConfig;
  final int newCount;
  final int learningCount;
  final int reviewDueCount;
  final int dueCount;
  final int totalCount;
  final int updatedSeq;

  String get shortName {
    final parts = name.split('::');
    return parts.isEmpty ? name : parts.last;
  }

  int get depth => name.split('::').length - 1;

  factory DeckSummaryModel.fromJson(Map<String, dynamic> json) {
    return DeckSummaryModel(
      id: json['id'] as String,
      name: json['name'] as String,
      fsrsConfig: FsrsConfigModel.fromJson(
        json['fsrs_config'] as Map<String, dynamic>?,
      ),
      newCount: (json['new_count'] as num?)?.toInt() ?? 0,
      learningCount: (json['learning_count'] as num?)?.toInt() ?? 0,
      reviewDueCount: (json['review_due_count'] as num?)?.toInt() ?? 0,
      dueCount: (json['due_count'] as num?)?.toInt() ?? 0,
      totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
      updatedSeq: (json['updated_seq'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'fsrs_config': fsrsConfig.toJson(),
        'new_count': newCount,
        'learning_count': learningCount,
        'review_due_count': reviewDueCount,
        'due_count': dueCount,
        'total_count': totalCount,
        'updated_seq': updatedSeq,
      };

  DeckSummaryModel copyWith({
    String? name,
    FsrsConfigModel? fsrsConfig,
    int? newCount,
    int? learningCount,
    int? reviewDueCount,
    int? dueCount,
    int? totalCount,
    int? updatedSeq,
  }) {
    return DeckSummaryModel(
      id: id,
      name: name ?? this.name,
      fsrsConfig: fsrsConfig ?? this.fsrsConfig,
      newCount: newCount ?? this.newCount,
      learningCount: learningCount ?? this.learningCount,
      reviewDueCount: reviewDueCount ?? this.reviewDueCount,
      dueCount: dueCount ?? this.dueCount,
      totalCount: totalCount ?? this.totalCount,
      updatedSeq: updatedSeq ?? this.updatedSeq,
    );
  }
}

@immutable
class StudyCardModel {
  const StudyCardModel({
    required this.cardId,
    required this.deckId,
    required this.deckName,
    required this.ankiNoteId,
    this.templateOrd = 0,
    this.noteTypeKind = 'basic',
    this.noteTypeName = '拾遗基础卡',
    this.fields = const {},
    this.templates = const [],
    this.css = '',
    this.tags = const [],
    this.sourceType = 'manual',
    this.sourceQuestionId,
    this.mediaUrls = const {},
    this.state = 'new',
    this.step = 0,
    this.dueAt,
    this.stability = 0.0,
    this.difficulty = 0.0,
    this.scheduledDays = 0,
    this.reps = 0,
    this.lapses = 0,
    this.lastReviewAt,
    this.suspended = false,
    this.buriedUntil,
    this.updatedSeq = 0,
    this.intervalPreviews = const {},
  });

  final String cardId;
  final String deckId;
  final String deckName;
  final String ankiNoteId;
  final int templateOrd;
  final String noteTypeKind;
  final String noteTypeName;
  final Map<String, String> fields;
  final List<Map<String, dynamic>> templates;
  final String css;
  final List<String> tags;
  final String sourceType;
  final String? sourceQuestionId;
  final Map<String, String> mediaUrls;
  final String state; // new | learning | review | relearning
  final int step;
  final DateTime? dueAt;
  final double stability;
  final double difficulty;
  final int scheduledDays;
  final int reps;
  final int lapses;
  final DateTime? lastReviewAt;
  final bool suspended;
  final DateTime? buriedUntil;
  final int updatedSeq;
  final Map<String, String> intervalPreviews;

  String get primaryPreviewText {
    final raw = noteTypeKind == 'cloze'
        ? (fields['Text'] ?? fields.values.firstOrNull ?? '')
        : (fields['Front'] ?? fields.values.firstOrNull ?? '');
    return raw.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  String get secondaryPreviewText {
    final raw = noteTypeKind == 'cloze'
        ? (fields['Extra'] ?? '')
        : (fields['Back'] ?? '');
    return raw.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  bool isBuriedAt(DateTime now) {
    if (buriedUntil == null) return false;
    return buriedUntil!.toUtc().isAfter(now.toUtc());
  }

  bool isDueAt(DateTime now) {
    if (suspended || isBuriedAt(now)) return false;
    if (state == 'new') return true;
    if (dueAt == null) return true;
    return !dueAt!.toUtc().isAfter(now.toUtc());
  }

  factory StudyCardModel.fromJson(Map<String, dynamic> json) {
    final rawFields = (json['fields'] as Map<String, dynamic>?) ?? const {};
    final rawMedia = (json['media_urls'] as Map<String, dynamic>?) ?? const {};
    final rawPreviews =
        (json['interval_previews'] as Map<String, dynamic>?) ?? const {};
    return StudyCardModel(
      cardId: json['card_id'] as String,
      deckId: json['deck_id'] as String,
      deckName: json['deck_name'] as String,
      ankiNoteId: json['anki_note_id'] as String,
      templateOrd: (json['template_ord'] as num?)?.toInt() ?? 0,
      noteTypeKind: json['note_type_kind'] as String? ?? 'basic',
      noteTypeName: json['note_type_name'] as String? ?? '拾遗基础卡',
      fields: rawFields.map((k, v) => MapEntry(k, v?.toString() ?? '')),
      templates: (json['templates'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          const [],
      css: json['css'] as String? ?? '',
      tags: (json['tags'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      sourceType: json['source_type'] as String? ?? 'manual',
      sourceQuestionId: json['source_question_id'] as String?,
      mediaUrls: rawMedia.map((k, v) => MapEntry(k, v?.toString() ?? '')),
      state: json['state'] as String? ?? 'new',
      step: (json['step'] as num?)?.toInt() ?? 0,
      dueAt: json['due_at'] != null
          ? DateTime.tryParse(json['due_at'] as String)
          : null,
      stability: (json['stability'] as num?)?.toDouble() ?? 0.0,
      difficulty: (json['difficulty'] as num?)?.toDouble() ?? 0.0,
      scheduledDays: (json['scheduled_days'] as num?)?.toInt() ?? 0,
      reps: (json['reps'] as num?)?.toInt() ?? 0,
      lapses: (json['lapses'] as num?)?.toInt() ?? 0,
      lastReviewAt: json['last_review_at'] != null
          ? DateTime.tryParse(json['last_review_at'] as String)
          : null,
      suspended: json['suspended'] as bool? ?? false,
      buriedUntil: json['buried_until'] != null
          ? DateTime.tryParse(json['buried_until'] as String)
          : null,
      updatedSeq: (json['updated_seq'] as num?)?.toInt() ?? 0,
      intervalPreviews:
          rawPreviews.map((k, v) => MapEntry(k, v?.toString() ?? '')),
    );
  }

  Map<String, dynamic> toJson() => {
        'card_id': cardId,
        'deck_id': deckId,
        'deck_name': deckName,
        'anki_note_id': ankiNoteId,
        'template_ord': templateOrd,
        'note_type_kind': noteTypeKind,
        'note_type_name': noteTypeName,
        'fields': fields,
        'templates': templates,
        'css': css,
        'tags': tags,
        'source_type': sourceType,
        'source_question_id': sourceQuestionId,
        'media_urls': mediaUrls,
        'state': state,
        'step': step,
        'due_at': dueAt?.toUtc().toIso8601String(),
        'stability': stability,
        'difficulty': difficulty,
        'scheduled_days': scheduledDays,
        'reps': reps,
        'lapses': lapses,
        'last_review_at': lastReviewAt?.toUtc().toIso8601String(),
        'suspended': suspended,
        'buried_until': buriedUntil?.toUtc().toIso8601String(),
        'updated_seq': updatedSeq,
        'interval_previews': intervalPreviews,
      };

  StudyCardModel copyWith({
    String? state,
    int? step,
    DateTime? dueAt,
    bool clearDueAt = false,
    double? stability,
    double? difficulty,
    int? scheduledDays,
    int? reps,
    int? lapses,
    DateTime? lastReviewAt,
    bool clearLastReviewAt = false,
    bool? suspended,
    DateTime? buriedUntil,
    bool clearBuriedUntil = false,
    Map<String, String>? intervalPreviews,
  }) {
    return StudyCardModel(
      cardId: cardId,
      deckId: deckId,
      deckName: deckName,
      ankiNoteId: ankiNoteId,
      templateOrd: templateOrd,
      noteTypeKind: noteTypeKind,
      noteTypeName: noteTypeName,
      fields: fields,
      templates: templates,
      css: css,
      tags: tags,
      sourceType: sourceType,
      sourceQuestionId: sourceQuestionId,
      mediaUrls: mediaUrls,
      state: state ?? this.state,
      step: step ?? this.step,
      dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
      stability: stability ?? this.stability,
      difficulty: difficulty ?? this.difficulty,
      scheduledDays: scheduledDays ?? this.scheduledDays,
      reps: reps ?? this.reps,
      lapses: lapses ?? this.lapses,
      lastReviewAt:
          clearLastReviewAt ? null : (lastReviewAt ?? this.lastReviewAt),
      suspended: suspended ?? this.suspended,
      buriedUntil:
          clearBuriedUntil ? null : (buriedUntil ?? this.buriedUntil),
      updatedSeq: updatedSeq,
      intervalPreviews: intervalPreviews ?? this.intervalPreviews,
    );
  }
}

@immutable
class PendingReviewLogModel {
  const PendingReviewLogModel({
    required this.id,
    required this.cardId,
    required this.rating,
    required this.reviewedAt,
    this.reviewDurationMs = 0,
    this.clientDevice,
  });

  final String id;
  final String cardId;
  final int rating;
  final DateTime reviewedAt;
  final int reviewDurationMs;
  final String? clientDevice;

  factory PendingReviewLogModel.fromJson(Map<String, dynamic> json) {
    return PendingReviewLogModel(
      id: json['id'] as String,
      cardId: json['card_id'] as String,
      rating: (json['rating'] as num).toInt(),
      reviewedAt: DateTime.parse(json['reviewed_at'] as String).toUtc(),
      reviewDurationMs: (json['review_duration_ms'] as num?)?.toInt() ?? 0,
      clientDevice: json['client_device'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'card_id': cardId,
        'rating': rating,
        'reviewed_at': reviewedAt.toUtc().toIso8601String(),
        'review_duration_ms': reviewDurationMs,
        'client_device': clientDevice,
      };
}

@immutable
class CsvDeckCountModel {
  const CsvDeckCountModel({required this.name, required this.cardCount});
  final String name;
  final int cardCount;

  factory CsvDeckCountModel.fromJson(Map<String, dynamic> json) =>
      CsvDeckCountModel(
        name: json['name'] as String,
        cardCount: (json['card_count'] as num).toInt(),
      );
}

@immutable
class CsvSampleCardModel {
  const CsvSampleCardModel({
    required this.deck,
    required this.kind,
    required this.front,
    required this.back,
    required this.tags,
    required this.sourceFile,
    required this.rowNumber,
  });

  final String deck;
  final String kind;
  final String front;
  final String back;
  final List<String> tags;
  final String sourceFile;
  final int rowNumber;

  factory CsvSampleCardModel.fromJson(Map<String, dynamic> json) =>
      CsvSampleCardModel(
        deck: json['deck'] as String,
        kind: json['kind'] as String,
        front: json['front'] as String? ?? '',
        back: json['back'] as String? ?? '',
        tags: (json['tags'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        sourceFile: json['source_file'] as String? ?? '',
        rowNumber: (json['row_number'] as num?)?.toInt() ?? 1,
      );
}

@immutable
class CsvPreviewModel {
  const CsvPreviewModel({
    required this.filesProcessed,
    required this.totalCards,
    required this.totalFormulas,
    required this.duplicatesCount,
    required this.detectedAnkiHeaders,
    required this.decks,
    required this.warnings,
    required this.sampleCards,
  });

  final int filesProcessed;
  final int totalCards;
  final int totalFormulas;
  final int duplicatesCount;
  final Map<String, String> detectedAnkiHeaders;
  final List<CsvDeckCountModel> decks;
  final List<String> warnings;
  final List<CsvSampleCardModel> sampleCards;

  factory CsvPreviewModel.fromJson(Map<String, dynamic> json) {
    final hdrs = (json['detected_anki_headers'] as Map<String, dynamic>?) ?? {};
    return CsvPreviewModel(
      filesProcessed: (json['files_processed'] as num?)?.toInt() ?? 0,
      totalCards: (json['total_cards'] as num?)?.toInt() ?? 0,
      totalFormulas: (json['total_formulas'] as num?)?.toInt() ?? 0,
      duplicatesCount: (json['duplicates_count'] as num?)?.toInt() ?? 0,
      detectedAnkiHeaders: hdrs.map((k, v) => MapEntry(k, v.toString())),
      decks: (json['decks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CsvDeckCountModel.fromJson)
          .toList(),
      warnings: (json['warnings'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      sampleCards: (json['sample_cards'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CsvSampleCardModel.fromJson)
          .toList(),
    );
  }
}

@immutable
class CsvCommitResultModel {
  const CsvCommitResultModel({
    required this.filesProcessed,
    required this.importedNotes,
    required this.importedCards,
    required this.skippedDuplicates,
    required this.updatedDuplicates,
    required this.decksCreated,
    required this.totalFormulas,
    required this.warnings,
  });

  final int filesProcessed;
  final int importedNotes;
  final int importedCards;
  final int skippedDuplicates;
  final int updatedDuplicates;
  final List<String> decksCreated;
  final int totalFormulas;
  final List<String> warnings;

  factory CsvCommitResultModel.fromJson(Map<String, dynamic> json) =>
      CsvCommitResultModel(
        filesProcessed: (json['files_processed'] as num?)?.toInt() ?? 0,
        importedNotes: (json['imported_notes'] as num?)?.toInt() ?? 0,
        importedCards: (json['imported_cards'] as num?)?.toInt() ?? 0,
        skippedDuplicates: (json['skipped_duplicates'] as num?)?.toInt() ?? 0,
        updatedDuplicates: (json['updated_duplicates'] as num?)?.toInt() ?? 0,
        decksCreated: (json['decks_created'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        totalFormulas: (json['total_formulas'] as num?)?.toInt() ?? 0,
        warnings: (json['warnings'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

@immutable
class ApkgImportResultModel {
  const ApkgImportResultModel({
    required this.importedNotes,
    required this.importedCards,
    required this.skippedDuplicates,
    required this.mediaImported,
    required this.decksCreated,
    required this.warnings,
  });

  final int importedNotes;
  final int importedCards;
  final int skippedDuplicates;
  final int mediaImported;
  final List<String> decksCreated;
  final List<String> warnings;

  factory ApkgImportResultModel.fromJson(Map<String, dynamic> json) =>
      ApkgImportResultModel(
        importedNotes: (json['imported_notes'] as num?)?.toInt() ?? 0,
        importedCards: (json['imported_cards'] as num?)?.toInt() ?? 0,
        skippedDuplicates: (json['skipped_duplicates'] as num?)?.toInt() ?? 0,
        mediaImported: (json['media_imported'] as num?)?.toInt() ?? 0,
        decksCreated: (json['decks_created'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        warnings: (json['warnings'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

@immutable
class DailyActivityModel {
  const DailyActivityModel({required this.date, required this.reviews});
  final String date;
  final int reviews;

  factory DailyActivityModel.fromJson(Map<String, dynamic> json) =>
      DailyActivityModel(
        date: json['date'] as String,
        reviews: (json['reviews'] as num).toInt(),
      );
}

@immutable
class ForecastDayModel {
  const ForecastDayModel({required this.date, required this.dueCount});
  final String date;
  final int dueCount;

  factory ForecastDayModel.fromJson(Map<String, dynamic> json) =>
      ForecastDayModel(
        date: json['date'] as String,
        dueCount: (json['due_count'] as num).toInt(),
      );
}

@immutable
class FlashcardStatsModel {
  const FlashcardStatsModel({
    this.dueToday = 0,
    this.newAvailable = 0,
    this.reviewedToday = 0,
    this.streakDays = 0,
    this.totalCards = 0,
    this.matureCards = 0,
    this.learningCards = 0,
    this.newCards = 0,
    this.heatmap90d = const [],
    this.forecast7d = const [],
  });

  final int dueToday;
  final int newAvailable;
  final int reviewedToday;
  final int streakDays;
  final int totalCards;
  final int matureCards;
  final int learningCards;
  final int newCards;
  final List<DailyActivityModel> heatmap90d;
  final List<ForecastDayModel> forecast7d;

  factory FlashcardStatsModel.fromJson(Map<String, dynamic> json) =>
      FlashcardStatsModel(
        dueToday: (json['due_today'] as num?)?.toInt() ?? 0,
        newAvailable: (json['new_available'] as num?)?.toInt() ?? 0,
        reviewedToday: (json['reviewed_today'] as num?)?.toInt() ?? 0,
        streakDays: (json['streak_days'] as num?)?.toInt() ?? 0,
        totalCards: (json['total_cards'] as num?)?.toInt() ?? 0,
        matureCards: (json['mature_cards'] as num?)?.toInt() ?? 0,
        learningCards: (json['learning_cards'] as num?)?.toInt() ?? 0,
        newCards: (json['new_cards'] as num?)?.toInt() ?? 0,
        heatmap90d: (json['heatmap_90d'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DailyActivityModel.fromJson)
            .toList(),
        forecast7d: (json['forecast_7d'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ForecastDayModel.fromJson)
            .toList(),
      );
}
