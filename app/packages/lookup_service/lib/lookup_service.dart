/// Adapters over the service's online API: phrase translation as a
/// `LookupProvider` and word-in-context as a `ContextTranslator`.
library;

export 'src/service_context_translator.dart';
export 'src/service_phrase_provider.dart';
export 'src/service_transport.dart' show defaultServiceUrl, serviceTimeout;
