// WhatsApp outreach helper.
//
// What this does and does not do (read before changing anything here):
//
// - It only ever OPENS WhatsApp with a chat pre-filled. It never sends a
//   message itself, and it never confirms delivery — WhatsApp has no public
//   API for either on a plain phone, and this app does not use the paid
//   WhatsApp Cloud API. The UI must never say "message sent"; the correct
//   wording is "Opened WhatsApp" / "WhatsApp opened".
//
// - The business has two WhatsApp accounts on one phone: the personal
//   number and the Business number (+91 93562 21329). When both are
//   installed as two separate apps (regular WhatsApp, package
//   `com.whatsapp`, and WhatsApp Business, package `com.whatsapp.w4b`),
//   this helper targets `com.whatsapp.w4b` explicitly via an Android
//   intent, so the Business app opens directly without asking.
//
// - If WhatsApp Business isn't installed as a separate app — for example
//   if the two accounts are run via the phone's own "Dual Apps" / "Clone
//   apps" feature as two copies of the *same* package — there is no
//   Android API, public or private, that lets a third-party app target
//   one specific clone of an installed package. That is an OS-level wall,
//   not a gap in this code. In that situation this helper falls back to
//   the plain `https://wa.me/...` link, which lets Android show its own
//   app-selection sheet if more than one handler is registered. That is
//   the "clear account selection" the owner asked for in that case —
//   never a silent guess at which account to use.
import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Key under which the business's WhatsApp number is stored in the
/// existing `rent_crm.settings` table (setting_key/setting_value jsonb) —
/// no schema change needed, this table exists for exactly this purpose.
const String kBusinessWhatsAppSettingKey = 'business_whatsapp_number';

/// Fallback used only if the settings row hasn't been created yet — the
/// number the owner gave when asking for this feature. Editable from the
/// WhatsApp Settings screen; never hardcoded anywhere else in the app.
const String kDefaultBusinessWhatsAppNumber = '9356221329';

/// Reads the configured business WhatsApp number from
/// `rent_crm.settings`, falling back to [kDefaultBusinessWhatsAppNumber]
/// if no row exists yet or the read fails for any reason.
Future<String> getBusinessWhatsAppNumber(SupabaseQuerySchema crm) async {
  try {
    final row = await crm.from('settings').select('setting_value').eq('setting_key', kBusinessWhatsAppSettingKey).maybeSingle();
    final value = row?['setting_value'];
    if (value is Map && value['number'] is String && (value['number'] as String).isNotEmpty) {
      return value['number'] as String;
    }
  } catch (_) {
    // Table not reachable for some reason (offline, RLS edge case) —
    // fall back rather than leaving the field blank.
  }
  return kDefaultBusinessWhatsAppNumber;
}

/// Saves the business WhatsApp number to `rent_crm.settings`, upserting
/// so the first save creates the row and later saves just update it.
Future<void> setBusinessWhatsAppNumber(SupabaseQuerySchema crm, String number) async {
  await crm.from('settings').upsert({
    'setting_key': kBusinessWhatsAppSettingKey,
    'setting_value': {'number': number},
    'updated_at': DateTime.now().toIso8601String(),
  }, onConflict: 'setting_key');
}

/// Key under which the owner's chosen acquisition first-touch outreach
/// language (Marathi/Hindi/English — see [OutreachLanguage] in
/// business_logic.dart) is stored, same `rent_crm.settings` table as
/// [kBusinessWhatsAppSettingKey]. Shared across whoever uses the app
/// (not per-device) so the whole team sends whichever version the owner
/// picked, and it survives app reinstalls/updates.
const String kOutreachLanguageSettingKey = 'acquisition_outreach_language';

/// Reads the saved outreach language code ('mr' / 'hi' / 'en'), falling
/// back to Marathi (the existing default/live-test language) if no row
/// exists yet or the read fails.
Future<String> getOutreachLanguageCode(SupabaseQuerySchema crm) async {
  try {
    final row = await crm.from('settings').select('setting_value').eq('setting_key', kOutreachLanguageSettingKey).maybeSingle();
    final value = row?['setting_value'];
    if (value is Map && value['code'] is String && (value['code'] as String).isNotEmpty) {
      return value['code'] as String;
    }
  } catch (_) {
    // Table not reachable — fall back rather than crashing the screen.
  }
  return 'mr';
}

