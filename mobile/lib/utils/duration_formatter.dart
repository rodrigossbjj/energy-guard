/// Formata uma duração em minutos decimais para um formato legível em português
/// (ex: `0.77` -> `46 s`, `1.6` -> `1 min 36 s`, `8.5` -> `8 min 30 s`, `65` -> `1h 05min`).
String formatDurationFromMinutes(double minutes) {
  if (minutes <= 0) return '0 min';

  final totalSeconds = (minutes * 60).round();
  if (totalSeconds <= 0) return '0 min';
  if (totalSeconds < 60) {
    return '$totalSeconds s';
  }

  if (totalSeconds < 3600) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return secs == 0 ? '$mins min' : '$mins min $secs s';
  }

  final hours = totalSeconds ~/ 3600;
  final remMins = (totalSeconds % 3600) ~/ 60;
  return remMins == 0
      ? '${hours}h'
      : '${hours}h ${remMins.toString().padLeft(2, '0')}min';
}

