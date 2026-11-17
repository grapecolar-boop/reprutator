import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:check_app/core/core.dart';

void main() {
  group('Ed25519Verifier & TrustedPublicKey', () {
    test('parses public key from Base64, Hex, and SPKI PEM', () async {
      final algo = Ed25519();
      final keyPair = await algo.newKeyPair();
      final pubKey = await keyPair.extractPublicKey();
      final rawBytes = pubKey.bytes;

      final b64 = base64.encode(rawBytes);
      final fromB64 = TrustedPublicKey.parse('test_b64', b64);
      expect(fromB64.rawBytes, equals(rawBytes));

      final hex = rawBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      final fromHex = TrustedPublicKey.parse('test_hex', hex);
      expect(fromHex.rawBytes, equals(rawBytes));

      final pem = '-----BEGIN PUBLIC KEY-----\n$b64\n-----END PUBLIC KEY-----';
      final fromPem = TrustedPublicKey.parse('test_pem', pem);
      expect(fromPem.rawBytes, equals(rawBytes));
    });

    test('verifies valid signature generated dynamically', () async {
      final algo = Ed25519();
      final keyPair = await algo.newKeyPair();
      final pubKey = await keyPair.extractPublicKey();

      final trustedKey = TrustedPublicKey(
        id: 'dyn_key',
        bytes: pubKey.bytes,
      );

      final verifier = Ed25519Verifier(trustedKeys: [trustedKey]);

      const testContent = '{"schema": 1, "test": true}';
      final contentBytes = utf8.encode(testContent);
      final signature = await algo.sign(contentBytes, keyPair: keyPair);

      // Verify raw bytes
      final rawResult = await verifier.verifyBytes(
        data: contentBytes,
        signatureBytes: signature.bytes,
      );
      expect(rawResult, isTrue);

      // Verify Base64 string
      final b64Sig = base64.encode(signature.bytes);
      final b64Result = await verifier.verifyContent(
        content: testContent,
        signatureSource: b64Sig,
      );
      expect(b64Result, isTrue);

      // Verify Base64 string with trailing newline/whitespaces (as sign.py produces)
      final paddedB64Result = await verifier.verifyContent(
        content: testContent,
        signatureSource: '$b64Sig\n  ',
      );
      expect(paddedB64Result, isTrue);
    });

    test('rejects tampered content', () async {
      final algo = Ed25519();
      final keyPair = await algo.newKeyPair();
      final pubKey = await keyPair.extractPublicKey();
      final verifier = Ed25519Verifier(
        trustedKeys: [TrustedPublicKey(id: 'k1', bytes: pubKey.bytes)],
      );

      const original = '{"schema": 1, "version": 1}';
      final signature = await algo.sign(utf8.encode(original), keyPair: keyPair);
      final b64Sig = base64.encode(signature.bytes);

      // Tampered 1 character
      const tampered = '{"schema": 1, "version": 2}';
      final isValid = await verifier.verifyContent(
        content: tampered,
        signatureSource: b64Sig,
      );
      expect(isValid, isFalse);
    });

    test('rejects tampered signature', () async {
      final algo = Ed25519();
      final keyPair = await algo.newKeyPair();
      final pubKey = await keyPair.extractPublicKey();
      final verifier = Ed25519Verifier(
        trustedKeys: [TrustedPublicKey(id: 'k1', bytes: pubKey.bytes)],
      );

      const content = '{"test": 123}';
      final signature = await algo.sign(utf8.encode(content), keyPair: keyPair);
      final tamperedSig = List<int>.from(signature.bytes);
      tamperedSig[0] ^= 0xFF; // flip bits

      final isValid = await verifier.verifyBytes(
        data: utf8.encode(content),
        signatureBytes: tamperedSig,
      );
      expect(isValid, isFalse);
    });

    test('rejects signatures created by untrusted key', () async {
      final algo = Ed25519();
      final trustedPair = await algo.newKeyPair();
      final untrustedPair = await algo.newKeyPair();

      final trustedPub = await trustedPair.extractPublicKey();
      final verifier = Ed25519Verifier(
        trustedKeys: [TrustedPublicKey(id: 'trusted', bytes: trustedPub.bytes)],
      );

      const content = '{"legit": true}';
      final untrustedSig = await algo.sign(
        utf8.encode(content),
        keyPair: untrustedPair,
      );

      final isValid = await verifier.verifyBytes(
        data: utf8.encode(content),
        signatureBytes: untrustedSig.bytes,
      );
      expect(isValid, isFalse);
    });

    test('supports key rotation with multiple trusted keys', () async {
      final algo = Ed25519();
      final oldKey = await algo.newKeyPair();
      final newKey = await algo.newKeyPair();

      final oldPub = await oldKey.extractPublicKey();
      final newPub = await newKey.extractPublicKey();

      final verifier = Ed25519Verifier(
        trustedKeys: [
          TrustedPublicKey(id: 'old_key', bytes: oldPub.bytes),
          TrustedPublicKey(id: 'new_key', bytes: newPub.bytes),
        ],
      );

      const content = '{"rotation": true}';
      final sigOld = await algo.sign(utf8.encode(content), keyPair: oldKey);
      final sigNew = await algo.sign(utf8.encode(content), keyPair: newKey);

      final resultOld = await verifier.verifyDetailed(
        data: utf8.encode(content),
        signatureBytes: sigOld.bytes,
      );
      expect(resultOld.isValid, isTrue);
      expect(resultOld.matchedKeyId, equals('old_key'));

      final resultNew = await verifier.verifyDetailed(
        data: utf8.encode(content),
        signatureBytes: sigNew.bytes,
      );
      expect(resultNew.isValid, isTrue);
      expect(resultNew.matchedKeyId, equals('new_key'));
    });

    test('verifies cross-language fixture from Python scripts/sign.py with embedded release key', () async {
      // Data signed by scripts/release_ed25519.key in Python
      const fixtureData = '{"schema": 1, "version": 10, "entries": []}';
      const fixtureSig =
          'OXHivtCuohSG3S9arXfRqkRNuNFCGe/8yuUs4jdZwqh32nVmbJBFBboRkKS3BR8LsDPSSDqTW5HxZxxq37PYCQ==';

      final defaultVerifier = Ed25519Verifier(); // uses kDefaultTrustedKeys
      final isValid = await defaultVerifier.verifyContent(
        content: fixtureData,
        signatureSource: fixtureSig,
      );

      expect(isValid, isTrue);
    });
  });
}
