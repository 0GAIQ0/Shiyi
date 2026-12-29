abstract class CardsRawStorage {
  Future<String?> readJson(String name);
  Future<void> writeJson(String name, String contents);
}

CardsRawStorage createCardsRawStorage() =>
    throw UnsupportedError('No platform storage available');
