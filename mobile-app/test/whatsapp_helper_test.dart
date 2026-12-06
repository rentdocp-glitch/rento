// Unit tests for the pure phone-number-normalization logic in
// lib/whatsapp_helper.dart (normalizeWhatsAppNumber). This is the one
// piece of the WhatsApp feature that is plain logic with no platform
// dependency (no Android intent, no url_launcher, no Supabase), so it
// can be exercised directly with `flutter test` — no device/emulator
// needed. The intent-launching and fallback behavior in
// openWhatsAppChat() itself still needs a real device, since it calls
// platform channels (AndroidIntent / url_launcher) that only work on an
// actual Android runtime; that part is NOT covered here and is listed
// as a device-only test in the QA report.
import 'package:flutter_test/flutter_test.dart';
import 'package:rento_crm/whatsapp_helper.dart';

void main() {
  group('normalizeWhatsAppNumber', () {
    test('plain 10-digit local number gets the 91 country code prefixed', () {
      expect(normalizeWhatsAppNumber('9356221329'), '919356221329');
    });

    test('strips spaces and a leading +91', () {
      expect(normalizeWhatsAppNumber('+91 93562 21329'), '919356221329');
    });

    test('12 digits already starting with 91 are passed through', () {
      expect(normalizeWhatsAppNumber('919356221329'), '919356221329');
    });

    test('11 digits with a leading 0 (STD-style) become 91 + the rest', () {
      expect(normalizeWhatsAppNumber('09356221329'), '919356221329');
    });

    test('strips punctuation like hyphens and dots', () {
      expect(normalizeWhatsAppNumber('93-562-21329'), '919356221329');
    });

    test('empty or non-numeric input returns null (no fake number guessed)', () {
      expect(normalizeWhatsAppNumber(''), isNull);
      expect(normalizeWhatsAppNumber('   '), isNull);
      expect(normalizeWhatsAppNumber('abc'), isNull);
    });

    test('an unusual-length number is passed through as digits, not rejected', () {
      // e.g. a non-Indian number already typed with its own country code,
      // in a length this function doesn't specifically recognize. The
      // function deliberately does not guess further in this case (see
      // its own doc comment) — it returns the digits as-is rather than
      // silently mangling an unfamiliar format.
      expect(normalizeWhatsAppNumber('14155552671'), '14155552671');
    });
  });
}
