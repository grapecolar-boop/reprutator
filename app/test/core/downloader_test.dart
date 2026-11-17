import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:check_app/core/core.dart';

class FakeHttpClient extends http.BaseClient {
  final Future<http.Response> Function(http.BaseRequest request) handler;

  FakeHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await handler(request);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}

void main() {
  group('ListDownloader & Storage', () {
    late Ed25519 algo;
    late SimpleKeyPair keyPair;
    late SimplePublicKey pubKey;
    late Ed25519Verifier verifier;

    setUp(() async {
      algo = Ed25519();
      keyPair = await algo.newKeyPair();
      pubKey = await keyPair.extractPublicKey();
      verifier = Ed25519Verifier(
        trustedKeys: [TrustedPublicKey(id: 'test_key', bytes: pubKey.bytes)],
      );
    });

    test('rejects non-HTTPS list or signature URLs (SPEC Section 9)', () {
      expect(
        () => ListDownloader(
          listUri: Uri.parse('http://example.com/list.json'),
          verifier: verifier,
        ),
        throwsA(isA<InsecureProtocolException>()),
      );

      expect(
        () => ListDownloader(
          listUri: Uri.parse('https://example.com/list.json'),
          signatureUri: Uri.parse('http://example.com/list.json.sig'),
          verifier: verifier,
        ),
        throwsA(isA<InsecureProtocolException>()),
      );
    });

    test('downloads, verifies signature, caches, and returns ListManifest on success', () async {
      const validJson = '''
{
  "schema": 1,
  "version": 100,
  "generated_at": "2026-11-12T00:00:00Z",
  "source_updated_at": "2026-11-11",
  "entries": [
    {
      "entry_id": "e-1",
      "origin": "official",
      "tg_id": 111,
      "type": "channel",
      "usernames": ["ch1"],
      "invite_hashes": [],
      "title": "Ch 1",
      "source_url": "",
      "added_at": "2026-11-11"
    }
  ]
}
''';
      final sig = await algo.sign(utf8.encode(validJson), keyPair: keyPair);
      final sigB64 = base64.encode(sig.bytes);

      final client = FakeHttpClient((request) async {
        if (request.url.path.endsWith('.json')) {
          return http.Response(validJson, 200);
        } else if (request.url.path.endsWith('.sig')) {
          return http.Response('$sigB64\n', 200);
        }
        return http.Response('Not found', 404);
      });

      final storage = InMemoryListCacheStorage();
      final downloader = ListDownloader(
        listUri: Uri.parse('https://example.com/list.json'),
        client: client,
        verifier: verifier,
        storage: storage,
      );

      final manifest = await downloader.fetchList();

      expect(manifest.version, equals(100));
      expect(manifest.entries.length, equals(1));
      expect(manifest.entries.first.entryId, equals('e-1'));

      // Verify that data was persisted to cache
      expect(await storage.readCachedList(), equals(validJson));
      expect(await storage.readCachedSignature(), equals(sigB64));
    });

    test('throws SignatureVerificationException when signature is invalid', () async {
      const jsonContent = '{"schema": 1, "version": 5, "entries": []}';
      const fakeSig =
          'AAAAOXHivtCuohSG3S9arXfRqkRNuNFCGe/8yuUs4jdZwqh32nVmbJBFBboRkKS3BR8LsDPSSDqTW5HxZxxq37PYCQ==';

      final client = FakeHttpClient((request) async {
        if (request.url.path.endsWith('.json')) {
          return http.Response(jsonContent, 200);
        }
        return http.Response(fakeSig, 200);
      });

      final downloader = ListDownloader(
        listUri: Uri.parse('https://example.com/list.json'),
        client: client,
        verifier: verifier,
      );

      expect(
        () => downloader.fetchList(),
        throwsA(isA<SignatureVerificationException>()),
      );
    });

    test('throws AntiRollbackException when server serves older version than cached', () async {
      const cachedJson = '{"schema": 1, "version": 50, "entries": []}';
      final cachedSig = await algo.sign(utf8.encode(cachedJson), keyPair: keyPair);

      final storage = InMemoryListCacheStorage(
        initialJson: cachedJson,
        initialSig: base64.encode(cachedSig.bytes),
      );

      // Server tries to serve an older version 40 (rollback attack)
      const olderJson = '{"schema": 1, "version": 40, "entries": []}';
      final olderSig = await algo.sign(utf8.encode(olderJson), keyPair: keyPair);

      final client = FakeHttpClient((request) async {
        if (request.url.path.endsWith('.json')) {
          return http.Response(olderJson, 200);
        }
        return http.Response(base64.encode(olderSig.bytes), 200);
      });

      final downloader = ListDownloader(
        listUri: Uri.parse('https://example.com/list.json'),
        client: client,
        verifier: verifier,
        storage: storage,
      );

      expect(
        () => downloader.fetchList(),
        throwsA(isA<AntiRollbackException>()),
      );
    });

    test('falls back to verified cached list when network is unavailable', () async {
      const cachedJson = '''
{
  "schema": 1,
  "version": 10,
  "generated_at": "2026-11-10T00:00:00Z",
  "source_updated_at": "2026-11-10",
  "entries": [
    {
      "entry_id": "cached-entry",
      "origin": "official",
      "type": "channel",
      "title": "Offline Channel"
    }
  ]
}
''';
      final cachedSig = await algo.sign(utf8.encode(cachedJson), keyPair: keyPair);

      final storage = InMemoryListCacheStorage(
        initialJson: cachedJson,
        initialSig: base64.encode(cachedSig.bytes),
      );

      // Failing network client (e.g. offline / HTTP 500)
      final client = FakeHttpClient((request) async {
        return http.Response('Server error', 500);
      });

      final downloader = ListDownloader(
        listUri: Uri.parse('https://example.com/list.json'),
        client: client,
        verifier: verifier,
        storage: storage,
      );

      final manifest = await downloader.fetchList();
      expect(manifest.version, equals(10));
      expect(manifest.entries.first.entryId, equals('cached-entry'));
      expect(manifest.entries.first.title, equals('Offline Channel'));
    });
  });
}
