/// Why a phrase or a word in context could not be translated.
enum PhraseFailureKind {
  /// No API key is stored (`no_key`).
  noKey,

  /// The request did not reach the service (`network`).
  network,

  /// The service did not answer in time (`timeout`).
  timeout,

  /// The service rejected the key (`bad_key`).
  badKey,

  /// The plan's character quota is used up (`quota`).
  quota,

  /// Too many requests (`rate_limit`).
  rateLimit,

  /// The service failed (`server_error`).
  serverError,

  /// Any other failure, including an unreadable answer.
  other,

  /// The provider answered with nothing to show.
  notFound,

  /// The selection is longer than one sentence, or longer than
  /// `TranslatePhrase.maxLength` characters. The provider was not asked.
  tooLong,

  /// The service rejected the access token (`bad_token`, HTTP 401).
  badToken,

  /// The service has no token set, so its online API is off
  /// (`service_disabled`, HTTP 503 `api_disabled`).
  serviceDisabled,

  /// The user turned the provider off in settings (`off`).
  turnedOff,
}

/// Reads the code a provider puts at the start of `ProviderUnavailable`.
///
/// Returns the code (`no_key`, `network`, ...) or `null` when the message does
/// not start with one.
String? providerFailureCode(String? message) =>
    RegExp('^[a-z0-9_]+').stringMatch(message ?? '');

/// Maps the code at the start of a `ProviderUnavailable` message to a kind;
/// an unknown or missing code is [PhraseFailureKind.other].
PhraseFailureKind phraseFailureKindOf(String? message) =>
    switch (providerFailureCode(message)) {
      'no_key' => PhraseFailureKind.noKey,
      'network' => PhraseFailureKind.network,
      'timeout' => PhraseFailureKind.timeout,
      'bad_key' => PhraseFailureKind.badKey,
      'quota' => PhraseFailureKind.quota,
      'rate_limit' => PhraseFailureKind.rateLimit,
      'server_error' => PhraseFailureKind.serverError,
      'bad_token' => PhraseFailureKind.badToken,
      'service_disabled' => PhraseFailureKind.serviceDisabled,
      'off' => PhraseFailureKind.turnedOff,
      _ => PhraseFailureKind.other,
    };
