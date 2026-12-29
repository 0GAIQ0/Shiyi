import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'cards_storage_stub.dart';
export 'cards_storage_stub.dart' show CardsRawStorage;

class _IoCardsRawStorage implements CardsRawStorage {
  Future<File> _fileFor(String name) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}${Platform.pathSeparator}shiyi_$name.json');
  }

  @override
  Future<String?> readJson(String name) async {
    try {
      final f = await _fileFor(name);
      if (!await f.exists()) return null;
      return await f.readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeJson(String name, String contents) async {
    try {
      final f = await _fileFor(name);
      await f.writeAsString(contents, flush: true);
    } catch (_) {
      // Ignore in headless test environments where path_provider isn't registered
    }
  }
}

CardsRawStorage createCardsRawStorage() => _IoCardsRawStorage();
