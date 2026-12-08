import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import 'service_transport.dart';

final Logger _log = Logger('ServicePhraseProvider');

/// Id of [ServicePhraseProvider] in history and `UserProfile.providerOrder`.
const servicePhraseProviderId = ProviderId('service');

// Limits of the service for `POST /api/v1/phrase`.
const _maxText = 500;
const _maxSentence = 1000;

/// Translates a phrase en to ru through `POST /api/v1/phrase` of the service.
///
/// The answer is one [Sense] with the translation and the `note`;
/// `LookupResult.provider` is `service/ollama` or `service/deepl`. Failures
/// are [ProviderUnavailable] with a code at the start of `message` (`no_key`
/// for a missing token, `network`, `timeout`, `bad_token`, `rate_limit`,
/// `service_disabled`, `server_error`, `http_<code>`, `bad_response`, `other`
/// for a text over the service limits) or [LookupNotFound] for an empty
/// translation. The token is never logged or put into a message.
class ServicePhraseProvider implements LookupProvider {
  /// Creates a provider.
  ///
  /// [baseUrl] and [token] are called on every lookup, because the user may
  /// change them in settings; a `null` address means [defaultServiceUrl], a
  /// `null` or blank token means no token. [timeout] limits one request.
  new({
    required http.Client client,
    required Future<String?> Function() baseUrl,
    required Future<String?> Function() token,
    this.timeout = serviceTimeout,
  }) : _transport = ServiceTransport(
         client: client,
         baseUrl: baseUrl,
         token: token,
         timeout: timeout,
         tag: 'phrase',
       );

  /// Limit of one request.
  final Duration timeout;

  final ServiceTransport _transport;

  @override
  ProviderId get id => servicePhraseProviderId;

  @override
  ProviderInfo get info => const ProviderInfo(
    name: 'Service',
    isOnline: true,
    modes: {LookupMode.enRu},
  );

  @override
  bool supports(LookupMode mode) => info.modes.contains(mode);

  @override
  Future<LookupResult> lookup(LookupQuery query, {CancelToken? cancel}) async {
    cancel?.throwIfCancelled();
    if (!supports(query.mode)) {
      throw const ProviderUnavailable('unsupported_mode');
    }
    final text = query.text.trim();
    final sentence = query.sentence?.trim();
    if (charCount(text) > _maxText ||
        (sentence != null && charCount(sentence) > _maxSentence)) {
      throw const ProviderUnavailable(
        'other: text is too long for the service',
      );
    }
    final context = contextField(query.context);
    final doc = await _transport.post('/api/v1/phrase', {
      'text': text,
      if (sentence != null && sentence.isNotEmpty) 'sentence': sentence,
      'context': ?context,
      'mode': 'en-ru',
    }, cancel);
    return _parse(doc);
  }

  LookupResult _parse(Map<String, Object?> doc) {
    final String translation;
    final String? note;
    final String provider;
    try {
      translation = (doc['translation'] ?? '') as String;
      note = (doc['note'] as String?)?.trim();
      provider = doc['provider']! as String;
    } on Object catch (e, s) {
      _log.warning('Bad phrase response', e, s);
      throw const ProviderUnavailable('bad_response');
    }
    if (translation.trim().isEmpty) {
      throw const LookupNotFound('empty translation');
    }
    return LookupResult(
      provider: ProviderId('service/$provider'),
      senses: [
        Sense(
          text: translation.trim(),
          note: note == null || note.isEmpty ? null : note,
        ),
      ],
    );
  }
}
