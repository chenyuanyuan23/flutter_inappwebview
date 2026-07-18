import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ships the Objective-C compatibility header expected by Xcode', () {
    final header = File(
      'ios/flutter_inappwebview_ios/Sources/'
      'flutter_inappwebview_ios_internal/include/'
      'flutter_inappwebview_ios.h',
    );

    expect(
      header.existsSync(),
      isTrue,
      reason: 'Xcode-generated Swift headers import '
          '<flutter_inappwebview_ios/flutter_inappwebview_ios.h>.',
    );

    final content = header.readAsStringSync();
    expect(content, contains('#ifndef FLUTTER_INAPPWEBVIEW_IOS_COMPAT_H'));
    expect(content, contains('#define FLUTTER_INAPPWEBVIEW_IOS_COMPAT_H'));
    expect(content, contains('#endif'));
  });
}
