import 'package:shared_preferences/shared_preferences.dart';

import 'cards_storage_stub.dart';
export 'cards_storage_stub.dart' show CardsRawStorage;

class _WebCardsRawStorage implements CardsRawStorage {
  @override
  Future<String?> readJson(String name) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('shiyi_cards_store_$name');
  }

  @override
  Future<void> writeJson(String name, String contents) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('shiyi_cards_store_$name', contents);
  }
}

CardsRawStorage createCardsRawStorage() => _WebCardsRawStorage();
