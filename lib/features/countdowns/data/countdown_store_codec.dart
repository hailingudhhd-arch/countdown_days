import 'dart:convert';

import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:crypto/crypto.dart';

/// Parsed validation envelope shared by the local repository and data exchange.
class CountdownStoreEnvelope {
  const CountdownStoreEnvelope({
    required this.schemaVersion,
    required this.integrityVerified,
    required this.rawEvents,
  });

  final int schemaVersion;
  final bool integrityVerified;
  final List<Object?> rawEvents;
}

class DecodedCountdownStore {
  const DecodedCountdownStore({
    required this.schemaVersion,
    required this.integrityVerified,
    required this.events,
  });

  final int schemaVersion;
  final bool integrityVerified;
  final List<CountdownEvent> events;
}

/// The single source of truth for the on-disk countdown JSON format.
class CountdownStoreCodec {
  const CountdownStoreCodec._();

  /// Schema written by this build. Version 1 stores remain readable and are
  /// upgraded atomically on the next successful save.
  static const int currentSchemaVersion = 2;
  static const int legacySchemaVersion = 1;
  static const String checksumAlgorithm = 'sha256';
  static const String integrityFailedMessage =
      'Countdown store integrity check failed.';
  static const String legacyIntegrityNotAllowedMessage =
      'schemaVersion 1 stores must not contain integrity metadata.';
  static const String unsupportedSchemaVersionPrefix =
      'Unsupported countdown schema version';
  static const Set<String> _storeEnvelopeFields = <String>{
    'schemaVersion',
    'integrity',
    'events',
  };
  static const Set<String> _integrityFields = <String>{'algorithm', 'digest'};
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

  /// Whether [error] means the payload was written by a newer schema version.
  /// Callers must fail closed instead of falling back to an older backup or
  /// overwriting the file in place.
  static bool isUnsupportedSchemaVersionError(FormatException error) {
    return error.message.toString().startsWith(unsupportedSchemaVersionPrefix);
  }

  static String encode(List<CountdownEvent> events) {
    final rawEvents = events
        .map((event) => event.toJson())
        .toList(growable: false);
    return jsonEncode(<String, Object>{
      'schemaVersion': currentSchemaVersion,
      'integrity': <String, Object>{
        'algorithm': checksumAlgorithm,
        'digest': digestFor(rawEvents),
      },
      'events': rawEvents,
    });
  }

  static DecodedCountdownStore decode(String source) {
    final envelope = parseEnvelope(source);
    return DecodedCountdownStore(
      schemaVersion: envelope.schemaVersion,
      integrityVerified: envelope.integrityVerified,
      events: decodeEvents(envelope.rawEvents),
    );
  }

  static CountdownStoreEnvelope parseEnvelope(String source) {
    final normalized = source.startsWith('\uFEFF')
        ? source.substring(1)
        : source;
    final decoded = jsonDecode(normalized);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Countdown store must be a JSON object.');
    }
    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int ||
        (schemaVersion != currentSchemaVersion &&
            schemaVersion != legacySchemaVersion)) {
      throw FormatException('$unsupportedSchemaVersionPrefix: $schemaVersion');
    }

    final rawEvents = decoded['events'];
    if (rawEvents is! List<Object?>) {
      throw const FormatException('Countdown store events must be a list.');
    }
    if (schemaVersion == legacySchemaVersion &&
        decoded.containsKey('integrity')) {
      throw const FormatException(legacyIntegrityNotAllowedMessage);
    }
    _rejectUnknownFields(decoded, _storeEnvelopeFields, 'Countdown store');
    var integrityVerified = false;
    if (schemaVersion == currentSchemaVersion) {
      _verifyIntegrity(decoded, rawEvents);
      integrityVerified = true;
    }
    return CountdownStoreEnvelope(
      schemaVersion: schemaVersion,
      integrityVerified: integrityVerified,
      rawEvents: List<Object?>.unmodifiable(rawEvents),
    );
  }

  static List<CountdownEvent> decodeEvents(List<Object?> rawEvents) {
    return rawEvents
        .map((rawEvent) {
          if (rawEvent is! Map<String, dynamic>) {
            throw const FormatException('A countdown event must be an object.');
          }
          return CountdownEvent.fromJson(rawEvent);
        })
        .toList(growable: false);
  }

  static void _verifyIntegrity(
    Map<String, dynamic> decoded,
    List<Object?> rawEvents,
  ) {
    final integrity = decoded['integrity'];
    if (integrity is! Map) {
      throw const FormatException(
        'Countdown store integrity metadata is missing.',
      );
    }
    for (final key in integrity.keys) {
      if (!_integrityFields.contains(key)) {
        throw FormatException(
          'Countdown store integrity contains unknown field: $key',
        );
      }
    }
    final algorithm = integrity['algorithm'];
    if (algorithm != checksumAlgorithm) {
      throw FormatException(
        'Unsupported countdown integrity algorithm: $algorithm',
      );
    }
    final digest = integrity['digest'];
    if (digest is! String || !_sha256Pattern.hasMatch(digest)) {
      throw const FormatException(
        'Countdown store integrity digest is malformed.',
      );
    }
    if (digestFor(rawEvents) != digest) {
      throw const FormatException(integrityFailedMessage);
    }
  }

  static void _rejectUnknownFields(
    Map<dynamic, dynamic> json,
    Set<String> allowedFields,
    String owner,
  ) {
    for (final key in json.keys) {
      if (key is! String || !allowedFields.contains(key)) {
        throw FormatException('$owner contains unknown field: $key');
      }
    }
  }

  /// Stable SHA-256 over a canonical JSON encoding (object keys sorted at
  /// every depth), so harmless whitespace or key-order differences do not
  /// break integrity while any edited value does.
  static String digestFor(Object? value) {
    final canonical = _canonicalJson(value);
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  static String _canonicalJson(Object? value) {
    if (value == null || value is num || value is bool || value is String) {
      return jsonEncode(value);
    }
    if (value is List) {
      return '[${value.map(_canonicalJson).join(',')}]';
    }
    if (value is Map) {
      final entries =
          value.entries
              .map(
                (entry) => MapEntry<String, Object?>(
                  entry.key.toString(),
                  entry.value,
                ),
              )
              .toList(growable: false)
            ..sort((left, right) => left.key.compareTo(right.key));
      return '{${entries.map((entry) => '${jsonEncode(entry.key)}:${_canonicalJson(entry.value)}').join(',')}}';
    }
    throw FormatException(
      'Countdown store contains an unsupported JSON value: ${value.runtimeType}',
    );
  }
}
