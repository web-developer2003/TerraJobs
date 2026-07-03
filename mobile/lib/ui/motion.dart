import 'package:flutter/material.dart';

/// Shared motion constants (spec §2.4). Animate only transform/opacity.
class AppMotion {
  AppMotion._();

  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);
  static const curve = Curves.easeOutCubic;
}
