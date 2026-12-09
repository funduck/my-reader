import '../../domain/lookup/ids.dart';
import '../../domain/lookup/lookup_mode.dart';
import '../../domain/lookup/lookup_query.dart';
import '../../domain/lookup/lookup_result.dart';
import '../../domain/lookup/provider_info.dart';
import '../../ports/cancel_token.dart';
import '../../ports/lookup_provider.dart';
import 'phrase_failure_kind.dart';

/// Asks several providers in turn and answers with the first that can.
///
/// Used where one provider is the main one and another a spare: phrases go to
/// the service, then to the user's own DeepL key (T-160). Only providers that
/// support the query's mode are asked. A provider that throws
/// `ProviderUnavailable` passes the query on; `LookupNotFound` and
/// `CancelledException` end the search at once. When all are unavailable, the
/// thrown failure is the one of the first provider whose code is neither
/// `no_key` nor `off` (a missing key says less than a real network error);
/// else the first `no_key` (a provider turned off in settings says the least);
/// else the first failure. [id] and [info] are the first provider's.
class FallbackLookupProvider implements LookupProvider {
  /// Creates the provider over [providers], in the order they are asked.
  ///
  /// [providers] must not be empty.
  new(List<LookupProvider> providers)
    : assert(providers.isNotEmpty, 'no providers'),
      _providers = List.unmodifiable(providers);

  final List<LookupProvider> _providers;

  @override
  ProviderId get id => _providers.first.id;

  @override
  ProviderInfo get info => _providers.first.info;

  @override
  bool supports(LookupMode mode) => _providers.any((p) => p.supports(mode));

  @override
  Future<LookupResult> lookup(LookupQuery query, {CancelToken? cancel}) async {
    final failures = <ProviderUnavailable>[];
    for (final provider in _providers) {
      if (!provider.supports(query.mode)) continue;
      cancel?.throwIfCancelled();
      try {
        return await provider.lookup(query, cancel: cancel);
      } on ProviderUnavailable catch (e) {
        failures.add(e);
      }
    }
    if (failures.isEmpty) {
      throw ProviderUnavailable('other: no provider supports ${query.mode}');
    }
    String? code(ProviderUnavailable e) => providerFailureCode(e.message);
    throw failures.firstWhere(
      (e) => code(e) != 'no_key' && code(e) != 'off',
      orElse: () => failures.firstWhere(
        (e) => code(e) == 'no_key',
        orElse: () => failures.first,
      ),
    );
  }
}
