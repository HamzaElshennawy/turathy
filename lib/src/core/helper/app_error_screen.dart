import 'dart:developer' as developer;

import 'package:flutter/material.dart';

import '../../routing/app_router.dart';
import '../../routing/rout_constants.dart';
import 'flutter_error_text.dart';

/// Full-screen fallback for a widget that failed while building.
///
/// Debug builds keep the exception text. Release builds never show isolate
/// addresses or a build id.
Widget buildAppErrorScreen(
  FlutterErrorDetails details, {
  bool diagnostics = false,
  VoidCallback? onRetry,
}) {
  developer.log(
    readableFlutterError(details),
    name: 'turathy.flutter',
    level: 1000,
  );
  if (diagnostics) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.red,
        title: const Text('An error occurred'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SelectableText(readableFlutterError(details)),
        ),
      ),
    );
  }
  return Directionality(
    textDirection: TextDirection.rtl,
    child: Material(
      color: const Color(0xFFFFFDF8),
      child: Scaffold(
        backgroundColor: const Color(0xFFFFFDF8),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 48,
                  color: Color(0xFF005D24),
                ),
                const SizedBox(height: 16),
                const Text(
                  'حدث خطأ غير متوقع',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Something went wrong. Try again.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: onRetry ?? openHomeAfterError,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF005D24),
                  ),
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void openHomeAfterError() {
  final navigator = rootNavigatorKey.currentState;
  if (navigator == null || !navigator.mounted) {
    developer.log(
      'retry skipped: navigator unavailable',
      name: 'turathy.flutter',
    );
    return;
  }
  try {
    goRouter.go(RouteConstants.home);
  } catch (error, stackTrace) {
    developer.log(
      '$error\n$stackTrace',
      name: 'turathy.flutter',
      level: 1000,
    );
  }
}
