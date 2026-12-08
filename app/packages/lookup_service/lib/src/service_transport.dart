import 'dart:async';
import 'dart:convert';

import 'package:core/ports.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

final Logger _log = Logger('ServiceTransport');

/// Address used when the user has not set one (`UserProfile.serviceUrl`).
const defaultServiceUrl = 'http://localhost:8080';

/// Default limit of one request: Ollama may be slow on the first call.
const serviceTimeout = Duration(seconds: 45);

/// How often a pending request checks its [CancelToken].
const _cancelPoll = Duration(milliseconds: 20);

/// Shortens [text] to at most [max] characters (code points).
String clip(String text, int max) {
  final runes = text.runes;
  return runes.length <= max ? text : String.fromCharCodes(runes.take(max));
}

/// Number of characters (code points) in [text], as the service counts them.
int charCount(String text) => text.runes.length;

/// Longest `context` the service accepts (T-167).
const maxServiceContext = 2000;

/// The `context` field of a request: [context] trimmed, or `null` (the field
/// is left out) when it is missing, blank or longer than
/// [maxServiceContext] characters. A long passage is dropped rather than
/// failing the request: the sentence is enough to answer.
String? contextField(String? context) {
  final passage = context?.trim();
  if (passage == null || passage.isEmpty) return null;
  if (charCount(passage) > maxServiceContext) {
    _log.fine('Context of ${charCount(passage)} characters is not sent');
    return null;
  }
  return passage;
}

/// One authorized JSON `POST` to the service, with error mapping.
///
/// Shared by the phrase provider and the context translator. Failures are
/// [ProviderUnavailable] with a code at the start of `message`. The token is
/// never logged or put into a message.
class ServiceTransport {
  /// Creates a transport; [baseUrl] and [token] are read on every request.
  const new({
    required this.client,
    required this.baseUrl,
    required this.token,
    required this.timeout,
    required this.tag,
  });

  /// Client owned by the caller.
  final http.Client client;

  /// Address of the service; `null` or blank means [defaultServiceUrl].
  final Future<String?> Function() baseUrl;

  /// Bearer token; `null` or blank means no token.
  final Future<String?> Function() token;

  /// Limit of one request, including the body.
  final Duration timeout;

  /// Name for log lines.
  final String tag;

  /// Posts [body] to [path] and returns the decoded JSON object.
  Future<Map<String, Object?>> post(
    String path,
    Map<String, Object?> body,
    CancelToken? cancel,
  ) async {
    cancel?.throwIfCancelled();
    final key = (await token())?.trim();
    cancel?.throwIfCancelled();
    if (key == null || key.isEmpty) {
      throw const ProviderUnavailable('no_key');
    }
    final base = (await baseUrl())?.trim();
    cancel?.throwIfCancelled();
    final uri = _uri(
      base == null || base.isEmpty ? defaultServiceUrl : base,
      path,
    );
    final response = await _send(uri, key, body, cancel);
    cancel?.throwIfCancelled();
    return _decode(response);
  }

  Uri _uri(String base, String path) {
    final trimmed = base.replaceFirst(RegExp(r'/+$'), '');
    try {
      final uri = Uri.parse('$trimmed$path');
      if (!uri.hasScheme || uri.host.isEmpty) throw const FormatException();
      return uri;
    } on FormatException {
      throw const ProviderUnavailable('network: bad service address');
    }
  }

  Future<http.Response> _send(
    Uri uri,
    String key,
    Map<String, Object?> body,
    CancelToken? cancel,
  ) async {
    _log.fine('$tag: POST ${uri.host}${uri.path}');
    final request = http.Request('POST', uri)
      ..headers['Authorization'] = 'Bearer $key'
      ..headers['Content-Type'] = 'application/json; charset=utf-8'
      ..bodyBytes = utf8.encode(jsonEncode(body));

    final aborted = Completer<http.Response>();
    final poller = cancel == null
        ? null
        : Timer.periodic(_cancelPoll, (_) {
            if (cancel.isCancelled && !aborted.isCompleted) {
              aborted.completeError(const CancelledException());
            }
          });
    try {
      final pending = client.send(request).then(http.Response.fromStream);
      // The abandoned request may still fail later; do not leave it unhandled.
      unawaited(pending.then<void>((_) {}, onError: (Object _) {}));
      return await Future.any([pending, aborted.future]).timeout(timeout);
    } on TimeoutException {
      _log.warning('$tag: request timed out');
      throw const ProviderUnavailable('timeout');
    } on CancelledException {
      rethrow;
    } on Object catch (e, s) {
      // ClientException, socket and TLS errors: all mean "no network".
      _log.warning('$tag: request failed', e, s);
      throw const ProviderUnavailable('network');
    } finally {
      poller?.cancel();
    }
  }

  Map<String, Object?> _decode(http.Response response) {
    final code = response.statusCode;
    if (code != 200) {
      final reason = switch (code) {
        401 => 'bad_token',
        429 => 'rate_limit',
        503 when _errorCode(response) == 'api_disabled' => 'service_disabled',
        502 => 'server_error',
        504 => 'timeout',
        _ => 'http_$code',
      };
      _log.warning('$tag: service answered $code ($reason)');
      throw ProviderUnavailable('$reason: HTTP $code');
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes))!
          as Map<String, Object?>;
    } on Object catch (e, s) {
      _log.warning('$tag: bad response', e, s);
      throw const ProviderUnavailable('bad_response');
    }
  }

  String? _errorCode(http.Response response) {
    try {
      final doc = jsonDecode(utf8.decode(response.bodyBytes));
      return (doc as Map<String, Object?>)['error'] as String?;
    } on Object {
      return null;
    }
  }
}
