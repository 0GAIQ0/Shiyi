import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../models/note_models.dart';

class NotesRepository {
  const NotesRepository(this._client);

  final ShiyiApiClient _client;

  Future<List<NoteSourceModel>> listSources() async {
    try {
      final resp = await _client.dio.get<List<dynamic>>('/notes/sources');
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(NoteSourceModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<NoteSourceModel> seedDemoNotebook() async {
    try {
      final resp = await _client.dio
          .post<Map<String, dynamic>>('/notes/sources/seed-demo');
      return NoteSourceModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<SyncSummaryModel> uploadFiles({
    required String name,
    required List<(String filename, Uint8List bytes)> files,
    String? sourceId,
    bool replaceExisting = false,
  }) async {
    try {
      final form = FormData.fromMap({
        'name': name,
        'source_id': ?sourceId,
        'replace_existing': replaceExisting.toString(),
        'files': [
          for (final (filename, bytes) in files)
            MultipartFile.fromBytes(bytes, filename: filename),
        ],
      });
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/notes/sources/upload',
        data: form,
        options: Options(
          sendTimeout: const Duration(minutes: 2),
          receiveTimeout: const Duration(minutes: 2),
        ),
      );
      return SyncSummaryModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<NoteSourceModel> createLiveSyncSource({
    required String name,
    required String couchdbUrl,
    required String database,
    String username = '',
    String password = '',
    bool e2eeEnabled = false,
    String e2eePassphrase = '',
    bool obfuscatePaths = false,
  }) async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/notes/sources/livesync',
        data: {
          'name': name,
          'couchdb_url': couchdbUrl,
          'database': database,
          'username': username,
          'password': password,
          'e2ee_enabled': e2eeEnabled,
          'e2ee_passphrase': e2eePassphrase,
          'obfuscate_paths': obfuscatePaths,
        },
      );
      return NoteSourceModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<Map<String, dynamic>> testLiveSync(String sourceId) async {
    try {
      final resp = await _client.dio
          .post<Map<String, dynamic>>('/notes/sources/$sourceId/test');
      return resp.data ?? const {};
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<SyncSummaryModel> syncLiveSync(
    String sourceId, {
    bool fullResync = false,
  }) async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/notes/sources/$sourceId/sync',
        queryParameters: {'full_resync': fullResync},
        options: Options(receiveTimeout: const Duration(minutes: 2)),
      );
      return SyncSummaryModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> deleteSource(String sourceId) async {
    try {
      await _client.dio.delete<void>('/notes/sources/$sourceId');
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<(NoteSourceModel, List<NoteTreeItemModel>, List<String>)> getSourceTree(
    String sourceId, {
    String? tag,
  }) async {
    try {
      final resp = await _client.dio.get<Map<String, dynamic>>(
        '/notes/sources/$sourceId/tree',
        queryParameters: {
          if (tag != null && tag.isNotEmpty) 'tag': tag,
        },
      );
      final data = resp.data!;
      final source =
          NoteSourceModel.fromJson(data['source'] as Map<String, dynamic>);
      final notes = ((data['notes'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(NoteTreeItemModel.fromJson)
          .toList();
      final tags = ((data['tags'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList();
      return (source, notes, tags);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<NoteDetailModel> getNoteDetail(String noteId) async {
    try {
      final resp =
          await _client.dio.get<Map<String, dynamic>>('/notes/$noteId');
      return NoteDetailModel.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<NoteSearchHitModel>> searchNotes({
    required String query,
    String? sourceId,
    String? tag,
  }) async {
    try {
      final resp = await _client.dio.get<List<dynamic>>(
        '/notes/search',
        queryParameters: {
          'q': query,
          'source_id': ?sourceId,
          if (tag != null && tag.isNotEmpty) 'tag': tag,
        },
      );
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(NoteSearchHitModel.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<(String? noteId, String? heading)> resolveWikiLink({
    required String sourceId,
    required String target,
  }) async {
    try {
      final resp = await _client.dio.get<Map<String, dynamic>>(
        '/notes/resolve',
        queryParameters: {'source_id': sourceId, 'target': target},
      );
      final data = resp.data ?? const {};
      if (data['found'] == true && data['note_id'] is String) {
        return (data['note_id'] as String, data['heading'] as String?);
      }
      return (null, data['heading'] as String?);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<Map<String, dynamic>> downloadOfflineBundle(String sourceId) async {
    try {
      final resp = await _client.dio.get<Map<String, dynamic>>(
        '/notes/sources/$sourceId/offline-bundle',
        options: Options(receiveTimeout: const Duration(minutes: 2)),
      );
      return resp.data!;
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }
}
