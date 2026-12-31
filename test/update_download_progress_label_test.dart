import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abrj_iraq/services/update_download_progress_label.dart';

void main() {
  testWidgets('known-size download progress label respects selected language',
      (tester) async {
    Future<void> render(bool english) => tester.pumpWidget(MaterialApp(
      home: Text(formatUpdateDownloadPercentLabel(
        percent: 42,
        attempt: 2,
        english: english,
      )),
    ));

    await render(false);
    expect(find.text('جاري تنزيل التحديث: 42% (2/5)'), findsOneWidget);
    expect(find.text('Downloading update: 42% (2/5)'), findsNothing);

    await render(true);
    expect(find.text('Downloading update: 42% (2/5)'), findsOneWidget);
    expect(find.text('جاري تنزيل التحديث: 42% (2/5)'), findsNothing);
  });

  test('percentage display retains existing rounding and retry count', () {
    expect(formatUpdateDownloadPercentLabel(
      percent: 99.7, attempt: 5, english: true,
    ), 'Downloading update: 100% (5/5)');
    expect(formatUpdateDownloadPercentLabel(
      percent: 0, attempt: 1, english: false,
    ), 'جاري تنزيل التحديث: 0% (1/5)');
  });
}
