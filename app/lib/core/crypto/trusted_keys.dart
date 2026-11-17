import 'dart:convert';
import 'package:meta/meta.dart';

/// Represents a trusted Ed25519 public key embedded into the application.
@immutable
class TrustedPublicKey {
  /// Unique identifier of this key (e.g. "release_2026_v1").
  final String id;

  /// The exact 32-byte raw Ed25519 public key.
  final List<int> rawBytes;

  TrustedPublicKey({
    required this.id,
    required List<int> bytes,
  }) : rawBytes = List.unmodifiable(_normalizeBytes(bytes));

  static List<int> _normalizeBytes(List<int> bytes) {
    if (bytes.length == 32) {
      return bytes;
    }
    // Handle SubjectPublicKeyInfo DER format (44 bytes):
    // ASN.1 header is 12 bytes: 30 2a 30 05 06 03 2b 65 70 03 21 00
    if (bytes.length == 44 &&
        bytes[0] == 0x30 &&
        bytes[1] == 0x2a &&
        bytes[10] == 0x03 &&
        bytes[11] == 0x21 &&
        bytes[12] == 0x00) {
      return bytes.sublist(12);
    }
    throw ArgumentError(
      'Invalid Ed25519 public key byte length: ${bytes.length} (expected 32 raw bytes or 44 bytes SPKI)',
    );
  }

  /// Parse public key from Base64 string, Hex string, or PEM format.
  factory TrustedPublicKey.parse(String id, String encoded) {
    var clean = encoded.trim();

    // Strip PEM headers and footers if present
    if (clean.contains('-----BEGIN')) {
      clean = clean
          .replaceAll(RegExp(r'-----BEGIN[^-]+-----'), '')
          .replaceAll(RegExp(r'-----END[^-]+-----'), '')
          .replaceAll(RegExp(r'\s+'), '');
    } else {
      clean = clean.replaceAll(RegExp(r'\s+'), '');
    }

    // Try hex decoding if it's 64 or 88 hex chars
    if (RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(clean)) {
      final bytes = <int>[];
      for (var i = 0; i < clean.length; i += 2) {
        bytes.add(int.parse(clean.substring(i, i + 2), radix: 16));
      }
      return TrustedPublicKey(id: id, bytes: bytes);
    }

    // Otherwise decode as Base64
    final bytes = base64.decode(clean);
    return TrustedPublicKey(id: id, bytes: bytes);
  }

  /// Hexadecimal string representation of the 32-byte public key.
  String toHex() =>
      rawBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// Base64 string representation of the 32-byte raw public key.
  String toBase64() => base64.encode(rawBytes);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrustedPublicKey &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          toHex() == other.toHex();

  @override
  int get hashCode => Object.hash(id, toHex());

  @override
  String toString() => 'TrustedPublicKey(id: $id, hex: ${toHex()})';
}

/// Official embedded public keys (SPEC.md Section 4.4 and 9).
/// Contains the embedded primary key and supports key rotation via secondary keys.
const String kPrimaryReleasePublicKeyBase64 =
    'ganLxLRhhyDZUvlbsXa7twYfZJ7sv33zC2X3jKRdXRA=';

final List<TrustedPublicKey> kDefaultTrustedKeys = List.unmodifiable([
  TrustedPublicKey.parse('release_v1', kPrimaryReleasePublicKeyBase64),
]);
