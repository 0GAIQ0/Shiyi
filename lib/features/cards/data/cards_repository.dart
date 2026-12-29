import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../models/card_models.dart';

class CardsRepository {
  CardsRepository(this._api);

  final ShiyiApiClient _api;

  Future<List<DeckSummaryModel>> listDecks() async {
    try {
      final resp = await _api.dio.get<List<dynamic>>('/cards/decks');
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DeckSummaryModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<DeckSummaryModel> createDeck(
    String name, {
    FsrsConfigModel? fsrsConfig,
  }) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/cards/decks',
        data: {
          'name': name,
          'fsrs_config': ?fsrsConfig?.toJson(),
        },
      );
      return DeckSummaryModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<DeckSummaryModel> updateDeck(
    String deckId, {
    String? name,
    FsrsConfigModel? fsrsConfig,
  }) async {
    try {
      final resp = await _api.dio.patch<Map<String, dynamic>>(
        '/cards/decks/$deckId',
        data: {
          'name': ?name,
          'fsrs_config': ?fsrsConfig?.toJson(),
        },
      );
      return DeckSummaryModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> deleteDeck(String deckId, {bool includeSubdecks = true}) async {
    try {
      await _api.dio.delete<void>(
        '/cards/decks/$deckId',
        queryParameters: {'include_subdecks': includeSubdecks},
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<StudyCardModel>> listDeckCards(
    String deckId, {
    String query = '',
    String? state,
  }) async {
    try {
      final q = query.trim();
      final resp = await _api.dio.get<List<dynamic>>(
        '/cards/decks/$deckId/cards',
        queryParameters: {
          if (q.isNotEmpty) 'q': q,
          'state': ?state,
        },
      );
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(StudyCardModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<StudyCardModel>> createManualNote({
    required String deckName,
    required String kind,
    required String front,
    String back = '',
    String extra = '',
    List<String> tags = const [],
  }) async {
    try {
      final resp = await _api.dio.post<List<dynamic>>(
        '/cards/notes',
        data: {
          'deck_name': deckName,
          'kind': kind,
          'front': front,
          'back': back,
          'extra': extra,
          'tags': tags,
        },
      );
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(StudyCardModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<StudyCardModel> updateCard(
    String cardId, {
    bool? suspended,
    bool? buryToday,
    bool? unbury,
    String? deckId,
  }) async {
    try {
      final resp = await _api.dio.patch<Map<String, dynamic>>(
        '/cards/$cardId',
        data: {
          'suspended': ?suspended,
          'bury_today': ?buryToday,
          'unbury': ?unbury,
          'deck_id': ?deckId,
        },
      );
      return StudyCardModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> deleteCard(String cardId) async {
    try {
      await _api.dio.delete<void>('/cards/$cardId');
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<StudyCardModel>> getDueQueue({
    String? deckId,
    int limit = 200,
  }) async {
    try {
      final resp = await _api.dio.get<List<dynamic>>(
        '/cards/due',
        queryParameters: {
          if (deckId != null && deckId.isNotEmpty) 'deck_id': deckId,
          'limit': limit,
        },
      );
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(StudyCardModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<(int notesCreated, int cardsCreated)> seedDemo() async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/cards/seed-demo',
      );
      final data = resp.data ?? const {};
      return (
        (data['notes_created'] as num?)?.toInt() ?? 0,
        (data['cards_created'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  FormData _buildCsvFormData({
    required List<(String filename, Uint8List bytes)> files,
    required String parentDeck,
    required String extraTags,
    required String notetype,
    required bool escapeLtGt,
    required bool convertLegacyTags,
    required bool clozeSafeBraces,
    required bool newlineToBr,
    required bool skipHeaderRow,
    String? duplicateMode,
  }) {
    final form = FormData();
    for (final (name, bytes) in files) {
      form.files.add(
        MapEntry(
          'files',
          MultipartFile.fromBytes(bytes, filename: name),
        ),
      );
    }
    form.fields.addAll([
      MapEntry('parent_deck', parentDeck),
      MapEntry('extra_tags', extraTags),
      MapEntry('notetype', notetype),
      MapEntry('escape_lt_gt', escapeLtGt.toString()),
      MapEntry('convert_legacy_tags', convertLegacyTags.toString()),
      MapEntry('cloze_safe_braces', clozeSafeBraces.toString()),
      MapEntry('newline_to_br', newlineToBr.toString()),
      MapEntry('skip_header_row', skipHeaderRow.toString()),
      if (duplicateMode != null) MapEntry('duplicate_mode', duplicateMode),
    ]);
    return form;
  }

  Future<CsvPreviewModel> previewCsv({
    required List<(String filename, Uint8List bytes)> files,
    String parentDeck = '',
    String extraTags = '',
    String notetype = 'auto',
    bool escapeLtGt = true,
    bool convertLegacyTags = true,
    bool clozeSafeBraces = false,
    bool newlineToBr = false,
    bool skipHeaderRow = false,
  }) async {
    try {
      final form = _buildCsvFormData(
        files: files,
        parentDeck: parentDeck,
        extraTags: extraTags,
        notetype: notetype,
        escapeLtGt: escapeLtGt,
        convertLegacyTags: convertLegacyTags,
        clozeSafeBraces: clozeSafeBraces,
        newlineToBr: newlineToBr,
        skipHeaderRow: skipHeaderRow,
      );
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/cards/import/csv/preview',
        data: form,
      );
      return CsvPreviewModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<CsvCommitResultModel> commitCsv({
    required List<(String filename, Uint8List bytes)> files,
    String parentDeck = '',
    String extraTags = '',
    String notetype = 'auto',
    String duplicateMode = 'skip',
    bool escapeLtGt = true,
    bool convertLegacyTags = true,
    bool clozeSafeBraces = false,
    bool newlineToBr = false,
    bool skipHeaderRow = false,
  }) async {
    try {
      final form = _buildCsvFormData(
        files: files,
        parentDeck: parentDeck,
        extraTags: extraTags,
        notetype: notetype,
        escapeLtGt: escapeLtGt,
        convertLegacyTags: convertLegacyTags,
        clozeSafeBraces: clozeSafeBraces,
        newlineToBr: newlineToBr,
        skipHeaderRow: skipHeaderRow,
        duplicateMode: duplicateMode,
      );
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/cards/import/csv/commit',
        data: form,
      );
      return CsvCommitResultModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ApkgImportResultModel> importApkg({
    required String filename,
    required Uint8List bytes,
    String parentDeck = '',
    String extraTags = '',
  }) async {
    try {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
        'parent_deck': parentDeck,
        'extra_tags': extraTags,
      });
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/cards/import/apkg',
        data: form,
      );
      return ApkgImportResultModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<({
    int accepted,
    int deduplicated,
    int latestSeq,
    List<StudyCardModel> updatedCards,
  })> syncPush({
    required List<PendingReviewLogModel> reviewLogs,
  }) async {
    try {
      final resp = await _api.dio.post<Map<String, dynamic>>(
        '/cards/sync/push',
        data: {
          'review_logs': reviewLogs.map((e) => e.toJson()).toList(),
          'card_flags': const [],
        },
      );
      final data = resp.data ?? const {};
      return (
        accepted: (data['accepted_logs'] as num?)?.toInt() ?? 0,
        deduplicated: (data['deduplicated_logs'] as num?)?.toInt() ?? 0,
        latestSeq: (data['latest_seq'] as num?)?.toInt() ?? 0,
        updatedCards: (data['updated_cards'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(StudyCardModel.fromJson)
            .toList(),
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<({
    int latestSeq,
    List<DeckSummaryModel> decks,
    List<StudyCardModel> cards,
    List<String> deletedDeckIds,
    List<String> deletedCardIds,
  })> syncPull({int sinceSeq = 0}) async {
    try {
      final resp = await _api.dio.get<Map<String, dynamic>>(
        '/cards/sync/pull',
        queryParameters: {'since_seq': sinceSeq},
      );
      final data = resp.data ?? const {};
      return (
        latestSeq: (data['latest_seq'] as num?)?.toInt() ?? 0,
        decks: (data['decks'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DeckSummaryModel.fromJson)
            .toList(),
        cards: (data['cards'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(StudyCardModel.fromJson)
            .toList(),
        deletedDeckIds: (data['deleted_deck_ids'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        deletedCardIds: (data['deleted_card_ids'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<FlashcardStatsModel> getStats() async {
    try {
      final resp = await _api.dio.get<Map<String, dynamic>>('/cards/stats');
      return FlashcardStatsModel.fromJson(resp.data ?? const {});
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }
}
