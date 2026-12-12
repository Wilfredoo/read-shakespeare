/// Shared types for the EPUB storage layer.
///
/// The app stores a book under a "key". On mobile that key is a file path on
/// disk; on web it is an in-memory handle (the browser has no filesystem). The
/// platform-specific implementations live in `epub_store_io.dart` and
/// `epub_store_web.dart`, selected via `epub_store.dart`.
library;

class PickedBook {
  /// Opaque storage key: a file path on mobile, an in-memory id on web.
  final String key;

  /// Human-friendly file name, e.g. "hamlet.epub".
  final String fileName;

  const PickedBook({required this.key, required this.fileName});
}

/// Returns true if the first bytes are the ZIP/EPUB magic number ("PK\x03\x04").
bool looksLikeEpub(List<int> bytes) {
  if (bytes.length < 4) {
    return false;
  }
  return bytes[0] == 0x50 &&
      bytes[1] == 0x4b &&
      bytes[2] == 0x03 &&
      bytes[3] == 0x04;
}
