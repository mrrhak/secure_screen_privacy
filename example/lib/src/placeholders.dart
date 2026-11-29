import 'package:material_ui/material_ui.dart';
import 'package:secure_screen_privacy/secure_screen_privacy.dart';

/// Shown instead of black in screenshots and recordings (iOS) wherever a
/// route doesn't set its own. Set in main.dart. The plugin's default: a
/// dark card with the security policy message.
const appCapturePlaceholder = CapturePlaceholder();

/// The Payment route's own placeholder, see `routePolicies`.
const paymentCapturePlaceholder = CapturePlaceholder(
  icon: Icons.credit_card_off_outlined,
  text: 'Payment details are hidden',
  backgroundColor: Color(0xFF111827),
  foregroundColor: Color(0xFFC7D2FE),
  cardColor: Color(0xFF1F2937),
  textStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
);
