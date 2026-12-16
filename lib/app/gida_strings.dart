import '../l10n/generated/gida_localizations.dart';

abstract final class GidaStrings {
  static const brand = 'GiDA';
  static const pairingResponseIncomplete =
      'The pairing response was incomplete.';
  static const pairingStorageError =
      'This phone could not save its connection.';
}

String formatGidaDuration(GidaLocalizations strings, Duration duration) {
  final minutes = duration.inMinutes;
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  return hours == 0
      ? strings.minutesShort(remainder)
      : strings.hoursMinutesShort(hours, remainder);
}
