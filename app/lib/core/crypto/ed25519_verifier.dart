import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:meta/meta.dart';
import 'trusted_keys.dart';

/// Detailed result of signature verification.
@immutable
class VerificationResult {
  final bool isValid;
  final String? matchedKeyId;
  final String? errorMessage;

  const VerificationResult.success(this.matchedKeyId)
      : isValid = true,
        errorMessage = null;

  const VerificationResult.failure(this.errorMessage)
      : isValid = false,
        matchedKeyId = null;

  @override
  String toString() => isValid
      ? 'VerificationResult.success(keyId: $matchedKeyId)'
      : 'VerificationResult.failure($errorMessage)';
}

/// Verifies Ed25519 signatures of list.json using embedded trusted public keys.
class Ed25519Verifier {
  final List<TrustedPublicKey> _trustedKeys;
  final Ed25519 _algorithm;

  Ed25519Verifier({
    List<TrustedPublicKey>? trustedKeys,
    Ed25519? algorithm,
  })  : _trustedKeys = trustedKeys ?? kDefaultTrustedKeys,
        _algorithm = algorithm ?? Ed25519();

  /// List of active trusted public keys configured in this verifier.
  List<TrustedPublicKey> get trustedKeys => _trustedKeys;

  /// Decodes signature bytes from raw bytes, base64 text, or hex string.
  static List<int>? parseSignature(dynamic signatureSource) {
    if (signatureSource == null) return null;

    if (signatureSource is List<int>) {
      if (signatureSource.length == 64) {
        return signatureSource;
      }
      // If it's a byte array containing ASCII/UTF-8 base64 text:
      try {
        final text = utf8.decode(signatureSource).trim();
        return parseSignature(text);
      } catch (_) {
        return null;
      }
    }

    if (signatureSource is String) {
      final clean = signatureSource.replaceAll(RegExp(r'\s+'), '');
      if (clean.length == 128 && RegExp(r'^[0-9a-fA-F]+$').hasMatch(clean)) {
        final bytes = <int>[];
        for (var i = 0; i < clean.length; i += 2) {
          bytes.add(int.parse(clean.substring(i, i + 2), radix: 16));
        }
        return bytes.length == 64 ? bytes : null;
      }

      try {
        final decoded = base64.decode(clean);
        return decoded.length == 64 ? decoded : null;
      } catch (_) {
        return null;
      }
    }

    return null;
  }

  /// Verifies [data] bytes against [signatureBytes] using all embedded trusted keys.
  Future<VerificationResult> verifyDetailed({
    required List<int> data,
    required List<int> signatureBytes,
  }) async {
    if (signatureBytes.length != 64) {
      return VerificationResult.failure(
        'Invalid signature length: ${signatureBytes.length} bytes (expected 64)',
      );
    }

    if (_trustedKeys.isEmpty) {
      return const VerificationResult.failure(
        'No trusted public keys configured in verifier',
      );
    }

    for (final key in _trustedKeys) {
      try {
        final publicKey = SimplePublicKey(
          key.rawBytes,
          type: KeyPairType.ed25519,
        );

        final signature = Signature(
          signatureBytes,
          publicKey: publicKey,
        );

        final isMatch = await _algorithm.verify(
          data,
          signature: signature,
        );

        if (isMatch) {
          return VerificationResult.success(key.id);
        }
      } catch (_) {
        // Continue to check next trusted key
      }
    }

    return const VerificationResult.failure(
      'Signature verification failed against all trusted public keys',
    );
  }

  /// Convenience boolean verification for raw bytes.
  Future<bool> verifyBytes({
    required List<int> data,
    required List<int> signatureBytes,
  }) async {
    final result = await verifyDetailed(
      data: data,
      signatureBytes: signatureBytes,
    );
    return result.isValid;
  }

  /// Verifies UTF-8 [content] against [signatureSource] (base64 string, hex string, or raw bytes).
  Future<bool> verifyContent({
    required String content,
    required dynamic signatureSource,
  }) async {
    final sigBytes = parseSignature(signatureSource);
    if (sigBytes == null) return false;

    final dataBytes = utf8.encode(content);
    return verifyBytes(data: dataBytes, signatureBytes: sigBytes);
  }
}
