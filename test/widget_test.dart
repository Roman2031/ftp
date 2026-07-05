// Widget tests for the FTP Browser app.
//
// Tests verify that the app renders correctly and the key UI elements
// (app bar, home button, refresh button) are present on launch.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ftp_server/main.dart';

void main() {
  // webview_flutter requires a platform view, which is not available in the
  // test environment. We only pump the app shell (MaterialApp + Scaffold/AppBar)
  // and skip the WebViewWidget itself.

  testWidgets('FtpBrowserApp renders the app bar with correct title',
      (WidgetTester tester) async {
    await tester.pumpWidget(const FtpBrowserApp());

    // AppBar title should contain 'FTP Browser'
    expect(find.text('FTP Browser'), findsOneWidget);
  });

  testWidgets('FtpBrowserApp renders the home action button',
      (WidgetTester tester) async {
    await tester.pumpWidget(const FtpBrowserApp());

    // Home icon should be present in the action bar
    expect(find.byIcon(Icons.home_rounded), findsOneWidget);
  });

  testWidgets('FtpBrowserApp renders the refresh action button',
      (WidgetTester tester) async {
    await tester.pumpWidget(const FtpBrowserApp());

    // Refresh icon should be present
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
  });

  testWidgets('FtpBrowserApp uses a dark theme', (WidgetTester tester) async {
    await tester.pumpWidget(const FtpBrowserApp());

    final MaterialApp app = tester.widget(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });
}
