import '../../domain/lookup/context_gloss.dart';
import '../../domain/lookup/ids.dart';
import '../../domain/lookup/lookup_mode.dart';
import '../../domain/lookup/lookup_query.dart';
import '../../domain/lookup/lookup_result.dart';
import '../../domain/lookup/provider_info.dart';
import '../../ports/cancel_token.dart';
import '../../ports/context_translator.dart';
import '../../ports/lookup_provider.dart';

/// Reads whether a provider is on; called before every request, so a change
/// in settings works at once.
typedef IsEnabled = Future<bool> Function();

/// A [LookupProvider] the user can turn off in settings.
///
/// While [_enabled] gives `false`, [lookup] throws `ProviderUnavailable` with
/// the code `off` and the wrapped provider is not asked. In a
/// `FallbackLookupProvider` it is then skipped.
class SwitchableLookupProvider implements LookupProvider {
  /// Wraps [_provider].
  new(this._provider, {required this._enabled});

  final LookupProvider _provider;
  final IsEnabled _enabled;

  @override
  ProviderId get id => _provider.id;

  @override
  ProviderInfo get info => _provider.info;

  @override
  bool supports(LookupMode mode) => _provider.supports(mode);

  @override
  Future<LookupResult> lookup(LookupQuery query, {CancelToken? cancel}) async {
    if (!await _enabled()) {
      throw ProviderUnavailable('off: ${id.value} is turned off in settings');
    }
    return await _provider.lookup(query, cancel: cancel);
  }
}

/// A [ContextTranslator] the user can turn off in settings.
///
/// While [_enabled] gives `false`, [translate] throws `ProviderUnavailable`
/// with the code `off` and the wrapped translator is not asked.
class SwitchableContextTranslator implements ContextTranslator {
  /// Wraps [_translator].
  new(this._translator, {required this._enabled});

  final ContextTranslator _translator;
  final IsEnabled _enabled;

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
    if (!await _enabled()) {
      throw const ProviderUnavailable('off: the service is turned off');
    }
    return await _translator.translate(
      word: word,
      sentence: sentence,
      mode: mode,
      lemma: lemma,
      context: context,
      senses: senses,
      cancel: cancel,
    );
  }
}
