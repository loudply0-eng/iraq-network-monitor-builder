/// Localized display only; does not start or control any download.
String formatUpdateDownloadPercentLabel({
  required num percent,
  required int attempt,
  required bool english,
}) {
  final progress = '${percent.toStringAsFixed(0)}% ($attempt/5)';
  return english
      ? 'Downloading update: $progress'
      : 'جاري تنزيل التحديث: $progress';
}
