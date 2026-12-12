import 'package:flutter/foundation.dart';

/// Tells the dashboard where we are in the post-login loading animation.
///   0 = loading screen is still covering the dashboard (keep it hidden)
///   1 = body is flying to the header (greeting + cards start animating)
///   2 = finished / normal state (default when the loading screen is not used)
class IntroGate {
  IntroGate._();
  static final ValueNotifier<int> stage = ValueNotifier<int>(2);
}