/// Saves the owner's chosen outreach language code, upserting so the
/// first save creates the row and later saves just update it.
Future<void> setOutreachLanguageCode(SupabaseQuerySchema crm, String code) async {
  await crm.from('settings').upsert({
    'setting_key': kOutreachLanguageSettingKey,
    'setting_value': {'code': code},
    'updated_at': DateTime.now().toIso8601String(),
  }, onConflict: 'setting_key');
}

/// Key under which the owner's own edited versions of the acquisition
/// first-touch templates are stored (11 Dec 2026 request — "let me
/// change it myself" without needing an app update each time). Same
/// `rent_crm.settings` table, one row holding all 3 languages as a
/// single JSON object: `{"mr": "...", "hi": "...", "en": "..."}`. A
/// language missing from the map means that language hasn't been
/// customized — [getAcquisitionTemplates] callers should fall back to
/// `defaultAcquisitionTemplate(lang)` from business_logic.dart in that
/// case (the WhatsAppSettingsScreen editor and acquisitionOutreachMessage
/// both already do this).
const String kAcquisitionTemplatesSettingKey = 'acquisition_templates';

/// Reads the owner's saved template overrides, keyed by language code
/// ('mr' / 'hi' / 'en'). Returns an empty map (never throws) if no row
/// exists yet or the read fails — callers fall back to the built-in
/// defaults for any language not present here.
Future<Map<String, String>> getAcquisitionTemplates(SupabaseQuerySchema crm) async {
  try {
    final row = await crm.from('settings').select('setting_value').eq('setting_key', kAcquisitionTemplatesSettingKey).maybeSingle();
    final value = row?['setting_value'];
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
    }
  } catch (_) {
    // Table not reachable — fall back to defaults rather than crashing.
  }
  return {};
}

/// Saves all 3 languages' templates in one write, replacing whatever was
/// there before (the editor screen always sends the full current text of
/// all 3 boxes together, so there's nothing to merge).
Future<void> setAcquisitionTemplates(SupabaseQuerySchema crm, Map<String, String> templatesByCode) async {
  await crm.from('settings').upsert({
    'setting_key': kAcquisitionTemplatesSettingKey,
    'setting_value': templatesByCode,
    'updated_at': DateTime.now().toIso8601String(),
  }, onConflict: 'setting_key');
}

/// Key for the owner's edited campaign banner caption, same
/// `rent_crm.settings` table. Missing means the built-in
/// `defaultCampaignBannerTemplate` is used.
const String kCampaignBannerTemplateSettingKey = 'campaign_banner_template';

/// Reads the saved campaign banner caption, or null (never throws) if it
/// was never edited or the read fails.
Future<String?> getCampaignBannerTemplate(SupabaseQuerySchema crm) async {
  try {
    final row = await crm.from('settings').select('setting_value').eq('setting_key', kCampaignBannerTemplateSettingKey).maybeSingle();
    final value = row?['setting_value'];
    if (value is Map && value['text'] is String) return value['text'] as String;
  } catch (_) {
    // Table not reachable — fall back to the default caption.
  }
  return null;
}

Future<void> setCampaignBannerTemplate(SupabaseQuerySchema crm, String text) async {
  await crm.from('settings').upsert({
    'setting_key': kCampaignBannerTemplateSettingKey,
    'setting_value': {'text': text},
    'updated_at': DateTime.now().toIso8601String(),
  }, onConflict: 'setting_key');
}

/// Android package name for the WhatsApp Business app.
const String whatsappBusinessPackage = 'com.whatsapp.w4b';

/// Android package name for regular (personal) WhatsApp.
const String whatsappPersonalPackage = 'com.whatsapp';

enum WhatsAppOpenResult {
  /// Opened directly in the WhatsApp Business app (highest confidence —
  /// this is the one the business wants used for customer messaging).
  openedBusinessApp,

