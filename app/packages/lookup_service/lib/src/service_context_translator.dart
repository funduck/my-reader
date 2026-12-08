import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import 'service_transport.dart';

final Logger _log = Logger('ServiceContextTranslator');

// Limits of the service for `POST /api/v1/word`.
const _maxWord = 100;
const _maxSentence = 1000;
const _maxSenses = 30;
const _maxSenseLength = 300;

/// Tells what a word means in its sentence through `POST /api/v1/word`.
///
/// `senses` are cut to 30 strings of 300 characters; a `word` over 100 or a
/// `sentence` over 1000 characters is not sent: the call fails with
/// `ProviderUnavailable('other: ...')`. `context` (T-167) is sent trimmed
/// when it is not blank and fits 2000 characters; a longer one is left out.
/// `ContextGloss.provider` is `service/<provider>`; `at` comes from the clock (`ExplainInContext`
/// replaces it anyway). Failures are the same as for `ServicePhraseProvider`.
/// The token is never logged or put into a message.
class ServiceContextTranslator implements ContextTranslator {
  /// Creates a translator.
  ///
  /// `baseUrl` and `token` are called on every request. `clock` gives the
  /// time of the answer. [timeout] limits one request.
  new({
    required http.Client client,
    required Future<String?> Function() baseUrl,
    required Future<String?> Function() token,
    required this._clock,
    this.timeout = serviceTimeout,
  }) : _transport = ServiceTransport(
         client: client,
         baseUrl: baseUrl,
         token: token,
         timeout: timeout,
         tag: 'word',
       );

  /// Limit of one request.
  final Duration timeout;

  final DateTime Function() _clock;
  final ServiceTransport _transport;

  @override
  Future<ContextGloss> translate({
    required String word,
    required String sentence,
    required LookupMode mode,
    String? lemma,
    String? context,
    List<String> senses = const [],
    CancelToken? cancel,
  }) async {
    cancel?.throwIfCancelled();
    final w = word.trim();
    final s = sentence.trim();
    if (charCount(w) > _maxWord || charCount(s) > _maxSentence) {
      throw const ProviderUnavailable(
        'other: text is too long for the service',
      );
    }
    final base = lemma?.trim();
    final passage = contextField(context);
    final doc = await _transport.post('/api/v1/word', {
      'word': w,
      if (base != null && base.isNotEmpty) 'lemma': base,
      'sentence': s,
      'context': ?passage,
      'senses': [
        for (final sense in senses.take(_maxSenses))
          clip(sense, _maxSenseLength),
      ],
      'mode': mode == LookupMode.enRu ? 'en-ru' : 'en-en',
    }, cancel);
    return _parse(doc, mode);
  }

  ContextGloss _parse(Map<String, Object?> doc, LookupMode mode) {
    final String translation;
    final String? note;
    final int? sense;
    final String provider;
    try {
      translation = (doc['translation'] ?? '') as String;
      note = (doc['note'] as String?)?.trim();
      sense = (doc['sense'] as num?)?.toInt();
      provider = doc['provider']! as String;
    } on Object catch (e, s) {
      _log.warning('Bad word response', e, s);
      throw const ProviderUnavailable('bad_response');
    }
    if (translation.trim().isEmpty) {
      throw const LookupNotFound('empty translation');
    }
    return ContextGloss(
      translation: translation.trim(),
      note: note == null || note.isEmpty ? null : note,
      senseIndex: sense,
      provider: ProviderId('service/$provider'),
      mode: mode,
      at: _clock().toUtc(),
    );
  }
}
