// mobile/lib/core/error_text.dart
import 'api_exception.dart';
import '../l10n/gen/app_localizations.dart';

/// Maps an error caught on a LOAD path to a localized, user-facing string.
///
/// Load paths (job_detail_screen._load, worker_history_screen._load,
/// inbox_screen._load, ...) used to fall back to `e.toString()`, which for
/// any [ApiException] leaks its runtime type and status code (e.g.
/// "NetworkException: Connection refused (HTTP -)") straight into the UI —
/// see ApiException.toString(). This mirrors the typed-exception chain
/// already used inline on ACTION paths (job_detail_screen._runAction,
/// post_job_screen._submit, worker_history_screen._offer, ...), so load
/// paths get the same localized, type-free messages instead.
String describeApiError(Object e, AppLocalizations t) {
  if (e is NetworkException) return t.commonNetworkError;
  if (e is ApiTimeoutException) return t.commonTimeoutError;
  if (e is ApiException) return e.message;
  return e.toString();
}
