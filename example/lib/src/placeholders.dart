import 'package:material_ui/material_ui.dart';
import 'package:secure_screen_privacy/secure_screen_privacy.dart';

/// Shown instead of black in screenshots and recordings (iOS) wherever a
/// route doesn't set its own. Set in main.dart.
const appCapturePlaceholder = CapturePlaceholder(
  icon: Icons.videocam_off_outlined,
  iconSize: 32,
  text:
      'Due to security policy, the screenshot '
      'or screen recording is restricted.',
  backgroundColor: Color(0xFF000000),
  foregroundColor: Color(0xFFFFFFFF),
  textStyle: TextStyle(fontSize: 16, height: 1.5),
  cardColor: Color(0xFF1C1C1E),
);

/// The Payment route's own placeholder, see `routePolicies`.
const paymentCapturePlaceholder = CapturePlaceholder(
  icon: Icons.credit_card_off_outlined,
  text: 'Payment details are hidden',
  backgroundColor: Color(0xFF111827),
  foregroundColor: Color(0xFFC7D2FE),
  textStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
);
