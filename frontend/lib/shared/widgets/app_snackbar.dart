import 'package:flutter/material.dart';

/// One-line floating message (style comes from the app theme).
class AppSnackbar {
  AppSnackbar._();

  static void show(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
