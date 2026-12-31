/// Operations that touch a child's whole data set and therefore need a
/// guardian's explicit approval.
enum ProtectedOperation {
  /// Copy a profile out of the store (backup, move to another device).
  exportProfile,

  /// Write a snapshot into the store as a profile.
  restoreProfile,

  /// Permanently delete a profile and everything it owns.
  deleteProfile,

  /// Send a profile to, or fetch it from, a [SyncTransport].
  sync,
}

/// What is being asked, with enough context for a guardian prompt.
class GuardianRequest {
  /// Creates a request.
  const GuardianRequest({
    required this.operation,
    required this.profileId,
    required this.appId,
    this.profileName,
    this.detail,
  });

  /// The operation.
  final ProtectedOperation operation;

  /// Profile concerned.
  final String profileId;

  /// Nickname of the profile when known (for the prompt).
  final String? profileName;

  /// App asking.
  final String appId;

  /// Extra context, for example the snapshot date for a restore.
  final String? detail;

  @override
  String toString() =>
      'GuardianRequest(${operation.name}, profile: $profileId, app: $appId)';
}

/// Decides whether a guardian approved a [GuardianRequest].
///
/// Consumer apps implement this with their own adult check (a PIN, a parental
/// gate, the platform's device authentication, a parent account). The kit
/// calls it for every protected operation and never caches the answer, so an
/// implementation can show a prompt each time or keep its own short session.
///
/// Return true only after a real approval. Throwing is treated as a denial.
abstract interface class GuardianAuthorizer {
  /// Returns true when the guardian approved [request].
  Future<bool> authorize(GuardianRequest request);
}

/// The default: refuses every protected operation.
///
/// Apps that never configure a guardian therefore cannot export, restore,
/// delete or sync profiles through the SDK.
class DenyAllGuardian implements GuardianAuthorizer {
  /// Creates the default authorizer.
  const DenyAllGuardian();

  @override
  Future<bool> authorize(GuardianRequest request) async => false;
}

/// Adapts a function to [GuardianAuthorizer].
class CallbackGuardian implements GuardianAuthorizer {
  /// Creates an authorizer that calls [decide].
  const CallbackGuardian(this.decide);

  /// The decision function.
  final Future<bool> Function(GuardianRequest request) decide;

  @override
  Future<bool> authorize(GuardianRequest request) => decide(request);
}

/// Thrown when a protected operation was not approved. Nothing was changed
/// or read.
class GuardianDeniedException implements Exception {
  /// Creates the exception.
  GuardianDeniedException(this.request, [this.cause]);

  /// The refused request.
  final GuardianRequest request;

  /// Error thrown by the authorizer, if that is why it was refused.
  final Object? cause;

  @override
  String toString() =>
      'GuardianDeniedException: ${request.operation.name} of profile '
      '"${request.profileId}" was not approved by a guardian'
      '${cause == null ? '' : ' (authorizer failed: $cause)'}';
}
