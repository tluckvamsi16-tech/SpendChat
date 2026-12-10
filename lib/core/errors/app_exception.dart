/// Base class for errors that are safe to show to the user.
class AppException implements Exception {
  const AppException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'AppException: $message${cause == null ? '' : ' ($cause)'}';
}

class ValidationException extends AppException {
  const ValidationException(super.message);
}

class BackupException extends AppException {
  const BackupException(super.message, [super.cause]);
}

/// Turns any error into a short, human readable message.
String friendlyError(Object error) {
  if (error is AppException) return error.message;
  return 'Something went wrong. Please try again.';
}
