/// Platform-agnostic entry point for EPUB storage.
///
/// Dart picks the matching implementation at compile time: the dart:io version
/// on mobile/desktop, the in-memory version on web.
export 'epub_store_io.dart' if (dart.library.html) 'epub_store_web.dart';
