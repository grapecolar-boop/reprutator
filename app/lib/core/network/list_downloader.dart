import 'package:http/http.dart' as http;
import '../crypto/ed25519_verifier.dart';
import '../models/list_manifest.dart';
import 'list_cache_storage.dart';

/// Base exception for list downloading failures.
class ListFetchException implements Exception {
  final String message;
  final dynamic cause;

  const ListFetchException(this.message, [this.cause]);

  @override
  String toString() => cause != null
      ? 'ListFetchException: $message (Caused by: $cause)'
      : 'ListFetchException: $message';
}

/// Thrown when plain HTTP or non-HTTPS protocol is attempted (SPEC.md Section 9).
class InsecureProtocolException extends ListFetchException {
  const InsecureProtocolException(String url)
      : super('Cleartext/non-HTTPS connections are prohibited: $url');
}

/// Thrown when Ed25519 signature verification fails.
class SignatureVerificationException extends ListFetchException {
  const SignatureVerificationException(super.message);
}

/// Thrown when server attempts to serve an older version than already cached (anti-rollback).
class AntiRollbackException extends ListFetchException {
  const AntiRollbackException(super.message);
}

/// Downloads and validates list.json and list.json.sig over direct HTTPS.
class ListDownloader {
  /// Direct HTTPS URL to list.json.
  final Uri listUri;

  /// Direct HTTPS URL to list.json.sig.
  final Uri signatureUri;

  final http.Client _client;
  final Ed25519Verifier _verifier;
  final ListCacheStorage? storage;

  ListDownloader({
    required this.listUri,
    Uri? signatureUri,
    http.Client? client,
    Ed25519Verifier? verifier,
    this.storage,
  })  : signatureUri = signatureUri ??
            Uri.parse('${listUri.toString().replaceAll(RegExp(r'\.json$'), '')}.json.sig'),
        _client = client ?? http.Client(),
        _verifier = verifier ?? Ed25519Verifier() {
    _validateScheme(listUri);
    _validateScheme(signatureUri ?? this.signatureUri);
  }

  static void _validateScheme(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https') {
      throw InsecureProtocolException(uri.toString());
    }
  }

  /// Fetches and verifies list.json.
  ///
  /// Steps:
  /// 1. Download list.json and list.json.sig over HTTPS.
  /// 2. Verify Ed25519 signature before any processing.
  /// 3. Parse and validate schema.
  /// 4. Verify version monotonicity against local cache (anti-rollback).
  /// 5. Save verified files to cache.
  /// 6. If network fails, falls back to locally cached list (verifying cached signature).
  Future<ListManifest> fetchList({bool forceRefresh = false}) async {
    int? cachedVersion;
    final cacheStorage = storage;

    // Read cached version if storage is available
    if (cacheStorage != null) {
      final cachedJson = await cacheStorage.readCachedList();
      if (cachedJson != null) {
        try {
          final cachedManifest = ListManifest.fromString(cachedJson);
          cachedVersion = cachedManifest.version;
        } catch (_) {}
      }
    }

    try {
      final responseList = await _client.get(
        listUri,
        headers: {'Accept': 'application/json'},
      );
      if (responseList.statusCode != 200) {
        throw ListFetchException(
          'Failed to download list.json: HTTP ${responseList.statusCode}',
        );
      }

      final responseSig = await _client.get(
        signatureUri,
        headers: {'Accept': 'text/plain'},
      );
      if (responseSig.statusCode != 200) {
        throw ListFetchException(
          'Failed to download list.json.sig: HTTP ${responseSig.statusCode}',
        );
      }

      final jsonContent = responseList.body;
      final sigContent = responseSig.body.trim();

      // Step 2: Ed25519 signature verification
      final isSigValid = await _verifier.verifyContent(
        content: jsonContent,
        signatureSource: sigContent,
      );

      if (!isSigValid) {
        throw const SignatureVerificationException(
          'Downloaded list.json signature is invalid or not signed by trusted key',
        );
      }

      // Step 3: Parse and schema check
      final manifest = ListManifest.fromString(jsonContent);

      // Step 4: Anti-rollback check
      if (cachedVersion != null && manifest.version < cachedVersion) {
        throw AntiRollbackException(
          'Server returned version ${manifest.version}, but cached version is $cachedVersion',
        );
      }

      // Step 5: Save to cache
      if (cacheStorage != null) {
        await cacheStorage.save(
          jsonContent: jsonContent,
          signature: sigContent,
        );
      }

      return manifest;
    } on SignatureVerificationException {
      rethrow;
    } on AntiRollbackException {
      rethrow;
    } on InsecureProtocolException {
      rethrow;
    } catch (e) {
      // Only fall back to cache when network/transport fails (SPEC.md Section 6.1)
      if (cacheStorage != null) {
        final cachedFallback = await _loadFromCache(cacheStorage);
        if (cachedFallback != null) {
          return cachedFallback;
        }
      }

      if (e is ListFetchException) rethrow;
      throw ListFetchException('Error fetching list from network', e);
    }
  }

  /// Loads and verifies manifest from local cache.
  Future<ListManifest?> _loadFromCache(ListCacheStorage storage) async {
    try {
      final jsonContent = await storage.readCachedList();
      final sigContent = await storage.readCachedSignature();

      if (jsonContent == null || sigContent == null) return null;

      final isSigValid = await _verifier.verifyContent(
        content: jsonContent,
        signatureSource: sigContent,
      );

      if (!isSigValid) {
        return null;
      }

      return ListManifest.fromString(jsonContent);
    } catch (_) {
      return null;
    }
  }
}
