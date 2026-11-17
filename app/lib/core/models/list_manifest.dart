import 'dart:convert';
import 'package:meta/meta.dart';
import 'list_entry.dart';

/// Exception thrown when list.json does not conform to specification or violates integrity rules.
class ListValidationException implements Exception {
  final String message;
  const ListValidationException(this.message);

  @override
  String toString() => 'ListValidationException: $message';
}

/// Represents the top-level structure of list.json (SPEC.md Section 5).
@immutable
class ListManifest {
  /// Schema version, must be 1.
  final int schema;

  /// Monotonically increasing dataset version number.
  final int version;

  /// ISO 8601 timestamp when this file was generated.
  final DateTime generatedAt;

  /// Date when the upstream source was last updated (e.g. "2026-11-10").
  final String sourceUpdatedAt;

  /// List of extremist entries.
  final List<ListEntry> entries;

  const ListManifest({
    required this.schema,
    required this.version,
    required this.generatedAt,
    required this.sourceUpdatedAt,
    required this.entries,
  });

  /// Parse from JSON map with schema validation.
  factory ListManifest.fromJson(Map<String, dynamic> json) {
    final schema = json['schema'] as int?;
    if (schema == null) {
      throw const ListValidationException("Missing 'schema' field in list.json");
    }
    if (schema != 1) {
      throw ListValidationException(
        "Unsupported schema version: $schema (expected 1)",
      );
    }

    final version = json['version'] as int?;
    if (version == null) {
      throw const ListValidationException("Missing 'version' field in list.json");
    }
    if (version <= 0) {
      throw ListValidationException("Invalid version number: $version");
    }

    final genAtRaw = json['generated_at'] as String?;
    DateTime generatedAt;
    if (genAtRaw == null || genAtRaw.isEmpty) {
      generatedAt = DateTime.now().toUtc();
    } else {
      try {
        generatedAt = DateTime.parse(genAtRaw).toUtc();
      } catch (e) {
        throw ListValidationException("Invalid 'generated_at' timestamp: $genAtRaw");
      }
    }

    final sourceUpdatedAt = (json['source_updated_at'] as String?)?.trim() ?? '';

    final entriesRaw = json['entries'];
    if (entriesRaw is! List) {
      throw const ListValidationException(
        "Missing or invalid 'entries' list in list.json",
      );
    }

    final entries = <ListEntry>[];
    for (var i = 0; i < entriesRaw.length; i++) {
      final item = entriesRaw[i];
      if (item is Map<String, dynamic>) {
        entries.add(ListEntry.fromJson(item));
      } else if (item is Map) {
        entries.add(ListEntry.fromJson(Map<String, dynamic>.from(item)));
      } else {
        throw ListValidationException(
          "Invalid entry format at index $i in 'entries'",
        );
      }
    }

    return ListManifest(
      schema: schema,
      version: version,
      generatedAt: generatedAt,
      sourceUpdatedAt: sourceUpdatedAt,
      entries: List.unmodifiable(entries),
    );
  }

  /// Parse from raw JSON string.
  factory ListManifest.fromString(String jsonString) {
    try {
      final dynamic decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic> && decoded is! Map) {
        throw const ListValidationException(
          "Invalid list.json root: expected a JSON object",
        );
      }
      return ListManifest.fromJson(Map<String, dynamic>.from(decoded as Map));
    } on FormatException catch (e) {
      throw ListValidationException("Failed to decode JSON: ${e.message}");
    }
  }

  /// Validates anti-rollback: new version must not be strictly less than cached version.
  void ensureNotRollback(int? cachedVersion) {
    if (cachedVersion != null && version < cachedVersion) {
      throw ListValidationException(
        "Rollback rejected: list version $version is older than cached version $cachedVersion",
      );
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'schema': schema,
      'version': version,
      'generated_at': generatedAt.toIso8601String(),
      'source_updated_at': sourceUpdatedAt,
      'entries': entries.map((e) => e.toJson()).toList(),
    };
  }

  @override
  String toString() =>
      'ListManifest(v: $version, generated: $generatedAt, entries: ${entries.length})';
}
