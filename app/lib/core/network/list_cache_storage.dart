import 'dart:io';

/// Storage interface for caching list.json and its Ed25519 signature locally.
/// SPEC.md Section 6.2 explicitly permits caching list.json and signature.
abstract class ListCacheStorage {
  /// Read cached list.json contents, or null if no cache exists.
  Future<String?> readCachedList();

  /// Read cached list.json.sig contents, or null if no signature exists.
  Future<String?> readCachedSignature();

  /// Save verified list.json and signature to cache.
  Future<void> save({
    required String jsonContent,
    required String signature,
  });

  /// Clear the local cache.
  Future<void> clear();
}

/// In-memory cache implementation, ideal for testing and ephemeral execution.
class InMemoryListCacheStorage implements ListCacheStorage {
  String? _json;
  String? _sig;

  InMemoryListCacheStorage({String? initialJson, String? initialSig})
      : _json = initialJson,
        _sig = initialSig;

  @override
  Future<String?> readCachedList() async => _json;

  @override
  Future<String?> readCachedSignature() async => _sig;

  @override
  Future<void> save({
    required String jsonContent,
    required String signature,
  }) async {
    _json = jsonContent;
    _sig = signature;
  }

  @override
  Future<void> clear() async {
    _json = null;
    _sig = null;
  }
}

/// File-system based cache implementation writing to an app-private cache directory.
class FileListCacheStorage implements ListCacheStorage {
  final Directory cacheDirectory;
  final String listFileName;
  final String sigFileName;

  FileListCacheStorage({
    required this.cacheDirectory,
    this.listFileName = 'cached_list.json',
    this.sigFileName = 'cached_list.json.sig',
  });

  File get _listFile => File('${cacheDirectory.path}/$listFileName');
  File get _sigFile => File('${cacheDirectory.path}/$sigFileName');

  @override
  Future<String?> readCachedList() async {
    if (await _listFile.exists()) {
      return _listFile.readAsString();
    }
    return null;
  }

  @override
  Future<String?> readCachedSignature() async {
    if (await _sigFile.exists()) {
      return _sigFile.readAsString();
    }
    return null;
  }

  @override
  Future<void> save({
    required String jsonContent,
    required String signature,
  }) async {
    if (!await cacheDirectory.exists()) {
      await cacheDirectory.create(recursive: true);
    }
    await _listFile.writeAsString(jsonContent, flush: true);
    await _sigFile.writeAsString(signature, flush: true);
  }

  @override
  Future<void> clear() async {
    if (await _listFile.exists()) {
      await _listFile.delete();
    }
    if (await _sigFile.exists()) {
      await _sigFile.delete();
    }
  }
}