  /// Opened via the generic wa.me link. Could be WhatsApp Business,
  /// regular WhatsApp, or an Android chooser dialog, depending on what's
  /// installed and how the phone is set up. Never silently assumed to be
  /// the Business account.
  openedGeneric,

  /// Nothing could be opened (no WhatsApp installed / launch failed).
  failed,

  /// The phone number was empty or clearly invalid.
  invalidNumber,
}

/// Normalizes a phone number to the digits-only, country-code-prefixed
/// form WhatsApp's `wa.me` links expect (e.g. "919356221329"). Assumes
/// India (+91) when a 10-digit local number is given, since every number
/// in this app's data is a Pune-area mobile number.
String? normalizeWhatsAppNumber(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  if (digits.length == 10) return '91$digits';
  if (digits.length == 12 && digits.startsWith('91')) return digits;
  if (digits.length == 11 && digits.startsWith('0')) return '91${digits.substring(1)}';
  // Already has some other country code, or is an unusual length — pass
  // through as-is rather than guessing further.
  return digits;
}

/// A small reusable icon button that opens a WhatsApp chat with
/// [phone] (pre-filled with [message]) when tapped, and reports back
/// honestly via a SnackBar — "Opened WhatsApp…", never "Sent" or
/// "Delivered", since this app has no way to confirm either.
class WhatsAppActionButton extends StatelessWidget {
  const WhatsAppActionButton({super.key, required this.phone, this.message, this.tooltip = 'Message on WhatsApp', this.onOpened});

  final String? phone;
  final String? message;
  final String tooltip;

  /// Called after WhatsApp is actually opened (openedBusinessApp or
  /// openedGeneric only — never on failed/invalidNumber). Callers that
  /// track "was this contacted" (e.g. Acquisition Contacts) use this to
  /// stamp a status/last-contacted date; most callers can leave it null.
  final void Function()? onOpened;

  @override
  Widget build(BuildContext context) {
    final hasPhone = phone != null && phone!.trim().isNotEmpty;
    return IconButton(
      icon: Icon(Icons.chat_bubble_outline, size: 20, color: hasPhone ? const Color(0xFF16A34A) : const Color(0xFF9CA3AF)),
      tooltip: hasPhone ? tooltip : 'No phone number on this record',
      onPressed: () async {
        if (!hasPhone) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No phone number on this record to message.')),
          );
          return;
        }
        final result = await openWhatsAppChat(recipientPhone: phone!, message: message);
        if (result == WhatsAppOpenResult.openedBusinessApp || result == WhatsAppOpenResult.openedGeneric) {
          onOpened?.call();
        }
        if (!context.mounted) return;
        final text = switch (result) {
          WhatsAppOpenResult.openedBusinessApp => 'Opened in WhatsApp Business. Nothing is sent until you tap Send there.',
          WhatsAppOpenResult.openedGeneric => 'Opened WhatsApp — if asked, choose your Business account. Nothing is sent until you tap Send there.',
          WhatsAppOpenResult.failed => 'Could not open WhatsApp. Is it installed?',
          WhatsAppOpenResult.invalidNumber => 'This phone number looks invalid.',
        };
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      },
    );
  }
}

/// Opens a WhatsApp chat with [recipientPhone], optionally with
/// [message] pre-filled. Tries the Business app explicitly first (see
/// file header), falls back to the generic link. Returns which path was
/// taken so the caller can show an honest status message — never
/// "sent".
Future<WhatsAppOpenResult> openWhatsAppChat({
  required String recipientPhone,
  String? message,
}) async {
  final number = normalizeWhatsAppNumber(recipientPhone);
  if (number == null) return WhatsAppOpenResult.invalidNumber;

  final encodedMessage = message == null || message.isEmpty ? '' : '?text=${Uri.encodeComponent(message)}';
  final waMeUri = 'https://wa.me/$number$encodedMessage';

  if (Platform.isAndroid) {
    try {
      final intent = AndroidIntent(
        action: 'action_view',
        package: whatsappBusinessPackage,
        data: waMeUri,
      );
      await intent.launch();
      return WhatsAppOpenResult.openedBusinessApp;
    } catch (_) {
      // WhatsApp Business isn't installed as a separate app, or couldn't
      // handle the intent — fall through to the generic link below.
    }
  }

  try {
    final launched = await launchUrl(Uri.parse(waMeUri), mode: LaunchMode.externalApplication);
    return launched ? WhatsAppOpenResult.openedGeneric : WhatsAppOpenResult.failed;
  } catch (_) {
    return WhatsAppOpenResult.failed;
  }
}

