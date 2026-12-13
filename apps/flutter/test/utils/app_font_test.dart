import 'package:c001apk_flutter/utils/app_font.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppFont stored file names', () {
    const stored = '3f2a9c8b1d4e-思源黑体.ttf';

    test('derives a stable engine family from the content hash', () {
      expect(AppFont.familyFor(stored), 'UserFont_3f2a9c8b1d4e');
    });

    test('recovers the display name, keeping inner dashes', () {
      expect(AppFont.displayNameOf(stored), '思源黑体');
      expect(
          AppFont.displayNameOf('a1b2c3d4e5f6-SourceHan-Bold.otf'),
          'SourceHan-Bold');
    });

    test('families differ when file contents differ', () {
      expect(
        AppFont.familyFor('000000000000-x.ttf'),
        isNot(AppFont.familyFor('111111111111-x.ttf')),
      );
    });

    test('tolerates names without the hash prefix', () {
      expect(AppFont.displayNameOf('plain.ttf'), 'plain');
    });
  });
}