// ---------------------------------------------------------------------
// Image + caption share, "JustDial-style" — added 30 Dec 2026.
//
// The owner saw JustDial's own app open a specific customer's WhatsApp
// chat with an image (their banner) and a caption already attached, and
// asked for the same here for campaign banners (starting with the New
// Year banner in campaign_banner_new_year.png).
//
// IMPORTANT — what this can and cannot promise:
// Android/WhatsApp have no PUBLIC api that opens one specific contact's
// chat with an image pre-attached — wa.me/whatsapp://send only ever
// carry text. The "jid" extra used in MainActivity.kt is the same
// undocumented trick JustDial's own app appears to use (confirmed by the
// owner's screenshots): it usually lands directly in the right contact's
// chat with the image+caption ready, needing only one tap on WhatsApp's
// own Send button — but it is NOT guaranteed by WhatsApp, can behave
// differently across WhatsApp versions/devices, and was never verified
// on a real device before shipping (this build environment has no
// Flutter SDK or Android device/emulator). If it doesn't land directly,
// WhatsApp still opens with the image+caption attached and its own
// contact-picker on top — never silently nothing, and never an
// auto-send: the owner still presses Send himself every time, same as
// the text-only flow above.
enum WhatsAppImageShareResult {
  /// Best case: WhatsApp (likely) opened straight into the contact's
  /// chat with the image+caption attached, via the native "jid" path.
  openedDirectAttempt,

  /// Native path wasn't available (older WhatsApp, OEM restriction,
  /// etc.) — fell back to Android's normal share sheet with the image
  /// and caption attached; the owner picks WhatsApp, then the contact.
  openedShareSheet,

  /// Nothing could be opened at all.
  failed,

  /// The phone number was empty or clearly invalid.
  invalidNumber,
}

const MethodChannel _whatsappImageShareChannel = MethodChannel('rento/whatsapp_image_share');

/// Shares [assetPath] (a bundled Flutter asset, e.g.
/// 'assets/images/campaign_banner_new_year.png') with [caption] to
/// [recipientPhone], attempting to land directly in that contact's
/// WhatsApp chat (see the doc comment above for what this can and can't
/// promise). Tries WhatsApp Business first, then regular WhatsApp, then
/// falls back to Android's own share sheet so there's always some way
/// forward. Never sends anything itself — the owner always presses
/// WhatsApp's own Send button.
Future<WhatsAppImageShareResult> shareImageDirectToWhatsAppContact({
  required String recipientPhone,
  required String assetPath,
  required String caption,
}) async {
  final number = normalizeWhatsAppNumber(recipientPhone);
  if (number == null) return WhatsAppImageShareResult.invalidNumber;

  late final Uint8List bytes;
  try {
    final data = await rootBundle.load(assetPath);
    bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } catch (_) {
    return WhatsAppImageShareResult.failed;
  }

  if (Platform.isAndroid) {
    for (final pkg in [whatsappBusinessPackage, whatsappPersonalPackage]) {
      try {
        final ok = await _whatsappImageShareChannel.invokeMethod<bool>('shareToContact', {
          'imageBytes': bytes,
          'caption': caption,
          'phone': number,
          'package': pkg,
        });
        if (ok == true) return WhatsAppImageShareResult.openedDirectAttempt;
      } catch (_) {
        // Try the next package, or fall through to the share sheet below.
      }
    }
  }

  try {
    await SharePlus.instance.share(
      ShareParams(
        text: caption,
        files: [XFile.fromData(bytes, mimeType: 'image/png', name: 'campaign_banner.png')],
      ),
    );
    return WhatsAppImageShareResult.openedShareSheet;
  } catch (_) {
    return WhatsAppImageShareResult.failed;
  }
}
