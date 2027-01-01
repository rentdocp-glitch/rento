import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, FilteringTextInputFormatter, TextInputFormatter;
import 'dart:typed_data';

import 'package:android_intent_plus/android_intent.dart';
import 'package:excel/excel.dart' as xls;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'business_logic.dart';
import 'whatsapp_helper.dart';

const supabaseUrl = 'https://xqvkjzzcvajundvnwalb.supabase.co';
const supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InhxdmtqenpjdmFqdW5kdm53YWxiIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTMxMjU0MTMsImV4cCI6MjEwODcwMTQxM30.nLfs0WBHeiLK5D-pZiCoRx9gGtGvwhva477hm7C_eTo';

SupabaseClient get supabase => Supabase.instance.client;
SupabaseQuerySchema get crm => supabase.schema('rent_crm');
final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final dfmt = DateFormat('dd MMM yyyy');

// ---------------- CROSS-SCREEN PHONE LOOKUP ----------------
// A raw phone number only lives in two places in this schema: a customer's
// `mobile` (rent_crm.customers) and a cold-outreach contact's `phone`
// (rent_crm.acquisition_contacts) — everywhere else (leads, agreements,
// properties) a person is referenced via customer_id/owner_id, so their
// number is really the same customers row. `phone_digits`/`mobile_digits`
// are DB-generated, digits-only, last-10 columns (see the Dec 2026
// migration) that match regardless of how the number was typed or pasted
// ("+91 86000 01369" vs "8600001369"). These two lookups let a screen that
// found nothing locally for a phone-like search check the *other* table and
// offer to open the matching record there, so a number is never a dead end
// just because it's filed under a different list.

/// A customer whose mobile_digits exactly equals [digits10], or null if
/// there isn't one (or digits10 isn't a full 10-digit number).
Future<Map<String, dynamic>?> findCustomerByPhoneDigits(String digits10) async {
  if (digits10.length != 10) return null;
  try {
    return await crm.from('customers').select().eq('mobile_digits', digits10).limit(1).maybeSingle();
  } catch (_) {
    return null; // non-critical lookup — a failure here just skips the hint
  }
}

/// An acquisition_contacts row whose phone_digits exactly equals [digits10],
/// or null if there isn't one (or digits10 isn't a full 10-digit number).
Future<Map<String, dynamic>?> findAcquisitionContactByPhoneDigits(String digits10) async {
  if (digits10.length != 10) return null;
  try {
    return await crm.from('acquisition_contacts').select().eq('phone_digits', digits10).limit(1).maybeSingle();
  } catch (_) {
    return null;
  }
}

/// A small tappable banner used by both CustomersScreen and AcquisitionScreen
/// when a phone-like search found nothing locally but the number exists on
/// the *other* list — e.g. you searched a number in Acquisition Contacts and
/// it's actually already a saved Customer. Tapping it opens that record.
class FoundElsewhereBanner extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const FoundElsewhereBanner({super.key, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: brandBlue.withOpacity(0.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: brandBlue.withOpacity(0.3))),
          child: Row(
            children: [
              const Icon(Icons.phone_forwarded_outlined, size: 18, color: brandBlue),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: brandBlue))),
              const Icon(Icons.chevron_right, size: 18, color: brandBlue),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- IN-APP UPDATE CHECK ----------------
// This APK is sideloaded (not on the Play Store), so Android never updates
// it on its own. Instead, every CI build publishes a GitHub Release tagged
// "v<versionName>+<versionCode>" with the signed APK attached (same
// permanent signing key every time, so installing the new one always
// updates in place and keeps all data). On launch, the Dashboard quietly
// asks GitHub for the latest release and compares its versionCode against
// what's actually installed; if there's a newer one, it shows a small
// banner with a one-tap download link. No account, server, or paid service
// needed — just the repo's own public releases.
const _githubRepoForUpdates = 'rentdocp-glitch/rento';

class AppUpdateInfo {
  final String versionName;
  final int versionCode;
  final String downloadUrl;
  AppUpdateInfo({required this.versionName, required this.versionCode, required this.downloadUrl});
}

/// Returns update info if a newer signed APK is published on GitHub than
/// the one currently installed, otherwise null. Never throws — any network
/// or parsing failure just means "no update banner today", silently.
Future<AppUpdateInfo?> checkForAppUpdate() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final installedCode = int.tryParse(info.buildNumber) ?? 0;
    final res = await http
        .get(
          Uri.parse('https://api.github.com/repos/$_githubRepoForUpdates/releases/latest'),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final tag = body['tag_name']?.toString() ?? '';
    final parsed = parseReleaseTag(tag);
    if (parsed == null) return null;
    final remoteName = parsed.versionName;
    final remoteCode = parsed.versionCode;
    if (remoteCode <= installedCode) return null;
    final assets = (body['assets'] as List?) ?? [];
    String? apkUrl;
    for (final a in assets) {
      final name = (a as Map<String, dynamic>)['name']?.toString() ?? '';
      if (name.toLowerCase().endsWith('.apk')) {
        apkUrl = a['browser_download_url']?.toString();
        break;
      }
    }
    if (apkUrl == null) return null;
    return AppUpdateInfo(versionName: remoteName, versionCode: remoteCode, downloadUrl: apkUrl);
  } catch (_) {
    return null;
  }
}

/// Small dismissible banner shown when a newer build is available. Tapping
/// "Update" opens the APK's direct GitHub download link in the browser —
/// Android downloads it and the usual "tap to install" notification takes
/// over from there, same as any manual APK install.
class UpdateBanner extends StatelessWidget {
  final AppUpdateInfo info;
  final VoidCallback onDismiss;
  const UpdateBanner({super.key, required this.info, required this.onDismiss});
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: successGreen.withOpacity(0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: successGreen.withOpacity(0.3))),
      child: Row(
        children: [
          const Icon(Icons.system_update_alt, color: successGreen, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'New version available: v${info.versionName}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: textDark),
            ),
          ),
          TextButton(
            onPressed: () => launchUrl(Uri.parse(info.downloadUrl), mode: LaunchMode.externalApplication),
            child: const Text('Update', style: TextStyle(fontWeight: FontWeight.w700, color: successGreen)),
          ),
          IconButton(onPressed: onDismiss, icon: const Icon(Icons.close, size: 18, color: textMuted), padding: EdgeInsets.zero, constraints: const BoxConstraints()),
        ],
      ),
    );
  }
}

/// Prominent, tappable banner shown on the Home dashboard whenever at least
/// one acquisition contact has replied "Interested" to the WhatsApp outreach
/// template — so a fresh reply is noticed at a glance instead of being
/// buried inside the Overview grid. Tapping it opens the Acquisition list
/// pre-filtered to "Interested".
class InterestedRepliesBanner extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const InterestedRepliesBanner({super.key, required this.count, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: successGreen.withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: successGreen.withOpacity(0.35)),
          ),
          child: Row(
            children: [
              const Icon(Icons.mark_chat_unread, color: successGreen, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  count == 1
                      ? '1 customer ne WhatsApp pe "Interested" reply kiya hai!'
                      : '$count customers ne WhatsApp pe "Interested" reply kiya hai!',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textDark),
                ),
              ),
              const Icon(Icons.chevron_right, color: successGreen, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  runApp(const RentoApp());
}

// ---------------- DESIGN SYSTEM ----------------

const brandBlue = Color(0xFF2452E8);
const brandBlueDark = Color(0xFF17359E);
const bgLight = Color(0xFFF5F7FB);
const cardBorder = Color(0xFFE7EAF3);
const textDark = Color(0xFF1A1F36);
const textMuted = Color(0xFF6B7280);
const successGreen = Color(0xFF16A34A);
const warningAmber = Color(0xFFD97706);
const dangerRed = Color(0xFFDC2626);
const neutralGrey = Color(0xFF6B7280);
const brandBlueTint = Color(0xFFE3E9FD);
const fieldBorder = Color(0xFFC9D0E0);
const textSecondary = Color(0xFF4A5266);
const successTint = Color(0xFFE3F5EA);
const successDark = Color(0xFF0B5A2C);

/// Bumped after any lead is added/changed, so Home's counts and the Leads
/// tab (both kept alive by HomeShell's IndexedStack) never show old data
/// after a change made on the other one.
final leadsRevision = ValueNotifier<int>(0);

/// Maps a free-form status string from any table (lead/agreement/payment/
/// document/task) to a consistent semantic color, so the same word always
/// reads the same way across every screen.
Color statusColor(String status) {
  final s = status.toLowerCase();
  if (s.contains('cancel') || s.contains('reject') || s.contains('not interested') || s.contains('not reachable') || s == 'expired') {
    return dangerRed;
  }
  if (s.contains('complet') || s.contains('deliver') || s == 'converted' || s == 'done' || s == 'paid' || s == 'verified' || s == 'active') {
    return successGreen;
  }
  if (s.contains('pending') || s.contains('new') || s.contains('follow') || s.contains('draft') || s == 'open' || s == 'partial' || s.contains('expir')) {
    return warningAmber;
  }
  return brandBlue;
}

class RentoApp extends StatelessWidget {
  const RentoApp({super.key});
  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(seedColor: brandBlue, brightness: Brightness.light);
    return MaterialApp(
      title: 'Rento',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: bgLight,
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(
          backgroundColor: brandBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: 0.1),
        ),
        // 30 Dec 2026: "soft & polished" pass -- bigger rounded corners and a
        // genuine (if faint) shadow instead of a flat bordered outline, so
        // cards read as gently lifted off the page rather than just boxed.
        cardTheme: CardThemeData(
          elevation: 2,
          shadowColor: const Color(0x1A17359E), // brandBlueDark at ~10% opacity
          color: Colors.white,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: cardBorder)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFFAFBFE), // barely-tinted white, softer than flat white
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: cardBorder)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: cardBorder)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: brandBlue, width: 1.6)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: brandBlue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5, letterSpacing: 0.2),
            elevation: 1.5,
            shadowColor: brandBlue.withOpacity(0.4),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: brandBlue,
            side: const BorderSide(color: cardBorder, width: 1.2),
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
          ),
        ),
        chipTheme: ChipThemeData(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: cardBorder)),
          labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: brandBlue.withOpacity(0.12),
          elevation: 2,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              fontSize: 11.5,
              fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: states.contains(WidgetState.selected) ? brandBlue : textMuted,
            ),
          ),
        ),
        textTheme: const TextTheme(
          titleLarge: TextStyle(color: textDark, fontWeight: FontWeight.w700),
          titleMedium: TextStyle(color: textDark, fontWeight: FontWeight.w600),
          bodyLarge: TextStyle(color: textDark),
          bodyMedium: TextStyle(color: textDark),
          bodySmall: TextStyle(color: textMuted),
        ),
        dividerTheme: const DividerThemeData(color: cardBorder, space: 1, thickness: 1),
      ),
      home: const AuthGate(),
    );
  }
}

/// A small rounded badge used for every status word in the app (lead
/// status, agreement status, payment/verification status, task priority).
/// Keeping one widget for this means every screen reads the same way.
class StatusPill extends StatelessWidget {
  final String label;
  final Color? color;
  const StatusPill(this.label, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? statusColor(label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

/// Consistent search box used at the top of every list screen.
class AppSearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  const AppSearchField({super.key, required this.hint, required this.onChanged, this.controller});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: textMuted, fontSize: 14),
          prefixIcon: const Icon(Icons.search, color: textMuted, size: 20),
          isDense: true,
        ),
      ),
    );
  }
}

/// One row of equal-height tap-to-pick chips that always fits the screen
/// width (labels shrink slightly on narrow phones instead of scrolling off
/// the edge). Used by the Home quick-add form.
class ChoiceRow extends StatelessWidget {
  final List<String> options;
  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  const ChoiceRow({super.key, required this.options, required this.selectedIndex, required this.onSelected});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            flex: 5 + options[i].length,
            child: Semantics(
              button: true,
              selected: i == selectedIndex,
              child: Material(
                color: i == selectedIndex ? brandBlueTint : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: i == selectedIndex ? brandBlue : fieldBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelected(i),
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        options[i],
                        maxLines: 1,
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: i == selectedIndex ? brandBlueDark : textDark),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Horizontal row of quick filter chips (All / New / Active / ...).
class FilterChipsRow extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;
  const FilterChipsRow({super.key, required this.options, required this.selected, required this.onSelected});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final o = options[i];
          final isSelected = o == selected;
          return ChoiceChip(
            label: Text(o, style: TextStyle(fontSize: 12.5, color: isSelected ? Colors.white : textDark, fontWeight: FontWeight.w600)),
            selected: isSelected,
            onSelected: (_) => onSelected(o),
            selectedColor: brandBlue,
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: cardBorder)),
            showCheckmark: false,
            padding: const EdgeInsets.symmetric(horizontal: 4),
          );
        },
      ),
    );
  }
}

/// A compact, left-aligned alternative to FilterChipsRow for screens with
/// many status options (e.g. Leads' 9 statuses) where the horizontal chip
/// row scrolls off-screen on a phone — owner reported only seeing about
/// half the chips before having to scroll. Tapping opens the full option
/// list in a bottom sheet instead, same pattern as the status-change sheet.
class StatusFilterDropdown extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;
  const StatusFilterDropdown({super.key, required this.options, required this.selected, required this.onSelected});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: () async {
            final chosen = await showModalBottomSheet<String>(
              context: context,
              builder: (ctx) => SafeArea(
                child: ListView(
                  shrinkWrap: true,
                  children: options
                      .map((o) => ListTile(
                            title: Text(o),
                            trailing: o == selected ? const Icon(Icons.check, color: brandBlue) : null,
                            onTap: () => Navigator.pop(ctx, o),
                          ))
                      .toList(),
                ),
              ),
            );
            if (chosen != null) onSelected(chosen);
          },
          icon: const Icon(Icons.filter_list, size: 16),
          label: Text(selected.isEmpty ? 'All' : selected, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          style: OutlinedButton.styleFrom(
            foregroundColor: textDark,
            side: const BorderSide(color: cardBorder),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          ),
        ),
      ),
    );
  }
}

/// One circular icon button used in the Dashboard's "Quick actions" row.
class QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  const QuickActionButton({super.key, required this.icon, required this.label, required this.onTap, this.color = brandBlue});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [color.withOpacity(0.20), color.withOpacity(0.10)],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: color.withOpacity(0.18), blurRadius: 8, offset: const Offset(0, 3))],
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: textDark, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

/// Avatar circle with initials, used as the leading element on list cards.
class InitialAvatar extends StatelessWidget {
  final String text;
  final Color color;
  const InitialAvatar({super.key, required this.text, this.color = brandBlue});
  @override
  Widget build(BuildContext context) {
    final letter = text.trim().isEmpty ? '?' : text.trim().substring(0, 1).toUpperCase();
    return CircleAvatar(
      radius: 21,
      backgroundColor: color.withOpacity(0.12),
      child: Text(letter, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 15)),
    );
  }
}

/// Shared card wrapper for every list row across the app, so Customers,
/// Leads, Agreements and Tasks all share one visual rhythm.
class ListRowCard extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailingTop;
  final Widget? trailingBottom;
  /// Optional full-width strip below the main row, separated by a divider
  /// — used for the Call/WhatsApp/SMS quick-action row (ContactQuickActions)
  /// so a number can be reached in one tap straight from the list, without
  /// opening the record first. Null (the default) renders exactly as
  /// before, so this is backward-compatible with every existing call site.
  final Widget? footer;
  final VoidCallback? onTap;
  const ListRowCard({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailingTop,
    this.trailingBottom,
    this.footer,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: cardBorder)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    leading,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: textDark)),
                          if (subtitle != null && subtitle!.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: textMuted, fontSize: 12.5)),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (trailingTop != null || trailingBottom != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (trailingTop != null) trailingTop!,
                          if (trailingBottom != null) ...[const SizedBox(height: 4), trailingBottom!],
                        ],
                      ),
                  ],
                ),
                if (footer != null) ...[
                  const SizedBox(height: 10),
                  const Divider(height: 1, color: cardBorder),
                  const SizedBox(height: 10),
                  footer!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One Call / WhatsApp / SMS button, used only inside [ContactQuickActions].
class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onPressed;
  const _QuickActionButton({required this.icon, required this.label, required this.color, this.onPressed});
  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: enabled ? color : textMuted,
        side: BorderSide(color: enabled ? color.withOpacity(0.35) : cardBorder),
        padding: const EdgeInsets.symmetric(vertical: 8),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Call / WhatsApp / SMS quick actions for one phone number, shown as a
/// [ListRowCard] footer so a number can be reached in a single tap
/// straight from a list — without first opening the record. WhatsApp
/// reuses the same business-app-targeting logic as [WhatsAppActionButton]
/// elsewhere in the app (see whatsapp_helper.dart); SMS opens the phone's
/// own Messages app with the same text pre-filled, since this app never
/// sends a message itself — only opens the other app with it ready to send.
enum ContactActionsStyle { outlined, prominent, icons }

class ContactQuickActions extends StatelessWidget {
  final String? phone;
  final String? whatsappMessage;

  /// When set, shows a 4th button that sends the campaign banner image
  /// (assets/images/campaign_banner_new_year.png) together with this
  /// caption, instead of plain text — see whatsapp_helper.dart's
  /// shareImageDirectToWhatsAppContact doc comment for what this can and
  /// can't promise. Left null everywhere except the Customers screen for
  /// now (30 Dec 2026 New Year campaign) — pass it elsewhere too if the
  /// owner wants the same for Leads/Agreements/Properties later.
  final String? campaignBannerCaption;

  /// How the buttons look: the original outlined trio, the Leads screen's
  /// big filled Call/WhatsApp pair, or Home's icon-only pair.
  final ContactActionsStyle style;
  const ContactQuickActions({super.key, this.phone, this.whatsappMessage, this.campaignBannerCaption, this.style = ContactActionsStyle.outlined});

  Future<void> _openWhatsApp(BuildContext context, String cleanPhone) async {
    final result = await openWhatsAppChat(recipientPhone: cleanPhone, message: whatsappMessage);
    if (!context.mounted) return;
    final text = switch (result) {
      WhatsAppOpenResult.openedBusinessApp => 'Opened in WhatsApp Business. Nothing is sent until you tap Send there.',
      WhatsAppOpenResult.openedGeneric => 'Opened WhatsApp — if asked, choose your Business account. Nothing is sent until you tap Send there.',
      WhatsAppOpenResult.failed => 'Could not open WhatsApp. Is it installed?',
      WhatsAppOpenResult.invalidNumber => 'This phone number looks invalid.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _openSms(String cleanPhone) {
    final body = (whatsappMessage?.isEmpty ?? true) ? '' : '?body=${Uri.encodeComponent(whatsappMessage!)}';
    launchUrl(Uri.parse('sms:$cleanPhone$body'));
  }

  @override
  Widget build(BuildContext context) {
    final cleanPhone = phone?.trim();
    final hasPhone = cleanPhone != null && cleanPhone.isNotEmpty;
    final showBanner = hasPhone && (campaignBannerCaption?.isNotEmpty ?? false);
    final onCall = hasPhone ? () => launchUrl(Uri.parse('tel:$cleanPhone')) : null;
    final onWhatsApp = hasPhone ? () => _openWhatsApp(context, cleanPhone) : null;
    if (style == ContactActionsStyle.icons) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(tooltip: 'Call', icon: const Icon(Icons.call_outlined, size: 22), color: brandBlue, onPressed: onCall),
          IconButton(tooltip: 'WhatsApp', icon: const Icon(Icons.chat_bubble_outline, size: 21), color: const Color(0xFF0F7A3D), onPressed: onWhatsApp),
        ],
      );
    }
    if (style == ContactActionsStyle.prominent) {
      ButtonStyle filled(Color bg, Color fg) => FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            iconColor: fg,
            elevation: 0,
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          );
      return Row(
        children: [
          Expanded(child: FilledButton.icon(style: filled(brandBlue, Colors.white), onPressed: onCall, icon: const Icon(Icons.call_outlined, size: 18), label: const Text('Call', maxLines: 1))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.icon(style: filled(successTint, successDark), onPressed: onWhatsApp, icon: const Icon(Icons.chat_bubble_outline, size: 18), label: const FittedBox(fit: BoxFit.scaleDown, child: Text('WhatsApp', maxLines: 1)))),
          const SizedBox(width: 8),
          Tooltip(
            message: 'SMS',
            child: FilledButton(
              style: filled(const Color(0xFFEEF1F8), textDark).copyWith(minimumSize: const WidgetStatePropertyAll(Size(48, 44))),
              onPressed: hasPhone ? () => _openSms(cleanPhone) : null,
              child: const Icon(Icons.sms_outlined, size: 20, semanticLabel: 'SMS'),
            ),
          ),
        ],
      );
    }
    final actionsRow = Row(
      children: [
        Expanded(
          child: _QuickActionButton(
            icon: Icons.call_outlined,
            label: 'Call',
            color: brandBlue,
            onPressed: hasPhone ? () => launchUrl(Uri.parse('tel:$cleanPhone')) : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickActionButton(
            icon: Icons.chat_bubble_outline,
            label: 'WhatsApp',
            color: successGreen,
            onPressed: !hasPhone
                ? null
                : () => _openWhatsApp(context, cleanPhone),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickActionButton(
            icon: Icons.sms_outlined,
            label: 'SMS',
            color: textMuted,
            onPressed: !hasPhone
                ? null
                : () => _openSms(cleanPhone),
          ),
        ),
      ],
    );
    if (!showBanner) return actionsRow;
    // Banner button gets its own full-width row below the usual 3, rather
    // than squeezing a 4th narrow column in — this only shows on screens
    // that pass campaignBannerCaption (Customers, for the 30 Dec 2026 New
    // Year campaign).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        actionsRow,
        const SizedBox(height: 8),
        _QuickActionButton(
          icon: Icons.celebration_outlined,
          label: 'Send New Year Banner on WhatsApp',
          color: const Color(0xFFC9972E),
          onPressed: () async {
            final result = await shareImageDirectToWhatsAppContact(
              recipientPhone: cleanPhone,
              assetPath: 'assets/images/campaign_banner_new_year.png',
              caption: campaignBannerCaption!,
            );
            if (!context.mounted) return;
            final text = switch (result) {
              WhatsAppImageShareResult.openedDirectAttempt =>
                'WhatsApp khola — agar seedha is customer ki chat khuli ho to bas Send dabayein. Nahi khuli to WhatsApp ne khud contact-picker dikhaya hoga.',
              WhatsAppImageShareResult.openedShareSheet => 'Share list khul gayi — WhatsApp chuniye, phir is customer ko. Send abhi bhi khud dabana hoga.',
              WhatsAppImageShareResult.failed => 'Banner share nahi ho saka. WhatsApp installed hai?',
              WhatsAppImageShareResult.invalidNumber => 'Ye phone number sahi nahi lag raha.',
            };
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
          },
        ),
      ],
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Stream<AuthState> _authStream;
  @override
  void initState() {
    super.initState();
    _authStream = supabase.auth.onAuthStateChange;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: _authStream,
      initialData: AuthState(AuthChangeEvent.initialSession, supabase.auth.currentSession),
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? supabase.auth.currentSession;
        if (session == null) return const LoginScreen();
        return const HomeShell();
      },
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await supabase.auth.signInWithPassword(email: _emailCtrl.text.trim(), password: _passCtrl.text);
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Login failed. Please check your connection.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(color: brandBlue, borderRadius: BorderRadius.circular(16)),
                  alignment: Alignment.center,
                  child: const Text('R', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 16),
                const Text('Rento', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const Text('Doorstep Rent Agreement Service', style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 32),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                  onSubmitted: (_) => _signIn(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _loading ? null : _signIn,
                    style: FilledButton.styleFrom(backgroundColor: brandBlue, padding: const EdgeInsets.all(14)),
                    child: _loading
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Text('Log In'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  // 30 Dec 2026: 'More' moved off the bottom bar into the hamburger-icon
  // drawer (AppDrawer, opened from each screen's own AppBar) -- these 4
  // are the only ones the owner actually switches between tab-to-tab.
  final _screens = const [
    QuickLeadHomeScreen(),
    CustomersScreen(),
    LeadsScreen(),
    AgreementsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 30 Dec 2026: owner said the app feels slow and every tab reloads
      // from scratch on every tap. The cause: swapping `_screens[_index]`
      // directly makes Flutter throw away the old tab's screen (and its
      // Supabase data) and rebuild the new one from zero, every single
      // time -- even going back to a tab you were just on. IndexedStack
      // keeps all 5 tab screens alive in the tree (just hides the ones
      // not showing), so once a tab has loaded once, switching to it
      // again is instant -- no network call, no spinner, no rebuild.
      body: SafeArea(child: IndexedStack(index: _index, children: _screens)),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          height: 66,
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
                fontSize: 11.5,
                fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w600,
                color: states.contains(WidgetState.selected) ? brandBlue : textMuted,
              )),
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
                size: 25,
                color: states.contains(WidgetState.selected) ? brandBlue : textMuted,
              )),
          indicatorColor: brandBlue.withOpacity(0.14),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Customers'),
            NavigationDestination(icon: Icon(Icons.call_outlined), selectedIcon: Icon(Icons.call), label: 'Leads'),
            NavigationDestination(icon: Icon(Icons.description_outlined), selectedIcon: Icon(Icons.description), label: 'Agreements'),
          ],
        ),
      ),
    );
  }
}

/// 30 Dec 2026: owner wants screens that are opened "bar bar" (Calculator
/// especially) to pop open on a single tap with zero felt delay, like a
/// native phone app -- not even the normal ~300ms slide-in animation.
/// A plain Navigator.push(MaterialPageRoute(...)) always plays that
/// slide transition; this route has zero transition duration, so the
/// screen is simply there the instant you tap, no animation to wait out.
Route<T> instantRoute<T>(Widget child) {
  return PageRouteBuilder<T>(
    pageBuilder: (_, __, ___) => child,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
  );
}

// 30 Dec 2026: owner asked for a "premium, good feeling" look across the
// whole app -- this one shared helper is used by every screen's AppBar, so
// a soft gradient + gentle rounded-bottom shape + a faint shadow here
// instantly lifts every screen at once, with none of the risk of touching
// 16+ screens individually.
AppBar topBar(String title, {List<Widget>? actions}) {
  return AppBar(
    title: Text(title),
    flexibleSpace: Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [brandBlue, brandBlueDark]),
      ),
    ),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(18))),
    elevation: 3,
    shadowColor: brandBlueDark.withOpacity(0.35),
    actions: [...?actions, IconButton(icon: const Icon(Icons.logout), onPressed: () => supabase.auth.signOut())],
  );
}

/// Flat header for the redesigned Home and Leads screens: title plus one
/// small piece of context (today's date / lead count). Log out is in the
/// menu drawer, so it isn't repeated here where it could be hit by mistake.
AppBar plainTopBar(String title, String trailing) {
  return AppBar(
    title: Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: Colors.white)),
    backgroundColor: brandBlueDark,
    elevation: 0,
    scrolledUnderElevation: 0,
    actions: [
      Center(
        child: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Text(trailing, style: const TextStyle(fontSize: 13, color: Color(0xFFD5DEFB))),
        ),
      ),
    ],
  );
}

class _EmptyState extends StatelessWidget {
  final String text;
  final IconData icon;
  const _EmptyState({required this.text, this.icon = Icons.inbox_outlined});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(
          height: c.maxHeight,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 42, color: textMuted.withOpacity(0.5)),
                  const SizedBox(height: 10),
                  Text(text, textAlign: TextAlign.center, style: const TextStyle(color: textMuted, fontSize: 13.5)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _showError(BuildContext context, Object e) async {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
}

Future<bool> confirmDelete(BuildContext context, String what) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete?'),
      content: Text('This will permanently delete this $what. This cannot be undone.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
      ],
    ),
  );
  return ok == true;
}

class RecordMenu extends StatelessWidget {
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const RecordMenu({super.key, required this.onEdit, required this.onDelete});
  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 20),
      onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
      itemBuilder: (ctx) => const [
        PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit, size: 18), SizedBox(width: 8), Text('Edit')])),
        PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, size: 18, color: Colors.red), SizedBox(width: 8), Text('Delete', style: TextStyle(color: Colors.red))])),
      ],
    );
  }
}

// ---------------- QUICK ADD HOME (simple lead capture) ----------------
// 30 Dec 2026: owner said the old stats Dashboard as the Home tab wasn't
// actually getting used day-to-day -- what he needs most, every single
// call, is to save a lead's name + mobile in one screen and immediately
// say whether it needs a Follow-up (date + time) or is Closed, with no
// other fields to fill in. This becomes the new Home tab; DashboardScreen
// below is kept as-is (unused for now) rather than deleted, in case the
// analytics view is wanted back behind another entry point later.
class QuickLeadHomeScreen extends StatefulWidget {
  const QuickLeadHomeScreen({super.key});
  @override
  State<QuickLeadHomeScreen> createState() => _QuickLeadHomeScreenState();
}

class _QuickLeadHomeScreenState extends State<QuickLeadHomeScreen> {
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _location = TextEditingController();
  String _decision = 'Follow-up'; // matches existing leadStatuses values exactly
  DateTime? _followupDate;
  TimeOfDay? _followupTime;
  // 30 Dec 2026: owner asked to also capture the Agreement Date + Tenure
  // right here when a lead actually becomes a paid customer -- both
  // optional, so a plain follow-up/closed lead still saves in one tap.
  // When filled, an agreement row is created alongside the lead/customer
  // so it shows up in renewal/expiry tracking (end date = agreement date
  // + tenure, same formula used everywhere else in the app).
  bool _showAgreementFields = false;
  DateTime? _agreementDate;
  final _tenureMonths = TextEditingController();
  bool _saving = false;
  List<Map<String, dynamic>> _recent = [];
  bool _loadingRecent = true;
  // 30 Dec 2026: owner asked for "the banner that was there" back -- these
  // two were on the old stats Dashboard and got dropped when Home was
  // replaced with this quick-add screen. Both are genuinely important, not
  // just decoration: the update banner is the ONLY way the owner finds out
  // a new build exists (this APK is sideloaded, never auto-updates), and
  // the Interested-replies banner is how he notices a hot WhatsApp lead
  // without digging into Acquisition every time.
  AppUpdateInfo? _updateInfo;
  int _interestedCount = 0;
  // Null until loaded (or if the count failed), shown as a dash rather than
  // a misleading 0.
  int? _followupsDue;
  int? _expiringCount;
  static const _areas = ['Narhe', 'Dhayari', 'Baner', 'Wakad'];
  static const _quickTimes = [TimeOfDay(hour: 11, minute: 0), TimeOfDay(hour: 16, minute: 0), TimeOfDay(hour: 19, minute: 0)];
  static const _quickTenures = ['11', '22', '33'];
  bool _customTenure = false;

  void _onLeadsChanged() {
    _loadRecent();
    _loadCounts();
  }

  /// Counts behind the shortcut tiles. Each uses the same rule as the list
  /// its tile opens (Leads' "Aaj" tab includes late follow-ups; Agreements'
  /// "Expiring Soon" includes already-expired ones), so they always match.
  Future<void> _loadCounts() async {
    final now = DateTime.now();
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    Future<int?> count(Future<PostgrestResponse<dynamic>> q) async {
      try {
        return (await q).count;
      } catch (_) {
        return null;
      }
    }

    final res = await Future.wait([
      count(crm.from('leads').select('id').eq('status', 'Follow-up').lte('followup_date', day(now)).count(CountOption.exact)),
      count(crm.from('agreements').select('id').neq('status', 'Cancelled').lte('end_date', day(DateTime(now.year, now.month, now.day + 31))).count(CountOption.exact)),
    ]);
    if (!mounted) return;
    setState(() {
      _followupsDue = res[0] ?? _followupsDue;
      _expiringCount = res[1] ?? _expiringCount;
    });
  }

  @override
  void initState() {
    super.initState();
    _loadRecent();
    _loadCounts();
    leadsRevision.addListener(_onLeadsChanged);
    checkForAppUpdate().then((u) {
      if (mounted && u != null) setState(() => _updateInfo = u);
    });
    crm.from('acquisition_contacts').select('id').eq('acquisition_status', 'Interested').count(CountOption.exact).then((res) {
      if (mounted) setState(() => _interestedCount = res.count);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    leadsRevision.removeListener(_onLeadsChanged);
    _name.dispose();
    _mobile.dispose();
    _location.dispose();
    _tenureMonths.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    try {
      final data = await crm
          .from('leads')
          .select('*, customer:customer_id(full_name, mobile, mobile_digits)')
          .order('created_at', ascending: false)
          .limit(15);
      if (!mounted) return;
      setState(() {
        _recent = List<Map<String, dynamic>>.from(data);
        _loadingRecent = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loadingRecent = false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _followupDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Follow-up kab lena hai?',
    );
    if (picked != null) setState(() => _followupDate = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _followupTime ?? TimeOfDay.now(),
      helpText: 'Follow-up kis time par?',
    );
    if (picked != null) setState(() => _followupTime = picked);
  }

  Future<void> _pickAgreementDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _agreementDate ?? DateTime.now(),
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
      helpText: 'Agreement date chunein',
    );
    if (picked != null) setState(() => _agreementDate = picked);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final digits = normalizedPhoneSearchTerm(_mobile.text.trim());
    if (name.isEmpty) {
      await _showError(context, 'Naam dalna zaroori hai');
      return;
    }
    if (digits.length != 10) {
      await _showError(context, 'Sahi 10-digit mobile number dalein');
      return;
    }
    if (_decision == 'Follow-up' && (_followupDate == null || _followupTime == null)) {
      await _showError(context, 'Follow-up ke liye date aur time dono chunein');
      return;
    }
    setState(() => _saving = true);
    try {
      // Reuse the existing customer if this mobile is already in the CRM
      // (e.g. a past paid customer) instead of creating a duplicate record.
      var customer = await findCustomerByPhoneDigits(digits);
      if (customer == null) {
        customer = await crm.from('customers').insert({
          'full_name': name,
          'mobile': _mobile.text.trim(),
          'customer_type': 'tenant',
        }).select().single();
      } else if ((customer['full_name']?.toString().trim().isEmpty ?? true)) {
        await crm.from('customers').update({'full_name': name}).eq('id', customer['id']);
      }

      final payload = <String, dynamic>{
        'customer_id': customer['id'],
        'lead_type': 'tenant',
        'source': 'Quick Add',
        'status': _decision,
        'location': _location.text.trim().isEmpty ? null : _location.text.trim(),
      };
      if (_decision == 'Follow-up') {
        final d = _followupDate!;
        payload['followup_date'] = DateTime(d.year, d.month, d.day).toIso8601String().substring(0, 10);
        payload['followup_time'] =
            '${_followupTime!.hour.toString().padLeft(2, '0')}:${_followupTime!.minute.toString().padLeft(2, '0')}:00';
      }
      await crm.from('leads').insert(payload);

      // Agreement date / tenure (both optional) -- when given, this lead is
      // actually a paid customer, so record it as an agreement too, the
      // same way the rest of the app computes an end date (start + tenure
      // months), so it shows up in renewal/expiry tracking automatically.
      if (_agreementDate != null) {
        final months = int.tryParse(_tenureMonths.text.trim());
        final endDate = months != null && months > 0 ? computeAgreementEndDate(_agreementDate!, months) : null;
        // duration_months/end_date are sent explicitly as null when no
        // tenure was typed, rather than left out -- leaving them out would
        // let the table's own default (11 months) silently apply, which
        // would fabricate a tenure/end date the owner never entered.
        await crm.from('agreements').insert({
          'tenant_id': customer['id'],
          'agreement_type': 'Leave and License',
          'start_date': DateTime(_agreementDate!.year, _agreementDate!.month, _agreementDate!.day).toIso8601String().substring(0, 10),
          'duration_months': (months != null && months > 0) ? months : null,
          'end_date': endDate?.toIso8601String().substring(0, 10),
          'status': 'Agreement Completed',
          'notes': 'Added via Quick Add Home screen',
        });
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lead save ho gaya: $name'), backgroundColor: successGreen));
      _name.clear();
      _mobile.clear();
      _location.clear();
      _tenureMonths.clear();
      setState(() {
        _decision = 'Follow-up';
        _followupDate = null;
        _followupTime = null;
        _agreementDate = null;
        _showAgreementFields = false;
        _customTenure = false;
      });
      leadsRevision.value++; // refreshes this screen and the Leads tab
    } catch (e) {
      if (mounted) await _showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static const _fieldLabel = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textSecondary);

  Widget _field(String label, TextEditingController c, String hint, {TextInputType? keyboard, List<TextInputFormatter>? formatters, TextCapitalization caps = TextCapitalization.none, ValueChanged<String>? onChanged}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Text(label, style: _fieldLabel)),
        const SizedBox(height: 5),
        Semantics(
          label: label,
          child: TextField(
            controller: c,
            keyboardType: keyboard,
            inputFormatters: formatters,
            textCapitalization: caps,
            onChanged: onChanged,
            style: const TextStyle(fontSize: 16, color: textDark),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(fontSize: 16, color: Color(0xFF5B6475)),
              fillColor: Colors.white,
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: fieldBorder)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: brandBlue, width: 1.6)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              isDense: true,
            ),
          ),
        ),
      ],
    );
  }

  /// One of the three shortcuts at the top of Home, showing its live count.
  Widget _shortcut(String value, String label, IconData icon, Color color, VoidCallback onTap) {
    return Expanded(
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: cardBorder)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 11, 11, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(value, maxLines: 1, style: TextStyle(fontSize: 22, height: 1.1, fontWeight: FontWeight.w700, color: color))),
                    Icon(icon, size: 20, color: color),
                  ],
                ),
                const SizedBox(height: 7),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(label, maxLines: 1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: textDark))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  DateTime _dayFromToday(int offset) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + offset);
  }

  /// Which chip a picked date belongs to: one of the [offsets] shortcuts,
  /// or the last "Date chunein" chip for any other date.
  int? _dayIndex(DateTime? picked, List<int> offsets) {
    if (picked == null) return null;
    final i = offsets.indexWhere((o) => DateUtils.isSameDay(picked, _dayFromToday(o)));
    return i >= 0 ? i : offsets.length;
  }

  Widget _decisionTabs() {
    Widget tab(String value, Color selectedColor) {
      final on = _decision == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: Material(
            color: on ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            child: InkWell(
              borderRadius: BorderRadius.circular(11),
              // 30 Dec 2026: owner said "Closed" means the agreement
              // actually happened, so its date is asked right away.
              onTap: () => setState(() {
                _decision = value;
                _showAgreementFields = value == 'Closed' || _agreementDate != null;
              }),
              child: Container(
                height: 44,
                alignment: Alignment.center,
                child: Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: on ? selectedColor : textSecondary)),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFE9EDF7), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [tab('Follow-up', brandBlueDark), const SizedBox(width: 4), tab('Closed', successDark)]),
    );
  }

  List<Widget> _followupFields() {
    const offsets = [0, 1, 2];
    final dayIndex = _dayIndex(_followupDate, offsets);
    final timeIndex = _followupTime == null ? null : (_quickTimes.contains(_followupTime) ? _quickTimes.indexOf(_followupTime!) : _quickTimes.length);
    return [
      const Text('Kab call karna hai?', style: _fieldLabel),
      const SizedBox(height: 6),
      ChoiceRow(
        options: ['Aaj', 'Kal', 'Parso', dayIndex == offsets.length ? DateFormat('d MMM yyyy').format(_followupDate!) : 'Date chunein'],
        selectedIndex: dayIndex,
        onSelected: (i) => i == offsets.length ? _pickDate() : setState(() => _followupDate = _dayFromToday(offsets[i])),
      ),
      const SizedBox(height: 6),
      ChoiceRow(
        options: ['11 AM', '4 PM', '7 PM', timeIndex == _quickTimes.length ? _followupTime!.format(context) : 'Time chunein'],
        selectedIndex: timeIndex,
        onSelected: (i) => i == _quickTimes.length ? _pickTime() : setState(() => _followupTime = _quickTimes[i]),
      ),
      const SizedBox(height: 4),
      InkWell(
        // Folding the section away also clears it, so an agreement can never
        // be saved from fields that are no longer visible.
        onTap: () => setState(() {
          _showAgreementFields = !_showAgreementFields;
          if (!_showAgreementFields) {
            _agreementDate = null;
            _tenureMonths.clear();
            _customTenure = false;
          }
        }),
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              Icon(_showAgreementFields ? Icons.expand_less : Icons.expand_more, size: 20, color: textSecondary),
              const SizedBox(width: 4),
              const Expanded(child: Text('Agreement ho gaya hai? (optional)', style: TextStyle(fontSize: 13.5, color: textSecondary, fontWeight: FontWeight.w600))),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _agreementFields() {
    const offsets = [0, -1];
    final dayIndex = _dayIndex(_agreementDate, offsets);
    final tenure = _tenureMonths.text;
    final quickTenure = _quickTenures.indexOf(tenure);
    return [
      const Text('Agreement kis din hua?', style: _fieldLabel),
      const SizedBox(height: 6),
      ChoiceRow(
        options: ['Aaj', 'Kal hua', dayIndex == offsets.length ? DateFormat('d MMM yyyy').format(_agreementDate!) : 'Date chunein'],
        selectedIndex: dayIndex,
        onSelected: (i) => i == offsets.length ? _pickAgreementDate() : setState(() => _agreementDate = _dayFromToday(offsets[i])),
      ),
      const SizedBox(height: 10),
      const Text('Kitne mahine ka? (optional)', style: _fieldLabel),
      const SizedBox(height: 6),
      ChoiceRow(
        options: const [..._quickTenures, 'Dusra'],
        selectedIndex: _customTenure ? _quickTenures.length : (quickTenure >= 0 ? quickTenure : null),
        onSelected: (i) => setState(() {
          final custom = i == _quickTenures.length;
          final again = custom ? _customTenure : (!_customTenure && quickTenure == i);
          _customTenure = custom && !again;
          _tenureMonths.text = custom || again ? '' : _quickTenures[i]; // tap again to clear
        }),
      ),
      if (_customTenure) ...[
        const SizedBox(height: 10),
        _field('Mahine', _tenureMonths, 'Jaise 24', keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly]),
      ],
    ];
  }

  Widget _recentRow(Map<String, dynamic> l) {
    final cust = l['customer'] as Map<String, dynamic>?;
    final name = cust?['full_name']?.toString().trim() ?? '';
    final followupDate = DateTime.tryParse(l['followup_date']?.toString() ?? '');
    final status = l['status']?.toString() ?? '';
    final when = status == 'Follow-up' && followupDate != null
        ? [DateFormat('d MMM').format(followupDate), formatFollowupTime(l['followup_time']?.toString())].whereType<String>().join(', ')
        : null;
    final sub = [l['location']?.toString(), when == null ? status : 'Follow-up $when'].where((x) => x != null && x.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name.isEmpty ? 'Unknown' : name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: textDark)),
                const SizedBox(height: 2),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0xFF5B6475))),
              ],
            ),
          ),
          ContactQuickActions(phone: cust?['mobile']?.toString(), whatsappMessage: cust == null ? null : leadWhatsappMessage(name), style: ContactActionsStyle.icons),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final areaIndex = _areas.indexOf(_location.text.trim());
    return Scaffold(
      appBar: plainTopBar('Rento', DateFormat('EEE, d MMM').format(DateTime.now())),
      drawer: const AppDrawer(),
      body: RefreshIndicator(
        onRefresh: () => Future.wait([_loadRecent(), _loadCounts()]),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            if (_updateInfo != null) UpdateBanner(info: _updateInfo!, onDismiss: () => setState(() => _updateInfo = null)),
            if (_interestedCount > 0)
              InterestedRepliesBanner(
                count: _interestedCount,
                onTap: () => Navigator.push(context, instantRoute(const AcquisitionScreen(initialStatusFilter: 'Interested'))),
              ),
            // 30 Dec 2026: the 3 things the owner opens "bar bar" stay right
            // at the top; everything else is in the menu, not on Home.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _shortcut('${_followupsDue ?? '–'}', 'Follow-ups aaj', Icons.event_available_outlined, brandBlue,
                    () => Navigator.push(context, instantRoute(const LeadsScreen(initialFollowupToday: true)))),
                const SizedBox(width: 8),
                _shortcut('${_expiringCount ?? '–'}', 'Expiring', Icons.hourglass_bottom, const Color(0xFF9A5200),
                    () => Navigator.push(context, instantRoute(const AgreementsScreen(initialFilter: 'Expiring Soon'))).then((_) => _loadCounts())),
                const SizedBox(width: 8),
                _shortcut('₹', 'Calculator', Icons.calculate_outlined, brandBlueDark, () => Navigator.push(context, instantRoute(const FeeCalculatorScreen()))),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: cardBorder)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Naya lead', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: textDark)),
                  const SizedBox(height: 12),
                  _field('Naam', _name, 'Customer ka naam', caps: TextCapitalization.words),
                  const SizedBox(height: 12),
                  _field('Mobile number', _mobile, '10 digit number', keyboard: TextInputType.phone, formatters: [FilteringTextInputFormatter.digitsOnly]),
                  const SizedBox(height: 12),
                  _field('Area (optional)', _location, 'Likhein ya neeche se chunein', caps: TextCapitalization.words, onChanged: (_) => setState(() {})),
                  const SizedBox(height: 6),
                  ChoiceRow(
                    options: _areas,
                    selectedIndex: areaIndex < 0 ? null : areaIndex,
                    onSelected: (i) => setState(() => _location.text = i == areaIndex ? '' : _areas[i]), // tap again to clear
                  ),
                  const SizedBox(height: 12),
                  _decisionTabs(),
                  const SizedBox(height: 12),
                  if (_decision == 'Follow-up') ..._followupFields(),
                  if (_decision == 'Closed' || _showAgreementFields) ..._agreementFields(),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Lead save karein', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text('Recent leads', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textDark)),
            const SizedBox(height: 8),
            if (_loadingRecent)
              const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
            else if (_recent.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Abhi tak koi lead nahi.', style: TextStyle(color: textSecondary)))
            else
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: cardBorder)),
                child: Column(
                  children: [
                    for (var i = 0; i < _recent.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
                      _recentRow(_recent[i]),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------- DASHBOARD ----------------

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, int> _counts = {};
  Map<String, double> _money = {};
  List<Map<String, dynamic>> _recentActivity = [];
  bool _loading = true;
  AppUpdateInfo? _updateInfo;

  @override
  void initState() {
    super.initState();
    _load();
    checkForAppUpdate().then((u) {
      if (mounted && u != null) setState(() => _updateInfo = u);
    });
  }

  Future<void> _load() async {
    try {
      // 28 Dec 2026 fix: this used to `await` 17 Supabase round-trips one
      // after another (14 count queries + payments + expenses + activity),
      // so opening/refreshing the Dashboard waited for the SUM of all their
      // latencies -- easily several seconds even on a good connection, and
      // the single biggest reason the app as a whole felt slow, since the
      // Dashboard is the first screen on every app open. These 17 queries
      // are all independent (none depends on another's result), so they now
      // run concurrently via Future.wait -- total wait time becomes roughly
      // the SLOWEST single query instead of the sum of all of them.
      await sweepStaleDailyData();
      final todayStr = DateTime.now().toIso8601String().substring(0, 10);
      final monthStart = DateTime(DateTime.now().year, DateTime.now().month, 1).toIso8601String().substring(0, 10);

      final results = await Future.wait([
        crm.from('acquisition_contacts').select('id').eq('acquisition_status', 'Daily Data').count(CountOption.exact),
        crm.from('acquisition_contacts').select('id').eq('acquisition_status', 'Interested').count(CountOption.exact),
        crm.from('acquisition_contacts').select('id').gte('last_contact_at', todayStr).count(CountOption.exact),
        crm.from('acquisition_contacts').select('id').not('last_contact_at', 'is', null).count(CountOption.exact),
        crm.from('leads').select('id').eq('status', 'New').count(CountOption.exact),
        crm.from('leads').select('id').eq('followup_date', todayStr).count(CountOption.exact),
        crm.from('tasks').select('id').eq('status', 'open').lte('due_date', todayStr).count(CountOption.exact),
        crm.from('customers').select('id').count(CountOption.exact),
        crm.from('agreements').select('id').count(CountOption.exact),
        crm.from('agreements').select('id').neq('status', 'Cancelled').count(CountOption.exact),
        crm
            .from('agreements')
            .select('id')
            .neq('status', 'Cancelled')
            .lte('end_date', DateTime.now().add(const Duration(days: 30)).toIso8601String().substring(0, 10))
            .gte('end_date', todayStr)
            .count(CountOption.exact),
      ]);
      final newAcquisitionContacts = results[0];
      final interestedReplies = results[1];
      final messagedToday = results[2];
      final messagedTotal = results[3];
      final newLeads = results[4];
      final followupsToday = results[5];
      final overdueTasks = results[6];
      final customers = results[7];
      final totalAgreements = results[8];
      final activeAgreements = results[9];
      final expiringSoon = results[10];

      final rowResults = await Future.wait([
        crm.from('payments').select('amount, payment_status, payment_date'),
        crm.from('expenses').select('amount, expense_date'),
        crm.from('activity_logs').select('entity_type, action, description, created_at').order('created_at', ascending: false).limit(5),
      ]);
      final paymentsRows = rowResults[0];
      final expensesRows = rowResults[1];
      final activityRows = rowResults[2];

      double received = 0, pending = 0, totalExpenses = 0, monthReceived = 0, monthExpenses = 0;
      for (final r in List<Map<String, dynamic>>.from(paymentsRows)) {
        final amt = (r['amount'] as num?)?.toDouble() ?? 0;
        if (r['payment_status'] == 'paid') {
          received += amt;
          if ((r['payment_date']?.toString() ?? '').compareTo(monthStart) >= 0) monthReceived += amt;
        } else {
          pending += amt;
        }
      }
      for (final r in List<Map<String, dynamic>>.from(expensesRows)) {
        final amt = (r['amount'] as num?)?.toDouble() ?? 0;
        totalExpenses += amt;
        if ((r['expense_date']?.toString() ?? '').compareTo(monthStart) >= 0) monthExpenses += amt;
      }

      setState(() {
        _counts = {
          'New Acquisition Contacts': newAcquisitionContacts.count,
          'Interested Replies': interestedReplies.count,
          'Messaged Today': messagedToday.count,
          'Total Messaged': messagedTotal.count,
          'New Leads': newLeads.count,
          'Follow-ups Today': followupsToday.count,
          'Overdue Tasks': overdueTasks.count,
          'Customers': customers.count,
          'Total Agreements': totalAgreements.count,
          'Active Agreements': activeAgreements.count,
          'Expiring in 30 Days': expiringSoon.count,
        };
        _money = {
          'Payments Received': received,
          'Pending Payments': pending,
          'Total Expenses': totalExpenses,
          'Profit This Month': monthReceived - monthExpenses,
        };
        _recentActivity = List<Map<String, dynamic>>.from(activityRows);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  // Overview section shows exactly these 8 (in this order); Active
  // Agreements / Expiring in 30 Days moved into "Agreements Overview" below,
  // per the approved design's section split.
  static const _overviewKeys = [
    'Interested Replies',
    'New Acquisition Contacts',
    'Messaged Today',
    'Total Messaged',
    'New Leads',
    'Follow-ups Today',
    'Overdue Tasks',
    'Customers',
    'Total Agreements',
  ];

  static const _overviewColors = {
    'Interested Replies': successGreen,
    'New Acquisition Contacts': brandBlue,
    'Messaged Today': Color(0xFF0EA5A4),
    'Total Messaged': Color(0xFF0284C7),
    'New Leads': Color(0xFFD97706),
    'Follow-ups Today': Color(0xFF7C3AED),
    'Overdue Tasks': dangerRed,
    'Customers': successGreen,
    'Total Agreements': Color(0xFFDB2777),
  };

  static const _icons = {
    'Interested Replies': Icons.mark_chat_unread,
    'New Acquisition Contacts': Icons.contacts_outlined,
    'Messaged Today': Icons.chat_bubble_outline,
    'Total Messaged': Icons.mark_chat_read_outlined,
    'New Leads': Icons.campaign_outlined,
    'Follow-ups Today': Icons.event_available_outlined,
    'Overdue Tasks': Icons.warning_amber_outlined,
    'Customers': Icons.people_outline,
    'Total Agreements': Icons.folder_outlined,
    'Active Agreements': Icons.task_alt_outlined,
    'Expiring in 30 Days': Icons.hourglass_bottom,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  _buildHeader(context),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_updateInfo != null) ...[
                          UpdateBanner(info: _updateInfo!, onDismiss: () => setState(() => _updateInfo = null)),
                          const SizedBox(height: 16),
                        ],
                        if ((_counts['Interested Replies'] ?? 0) > 0)
                          InterestedRepliesBanner(
                            count: _counts['Interested Replies'] ?? 0,
                            onTap: () => _openOverviewCard(context, 'Interested Replies'),
                          ),
                        const Text('Quick Actions', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: textDark)),
                        const SizedBox(height: 12),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              QuickActionButton(icon: Icons.person_add_alt_1, label: 'Customer', color: brandBlue, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomersScreen()))),
                              const SizedBox(width: 14),
                              QuickActionButton(icon: Icons.add_call, label: 'Lead', color: warningAmber, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LeadsScreen()))),
                              const SizedBox(width: 14),
                              QuickActionButton(icon: Icons.description, label: 'Agreement', color: const Color(0xFF8B5CF6), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AgreementsScreen()))),
                              const SizedBox(width: 14),
                              QuickActionButton(icon: Icons.task_alt, label: 'Task', color: successGreen, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TasksScreen()))),
                              const SizedBox(width: 14),
                              QuickActionButton(icon: Icons.contact_page, label: 'Acquisition', color: const Color(0xFFDB2777), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AcquisitionScreen()))),
                              const SizedBox(width: 14),
                              QuickActionButton(icon: Icons.calculate_outlined, label: 'Calculator', color: const Color(0xFF0D9488), onTap: () => Navigator.push(context, instantRoute(const FeeCalculatorScreen()))),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Text('Overview', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: textDark)),
                        const SizedBox(height: 10),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 2,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.56,
                          children: _overviewKeys
                              .map((k) => _StatCard(
                                    label: k,
                                    value: '${_counts[k] ?? 0}',
                                    icon: _icons[k] ?? Icons.insights,
                                    color: _overviewColors[k] ?? brandBlue,
                                    pastel: true,
                                    onTap: () => _openOverviewCard(context, k),
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 22),
                        const Text('Agreements Overview', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: textDark)),
                        const SizedBox(height: 10),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 2,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.56,
                          children: [
                            _StatCard(
                              label: 'Active Agreements',
                              value: '${_counts['Active Agreements'] ?? 0}',
                              icon: Icons.task_alt_outlined,
                              color: brandBlue,
                              pastel: true,
                              onTap: () => _openOverviewCard(context, 'Active Agreements'),
                            ),
                            _StatCard(
                              label: 'Expiring in 30 Days',
                              value: '${_counts['Expiring in 30 Days'] ?? 0}',
                              icon: Icons.hourglass_bottom,
                              color: warningAmber,
                              pastel: true,
                              onTap: () => _openOverviewCard(context, 'Expiring in 30 Days'),
                            ),
                            _StatCard(
                              label: 'Payments Received',
                              value: currency.format(_money['Payments Received'] ?? 0),
                              icon: Icons.account_balance_wallet_outlined,
                              color: successGreen,
                              pastel: true,
                              onTap: () => _openOverviewCard(context, 'Payments Received'),
                            ),
                            _StatCard(
                              label: 'Pending Payments',
                              value: currency.format(_money['Pending Payments'] ?? 0),
                              icon: Icons.pending_actions_outlined,
                              color: const Color(0xFF8B5CF6),
                              pastel: true,
                              onTap: () => _openOverviewCard(context, 'Pending Payments'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        const Text('Money', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: textDark)),
                        const SizedBox(height: 10),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 2,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.56,
                          children: [
                            _StatCard(
                              label: 'Total Expenses',
                              value: currency.format(_money['Total Expenses'] ?? 0),
                              icon: Icons.receipt_long_outlined,
                              color: dangerRed,
                              pastel: true,
                              onTap: () => _openOverviewCard(context, 'Total Expenses'),
                            ),
                            _StatCard(
                              label: 'Profit This Month',
                              value: currency.format(_money['Profit This Month'] ?? 0),
                              icon: Icons.trending_up,
                              color: (_money['Profit This Month'] ?? 0) < 0 ? dangerRed : successGreen,
                              pastel: true,
                              onTap: null,
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        const Text('Recent Activity', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: textDark)),
                        const SizedBox(height: 10),
                        _buildRecentActivity(),
                        const SizedBox(height: 22),
                        InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.push(context, instantRoute(const FeeCalculatorScreen())),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: cardBorder),
                              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 3))],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(color: brandBlue.withOpacity(0.12), borderRadius: BorderRadius.circular(11)),
                                  child: const Icon(Icons.calculate_outlined, color: brandBlue, size: 20),
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Fee Calculator', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: textDark)),
                                      Text('Stamp duty, registration aur service fee estimate', style: TextStyle(fontSize: 11.5, color: textMuted)),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right, color: textMuted, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  /// Scenic Pune-fort header: hamburger/title/bell/profile row, time-based
  /// greeting, and today's date + Pune location badge. All three icon taps
  /// open the existing More screen (account/settings/logout already live
  /// there) rather than adding a non-functional button.
  Widget _buildHeader(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'Good Morning' : (hour < 17 ? 'Good Afternoon' : 'Good Evening');
    final dateStr = DateFormat('EEE, d MMM yyyy').format(DateTime.now());
    void openMore() => Navigator.push(context, MaterialPageRoute(builder: (_) => const MoreScreen()));

    Widget pill(IconData icon, String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.28),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 13),
              const SizedBox(width: 5),
              Text(text, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
            ],
          ),
        );

    return SizedBox(
      height: 216,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/images/dashboard_banner.jpg', fit: BoxFit.cover),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [brandBlueDark.withOpacity(0.72), brandBlue.withOpacity(0.42), Colors.black.withOpacity(0.62)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    InkWell(borderRadius: BorderRadius.circular(20), onTap: openMore, child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.menu, color: Colors.white, size: 23))),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.24), borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.home_work_rounded, color: Colors.white, size: 19),
                    ),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Rento', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 19, height: 1.1, letterSpacing: 0.2), maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text('Rent Agreement Service • Pune', style: TextStyle(color: Colors.white70, fontSize: 10.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    InkWell(borderRadius: BorderRadius.circular(20), onTap: openMore, child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.notifications_outlined, color: Colors.white, size: 21))),
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: openMore,
                      child: const CircleAvatar(radius: 14, backgroundColor: Color(0x40FFFFFF), child: Icon(Icons.person, color: Colors.white, size: 16)),
                    ),
                  ],
                ),
                const Spacer(),
                Text('$greeting 👋', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20)),
                const SizedBox(height: 2),
                const Text('Live snapshot of your business, right now.', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
                const SizedBox(height: 10),
                Row(children: [pill(Icons.calendar_today, dateStr), const SizedBox(width: 8), pill(Icons.location_on, 'Pune')]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentActivity() {
    if (_recentActivity.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: cardBorder)),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: textMuted.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
              child: Icon(Icons.history_toggle_off, color: textMuted.withOpacity(0.8), size: 18),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('No recent activity yet.', style: TextStyle(color: textMuted, fontSize: 13, fontWeight: FontWeight.w500))),
          ],
        ),
      );
    }
    IconData iconFor(String entityType) => switch (entityType) {
          'agreement' => Icons.description_outlined,
          'payment' => Icons.payments_outlined,
          'customer' => Icons.person_outline,
          'lead' => Icons.campaign_outlined,
          'task' => Icons.task_alt_outlined,
          'document' => Icons.folder_outlined,
          _ => Icons.circle_notifications_outlined,
        };
    Color colorFor(String entityType) => switch (entityType) {
          'agreement' => const Color(0xFFDB2777),
          'payment' => successGreen,
          'customer' => brandBlue,
          'lead' => warningAmber,
          'task' => const Color(0xFF7C3AED),
          'document' => const Color(0xFF0284C7),
          _ => textMuted,
        };
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cardBorder),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        children: _recentActivity.map((row) {
          final isLast = row == _recentActivity.last;
          final ts = DateTime.tryParse(row['created_at']?.toString() ?? '');
          final entityType = row['entity_type']?.toString() ?? '';
          final tint = colorFor(entityType);
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: isLast ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: cardBorder))),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(color: tint.withOpacity(0.16), borderRadius: BorderRadius.circular(11)),
                  child: Icon(iconFor(entityType), color: tint, size: 19),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(row['description']?.toString() ?? row['action']?.toString() ?? '', style: const TextStyle(fontSize: 13.5, color: textDark, fontWeight: FontWeight.w600), maxLines: 2),
                ),
                if (ts != null) ...[
                  const SizedBox(width: 8),
                  Text(DateFormat('d MMM, h:mm a').format(ts), style: const TextStyle(fontSize: 11, color: textMuted, fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  /// Opens the list screen behind one Dashboard overview/money tile, with
  /// the matching filter already applied, so the number on the card and
  /// what you see after tapping it always match.
  void _openOverviewCard(BuildContext context, String key) {
    Widget? screen;
    switch (key) {
      case 'Interested Replies':
        screen = const AcquisitionScreen(initialStatusFilter: 'Interested');
        break;
      case 'New Acquisition Contacts':
        screen = const AcquisitionScreen(initialStatusFilter: 'Daily Data');
        break;
      case 'Messaged Today':
        screen = const AcquisitionScreen(initialMessagedFilter: 'today');
        break;
      case 'Total Messaged':
        screen = const AcquisitionScreen(initialMessagedFilter: 'all');
        break;
      case 'New Leads':
        screen = const LeadsScreen(initialStatusFilter: 'New');
        break;
      case 'Follow-ups Today':
        screen = const LeadsScreen(initialFollowupToday: true);
        break;
      case 'Overdue Tasks':
        screen = const TasksScreen(initialFilter: 'Overdue');
        break;
      case 'Customers':
        screen = const CustomersScreen();
        break;
      case 'Total Agreements':
        screen = const AgreementsScreen(initialFilter: 'All');
        break;
      case 'Active Agreements':
        screen = const AgreementsScreen(initialFilter: 'Active');
        break;
      case 'Expiring in 30 Days':
        screen = const AgreementsScreen(initialFilter: 'Expiring Soon');
        break;
      case 'Payments Received':
        screen = const PaymentsScreen(initialStatusFilter: 'paid');
        break;
      case 'Pending Payments':
        screen = const PaymentsScreen(initialStatusFilter: 'pending');
        break;
      case 'Total Expenses':
        screen = const ExpensesScreen();
        break;
    }
    if (screen != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen!)).then((_) => _load());
    }
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final bool pastel;
  const _StatCard({required this.label, required this.value, required this.icon, this.color = brandBlue, this.onTap, this.pastel = false});
  @override
  Widget build(BuildContext context) {
    final topTint = pastel ? color.withOpacity(0.16) : Colors.white;
    final bottomTint = pastel ? color.withOpacity(0.04) : Colors.white;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color.alphaBlend(topTint, Colors.white), Color.alphaBlend(bottomTint, Colors.white)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: pastel ? color.withOpacity(0.20) : cardBorder),
            boxShadow: [BoxShadow(color: color.withOpacity(0.12), blurRadius: 10, offset: const Offset(0, 4))],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(color: color.withOpacity(pastel ? 0.24 : 0.1), borderRadius: BorderRadius.circular(8)),
                    child: Icon(icon, color: color, size: 17),
                  ),
                  if (onTap != null) Icon(Icons.chevron_right_rounded, color: textMuted.withOpacity(0.55), size: 15),
                ],
              ),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: textDark, letterSpacing: -0.3), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(label, style: const TextStyle(color: textMuted, fontSize: 11, fontWeight: FontWeight.w600, height: 1.1), maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- CUSTOMERS ----------------

class CustomersScreen extends StatefulWidget {
  /// Opens the list and immediately shows this customer's edit sheet, once
  /// it's loaded — used when a phone number was searched elsewhere (e.g. in
  /// Acquisition Contacts) and found to already be a saved Customer.
  final String? autoOpenMobileDigits;
  const CustomersScreen({super.key, this.autoOpenMobileDigits});
  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String _query = '';
  String _typeFilter = 'All';
  // Guards against a duplicate record being created if the user re-opens
  // the add sheet (e.g. taps the FAB again) while the previous save is
  // still in flight. See business_logic_test.dart's note on this pattern.
  bool _submitting = false;

  /// Set after a phone-like search here comes back empty but that number
  /// exists as an Acquisition Contact — tap to open it, rather than it
  /// looking like the number simply isn't anywhere in the CRM.
  Map<String, dynamic>? _foundElsewhereAcquisition;
  bool _autoOpenHandled = false;

  /// Owner's edited caption for the campaign banner; null = built-in one.
  String? _bannerTemplate;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.autoOpenMobileDigits != null) _autoOpenFor(widget.autoOpenMobileDigits!);
  }

  /// Looks up a customer by mobile_digits directly (independent of whatever
  /// type filter is currently set) and opens its edit sheet once found.
  Future<void> _autoOpenFor(String digits10) async {
    final row = await findCustomerByPhoneDigits(digits10);
    if (row != null && mounted && !_autoOpenHandled) {
      _autoOpenHandled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _customerSheet(existing: row);
      });
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('customers').select().order('created_at', ascending: false).limit(300);
      final bannerTemplate = await getCampaignBannerTemplate(crm);
      if (!mounted) return;
      setState(() {
        _bannerTemplate = bannerTemplate;
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
      await _checkFoundElsewhere();
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  /// If the current search is a full phone number and no local customer
  /// matched it, checks whether it's an Acquisition Contact instead.
  Future<void> _checkFoundElsewhere() async {
    final digits = normalizedPhoneSearchTerm(_query.trim());
    if (_visible.isEmpty && digits.length == 10) {
      final found = await findAcquisitionContactByPhoneDigits(digits);
      if (mounted) setState(() => _foundElsewhereAcquisition = found);
    } else if (mounted) {
      setState(() => _foundElsewhereAcquisition = null);
    }
  }

  List<Map<String, dynamic>> get _visible {
    return _rows.where((c) {
      if (_typeFilter != 'All' && (c['customer_type']?.toString() ?? '') != _typeFilter.toLowerCase()) return false;
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      final mobileQ = normalizedPhoneSearchTerm(_query);
      // mobile_digits (DB-generated, digits-only, last-10) instead of the raw
      // `mobile` column — see the AcquisitionScreen phone_digits note above.
      return (c['full_name'] ?? '').toString().toLowerCase().contains(q) || (c['mobile_digits'] ?? '').toString().contains(mobileQ) || (c['locality'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _customerSheet({Map<String, dynamic>? existing}) async {
    if (_submitting) return;
    final name = TextEditingController(text: existing?['full_name']?.toString() ?? '');
    final mobile = TextEditingController(text: existing?['mobile']?.toString() ?? '');
    final locality = TextEditingController(text: existing?['locality']?.toString() ?? '');
    final address = TextEditingController(text: existing?['address']?.toString() ?? '');
    String type = existing?['customer_type']?.toString() ?? 'tenant';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Customer' : 'Edit Customer', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Full name *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: mobile, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: locality, decoration: const InputDecoration(labelText: 'Locality', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(
                  controller: address,
                  decoration: const InputDecoration(labelText: 'Address', border: OutlineInputBorder()),
                  maxLines: 2,
                  contextMenuBuilder: (context, state) => const SizedBox.shrink(), // 21 Dec 2026: prevent the floating selection toolbar covering a nearby button
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'owner', child: Text('Owner')),
                    DropdownMenuItem(value: 'tenant', child: Text('Tenant')),
                    DropdownMenuItem(value: 'both', child: Text('Both')),
                  ],
                  onChanged: (v) => setSheet(() => type = v ?? 'tenant'),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      // 30 Dec 2026: owner asked that Name and Mobile be compulsory for
                      // every customer, not just validated-if-filled.
                      if (name.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Name is required')));
                        return;
                      }
                      if (mobile.text.trim().isEmpty || mobile.text.trim().length < 10) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Valid 10-digit mobile number is required')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {
        'full_name': name.text.trim(),
        'mobile': mobile.text.trim(),
        'locality': locality.text.trim(),
        'address': address.text.trim(),
        'customer_type': type,
      };
      _submitting = true;
      try {
        if (existing == null) {
          await crm.from('customers').insert(payload);
        } else {
          await crm.from('customers').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      } finally {
        _submitting = false;
      }
    }
  }

  Future<void> _deleteCustomer(Map<String, dynamic> c) async {
    if (!await confirmDelete(context, 'customer')) return;
    try {
      // If this customer was created via "Convert to Lead" from an
      // Acquisition Contact, that contact still points back here
      // (converted_customer_id) — deleting the customer straight away hits
      // a foreign-key violation. Unlink it first (the contact itself stays,
      // it just stops pointing at a customer that's about to be gone).
      await crm.from('acquisition_contacts').update({'converted_customer_id': null}).eq('converted_customer_id', c['id']);
      await crm.from('customers').delete().eq('id', c['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: topBar('Customers'),
      drawer: const AppDrawer(),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _customerSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: Column(
                children: [
                  AppSearchField(hint: 'Search name, mobile or locality', onChanged: (v) {
                    setState(() => _query = v);
                    _checkFoundElsewhere();
                  }),
                  const SizedBox(height: 8),
                  FilterChipsRow(options: const ['All', 'Owner', 'Tenant', 'Both'], selected: _typeFilter, onSelected: (v) => setState(() => _typeFilter = v)),
                  const SizedBox(height: 8),
                  if (_foundElsewhereAcquisition != null)
                    FoundElsewhereBanner(
                      label: 'Ye number already Acquisition Contacts mein hai: ${_foundElsewhereAcquisition!['owner_name'] ?? 'No name'} (${_foundElsewhereAcquisition!['acquisition_status'] ?? ''}) — Dekhein',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => AcquisitionScreen(autoOpenPhoneDigits: _foundElsewhereAcquisition!['phone_digits']?.toString())),
                      ),
                    ),
                  Expanded(
                    child: visible.isEmpty
                        ? const _EmptyState(icon: Icons.people_outline, text: 'No customers match. Tap + to add one.')
                        : ListView.builder(
                            padding: const EdgeInsets.only(top: 4, bottom: 90),
                            itemCount: visible.length,
                            itemBuilder: (context, i) {
                              final c = visible[i];
                              // 30 Dec 2026: owner asked where a customer's "added on" date
                              // is visible -- it was only in the DB, not on screen. Show it
                              // right on the card (created_at = jab ye CRM mein add hua).
                              final addedAt = c['created_at'] == null ? null : DateTime.tryParse(c['created_at'].toString());
                              final addedLine = addedAt == null ? null : 'Added: ${DateFormat('d MMM yyyy').format(addedAt)}';
                              return ListRowCard(
                                leading: InitialAvatar(text: c['full_name']?.toString() ?? '?'),
                                title: c['full_name']?.toString() ?? '',
                                subtitle: [
                                  if ((c['mobile'] ?? '').toString().isNotEmpty) c['mobile'].toString(),
                                  if (addedLine != null) addedLine,
                                  if ((c['locality'] ?? '').toString().isNotEmpty) c['locality'].toString(),
                                ].join(' · '),
                                onTap: () => _customerSheet(existing: c),
                                trailingTop: StatusPill(
                                  (c['customer_type']?.toString() ?? '').isEmpty ? '-' : c['customer_type'].toString()[0].toUpperCase() + c['customer_type'].toString().substring(1),
                                  color: brandBlue,
                                ),
                                trailingBottom: RecordMenu(onEdit: () => _customerSheet(existing: c), onDelete: () => _deleteCustomer(c)),
                                footer: ContactQuickActions(
                                  phone: c['mobile']?.toString(),
                                  whatsappMessage: 'Namaste ji, Doorstep Rent Agreement Service se greetings!\n\nHum Pune mein ghar baithe hi Rent Agreement bana dete hain — fast, 100% legal aur hassle-free.\n\nWebsite: doorsteprentagreement.online\nContact: 93562 21329',
                                  // 30 Dec 2026 New Year campaign — owner asked for a
                                  // JustDial-style banner+caption send (see
                                  // shareImageDirectToWhatsAppContact). Remove or replace
                                  // this once the campaign is over.
                                  campaignBannerCaption: campaignBannerMessage(_bannerTemplate),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ---------------- ACQUISITION CONTACTS ----------------
// Bulk-imported property-owner leads (bought/collected lists, e.g. the
// 3,299-row Rent_ALL.csv import). Separate funnel from Leads: staff work
// through these, mark consent/status, and convert promising ones into a
// real Lead + Customer once there's been a genuine conversation.

// 22 Dec 2026: removed 5 unused statuses (Consent Pending, Eligible for
// WhatsApp, Property Available, Tenant Finalized, Agreement Required) per
// owner request -- none had ever actually been set on any contact (checked
// live in Supabase first), they were just cluttering the "OTHER STATUS"
// picker sheet with options nobody used.
const acquisitionStatuses = [
  'Daily Data', 'New Data', 'Campaign Sent', 'Delivered', 'Replied',
  'Interested', 'Follow-up',
  'Converted', 'Not Interested', 'Invalid Number', 'Do Not Contact',
];

/// 5 Dec 2026 request: every freshly added/imported acquisition contact now
/// starts life as 'Daily Data' instead of 'New Data' — a short-lived bucket
/// so staff can tell today's/this-week's brand-new uploads apart from the
/// older unactioned backlog at a glance. [sweepStaleDailyData] below moves
/// anything still sitting here past this window into 'New Data' on its own.
const dailyDataWindow = Duration(days: 5);

/// Moves any acquisition_contacts row still sitting in 'Daily Data' past
/// [dailyDataWindow] (5 days) into 'New Data' — called from both the
/// Dashboard load and the Acquisition screen load, so the "New Acquisition
/// Contacts" KPI and the Daily Data filter stay accurate whichever screen
/// is opened first. Failure here is non-critical and silent: the row(s)
/// just stay in Daily Data until the next successful sweep.
Future<void> sweepStaleDailyData() async {
  try {
    final cutoff = DateTime.now().subtract(dailyDataWindow).toIso8601String();
    await crm
        .from('acquisition_contacts')
        .update({'acquisition_status': 'New Data'})
        .eq('acquisition_status', 'Daily Data')
        .lt('created_at', cutoff);
  } catch (_) {}
}

// acquisitionOutreachMessage(row) now lives in business_logic.dart (pure,
// unit-tested) — personalizes the first-touch message with this row's own
// property details (society/flat/floor/locality/BHK/price), hiding any
// that aren't on the record. Same call sites, same behavior for rows with
// no property data (falls back to the original generic greeting).

class AcquisitionScreen extends StatefulWidget {
  /// Opens the list already filtered to this acquisition_status (e.g. from
  /// a Dashboard tile). Ignored when [initialMessagedFilter] is set.
  final String? initialStatusFilter;
  /// Opens the list already filtered by contact date instead of status:
  /// 'today' = messaged today, 'all' = ever messaged. Used by the
  /// Dashboard's "Messaged Today" / "Total Messaged" tiles.
  final String? initialMessagedFilter;
  /// Opens the list and immediately shows this contact's detail sheet, once
  /// it's loaded — used when a phone number was searched elsewhere (e.g. in
  /// Customers) and found to actually be an acquisition contact instead.
  final String? autoOpenPhoneDigits;
  const AcquisitionScreen({super.key, this.initialStatusFilter, this.initialMessagedFilter, this.autoOpenPhoneDigits});
  @override
  State<AcquisitionScreen> createState() => _AcquisitionScreenState();
}

class _AcquisitionScreenState extends State<AcquisitionScreen> {
  List<Map<String, dynamic>> _rows = [];
  int _totalCount = 0;
  bool _loading = true;
  String _query = '';
  String _statusFilter = 'Daily Data';
  // Multi-area locality filter (18 Dec 2026 request): empty set = no
  // locality filter applied ("All"). Previously a single-select dropdown
  // (_localityFilter); kept _localities (the full sorted list of distinct
  // localities found in the data, used to populate the picker) unchanged.
  final Set<String> _localityFilters = {};
  List<String> _localities = ['All'];
  Timer? _debounce;
  final TextEditingController _searchCtrl = TextEditingController();
  /// Non-null when the screen was opened from a Dashboard "messaged"
  /// tile: 'today' or 'all'. Overrides _statusFilter until cleared.
  String? _messagedFilter;
  bool _submitting = false;
  // 26 Dec 2026 fix: this was 150, which silently capped "Select All" well
  // below the intended 250-contact batch limit (_maxTemplateBatch below) --
  // Select All can only ever pick from rows already loaded into `_rows`,
  // and the list query below only ever fetched 150 rows at a time. Raised
  // to match _maxTemplateBatch so a full 250-contact batch is actually
  // loaded and selectable in one screen, as the "max 250" label already
  // promised.
  static const _pageLimit = 250;

  // Cloud-API WhatsApp template bulk-send (12/14 Dec 2026 request): lets the
  // owner pick several contacts on this same filtered list (locality +
  // status already narrow it down) and send the approved
  // `flat_rented_check_mr` template to all of them in one tap, via the
  // `whatsapp-send-template` Supabase Edge Function — the same one the web
  // CRM's Acquisition page uses. Replies are tracked automatically by the
  // `whatsapp-webhook` function (updates acquisition_status to Interested/
  // etc. on its own) — nothing further to do here once sent. Only
  // "sendable" contacts (Daily Data / New Data) show a checkbox, matching
  // the web CRM's own SENDABLE_STATUSES rule.
  static const _templateSendableStatuses = ['Daily Data', 'New Data'];
  // Raised 21 Dec 2026 (owner request, after confirming via Supabase that
  // 488 messages sent in the last rolling 24h all succeeded with zero
  // Meta errors — proof the WhatsApp tier has already grown past the old
  // 250/day figure). Mirrors the `whatsapp-send-template` edge function's
  // own MAX_BATCH, which was raised to match in the same change.
  static const _maxTemplateBatch = 250;
  final Set<String> _selectedForTemplate = {};
  bool _sendingTemplate = false;

  // Which Cloud-API template to send when the owner taps "Send Template"
  // below (16 Dec 2026 request): the owner wanted a second, Utility-category
  // template (`rent_agreement_service_info_v4_mr`, submitted to Meta under
  // the Easy Deals WABA, same ₹500 balance) usable here once it's approved,
  // instead of only the original `flat_rented_check_mr`. Selecting exactly
  // one contact in the list above and sending works the same as sending to
  // many — this already covers "send directly to one customer".
  // `rent_agreement_service_info_v4_mr` is still "In review" with Meta as of
  // 16 Dec — sending with it before approval will just fail per-contact with
  // Meta's own error (shown in the Sending result), nothing destructive. No
  // further app change is needed once Meta approves it; the owner can just
  // pick it here and it will start working.
  static const List<Map<String, dynamic>> _templateOptions = [
    {'id': 'flat_rented_check_mr', 'label': 'Flat Rented? (Marketing · live)', 'pending': false},
    {
      'id': 'rent_agreement_service_info_v4_mr',
      'label': 'Rent Agreement Reminder (Utility · pending Meta approval)',
      'pending': true,
    },
  ];
  String _selectedTemplateId = 'flat_rented_check_mr';

  void _toggleSelectedForTemplate(String id) {
    setState(() {
      if (_selectedForTemplate.contains(id)) {
        _selectedForTemplate.remove(id);
      } else {
        _selectedForTemplate.add(id);
      }
    });
  }

  // 18 Dec 2026 request: one tap to select every sendable (Daily Data / New
  // Data, not opted-out) contact currently loaded in _rows, instead of
  // ticking each checkbox by hand — capped at _maxTemplateBatch (250 as of
  // 21 Dec 2026) same as a manual selection would be. Only touches contacts already visible
  // on screen (the current filter/page), never contacts outside it.
  List<String> get _visibleSendableIds => _rows
      .where((row) =>
          row['id'] != null &&
          _templateSendableStatuses.contains(row['acquisition_status']?.toString()) &&
          row['opted_out'] != true)
      .map((row) => row['id'].toString())
      .toList();

  void _selectAllVisibleSendable() {
    setState(() {
      for (final id in _visibleSendableIds) {
        if (_selectedForTemplate.length >= _maxTemplateBatch) break;
        _selectedForTemplate.add(id);
      }
    });
  }

  Future<void> _sendTemplateToSelected() async {
    if (_selectedForTemplate.isEmpty || _sendingTemplate) return;
    final ids = _selectedForTemplate.toList();
    if (ids.length > _maxTemplateBatch) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Ek baar mein $_maxTemplateBatch se zyada contacts na bhejein — chhote batch mein bhejein.'),
      ));
      return;
    }
    setState(() => _sendingTemplate = true);
    try {
      final res = await supabase.functions.invoke(
        'whatsapp-send-template',
        body: {'contact_ids': ids, 'template': _selectedTemplateId},
      );
      final data = res.data;
      final sent = (data is Map && data['sent'] is num) ? data['sent'] as num : 0;
      final failed = (data is Map && data['failed'] is num) ? data['failed'] as num : 0;
      final skipped = (data is Map && data['skipped'] is num) ? data['skipped'] as num : 0;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Template bhej diya: $sent sent, $failed failed, $skipped skipped.'),
        ));
        setState(() => _selectedForTemplate.clear());
        _load();
      }
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _sendingTemplate = false);
    }
  }

  /// Which of the 3 first-touch templates (Marathi/Hindi/English) the
  /// owner currently has selected (11 Dec 2026 request) — shown as a
  /// toggle at the top of this screen, persisted in `rent_crm.settings`
  /// so it's the same for whoever opens the app next, and used by every
  /// WhatsApp button on this screen and its daily-queue flow.
  OutreachLanguage _outreachLang = OutreachLanguage.marathi;

  /// The owner's own edited wording for each language (keyed by language
  /// code), if they've customized it in WhatsApp Settings — see
  /// getAcquisitionTemplates in whatsapp_helper.dart. A language not in
  /// this map just uses the built-in default wording.
  Map<String, String> _templates = {};

  /// Set after a phone-like search here comes back empty but that number
  /// exists as a Customer — tap to open it, rather than it being a dead end.
  Map<String, dynamic>? _foundElsewhereCustomer;
  bool _autoOpenHandled = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialStatusFilter != null) _statusFilter = widget.initialStatusFilter!;
    _messagedFilter = widget.initialMessagedFilter;
    _load();
    _loadLocalities();
    _loadOutreachLanguage();
    if (widget.autoOpenPhoneDigits != null) _autoOpenFor(widget.autoOpenPhoneDigits!);
  }

  /// Looks up a contact by phone_digits directly (independent of whatever
  /// status/locality filter is currently set) and opens its detail sheet
  /// once found — used by [autoOpenPhoneDigits].
  Future<void> _autoOpenFor(String digits10) async {
    final row = await findAcquisitionContactByPhoneDigits(digits10);
    if (row != null && mounted && !_autoOpenHandled) {
      _autoOpenHandled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openDetail(row);
      });
    }
  }

  Future<void> _loadOutreachLanguage() async {
    final code = await getOutreachLanguageCode(crm);
    final templates = await getAcquisitionTemplates(crm);
    if (mounted) setState(() {
      _outreachLang = OutreachLanguage.fromCode(code);
      _templates = templates;
    });
  }

  Future<void> _setOutreachLang(OutreachLanguage lang) async {
    setState(() => _outreachLang = lang); // reflect the tap immediately
    try {
      await setOutreachLanguageCode(crm, lang.code);
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  /// The 3-way Marathi/Hindi/English toggle shown at the top of this
  /// screen and the daily-queue sheet — same widget, same state, so
  /// switching it anywhere switches every WhatsApp button on this screen.
  Widget _outreachLangToggle({double horizontalPadding = 16}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 0, horizontalPadding, 8),
      child: Row(
        children: [
          const Text('Message:', style: TextStyle(fontSize: 12.5, color: textMuted, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: OutreachLanguage.values.map((l) {
                final selected = l == _outreachLang;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(l.label, style: const TextStyle(fontSize: 12)),
                    selected: selected,
                    onSelected: (_) => _setOutreachLang(l),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadLocalities() async {
    try {
      final data = await crm.from('acquisition_contacts').select('locality');
      final set = <String>{};
      for (final r in List<Map<String, dynamic>>.from(data)) {
        final l = r['locality']?.toString().trim() ?? '';
        if (l.isNotEmpty) set.add(l);
      }
      final sorted = set.toList()..sort();
      if (mounted) setState(() => _localities = ['All', ...sorted]);
    } catch (_) {
      // Non-critical — filter just won't populate if this fails.
    }
  }

  /// Multi-select area/locality picker (18 Dec 2026 request) — a searchable
  /// checkbox list so the owner can target several areas in one filtered
  /// batch (e.g. Hinjawadi + Wakad + Baner together) instead of one at a
  /// time. Edits a working copy and only applies + reloads on "Apply", so
  /// backing out of the dialog (tap outside / back button) doesn't change
  /// anything.
  Future<void> _openLocalityPicker() async {
    final working = Set<String>.from(_localityFilters);
    String search = '';
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialogState) {
        final options = _localities.where((l) => l != 'All' && (search.isEmpty || l.toLowerCase().contains(search.toLowerCase()))).toList();
        return AlertDialog(
          title: const Text('Select areas'),
          content: SizedBox(
            width: double.maxFinite,
            height: 420,
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(hintText: 'Search area', prefixIcon: Icon(Icons.search), isDense: true),
                  onChanged: (v) => setDialogState(() => search = v),
                ),
                const SizedBox(height: 8),
                if (working.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setDialogState(() => working.clear()),
                      child: Text('Clear all (${working.length} selected)'),
                    ),
                  ),
                Expanded(
                  child: ListView.builder(
                    itemCount: options.length,
                    itemBuilder: (ctx, i) {
                      final l = options[i];
                      final checked = working.contains(l);
                      return CheckboxListTile(
                        dense: true,
                        title: Text(l),
                        value: checked,
                        onChanged: (v) => setDialogState(() {
                          if (v == true) {
                            working.add(l);
                          } else {
                            working.remove(l);
                          }
                        }),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, working),
              child: Text(working.isEmpty ? 'Apply (All areas)' : 'Apply (${working.length})'),
            ),
          ],
        );
      }),
    );
    if (result != null) {
      setState(() {
        _localityFilters
          ..clear()
          ..addAll(result);
      });
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      setState(() => _query = v);
      _load();
    });
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await sweepStaleDailyData();
      final todayStr = DateTime.now().toIso8601String().substring(0, 10);
      var builder = crm.from('acquisition_contacts').select();
      var countFilter = crm.from('acquisition_contacts').select('id');
      if (_messagedFilter != null) {
        // Opened from the Dashboard's "Messaged Today" / "Total Messaged"
        // tile — filter by contact date instead of status, across every
        // status a messaged lead could be in.
        if (_messagedFilter == 'today') {
          builder = builder.gte('last_contact_at', todayStr);
          countFilter = countFilter.gte('last_contact_at', todayStr);
        } else {
          builder = builder.not('last_contact_at', 'is', null);
          countFilter = countFilter.not('last_contact_at', 'is', null);
        }
      } else if (_statusFilter != 'All') {
        builder = builder.eq('acquisition_status', _statusFilter);
        countFilter = countFilter.eq('acquisition_status', _statusFilter);
      }
      if (_localityFilters.isNotEmpty) {
        final list = _localityFilters.toList();
        builder = builder.inFilter('locality', list);
        countFilter = countFilter.inFilter('locality', list);
      }
      final q = _query.trim();
      if (q.isNotEmpty) {
        final like = '%$q%';
        // Phone numbers are stored as plain digits with no country code
        // (e.g. "7972833302"), but a number pasted or typed from Contacts/
        // WhatsApp usually comes as "+91 79728 33302" — spaces and the
        // country code included. A raw ilike on the typed text would never
        // match, so search phone using a digits-only, country-code-stripped
        // version of the query instead; every other field still searches
        // on the raw text as typed.
        final phoneLike = '%${normalizedPhoneSearchTerm(q)}%';
        // Match on phone_digits (a DB-generated, digits-only, last-10 column)
        // instead of the raw `phone` text — phone is saved exactly as typed/
        // pasted ("+91 86000 01369", with spaces and the country code), so a
        // substring match against the raw column misses a normalized search
        // term whenever the stored number isn't a plain 10-digit string.
        builder = builder.or('owner_name.ilike.$like,phone_digits.ilike.$phoneLike,locality.ilike.$like,property_description.ilike.$like,society_name.ilike.$like,road.ilike.$like,pincode.ilike.$like');
      }
      final countBuilder = countFilter.count(CountOption.exact);
      final data = await builder.order('created_at', ascending: false).limit(_pageLimit);
      final countRes = q.isEmpty ? await countBuilder : null;
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        if (countRes != null) _totalCount = countRes.count;
        _loading = false;
        _foundElsewhereCustomer = null; // cleared on every reload; re-checked below if it still applies
      });
      // A full phone number that matched nothing here might still be a
      // saved Customer (e.g. already converted, or added straight as a
      // customer rather than through acquisition import) — check so the
      // search isn't a dead end just because it's on the other list.
      final digits = normalizedPhoneSearchTerm(q);
      if (_rows.isEmpty && digits.length == 10) {
        final found = await findCustomerByPhoneDigits(digits);
        if (mounted && _query.trim() == q) {
          setState(() => _foundElsewhereCustomer = found);
        }
      }
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _changeStatus(Map<String, dynamic> row) async {
    // Most replies to a bulk WhatsApp blast are a plain yes/no, so those two
    // outcomes get big one-tap buttons up top — the full 15-status list
    // stays below for the less common, more specific cases.
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Align(alignment: Alignment.centerLeft, child: Text('Got a WhatsApp reply?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: textDark))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: successGreen),
                      onPressed: () => Navigator.pop(ctx, 'Interested'),
                      icon: const Icon(Icons.thumb_up_alt_outlined, size: 18),
                      label: const Text('Yes, Interested'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: dangerRed),
                      onPressed: () => Navigator.pop(ctx, 'Not Interested'),
                      icon: const Icon(Icons.thumb_down_alt_outlined, size: 18),
                      label: const Text('No, Not Interested'),
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Align(alignment: Alignment.centerLeft, child: Text('OTHER STATUS', style: TextStyle(color: textMuted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.5))),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: acquisitionStatuses
                    .map((s) => ListTile(dense: true, title: Text(s), trailing: row['acquisition_status'] == s ? const Icon(Icons.check, color: brandBlue) : null, onTap: () => Navigator.pop(ctx, s)))
                    .toList(),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chosen != null && chosen != row['acquisition_status']) {
      try {
        await crm.from('acquisition_contacts').update({'acquisition_status': chosen}).eq('id', row['id']);
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  /// Finds a customer by this contact's phone (creating one if needed),
  /// inserts a new owner Lead pointing at them, marks this acquisition
  /// contact as Converted, and links it to the customer — same
  /// find-or-create-by-mobile pattern used by Properties/Leads elsewhere.
  Future<void> _convertToLead(Map<String, dynamic> row) async {
    final phone = row['phone']?.toString().trim() ?? '';
    if (phone.isEmpty) {
      _showError(context, 'No phone number on this record — cannot convert.');
      return;
    }
    try {
      // Match on the normalized digits, not the raw `phone` text — the raw
      // value here can be "+91 86000 01369" while an existing customer's
      // mobile is "8600001369" (or vice versa). An exact-string `.eq` on the
      // raw column would miss that match and silently create a duplicate
      // customer for someone already on file.
      final existing = await crm.from('customers').select('id').eq('mobile_digits', normalizedPhoneSearchTerm(phone)).maybeSingle();
      String customerId;
      if (existing != null) {
        customerId = existing['id'].toString();
      } else {
        final created = await crm
            .from('customers')
            .insert({
              'full_name': (row['owner_name']?.toString().trim().isEmpty ?? true) ? 'Owner ($phone)' : row['owner_name'],
              'mobile': phone,
              'locality': row['locality'],
              'customer_type': 'owner',
            })
            .select('id')
            .single();
        customerId = created['id'].toString();
      }
      await crm.from('leads').insert({
        'lead_type': 'owner',
        'source': 'Acquisition Import',
        'customer_id': customerId,
        'status': 'New',
        'remarks': [row['property_description'], row['locality'], row['bhk'], row['price_text']].where((e) => (e?.toString() ?? '').isNotEmpty).join(' · '),
      });
      leadsRevision.value++;
      await crm.from('acquisition_contacts').update({'acquisition_status': 'Converted', 'converted_customer_id': customerId}).eq('id', row['id']);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Converted — customer + lead created.')));
      }
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  void _openDetail(Map<String, dynamic> row) {
    final notesCtrl = TextEditingController(text: row['contact_notes']?.toString() ?? '');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: SingleChildScrollView(
          child: StatefulBuilder(builder: (ctx, setModalState) {
            return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row['owner_name']?.toString().trim().isNotEmpty == true
                    ? row['owner_name'].toString()
                    : (row['property_description']?.toString().trim().isNotEmpty == true
                        ? row['property_description'].toString()
                        : 'No name on record'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(row['phone']?.toString() ?? '', style: const TextStyle(color: textMuted)),
              const SizedBox(height: 12),
              if ((row['property_type']?.toString() ?? '').isNotEmpty) _detailLine('Property type', row['property_type'].toString()),
              if ((row['society_name']?.toString() ?? '').isNotEmpty) _detailLine('Society', row['society_name'].toString()),
              if ((row['flat_no']?.toString() ?? '').isNotEmpty || (row['floor']?.toString() ?? '').isNotEmpty)
                _detailLine('Flat / floor', [row['flat_no'], row['floor']].where((e) => (e?.toString() ?? '').isNotEmpty).join(' / ')),
              if ((row['road']?.toString() ?? '').isNotEmpty) _detailLine('Road', row['road'].toString()),
              if ((row['property_description']?.toString() ?? '').isNotEmpty) _detailLine('Property', row['property_description'].toString()),
              if ((row['locality']?.toString() ?? '').isNotEmpty) _detailLine('Locality', row['locality'].toString()),
              if ((row['pincode']?.toString() ?? '').isNotEmpty) _detailLine('Pincode', row['pincode'].toString()),
              if ((row['sqft']?.toString() ?? '').isNotEmpty) _detailLine('Square feet', row['sqft'].toString()),
              if ((row['bhk']?.toString() ?? '').isNotEmpty) _detailLine('BHK', row['bhk'].toString()),
              if ((row['price_text']?.toString() ?? '').isNotEmpty) _detailLine('Price', row['price_text'].toString()),
              if ((row['remarks']?.toString() ?? '').isNotEmpty) _detailLine('Remarks', row['remarks'].toString()),
              if ((row['last_contact_at']?.toString() ?? '').isNotEmpty)
                _detailLine('Last contacted', row['last_contact_at'].toString().split('T').first),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.call, size: 18),
                      label: const Text('Call'),
                      onPressed: (row['phone']?.toString() ?? '').isEmpty
                          ? null
                          : () => launchUrl(Uri.parse('tel:${row['phone']}')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  WhatsAppActionButton(
                    phone: row['phone']?.toString(),
                    message: acquisitionOutreachMessage(row, _outreachLang, _templates[_outreachLang.code]),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: Text('Status: ${row['acquisition_status'] ?? 'New Data'}'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _changeStatus(row);
                  },
                ),
              ),
              const SizedBox(height: 10),
              if (row['acquisition_status'] != 'Converted')
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    icon: const Icon(Icons.person_add_alt_1, size: 18),
                    label: const Text('Convert to Lead'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _convertToLead(row);
                    },
                  ),
                ),
              const SizedBox(height: 16),
              const Text('WhatsApp Conversation Notes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              TextField(
                controller: notesCtrl,
                maxLines: 4,
                // 21 Dec 2026 fix: with existing long notes (e.g. webhook-logged
                // wamid strings) the cursor often lands near the field's bottom
                // edge, and Android's floating "Paste / Select all" selection
                // toolbar then renders directly on top of the Save Notes button
                // just below — intercepting the tap so Save never fires. Hiding
                // that toolbar (selection by drag/long-press still works; only
                // the floating bubble menu is removed) stops it from ever
                // covering the button.
                contextMenuBuilder: (context, state) => const SizedBox.shrink(),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'e.g. "Interested, 15 din mein batayenge" ya "Not interested, already done elsewhere"',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Save Notes'),
                  onPressed: () async {
                    try {
                      await crm.from('acquisition_contacts').update({
                        'contact_notes': notesCtrl.text.trim(),
                        'last_contact_at': DateTime.now().toIso8601String(),
                      }).eq('id', row['id']);
                      row['contact_notes'] = notesCtrl.text.trim();
                      row['last_contact_at'] = DateTime.now().toIso8601String();
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Notes saved.')));
                      }
                    } catch (e) {
                      if (ctx.mounted) _showError(ctx, e);
                    }
                  },
                ),
              ),
              const SizedBox(height: 16),
            ],
          );
          }),
        ),
      ),
    );
  }

  Widget _detailLine(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: RichText(text: TextSpan(style: const TextStyle(color: textDark, fontSize: 13.5), children: [
          TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: value),
        ])),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Acquisition Contacts', actions: [
        IconButton(
          icon: const Icon(Icons.rocket_launch_outlined, color: Colors.white),
          tooltip: "Start today's outreach queue",
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OutreachQueueScreen())).then((_) => _load()),
        ),
        IconButton(
          icon: const Icon(Icons.file_upload_outlined, color: Colors.white),
          tooltip: 'Import leads from CSV',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AcquisitionImportScreen())).then((_) => _load()),
        ),
      ]),
      body: _loading && _rows.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: Column(
                children: [
                  AppSearchField(hint: 'Search name, phone, locality or property', controller: _searchCtrl, onChanged: _onSearchChanged),
                  _outreachLangToggle(),
                  if (_loading) const LinearProgressIndicator(minHeight: 2),
                  if (_messagedFilter != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: brandBlue.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
                        child: Row(
                          children: [
                            const Icon(Icons.filter_alt, size: 16, color: brandBlue),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _messagedFilter == 'today' ? 'Showing: Messaged Today' : 'Showing: Total Messaged (all time)',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: brandBlue),
                              ),
                            ),
                            GestureDetector(
                              onTap: () {
                                setState(() => _messagedFilter = null);
                                _load();
                              },
                              child: const Text('Clear', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: brandBlue)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: InkWell(
                      onTap: _openLocalityPicker,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Area / Locality',
                          isDense: true,
                          border: const OutlineInputBorder(),
                          suffixIcon: _localityFilters.isEmpty
                              ? const Icon(Icons.arrow_drop_down)
                              : IconButton(
                                  icon: const Icon(Icons.close, size: 18),
                                  tooltip: 'Clear area filter',
                                  onPressed: () {
                                    setState(() => _localityFilters.clear());
                                    _load();
                                  },
                                ),
                        ),
                        child: Text(
                          _localityFilters.isEmpty
                              ? 'All'
                              : (_localityFilters.length == 1
                                  ? _localityFilters.first
                                  : '${_localityFilters.length} areas selected'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  if (_localityFilters.length > 1)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _localityFilters.map((l) => Chip(
                          label: Text(l, style: const TextStyle(fontSize: 12)),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          onDeleted: () {
                            setState(() => _localityFilters.remove(l));
                            _load();
                          },
                        )).toList(),
                      ),
                    ),
                  const SizedBox(height: 8),
                  FilterChipsRow(options: const ['All', ...acquisitionStatuses], selected: _messagedFilter != null ? '' : _statusFilter, onSelected: (v) {
                    setState(() {
                      _statusFilter = v;
                      _messagedFilter = null;
                    });
                    _load();
                  }),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _query.isEmpty
                                ? 'Showing ${_rows.length} of $_totalCount contacts${_rows.length < _totalCount ? ' — search to narrow down' : ''}'
                                : 'Showing ${_rows.length} search result${_rows.length == 1 ? '' : 's'}',
                            style: const TextStyle(color: textMuted, fontSize: 12),
                          ),
                        ),
                        if (_visibleSendableIds.any((id) => !_selectedForTemplate.contains(id)))
                          TextButton(
                            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                            onPressed: _selectAllVisibleSendable,
                            child: Text(
                              _selectedForTemplate.isEmpty
                                  ? 'Select all (max $_maxTemplateBatch)'
                                  : 'Select more (max $_maxTemplateBatch)',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_foundElsewhereCustomer != null)
                    FoundElsewhereBanner(
                      label: 'Ye number already Customers mein hai: ${_foundElsewhereCustomer!['full_name'] ?? 'No name'} (${_foundElsewhereCustomer!['customer_type'] ?? ''}) — Dekhein',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => CustomersScreen(autoOpenMobileDigits: _foundElsewhereCustomer!['mobile_digits']?.toString())),
                      ),
                    ),
                  if (_selectedForTemplate.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(color: brandBlue.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<String>(
                              value: _selectedTemplateId,
                              isDense: true,
                              decoration: const InputDecoration(
                                labelText: 'Template',
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                border: OutlineInputBorder(),
                                filled: true,
                                fillColor: Colors.white,
                              ),
                              items: _templateOptions
                                  .map((t) => DropdownMenuItem<String>(
                                        value: t['id'] as String,
                                        child: Text(
                                          t['label'] as String,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: (t['pending'] as bool) ? textMuted : null,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() => _selectedTemplateId = v);
                              },
                            ),
                            if (_templateOptions.firstWhere((t) => t['id'] == _selectedTemplateId)['pending'] == true)
                              const Padding(
                                padding: EdgeInsets.only(top: 4, left: 2),
                                child: Text(
                                  'Ye template abhi Meta ke paas review mein hai — approve hone tak send fail ho sakta hai.',
                                  style: TextStyle(fontSize: 11, color: textMuted),
                                ),
                              ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${_selectedForTemplate.length} selected',
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: brandBlue),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _sendingTemplate ? null : () => setState(() => _selectedForTemplate.clear()),
                                  child: const Text('Clear'),
                                ),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(backgroundColor: brandBlue),
                                  onPressed: _sendingTemplate ? null : _sendTemplateToSelected,
                                  icon: _sendingTemplate
                                      ? const SizedBox(height: 14, width: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                      : const Icon(Icons.send_rounded, size: 16),
                                  label: Text(_sendingTemplate ? 'Sending...' : 'Send Template'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: _rows.isEmpty
                        ? const _EmptyState(icon: Icons.contacts_outlined, text: 'No contacts match this filter/search.')
                        : ListView.builder(
                            padding: const EdgeInsets.only(top: 4, bottom: 24),
                            itemCount: _rows.length,
                            itemBuilder: (context, i) {
                              final row = _rows[i];
                              final name = row['owner_name']?.toString().trim();
                              final propertyDesc = row['property_description']?.toString().trim();
                              // Many bulk-uploaded rows (broker/portal exports) never carry an owner
                              // name at all -- only a phone number and property details. Falling back
                              // to the property/society name (instead of a bare "No name") keeps the
                              // list usable and avoids it reading like a broken/error state.
                              final displayName = (name?.isNotEmpty ?? false)
                                  ? name!
                                  : (propertyDesc?.isNotEmpty ?? false)
                                      ? propertyDesc!
                                      : (row['phone']?.toString() ?? 'Contact');
                              final isCommercial = row['property_type']?.toString() == 'Commercial';
                              final sqftText = (row['sqft']?.toString() ?? '').isNotEmpty ? '${row['sqft']} sqft' : null;
                              final rowId = row['id']?.toString();
                              final isTemplateSendable = rowId != null &&
                                  _templateSendableStatuses.contains(row['acquisition_status']?.toString()) &&
                                  row['opted_out'] != true;
                              return ListRowCard(
                                leading: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (isTemplateSendable)
                                      Checkbox(
                                        visualDensity: VisualDensity.compact,
                                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        value: _selectedForTemplate.contains(rowId),
                                        onChanged: (_) => _toggleSelectedForTemplate(rowId),
                                      ),
                                    InitialAvatar(text: displayName),
                                  ],
                                ),
                                title: displayName,
                                subtitle: [
                                  if (isCommercial) 'Commercial',
                                  row['locality'],
                                  sqftText ?? row['bhk'],
                                  row['price_text'],
                                ].where((e) => (e?.toString() ?? '').isNotEmpty).join(' · '),
                                onTap: () => _openDetail(row),
                                trailingTop: GestureDetector(onTap: () => _changeStatus(row), child: StatusPill(row['acquisition_status']?.toString() ?? 'New Data')),
                                trailingBottom: Row(mainAxisSize: MainAxisSize.min, children: [
                                  WhatsAppActionButton(
                                    phone: row['phone']?.toString(),
                                    message: acquisitionOutreachMessage(row, _outreachLang, _templates[_outreachLang.code]),
                                    onOpened: () async {
                                      final nowIso = DateTime.now().toIso8601String();
                                      // 22 Dec 2026 fix: a contact who already replied (Interested /
                                      // Not Interested / Follow-up / Converted) was silently getting
                                      // flipped back to "Campaign Sent" whenever the owner tapped this
                                      // WhatsApp icon to follow up with them manually -- wiping out the
                                      // very reply the owner was trying to act on, with no trace in
                                      // contact_notes. Only auto-advance the status for a contact who
                                      // hasn't responded yet; for anyone who already has, just stamp
                                      // last_contact_at so "last touched" stays accurate without
                                      // touching their real status.
                                      const alreadyRespondedStatuses = ['Interested', 'Not Interested', 'Follow-up', 'Converted'];
                                      final currentStatus = row['acquisition_status']?.toString();
                                      final shouldAdvanceStatus = !alreadyRespondedStatuses.contains(currentStatus);
                                      try {
                                        final update = <String, dynamic>{'last_contact_at': nowIso};
                                        if (shouldAdvanceStatus) update['acquisition_status'] = 'Campaign Sent';
                                        await crm.from('acquisition_contacts').update(update).eq('id', row['id']);
                                        if (mounted) {
                                          setState(() {
                                            if (shouldAdvanceStatus) row['acquisition_status'] = 'Campaign Sent';
                                            row['last_contact_at'] = nowIso;
                                            // If we're viewing a specific status tab (e.g. "New Data") that this
                                            // lead no longer belongs to, drop it from the visible list now --
                                            // otherwise it sits there with an updated pill but never "moves".
                                            if (shouldAdvanceStatus && _statusFilter != 'All' && _statusFilter != 'Campaign Sent') {
                                              _rows.removeWhere((r) => r['id'] == row['id']);
                                              if (_totalCount > 0) _totalCount--;
                                            }
                                          });
                                        }
                                      } catch (_) {
                                        // Non-fatal: WhatsApp already opened either way; status just won't
                                        // auto-update this once if the network call fails.
                                      }
                                    },
                                  ),
                                ]),
                                // Call/SMS only here — WhatsApp already has its own
                                // button above (trailingBottom), which also stamps
                                // Campaign Sent/last_contact_at; a second WhatsApp
                                // button here wouldn't do that and would be confusing.
                                footer: Row(children: [
                                  Expanded(
                                    child: _QuickActionButton(
                                      icon: Icons.call_outlined,
                                      label: 'Call',
                                      color: brandBlue,
                                      onPressed: (row['phone']?.toString().trim().isNotEmpty ?? false) ? () => launchUrl(Uri.parse('tel:${row['phone'].toString().trim()}')) : null,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _QuickActionButton(
                                      icon: Icons.sms_outlined,
                                      label: 'SMS',
                                      color: textMuted,
                                      onPressed: (row['phone']?.toString().trim().isNotEmpty ?? false)
                                          ? () {
                                              final smsText = acquisitionOutreachMessage(row, _outreachLang, _templates[_outreachLang.code]);
                                              final body = smsText.isEmpty ? '' : '?body=${Uri.encodeComponent(smsText)}';
                                              launchUrl(Uri.parse('sms:${row['phone'].toString().trim()}$body'));
                                            }
                                          : null,
                                    ),
                                  ),
                                ]),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: brandBlue,
        tooltip: 'Add a single contact manually',
        onPressed: () => _contactSheet(),
        child: const Icon(Icons.person_add_alt_1, color: Colors.white),
      ),
    );
  }

  /// Adds one acquisition contact by hand — for the odd number that comes
  /// in by phone call, referral or a board/society visit rather than in a
  /// bulk CSV import. Goes in with the same "New Data" starting status as
  /// an imported row, so it flows through the normal WhatsApp/status funnel.
  Future<void> _contactSheet() async {
    if (_submitting) return;
    final name = TextEditingController();
    final phone = TextEditingController();
    final society = TextEditingController();
    final flatNo = TextEditingController();
    final floor = TextEditingController();
    final road = TextEditingController();
    final locality = TextEditingController();
    final pincode = TextEditingController();
    final sqft = TextEditingController();
    final bhk = TextEditingController();
    final price = TextEditingController();
    final remarks = TextEditingController();
    String propertyType = 'Residential';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: SingleChildScrollView(
          child: StatefulBuilder(builder: (ctx, setModalState) {
            return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Add Contact Manually', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('For a one-off number — a call, referral or society visit.', style: TextStyle(color: textMuted, fontSize: 12.5)),
              const SizedBox(height: 12),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Owner / contact name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone number *', border: OutlineInputBorder())),
              const SizedBox(height: 14),
              // Residential vs Commercial — most leads are residential, but the
              // owner does occasionally get commercial property enquiries too.
              const Text('Property type', style: TextStyle(fontSize: 12.5, color: textMuted)),
              const SizedBox(height: 6),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('Residential'),
                    selected: propertyType == 'Residential',
                    onSelected: (_) => setModalState(() => propertyType = 'Residential'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Commercial'),
                    selected: propertyType == 'Commercial',
                    onSelected: (_) => setModalState(() => propertyType = 'Commercial'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Property address', style: TextStyle(fontSize: 12.5, color: textMuted)),
              const SizedBox(height: 6),
              TextField(controller: society, decoration: const InputDecoration(labelText: 'Society / building name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(controller: flatNo, decoration: const InputDecoration(labelText: 'Flat no.', border: OutlineInputBorder()))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: floor, decoration: const InputDecoration(labelText: 'Floor', border: OutlineInputBorder()))),
                ],
              ),
              const SizedBox(height: 10),
              TextField(controller: road, decoration: const InputDecoration(labelText: 'Road', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: locality, decoration: const InputDecoration(labelText: 'Locality / area', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: pincode, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pincode', border: OutlineInputBorder())),
              const SizedBox(height: 14),
              const Text('Property details', style: TextStyle(fontSize: 12.5, color: textMuted)),
              const SizedBox(height: 6),
              // Square feet matters more for this business (deposit/rent/tenure
              // depend on it) than BHK, so it comes first and BHK is marked
              // optional, per the owner's own description of the business.
              Row(
                children: [
                  Expanded(child: TextField(controller: sqft, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Square feet', border: OutlineInputBorder()))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: bhk, decoration: const InputDecoration(labelText: 'BHK (optional)', border: OutlineInputBorder()))),
                ],
              ),
              const SizedBox(height: 10),
              TextField(controller: price, decoration: const InputDecoration(labelText: 'Rent / price', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(
                controller: remarks,
                decoration: const InputDecoration(labelText: 'Remarks (deposit, tenure, etc.)', border: OutlineInputBorder()),
                maxLines: 2,
                contextMenuBuilder: (context, state) => const SizedBox.shrink(), // 21 Dec 2026: prevent the floating selection toolbar covering the Save button below
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: brandBlue),
                  onPressed: () {
                    if (phone.text.trim().length < 10) {
                      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a valid phone number')));
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Save'),
                ),
              ),
              const SizedBox(height: 16),
            ],
            );
          }),
        ),
      ),
    );
    if (ok == true) {
      _submitting = true;
      try {
        await crm.from('acquisition_contacts').insert({
          'owner_name': name.text.trim().isEmpty ? null : name.text.trim(),
          'phone': phone.text.trim(),
          'property_type': propertyType,
          'society_name': society.text.trim().isEmpty ? null : society.text.trim(),
          'flat_no': flatNo.text.trim().isEmpty ? null : flatNo.text.trim(),
          'floor': floor.text.trim().isEmpty ? null : floor.text.trim(),
          'road': road.text.trim().isEmpty ? null : road.text.trim(),
          'locality': locality.text.trim().isEmpty ? null : locality.text.trim(),
          'pincode': pincode.text.trim().isEmpty ? null : pincode.text.trim(),
          'sqft': sqft.text.trim().isEmpty ? null : sqft.text.trim(),
          'bhk': bhk.text.trim().isEmpty ? null : bhk.text.trim(),
          'price_text': price.text.trim().isEmpty ? null : price.text.trim(),
          'remarks': remarks.text.trim().isEmpty ? null : remarks.text.trim(),
          'import_batch': 'manual-entry',
          'import_source': 'Manual (app)',
          'acquisition_status': 'Daily Data',
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contact added')));
        }
        _load();
      } catch (e) {
        // 18 Dec 2026: acquisition_contacts.phone_digits now has a DB-level
        // unique constraint (owner found 40 numbers duplicated 3x each,
        // risking repeat WhatsApp sends to the same person). A manual add
        // of a number already in the system hits that constraint — show a
        // clear message instead of the raw Postgres error.
        if (mounted) {
          final msg = e.toString();
          if (msg.contains('acquisition_contacts_phone_digits_unique') || msg.contains('duplicate key')) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ye number already CRM mein hai — dobara add nahi hua.')));
          } else {
            _showError(context, e);
          }
        }
      } finally {
        _submitting = false;
      }
    }
  }
}

/// Guided daily outreach for acquisition_contacts: oldest untouched "New
/// Data" / "Follow-up" leads first, a sensible daily cap so one WhatsApp
/// number doesn't send so many near-identical messages in a day that
/// WhatsApp flags it, and one tap per contact (WhatsApp -> auto-marks
/// Campaign Sent, or Skip / Not Interested / Invalid Number).
class OutreachQueueScreen extends StatefulWidget {
  const OutreachQueueScreen({super.key});
  @override
  State<OutreachQueueScreen> createState() => _OutreachQueueScreenState();
}

class _OutreachQueueScreenState extends State<OutreachQueueScreen> {
  static const int dailyCap = 50;

  /// Core service areas (business owner's stated target zone, now confirmed
  /// to include PCMC per the owner's own "Pune & PCMC" message signature).
  /// Leads in these localities are queued first — closer to the office,
  /// faster doorstep turnaround, and stronger "we serve your area" trust pitch.
  static const List<String> _priorityLocalities = [
    // Original Pune-side target zone
    'Narhe', 'Dhayari', 'Katraj', 'Sinhagad Road',
    'Baner', 'Wakad', 'Hinjawadi', 'Hinjewadi', 'Punawale', 'Tathawade', 'Bavdhan',
    // PCMC zone (owner confirmed service area)
    'Ravet', 'Chinchwad', 'Pimpri', 'Moshi', 'Chikhali', 'Charholi',
  ];

  List<Map<String, dynamic>> _queue = [];
  int _index = 0;
  int _sentToday = 0;
  bool _loading = true;

  /// Same 3-way Marathi/Hindi/English choice as AcquisitionScreen (11 Dec
  /// 2026 request), read from the same shared `rent_crm.settings` row so
  /// switching it on either screen switches both.
  OutreachLanguage _outreachLang = OutreachLanguage.marathi;

  /// Same owner-edited template overrides as AcquisitionScreen — see
  /// that class's own `_templates` field for details.
  Map<String, String> _templates = {};

  @override
  void initState() {
    super.initState();
    _load();
    _loadOutreachLanguage();
  }

  Future<void> _loadOutreachLanguage() async {
    final code = await getOutreachLanguageCode(crm);
    final templates = await getAcquisitionTemplates(crm);
    if (!mounted) return;
    setState(() {
      _outreachLang = OutreachLanguage.fromCode(code);
      _templates = templates;
    });
  }

  Future<void> _setOutreachLang(OutreachLanguage lang) async {
    setState(() => _outreachLang = lang);
    try {
      await setOutreachLanguageCode(crm, lang.code);
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Widget _outreachLangToggle({double horizontalPadding = 16}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 0, horizontalPadding, 8),
      child: Row(
        children: [
          const Text('Message:', style: TextStyle(fontSize: 12.5, color: textMuted, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: OutreachLanguage.values.map((l) {
                final selected = l == _outreachLang;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(l.label, style: const TextStyle(fontSize: 12)),
                    selected: selected,
                    onSelected: (_) => _setOutreachLang(l),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      // Fill today's queue with target-area leads first; only top up with
      // other-area leads if the cap isn't reached from the priority zone.
      final priorityRows = await crm
          .from('acquisition_contacts')
          .select()
          .inFilter('acquisition_status', ['New Data', 'Follow-up'])
          .inFilter('locality', _priorityLocalities)
          .order('created_at', ascending: true)
          .limit(dailyCap);
      final priorityList = List<Map<String, dynamic>>.from(priorityRows);

      var combined = priorityList;
      final remaining = dailyCap - priorityList.length;
      if (remaining > 0) {
        final priorityIds = priorityList.map((r) => r['id']).toList();
        var otherQuery = crm
            .from('acquisition_contacts')
            .select()
            .inFilter('acquisition_status', ['New Data', 'Follow-up']);
        if (priorityIds.isNotEmpty) {
          otherQuery = otherQuery.not('id', 'in', '(${priorityIds.join(',')})');
        }
        final otherRows = await otherQuery.order('created_at', ascending: true).limit(remaining);
        combined = [...priorityList, ...List<Map<String, dynamic>>.from(otherRows)];
      }

      setState(() {
        _queue = combined;
        _index = 0;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _setStatusAndAdvance(String status) async {
    if (_index >= _queue.length) return;
    final row = _queue[_index];
    try {
      await crm.from('acquisition_contacts').update({
        'acquisition_status': status,
        if (status == 'Campaign Sent') 'last_contact_at': DateTime.now().toIso8601String(),
      }).eq('id', row['id']);
    } catch (e) {
      if (mounted) _showError(context, e);
      return;
    }
    if (status == 'Campaign Sent') _sentToday++;
    setState(() => _index++);
  }

  @override
  Widget build(BuildContext context) {
    final done = _index >= _queue.length;
    final row = done ? null : _queue[_index];
    return Scaffold(
      appBar: topBar("Today's Outreach"),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _queue.isEmpty
              ? const _EmptyState(icon: Icons.task_alt, text: 'No new contacts waiting — sab caught up hai!')
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LinearProgressIndicator(value: _queue.isEmpty ? 0 : _index / _queue.length, color: brandBlue),
                      const SizedBox(height: 6),
                      Text('${_index.clamp(0, _queue.length)} / ${_queue.length} today  ·  $_sentToday sent', style: const TextStyle(color: textMuted, fontSize: 12)),
                      _outreachLangToggle(horizontalPadding: 0),
                      const SizedBox(height: 12),
                      if (done)
                        Expanded(
                          child: Center(
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const Icon(Icons.celebration, color: brandBlue, size: 48),
                              const SizedBox(height: 12),
                              Text('Aaj ka outreach batch complete! ($_sentToday sent)', textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              OutlinedButton(onPressed: _load, child: const Text('Check for more')),
                            ]),
                          ),
                        )
                      else
                        Expanded(
                          child: SingleChildScrollView(
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      row!['owner_name']?.toString().trim().isNotEmpty == true
                                          ? row['owner_name'].toString()
                                          : (row['property_description']?.toString().trim().isNotEmpty == true
                                              ? row['property_description'].toString()
                                              : 'No name on record'),
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(row['phone']?.toString() ?? '', style: const TextStyle(color: textMuted)),
                                    const SizedBox(height: 10),
                                    if ((row['locality']?.toString() ?? '').isNotEmpty) Text('📍 ${row['locality']}'),
                                    if ((row['bhk']?.toString() ?? '').isNotEmpty || (row['price_text']?.toString() ?? '').isNotEmpty)
                                      Padding(padding: const EdgeInsets.only(top: 4), child: Text([row['bhk'], row['price_text']].where((e) => (e?.toString() ?? '').isNotEmpty).join(' · '))),
                                    if ((row['property_description']?.toString() ?? '').isNotEmpty)
                                      Padding(padding: const EdgeInsets.only(top: 8), child: Text(row['property_description'].toString(), style: const TextStyle(color: textMuted, fontSize: 13))),
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.icon(
                                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
                                        icon: const Icon(Icons.message, color: Colors.white),
                                        label: const Text('Open WhatsApp & Next', style: TextStyle(color: Colors.white)),
                                        onPressed: () async {
                                          final phone = row['phone']?.toString();
                                          if (phone == null || phone.isEmpty) {
                                            _showError(context, 'No phone number.');
                                            return;
                                          }
                                          final result = await openWhatsAppChat(recipientPhone: phone, message: acquisitionOutreachMessage(row, _outreachLang, _templates[_outreachLang.code]));
                                          if (result == WhatsAppOpenResult.failed || result == WhatsAppOpenResult.invalidNumber) {
                                            if (context.mounted) _showError(context, 'Could not open WhatsApp for this number.');
                                            return;
                                          }
                                          _setStatusAndAdvance('Campaign Sent');
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(child: OutlinedButton(onPressed: () => _setStatusAndAdvance('Not Interested'), child: const Text('Not Interested'))),
                                        const SizedBox(width: 8),
                                        Expanded(child: OutlinedButton(onPressed: () => _setStatusAndAdvance('Invalid Number'), child: const Text('Invalid No.'))),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      width: double.infinity,
                                      child: TextButton(onPressed: () => setState(() => _index++), child: const Text('Skip for now')),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

// ---------------- LEADS ----------------

const leadStatuses = ['New', 'Contacted', 'Interested', 'Follow-up', 'Booking Confirmed', 'Not Interested', 'Not Reachable', 'Converted', 'Closed'];

class LeadsScreen extends StatefulWidget {
  /// Opens the list already filtered to this lead status (e.g. from a
  /// Dashboard tile like "New Leads").
  final String? initialStatusFilter;
  /// Opens the list already filtered to leads whose follow-up date is
  /// today, regardless of status — used by the Dashboard's
  /// "Follow-ups Today" tile.
  final bool initialFollowupToday;
  const LeadsScreen({super.key, this.initialStatusFilter, this.initialFollowupToday = false});
  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

/// Message pre-filled when WhatsApp/SMS is opened for a lead.
String leadWhatsappMessage(String name) =>
    'Namaste $name ji, Doorstep Rent Agreement Service se greetings!\n\nHum Pune mein ghar baithe hi Rent Agreement bana dete hain — fast, 100% legal aur hassle-free.\n\nWebsite: doorsteprentagreement.online\nContact: 93562 21329';

const _leadTabs = ['Aaj', 'Follow-up', 'New', 'Sab'];

class _LeadsScreenState extends State<LeadsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String _query = '';
  String _tab = 'Aaj';
  /// Set from the filter button for the statuses that have no tab of their
  /// own; while set, no tab is highlighted.
  String? _statusFilter;
  bool _submitting = false;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    final initial = widget.initialStatusFilter;
    if (initial != null && !widget.initialFollowupToday) _applyStatus(initial);
    leadsRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    leadsRevision.removeListener(_load);
    _search.dispose();
    super.dispose();
  }

  void _applyStatus(String status) {
    if (_leadTabs.contains(status)) {
      _tab = status;
      _statusFilter = null;
    } else {
      _statusFilter = status;
    }
  }

  FollowupBucket _bucketOf(Map<String, dynamic> l) =>
      followupBucket(status: l['status']?.toString(), followupDate: l['followup_date']?.toString(), now: DateTime.now());

  bool _inTab(Map<String, dynamic> l, String tab) => switch (tab) {
        'Aaj' => const [FollowupBucket.late, FollowupBucket.today].contains(_bucketOf(l)),
        'Sab' => true,
        _ => l['status'] == tab,
      };

  /// A search looks through every lead, whichever tab is open, so a name or
  /// number is never "not found" only because it is on another tab.
  List<Map<String, dynamic>> get _visible {
    final query = _query.trim();
    if (query.isEmpty) {
      return _rows.where((l) => _statusFilter != null ? l['status'] == _statusFilter : _inTab(l, _tab)).toList();
    }
    final mobileQ = normalizedPhoneSearchTerm(query);
    return _rows.where((l) {
      // A lead's own phone lives on its linked customer (joined in as
      // `customer` below), not on the lead row itself.
      final customer = l['customer'] as Map<String, dynamic>?;
      return matchesSearch(query, [
            customer?['full_name']?.toString(),
            l['location']?.toString(),
            l['source']?.toString(),
            l['remarks']?.toString(),
            l['lead_type']?.toString(),
          ]) ||
          (customer?['mobile_digits'] ?? '').toString().contains(mobileQ);
    }).toList();
  }

  Future<void> _load() async {
    try {
      // Embeds the linked customer's name/mobile (read-only join, no schema
      // change) so the Call/WhatsApp buttons have a number to use. Pending
      // follow-ups are fetched separately from the newest 300 leads, so an
      // older lead whose call is due today is never missing from "Aaj".
      const columns = '*, customer:customer_id(full_name, mobile, mobile_digits)';
      final results = await Future.wait([
        crm.from('leads').select(columns).order('created_at', ascending: false).limit(300),
        crm.from('leads').select(columns).eq('status', 'Follow-up').order('followup_date', ascending: true).limit(500),
      ]);
      if (!mounted) return;
      final byId = <dynamic, Map<String, dynamic>>{
        for (final r in results) for (final l in r) l['id']: l,
      };
      setState(() {
        _rows = byId.values.toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickStatusFilter() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: leadStatuses
              .map((s) => ListTile(
                    title: Text(s),
                    trailing: s == (_statusFilter ?? _tab) ? const Icon(Icons.check, color: brandBlue) : null,
                    onTap: () => Navigator.pop(ctx, s),
                  ))
              .toList(),
        ),
      ),
    );
    if (chosen != null && mounted) setState(() => _applyStatus(chosen));
  }

  // 30 Dec 2026: simplified per owner's "ye bahot confusing lagta hai" feedback.
  // Was 4 fields including a follow-up date picker that duplicated the one
  // already asked in _changeStatus (two places setting the same date was
  // the actual source of confusion) -- down to 3 fields, Owner/Tenant as
  // simple chips (matches the Home screen's style) instead of a dropdown,
  // and no date field here: a Follow-up's date/time is set only once, when
  // its status is actually changed to Follow-up.
  Future<void> _leadSheet({Map<String, dynamic>? existing}) async {
    if (_submitting) return;
    String leadType = existing?['lead_type']?.toString() ?? 'tenant';
    final remarks = TextEditingController(text: existing?['remarks']?.toString() ?? '');
    final source = TextEditingController(text: existing?['source']?.toString() ?? '');
    final location = TextEditingController(text: existing?['location']?.toString() ?? '');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Lead' : 'Edit Lead', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Center(child: Text('Tenant'))),
                        selected: leadType == 'tenant',
                        showCheckmark: false,
                        selectedColor: brandBlue.withOpacity(0.18),
                        onSelected: (_) => setSheet(() => leadType = 'tenant'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceChip(
                        label: const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Center(child: Text('Owner'))),
                        selected: leadType == 'owner',
                        showCheckmark: false,
                        selectedColor: brandBlue.withOpacity(0.18),
                        onSelected: (_) => setSheet(() => leadType = 'owner'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(controller: source, decoration: const InputDecoration(labelText: 'Source (optional, e.g. WhatsApp, Referral)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: location, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Location / Area (optional)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(
                  controller: remarks,
                  decoration: const InputDecoration(labelText: 'Notes (optional)', border: OutlineInputBorder()),
                  maxLines: 2,
                  contextMenuBuilder: (context, state) => const SizedBox.shrink(), // 21 Dec 2026: prevent the floating selection toolbar covering a nearby button
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(style: FilledButton.styleFrom(backgroundColor: brandBlue), onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {
        'lead_type': leadType,
        'source': source.text.trim(),
        'remarks': remarks.text.trim(),
        'location': location.text.trim().isEmpty ? null : location.text.trim(),
      };
      _submitting = true;
      try {
        if (existing == null) {
          await crm.from('leads').insert({...payload, 'status': 'New'});
        } else {
          await crm.from('leads').update(payload).eq('id', existing['id']);
        }
        leadsRevision.value++;
      } catch (e) {
        if (mounted) _showError(context, e);
      } finally {
        _submitting = false;
      }
    }
  }

  Future<void> _deleteLead(Map<String, dynamic> l) async {
    if (!await confirmDelete(context, 'lead')) return;
    try {
      await crm.from('leads').delete().eq('id', l['id']);
      leadsRevision.value++;
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _changeStatus(Map<String, dynamic> lead) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: leadStatuses
              .map((s) => ListTile(title: Text(s), trailing: lead['status'] == s ? const Icon(Icons.check, color: brandBlue) : null, onTap: () => Navigator.pop(ctx, s)))
              .toList(),
        ),
      ),
    );
    if (chosen != null && chosen != lead['status']) {
      final payload = <String, dynamic>{'status': chosen};
      // "Follow-up" without a date+time is useless — the owner can't tell
      // WHICH lead to call and WHEN. Ask for both right here, same screen
      // (same two-step flow as the Home quick-add screen, for consistency),
      // and only save once both are picked -- cancelling either picker
      // cancels the whole status change, rather than silently saving
      // "Follow-up" with no date/time.
      if (chosen == 'Follow-up') {
        final existingDate = lead['followup_date'] != null ? DateTime.tryParse(lead['followup_date'].toString()) : null;
        if (!mounted) return;
        final pickedDate = await showDatePicker(
          context: context,
          initialDate: existingDate ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
          helpText: 'Follow-up kab lena hai?',
        );
        if (pickedDate == null) return;
        if (!context.mounted) return;
        final existingTimeStr = lead['followup_time']?.toString();
        TimeOfDay? existingTime;
        if (existingTimeStr != null && existingTimeStr.length >= 5) {
          final parts = existingTimeStr.split(':');
          existingTime = TimeOfDay(hour: int.tryParse(parts[0]) ?? 10, minute: int.tryParse(parts[1]) ?? 0);
        }
        final pickedTime = await showTimePicker(
          context: context,
          initialTime: existingTime ?? TimeOfDay.now(),
          helpText: 'Follow-up kis time par?',
        );
        if (pickedTime == null) return;
        payload['followup_date'] = pickedDate.toIso8601String().substring(0, 10);
        payload['followup_time'] = '${pickedTime.hour.toString().padLeft(2, '0')}:${pickedTime.minute.toString().padLeft(2, '0')}:00';
      }
      try {
        await crm.from('leads').update(payload).eq('id', lead['id']);
        leadsRevision.value++;
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  Widget _tabBar() {
    return Row(
      children: _leadTabs.map((t) {
        final on = _statusFilter == null && _query.trim().isEmpty && _tab == t;
        return Expanded(
          flex: 6 + t.length,
          child: Semantics(
            button: true,
            selected: on,
            child: InkWell(
              onTap: () => setState(() {
                _tab = t;
                _statusFilter = null;
                _search.clear();
                _query = '';
              }),
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: on ? brandBlue : Colors.transparent))),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$t ${_rows.where((l) => _inTab(l, t)).length}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: on ? brandBlueDark : textSecondary)),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _leadCard(Map<String, dynamic> l) {
    final customer = l['customer'] as Map<String, dynamic>?;
    String? text(dynamic v) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? null : t;
    }

    final name = text(customer?['full_name']);
    final type = text(l['lead_type']);
    final mobile = text(customer?['mobile']);
    final title = name ?? (type == null ? 'Lead' : type[0].toUpperCase() + type.substring(1));
    final meta = [text(l['location']), mobile].whereType<String>().join(' · ');
    final bucket = _bucketOf(l);
    final date = DateTime.tryParse(l['followup_date']?.toString() ?? '');
    final time = formatFollowupTime(l['followup_time']?.toString());
    final when = bucket == FollowupBucket.none
        ? null
        : [if (bucket != FollowupBucket.today) DateFormat('d MMM').format(date!), if (time != null) time].join(', ');
    final note = [text(when), text(l['remarks']), text(l['source'])].whereType<String>().join(' · ');
    final status = l['status']?.toString() ?? '';
    final (Color pillBg, Color pillFg) = switch (status) {
      'Follow-up' => (const Color(0xFFFFF0DB), const Color(0xFF854600)),
      'New' || 'Contacted' => (brandBlueTint, brandBlueDark),
      'Interested' || 'Booking Confirmed' || 'Converted' => (successTint, successDark),
      'Not Interested' || 'Not Reachable' => (const Color(0xFFFDE8E6), const Color(0xFFB42318)),
      _ => (const Color(0xFFEEF1F8), textSecondary),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: cardBorder)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _leadSheet(existing: l),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: textDark))),
                    const SizedBox(width: 6),
                    Material(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _changeStatus(l),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(11, 7, 7, 7),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(status, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pillFg)),
                              Icon(Icons.expand_more, size: 16, color: pillFg),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Transform.translate(offset: const Offset(12, 0), child: RecordMenu(onEdit: () => _leadSheet(existing: l), onDelete: () => _deleteLead(l))),
                  ],
                ),
                if (meta.isNotEmpty) Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: textSecondary)),
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: textDark)),
                ],
                const SizedBox(height: 10),
                ContactQuickActions(phone: mobile, whatsappMessage: customer == null ? null : leadWhatsappMessage(name ?? ''), style: ContactActionsStyle.prominent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Late follow-ups first, then today's, then upcoming ones (each in
  /// calling order), then everything else newest first.
  List<Widget> _groupedCards(List<Map<String, dynamic>> visible) {
    const titles = {
      FollowupBucket.late: 'Late ho gaye',
      FollowupBucket.today: 'Aaj',
      FollowupBucket.upcoming: 'Aage ke follow-up',
      FollowupBucket.none: 'Baaki leads',
    };
    final out = <Widget>[];
    for (final bucket in FollowupBucket.values) {
      final items = visible.where((l) => _bucketOf(l) == bucket).toList();
      if (items.isEmpty) continue;
      if (bucket == FollowupBucket.none) {
        items.sort((a, b) => (b['created_at']?.toString() ?? '').compareTo(a['created_at']?.toString() ?? ''));
      } else {
        items.sort((a, b) => followupSortKey(a).compareTo(followupSortKey(b)));
      }
      // A lone "Baaki leads" heading would say nothing on e.g. the New tab.
      if (items.length < visible.length || bucket != FollowupBucket.none) {
        out.add(Padding(
          padding: EdgeInsets.fromLTRB(16, out.isEmpty ? 0 : 10, 16, 8),
          child: Text('${titles[bucket]} (${items.length})',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: bucket == FollowupBucket.late ? const Color(0xFFB42318) : textDark)),
        ));
      }
      out.addAll(items.map(_leadCard));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final cards = _groupedCards(visible);
    final emptyText = _query.trim().isNotEmpty
        ? 'Koi lead nahi mila.'
        : (_statusFilter == null && _tab == 'Aaj' ? 'Aaj koi follow-up baaki nahi hai.\nBaaki leads "Sab" mein hain.' : 'Yahan abhi koi lead nahi hai.');
    return Scaffold(
      appBar: plainTopBar('Leads', _loading ? '' : [if (_statusFilter != null) _statusFilter!, '${visible.length} leads'].join(' · ')),
      // Opened from Home's shortcut this is a pushed screen: show the back
      // arrow there, and the menu only when it is the bottom-bar tab.
      drawer: Navigator.canPop(context) ? null : const AppDrawer(),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: brandBlueDark,
        foregroundColor: Colors.white,
        onPressed: () => _leadSheet(),
        icon: const Icon(Icons.add),
        label: const Text('Naya lead', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: cardBorder))),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _search,
                              onChanged: (v) => setState(() => _query = v),
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                hintText: 'Naam, mobile ya area',
                                hintStyle: const TextStyle(color: Color(0xFF5B6475), fontSize: 16),
                                prefixIcon: const Icon(Icons.search, color: Color(0xFF5B6475), size: 22),
                                fillColor: bgLight,
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: fieldBorder)),
                                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Status se filter karein',
                            onPressed: _pickStatusFilter,
                            icon: const Icon(Icons.filter_list, size: 22),
                            style: IconButton.styleFrom(
                              fixedSize: const Size(48, 48),
                              foregroundColor: _statusFilter != null ? brandBlueDark : textDark,
                              backgroundColor: _statusFilter != null ? brandBlueTint : Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: _statusFilter != null ? brandBlue : fieldBorder)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _tabBar(),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: cards.isEmpty
                        ? _EmptyState(icon: Icons.call_outlined, text: emptyText)
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(top: 14, bottom: 90),
                            itemCount: cards.length,
                            itemBuilder: (context, i) => cards[i],
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}

// ---------------- AGREEMENTS ----------------

const agreementStatuses = [
  'New Enquiry', 'Customer Contacted', 'Booking Confirmed', 'Documents Pending', 'Documents Verified',
  'Draft Prepared', 'Appointment Scheduled', 'Registration In Process', 'Agreement Completed', 'Document Delivered', 'Cancelled',
];

class AgreementsScreen extends StatefulWidget {
  /// Opens the list already filtered (e.g. from a Dashboard tile):
  /// 'All' | 'Active' | 'Expiring Soon' | 'Completed' | 'Cancelled'.
  final String? initialFilter;
  const AgreementsScreen({super.key, this.initialFilter});
  @override
  State<AgreementsScreen> createState() => _AgreementsScreenState();
}

class _AgreementsScreenState extends State<AgreementsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String _query = '';
  String _filter = 'All';
  bool _submitting = false;
  // 30 Dec 2026: owner asked for a way to check, by month+year, whose
  // agreement has ended (tenure -> end_date). Both null = no date filter.
  int? _endMonth;
  int? _endYear;

  @override
  void initState() {
    super.initState();
    if (widget.initialFilter != null) _filter = widget.initialFilter!;
    _load();
  }

  Future<void> _pickEndMonthYear() async {
    int selMonth = _endMonth ?? DateTime.now().month;
    int selYear = _endYear ?? DateTime.now().year;
    final years = List<int>.generate(9, (i) => DateTime.now().year - 2 + i);
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Kis Month/Year mein khatam hua?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: selMonth,
                      decoration: const InputDecoration(labelText: 'Month', border: OutlineInputBorder(), isDense: true),
                      items: List.generate(12, (i) => i + 1)
                          .map((m) => DropdownMenuItem(value: m, child: Text(DateFormat('MMMM').format(DateTime(2020, m)))))
                          .toList(),
                      onChanged: (v) => setSheet(() => selMonth = v ?? selMonth),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: selYear,
                      decoration: const InputDecoration(labelText: 'Year', border: OutlineInputBorder(), isDense: true),
                      items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                      onChanged: (v) => setSheet(() => selYear = v ?? selYear),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Clear Filter'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: brandBlue),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
    if (result == true) {
      setState(() {
        _endMonth = selMonth;
        _endYear = selYear;
      });
    } else if (result == false) {
      setState(() {
        _endMonth = null;
        _endYear = null;
      });
    }
  }

  bool _isExpiringSoon(Map<String, dynamic> a) {
    return isAgreementExpiringSoon(
      status: a['status']?.toString(),
      endDate: a['end_date'] == null ? null : DateTime.tryParse(a['end_date'].toString()),
    );
  }

  List<Map<String, dynamic>> get _visible {
    return _rows.where((a) {
      final status = a['status']?.toString() ?? '';
      switch (_filter) {
        case 'Active':
          if (status == 'Cancelled' || status == 'Agreement Completed' || status == 'Document Delivered') return false;
          break;
        case 'Expiring Soon':
          if (!_isExpiringSoon(a)) return false;
          break;
        case 'Completed':
          if (status != 'Agreement Completed' && status != 'Document Delivered') return false;
          break;
        case 'Cancelled':
          if (status != 'Cancelled') return false;
          break;
      }
      if (_endMonth != null && _endYear != null) {
        final end = a['end_date'] == null ? null : DateTime.tryParse(a['end_date'].toString());
        if (end == null || end.month != _endMonth || end.year != _endYear) return false;
      }
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return (a['agreement_number'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      // Embeds the linked tenant's name/mobile (read-only join, no schema
      // change) — the tenant is who the WhatsApp button messages for an
      // agreement (renewal reminders, document requests, etc).
      final data = await crm
          .from('agreements')
          .select('*, tenant:tenant_id(full_name, mobile), owner:owner_id(full_name, mobile), property:property_id(locality, full_address)')
          .order('created_at', ascending: false)
          .limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _agreementSheet({Map<String, dynamic>? existing}) async {
    if (_submitting) return;
    final number = TextEditingController(text: existing?['agreement_number']?.toString() ?? '');
    final rent = TextEditingController(text: existing?['monthly_rent']?.toString() ?? '');
    final deposit = TextEditingController(text: existing?['security_deposit']?.toString() ?? '');
    final duration = TextEditingController(text: existing?['duration_months']?.toString() ?? '11');
    final propertyLocality = TextEditingController(text: (existing?['property'] as Map?)?['locality']?.toString() ?? '');
    final propertyAddress = TextEditingController(text: (existing?['property'] as Map?)?['full_address']?.toString() ?? '');
    final notes = TextEditingController(text: existing?['notes']?.toString() ?? '');
    DateTime? startDate = existing?['start_date'] != null ? DateTime.tryParse(existing!['start_date'].toString()) : null;
    Map<String, dynamic>? selectedOwner = existing?['owner'] is Map
        ? {'id': existing!['owner_id'], ...(existing['owner'] as Map)}
        : null;
    Map<String, dynamic>? selectedTenant = existing?['tenant'] is Map
        ? {'id': existing!['tenant_id'], ...(existing['tenant'] as Map)}
        : null;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Agreement' : 'Edit Agreement', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.home_outlined, size: 16),
                  label: Text(selectedOwner == null ? 'Select Owner' : 'Owner: ${selectedOwner!['full_name'] ?? ''}'),
                  onPressed: () async {
                    final picked = await _pickCustomerSheet(ctx, roleLabel: 'Owner', customerType: 'owner');
                    if (picked != null) setSheet(() => selectedOwner = picked);
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.person_outline, size: 16),
                  label: Text(selectedTenant == null ? 'Select Tenant *' : 'Tenant: ${selectedTenant!['full_name'] ?? ''}'),
                  onPressed: () async {
                    final picked = await _pickCustomerSheet(ctx, roleLabel: 'Tenant', customerType: 'tenant');
                    if (picked != null) setSheet(() => selectedTenant = picked);
                  },
                ),
                const SizedBox(height: 10),
                TextField(controller: propertyLocality, decoration: const InputDecoration(labelText: 'Property locality', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: propertyAddress, decoration: const InputDecoration(labelText: 'Property address / flat details', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: number, decoration: const InputDecoration(labelText: 'Agreement / Token number *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: rent, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly rent', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: deposit, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Security deposit', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: duration, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration / Tenure (months) *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event, size: 16),
                  label: Text(startDate == null ? 'Pick start date *' : dfmt.format(startDate!)),
                  onPressed: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: startDate ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (picked != null) setSheet(() => startDate = picked);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(labelText: 'Notes', border: OutlineInputBorder()),
                  maxLines: 3,
                  contextMenuBuilder: (context, state) => const SizedBox.shrink(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      // 30 Dec 2026: owner asked that Tenant, Start Date, Tenure and
                      // Token (agreement) number be compulsory for every agreement —
                      // these used to be optional, so an agreement could be saved
                      // with no way to know who it was for or when it ends.
                      if (selectedTenant == null) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Select a Tenant first (Name + Mobile)')));
                        return;
                      }
                      if (number.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Agreement / Token number is required')));
                        return;
                      }
                      if (startDate == null) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Pick the start date')));
                        return;
                      }
                      final months = int.tryParse(duration.text.trim());
                      if (months == null || months <= 0) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a valid tenure in months (e.g. 11, 22)')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      _submitting = true;
      try {
        final months = int.tryParse(duration.text.trim()) ?? 11;
        final endDate = startDate != null ? computeAgreementEndDate(startDate!, months) : null;

        String? propertyId = existing?['property_id']?.toString();
        final locality = propertyLocality.text.trim();
        final address = propertyAddress.text.trim();
        if (locality.isNotEmpty || address.isNotEmpty) {
          final propertyPayload = {
            if (selectedOwner != null) 'owner_id': selectedOwner!['id'],
            'locality': locality.isEmpty ? null : locality,
            'full_address': address.isEmpty ? null : address,
          };
          if (propertyId == null) {
            final created = await crm.from('properties').insert(propertyPayload).select('id').single();
            propertyId = created['id'].toString();
          } else {
            await crm.from('properties').update(propertyPayload).eq('id', propertyId);
          }
        }

        final payload = {
          'agreement_number': number.text.trim().isEmpty ? null : number.text.trim(),
          'monthly_rent': double.tryParse(rent.text.trim()),
          'security_deposit': double.tryParse(deposit.text.trim()),
          'duration_months': months,
          'start_date': startDate?.toIso8601String().substring(0, 10),
          'end_date': endDate?.toIso8601String().substring(0, 10),
          'owner_id': selectedOwner?['id'],
          'tenant_id': selectedTenant?['id'],
          'property_id': propertyId,
          'notes': notes.text.trim().isEmpty ? null : notes.text.trim(),
        };
        if (existing == null) {
          await crm.from('agreements').insert({...payload, 'status': 'New Enquiry'});
        } else {
          await crm.from('agreements').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      } finally {
        _submitting = false;
      }
    }
  }

  Future<void> _deleteAgreement(Map<String, dynamic> a) async {
    if (!await confirmDelete(context, 'agreement')) return;
    try {
      await crm.from('agreements').delete().eq('id', a['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Widget? _expiryChip(Map<String, dynamic> a) {
    final info = agreementExpiryChipInfo(
      status: a['status']?.toString(),
      endDate: a['end_date'] == null ? null : DateTime.tryParse(a['end_date'].toString()),
    );
    if (info == null) return null;
    final color = info.severe ? dangerRed : warningAmber;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.hourglass_bottom, size: 12, color: color),
      const SizedBox(width: 3),
      Text(info.label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
    ]);
  }

  Future<void> _changeStatus(Map<String, dynamic> a) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: agreementStatuses
              .map((s) => ListTile(title: Text(s), trailing: a['status'] == s ? const Icon(Icons.check, color: brandBlue) : null, onTap: () => Navigator.pop(ctx, s)))
              .toList(),
        ),
      ),
    );
    if (chosen != null && chosen != a['status']) {
      try {
        await crm.from('agreements').update({'status': chosen}).eq('id', a['id']);
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: topBar('Agreements'),
      drawer: const AppDrawer(),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _agreementSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: Column(
                children: [
                  AppSearchField(hint: 'Search agreement number', onChanged: (v) => setState(() => _query = v)),
                  const SizedBox(height: 8),
                  FilterChipsRow(options: const ['All', 'Active', 'Expiring Soon', 'Completed', 'Cancelled'], selected: _filter, onSelected: (v) => setState(() => _filter = v)),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _pickEndMonthYear,
                        icon: const Icon(Icons.event_busy, size: 16),
                        label: Text(
                          (_endMonth != null && _endYear != null)
                              ? 'Khatam: ${DateFormat('MMMM yyyy').format(DateTime(_endYear!, _endMonth!))}  ✕'
                              : 'Khatam hone ka Month/Year chunein',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        style: OutlinedButton.styleFrom(foregroundColor: textDark, side: const BorderSide(color: cardBorder)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: visible.isEmpty
                        ? const _EmptyState(icon: Icons.description_outlined, text: 'No agreements match. Tap + to add one.')
                        : ListView.builder(
                            padding: const EdgeInsets.only(top: 4, bottom: 90),
                            itemCount: visible.length,
                            itemBuilder: (context, i) {
                              final a = visible[i];
                              final rent = (a['monthly_rent'] as num?)?.toDouble() ?? 0;
                              final chip = _expiryChip(a);
                              final tenant = a['tenant'] as Map<String, dynamic>?;
                              final owner = a['owner'] as Map<String, dynamic>?;
                              final property = a['property'] as Map<String, dynamic>?;
                              // 30 Dec 2026: owner asked where an agreement's start date is
                              // visible -- it was only inside the edit sheet. Show it right
                              // on the card so it doesn't need a tap to check.
                              final startDate = a['start_date'] == null ? null : DateTime.tryParse(a['start_date'].toString());
                              final endDate = a['end_date'] == null ? null : DateTime.tryParse(a['end_date'].toString());
                              final months = a['duration_months'] as int?;
                              // 30 Dec 2026: owner also asked for the tenure (11/22/etc. months)
                              // and the actual end date on the card -- without it, two agreements
                              // with the same start date look identical even though one ends a
                              // year before the other.
                              final startLine = startDate == null
                                  ? null
                                  : [
                                      'Started: ${DateFormat('d MMM yyyy').format(startDate)}',
                                      if (months != null) '$months mo',
                                      if (endDate != null) 'Ends: ${DateFormat('d MMM yyyy').format(endDate)}',
                                    ].join(' · ');
                              final subtitleParts = [
                                if (startLine != null) startLine,
                                if (tenant?['full_name'] != null) 'Tenant: ${tenant!['full_name']}',
                                if (owner?['full_name'] != null) 'Owner: ${owner!['full_name']}',
                                if (property?['locality'] != null) property!['locality'].toString(),
                                if (rent > 0) '${currency.format(rent)}/month',
                              ];
                              return ListRowCard(
                                leading: InitialAvatar(text: a['agreement_number']?.toString() ?? 'A', color: brandBlue),
                                title: a['agreement_number']?.toString() ?? 'Agreement',
                                subtitle: subtitleParts.isEmpty ? null : subtitleParts.join(' · '),
                                onTap: () => _agreementSheet(existing: a),
                                trailingTop: GestureDetector(onTap: () => _changeStatus(a), child: StatusPill(a['status']?.toString() ?? '')),
                                trailingBottom: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (chip != null) ...[chip, const SizedBox(width: 6)],
                                    RecordMenu(onEdit: () => _agreementSheet(existing: a), onDelete: () => _deleteAgreement(a)),
                                  ],
                                ),
                                // Tenant is the primary day-to-day contact for an
                                // agreement (renewal reminders, document requests).
                                footer: ContactQuickActions(
                                  phone: tenant?['mobile']?.toString(),
                                  whatsappMessage: tenant == null ? null : 'Namaste ${tenant['full_name'] ?? ''} ji, Doorstep Rent Agreement Service se baat kar rahe hain, aapke rent agreement (Token: ${a['agreement_number'] ?? ''}) ke sambandh mein.\n\nKaise madad kar sakte hain?\n\nContact: 93562 21329',
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

Future<Map<String, dynamic>?> _addCustomerDialog(BuildContext context, String customerType) async {
  final name = TextEditingController();
  final mobile = TextEditingController();
  final locality = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Add New ${customerType == 'owner' ? 'Owner' : 'Tenant'}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 8),
          TextField(controller: mobile, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile')),
          const SizedBox(height: 8),
          TextField(controller: locality, decoration: const InputDecoration(labelText: 'Locality (optional)')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
      ],
    ),
  );
  if (ok != true || name.text.trim().isEmpty || mobile.text.trim().isEmpty) return null;
  final created = await crm.from('customers').insert({
    'full_name': name.text.trim(),
    'mobile': mobile.text.trim(),
    'locality': locality.text.trim().isEmpty ? null : locality.text.trim(),
    'customer_type': customerType,
  }).select().single();
  return created;
}

Future<Map<String, dynamic>?> _pickCustomerSheet(BuildContext context, {required String roleLabel, required String customerType}) async {
  List<Map<String, dynamic>> results = [];
  bool loading = true;
  bool loaded = false;

  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        Future<void> doSearch(String q) async {
          setSheet(() => loading = true);
          try {
            var builder = crm.from('customers').select('id, full_name, mobile, locality, customer_type');
            if (q.trim().isNotEmpty) {
              final trimmed = q.trim();
              final like = '%$trimmed%';
              final mobileLike = '%${normalizedPhoneSearchTerm(trimmed)}%';
              builder = builder.or('full_name.ilike.$like,mobile_digits.ilike.$mobileLike');
            }
            final data = await builder.order('full_name').limit(30);
            setSheet(() {
              results = List<Map<String, dynamic>>.from(data);
              loading = false;
            });
          } catch (_) {
            setSheet(() => loading = false);
          }
        }

        if (!loaded) {
          loaded = true;
          doSearch('');
        }

        return SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.75,
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('Select $roleLabel', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    decoration: const InputDecoration(labelText: 'Search name or mobile', border: OutlineInputBorder()),
                    onChanged: doSearch,
                  ),
                ),
                const SizedBox(height: 4),
                ListTile(
                  leading: const Icon(Icons.add_circle_outline, color: brandBlue),
                  title: Text('Add new $roleLabel'),
                  onTap: () async {
                    final created = await _addCustomerDialog(ctx, customerType);
                    if (created != null && ctx.mounted) Navigator.pop(ctx, created);
                  },
                ),
                const Divider(height: 1),
                Expanded(
                  child: loading
                      ? const Center(child: CircularProgressIndicator())
                      : results.isEmpty
                          ? const _EmptyState(icon: Icons.people_outline, text: 'No matches. Use "Add new" above.')
                          : ListView(
                              children: results
                                  .map((c) => ListTile(
                                        leading: InitialAvatar(text: c['full_name']?.toString() ?? '?'),
                                        title: Text(c['full_name']?.toString() ?? ''),
                                        subtitle: Text('${c['mobile'] ?? ''} · ${c['customer_type'] ?? ''}'),
                                        onTap: () => Navigator.pop(ctx, c),
                                      ))
                                  .toList(),
                            ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

// ---------------- PROPERTIES ----------------

class PropertiesScreen extends StatefulWidget {
  const PropertiesScreen({super.key});
  @override
  State<PropertiesScreen> createState() => _PropertiesScreenState();
}

class _PropertiesScreenState extends State<PropertiesScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String _query = '';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> get _visible {
    if (_query.isEmpty) return _rows;
    final q = _query.toLowerCase();
    final mobileQ = normalizedPhoneSearchTerm(_query);
    return _rows.where((p) {
      final owner = p['owner'] as Map<String, dynamic>?;
      return (p['locality']?.toString().toLowerCase().contains(q) ?? false) ||
          (p['full_address']?.toString().toLowerCase().contains(q) ?? false) ||
          (p['society_name']?.toString().toLowerCase().contains(q) ?? false) ||
          (owner?['full_name']?.toString().toLowerCase().contains(q) ?? false) ||
          // Lets the owner's mobile number find their property too — wasn't
          // searchable here at all before, only name/address/society/locality.
          (owner?['mobile_digits']?.toString().contains(mobileQ) ?? false);
    }).toList();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('properties').select('*, owner:owner_id(full_name, mobile, mobile_digits)').order('created_at', ascending: false).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _propertySheet({Map<String, dynamic>? existing}) async {
    if (_submitting) return;
    final locality = TextEditingController(text: existing?['locality']?.toString() ?? '');
    final address = TextEditingController(text: existing?['full_address']?.toString() ?? '');
    final society = TextEditingController(text: existing?['society_name']?.toString() ?? '');
    final rent = TextEditingController(text: existing?['monthly_rent']?.toString() ?? '');
    Map<String, dynamic>? selectedOwner = existing?['owner'] is Map ? {'id': existing!['owner_id'], ...(existing['owner'] as Map)} : null;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Property' : 'Edit Property', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.home_outlined, size: 16),
                  label: Text(selectedOwner == null ? 'Select Owner' : 'Owner: ${selectedOwner!['full_name'] ?? ''}'),
                  onPressed: () async {
                    final picked = await _pickCustomerSheet(ctx, roleLabel: 'Owner', customerType: 'owner');
                    if (picked != null) setSheet(() => selectedOwner = picked);
                  },
                ),
                const SizedBox(height: 10),
                TextField(controller: locality, decoration: const InputDecoration(labelText: 'Locality', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: society, decoration: const InputDecoration(labelText: 'Society / building name (optional)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: address, decoration: const InputDecoration(labelText: 'Flat / address details', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: rent, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Expected monthly rent (optional)', border: OutlineInputBorder())),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      if (locality.text.trim().isEmpty && address.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter at least a locality or address')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      _submitting = true;
      try {
        final payload = {
          'owner_id': selectedOwner?['id'],
          'locality': locality.text.trim().isEmpty ? null : locality.text.trim(),
          'society_name': society.text.trim().isEmpty ? null : society.text.trim(),
          'full_address': address.text.trim().isEmpty ? null : address.text.trim(),
          'monthly_rent': double.tryParse(rent.text.trim()),
        };
        if (existing == null) {
          await crm.from('properties').insert(payload);
        } else {
          await crm.from('properties').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      } finally {
        _submitting = false;
      }
    }
  }

  Future<void> _deleteProperty(Map<String, dynamic> p) async {
    if (!await confirmDelete(context, 'property')) return;
    try {
      await crm.from('properties').delete().eq('id', p['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: topBar('Properties'),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _propertySheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: Column(
                children: [
                  AppSearchField(hint: 'Search locality, society, address or owner', onChanged: (v) => setState(() => _query = v)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: visible.isEmpty
                        ? const _EmptyState(icon: Icons.apartment_outlined, text: 'No properties yet. Tap + to add one.')
                        : ListView.builder(
                            padding: const EdgeInsets.only(top: 4, bottom: 90),
                            itemCount: visible.length,
                            itemBuilder: (context, i) {
                              final p = visible[i];
                              final owner = p['owner'] as Map<String, dynamic>?;
                              final rent = (p['monthly_rent'] as num?)?.toDouble() ?? 0;
                              final subtitleParts = [
                                if (p['society_name'] != null) p['society_name'].toString(),
                                if (owner?['full_name'] != null) 'Owner: ${owner!['full_name']}',
                                if (rent > 0) '${currency.format(rent)}/month',
                              ];
                              return ListRowCard(
                                leading: InitialAvatar(text: p['locality']?.toString() ?? 'P', color: brandBlue),
                                title: p['locality']?.toString() ?? (p['full_address']?.toString() ?? 'Property'),
                                subtitle: subtitleParts.isEmpty ? null : subtitleParts.join(' · '),
                                onTap: () => _propertySheet(existing: p),
                                trailingBottom: RecordMenu(onEdit: () => _propertySheet(existing: p), onDelete: () => _deleteProperty(p)),
                                footer: ContactQuickActions(
                                  phone: owner?['mobile']?.toString(),
                                  whatsappMessage: owner == null ? null : 'Namaste ${owner['full_name'] ?? ''} ji, Doorstep Rent Agreement Service se baat kar rahe hain, aapki property${p['locality'] != null ? ' in ${p['locality']}' : ''} ke sambandh mein.\n\nKaise madad kar sakte hain?\n\nContact: 93562 21329',
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ---------------- TASKS ----------------

class TasksScreen extends StatefulWidget {
  /// Opens the list already filtered (e.g. from the Dashboard's "Overdue
  /// Tasks" tile): 'All' | 'Open' | 'Overdue' | 'Done'.
  final String? initialFilter;
  const TasksScreen({super.key, this.initialFilter});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String _query = '';
  String _filter = 'All';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFilter != null) _filter = widget.initialFilter!;
    _load();
  }

  bool _isOverdue(Map<String, dynamic> t) {
    return isTaskOverdue(
      status: t['status']?.toString(),
      dueDate: t['due_date'] == null ? null : DateTime.tryParse(t['due_date'].toString()),
    );
  }

  List<Map<String, dynamic>> get _visible {
    return _rows.where((t) {
      switch (_filter) {
        case 'Open':
          if (t['status'] == 'done' || t['status'] == 'cancelled') return false;
          break;
        case 'Overdue':
          if (!_isOverdue(t)) return false;
          break;
        case 'Done':
          if (t['status'] != 'done') return false;
          break;
      }
      if (_query.isEmpty) return true;
      return (t['title'] ?? '').toString().toLowerCase().contains(_query.toLowerCase());
    }).toList();
  }

  Color _priorityColor(String p) {
    switch (p) {
      case 'urgent':
        return dangerRed;
      case 'high':
        return warningAmber;
      case 'low':
        return neutralGrey;
      default:
        return brandBlue;
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('tasks').select().order('due_date', ascending: true).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _taskSheet({Map<String, dynamic>? existing}) async {
    if (_submitting) return;
    final title = TextEditingController(text: existing?['title']?.toString() ?? '');
    DateTime? due = existing?['due_date'] != null ? DateTime.tryParse(existing!['due_date'].toString()) : null;
    String priority = existing?['priority']?.toString() ?? 'medium';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Task' : 'Edit Task', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: title, decoration: const InputDecoration(labelText: 'Task title *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: priority,
                  decoration: const InputDecoration(labelText: 'Priority', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'low', child: Text('Low')),
                    DropdownMenuItem(value: 'medium', child: Text('Medium')),
                    DropdownMenuItem(value: 'high', child: Text('High')),
                    DropdownMenuItem(value: 'urgent', child: Text('Urgent')),
                  ],
                  onChanged: (v) => setSheet(() => priority = v ?? 'medium'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(due == null ? 'Pick due date' : dfmt.format(due!)),
                  onPressed: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: due ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (picked != null) setSheet(() => due = picked);
                  },
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      if (title.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Task title is required')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {'title': title.text.trim(), 'due_date': due?.toIso8601String().substring(0, 10), 'priority': priority};
      _submitting = true;
      try {
        if (existing == null) {
          await crm.from('tasks').insert({...payload, 'status': 'open'});
        } else {
          await crm.from('tasks').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      } finally {
        _submitting = false;
      }
    }
  }

  Future<void> _deleteTask(Map<String, dynamic> t) async {
    if (!await confirmDelete(context, 'task')) return;
    try {
      await crm.from('tasks').delete().eq('id', t['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _toggle(Map<String, dynamic> t) async {
    final newStatus = t['status'] == 'done' ? 'open' : 'done';
    try {
      await crm.from('tasks').update({'status': newStatus}).eq('id', t['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: topBar('Tasks'),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _taskSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: Column(
                children: [
                  AppSearchField(hint: 'Search task title', onChanged: (v) => setState(() => _query = v)),
                  const SizedBox(height: 8),
                  FilterChipsRow(options: const ['All', 'Open', 'Overdue', 'Done'], selected: _filter, onSelected: (v) => setState(() => _filter = v)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: visible.isEmpty
                        ? const _EmptyState(icon: Icons.task_alt_outlined, text: 'No tasks match. Tap + to add one.')
                        : ListView.builder(
                            padding: const EdgeInsets.only(top: 4, bottom: 90),
                            itemCount: visible.length,
                            itemBuilder: (context, i) {
                              final t = visible[i];
                              final done = t['status'] == 'done';
                              final overdue = _isOverdue(t);
                              final pColor = _priorityColor(t['priority']?.toString() ?? 'medium');
                              return Container(
                                margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: cardBorder)),
                                child: CheckboxListTile(
                                  value: done,
                                  onChanged: (_) => _toggle(t),
                                  activeColor: brandBlue,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                  controlAffinity: ListTileControlAffinity.leading,
                                  title: Text(
                                    t['title']?.toString() ?? '',
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: textDark, decoration: done ? TextDecoration.lineThrough : null, decorationColor: textMuted),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Row(
                                      children: [
                                        Container(width: 8, height: 8, decoration: BoxDecoration(color: pColor, shape: BoxShape.circle)),
                                        const SizedBox(width: 6),
                                        Text(t['priority']?.toString() ?? '', style: TextStyle(color: pColor, fontSize: 11.5, fontWeight: FontWeight.w600)),
                                        const SizedBox(width: 10),
                                        Text(
                                          t['due_date'] != null ? dfmt.format(DateTime.parse(t['due_date'])) : 'No due date',
                                          style: TextStyle(color: overdue ? dangerRed : textMuted, fontSize: 11.5, fontWeight: overdue ? FontWeight.w700 : FontWeight.w400),
                                        ),
                                        if (overdue) ...[const SizedBox(width: 4), const Icon(Icons.warning_amber, size: 13, color: dangerRed)],
                                      ],
                                    ),
                                  ),
                                  secondary: RecordMenu(onEdit: () => _taskSheet(existing: t), onDelete: () => _deleteTask(t)),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ---------------- PAYMENTS ----------------

class PaymentsScreen extends StatefulWidget {
  /// Opens the list already filtered (e.g. from a Dashboard tile):
  /// 'paid' or 'pending'. Null shows everything.
  final String? initialStatusFilter;
  const PaymentsScreen({super.key, this.initialStatusFilter});
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _submitting = false;
  String? _statusFilter;

  @override
  void initState() {
    super.initState();
    _statusFilter = widget.initialStatusFilter;
    _load();
  }

  List<Map<String, dynamic>> get _visible {
    if (_statusFilter == null) return _rows;
    return _rows.where((p) => (p['payment_status']?.toString() ?? '') == _statusFilter).toList();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('payments').select().order('payment_date', ascending: false).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _paymentSheet({Map<String, dynamic>? existing}) async {
    if (_submitting) return;
    final amount = TextEditingController(text: existing?['amount']?.toString() ?? '');
    final ref = TextEditingController(text: existing?['transaction_reference']?.toString() ?? '');
    String method = existing?['payment_method']?.toString() ?? 'cash';
    String status = existing?['payment_status']?.toString() ?? 'paid';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Payment' : 'Edit Payment', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: method,
                  decoration: const InputDecoration(labelText: 'Method', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'upi', child: Text('UPI')),
                    DropdownMenuItem(value: 'bank_transfer', child: Text('Bank Transfer')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) => setSheet(() => method = v ?? 'cash'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'paid', child: Text('Paid')),
                    DropdownMenuItem(value: 'pending', child: Text('Pending')),
                    DropdownMenuItem(value: 'partial', child: Text('Partial')),
                    DropdownMenuItem(value: 'refunded', child: Text('Refunded')),
                  ],
                  onChanged: (v) => setSheet(() => status = v ?? 'paid'),
                ),
                const SizedBox(height: 10),
                TextField(controller: ref, decoration: const InputDecoration(labelText: 'Reference (optional)', border: OutlineInputBorder())),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      if (parsePositiveAmount(amount.text) == null) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a valid amount')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {
        'amount': double.tryParse(amount.text.trim()) ?? 0,
        'payment_method': method,
        'payment_status': status,
        'transaction_reference': ref.text.trim(),
      };
      _submitting = true;
      try {
        if (existing == null) {
          await crm.from('payments').insert(payload);
        } else {
          await crm.from('payments').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      } finally {
        _submitting = false;
      }
    }
  }

  Future<void> _deletePayment(Map<String, dynamic> p) async {
    if (!await confirmDelete(context, 'payment')) return;
    try {
      await crm.from('payments').delete().eq('id', p['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(title: const Text('Payments'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _paymentSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: Column(
                children: [
                  if (_statusFilter != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: brandBlue.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
                        child: Row(
                          children: [
                            const Icon(Icons.filter_alt, size: 16, color: brandBlue),
                            const SizedBox(width: 6),
                            Expanded(child: Text('Showing: ${_statusFilter == 'paid' ? 'Payments Received' : 'Pending Payments'}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: brandBlue))),
                            GestureDetector(onTap: () => setState(() => _statusFilter = null), child: const Text('Clear', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: brandBlue))),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: visible.isEmpty
                        ? const _EmptyState(icon: Icons.payments_outlined, text: 'No payments recorded yet.')
                        : ListView.builder(
                            padding: const EdgeInsets.only(top: 12, bottom: 90),
                            itemCount: visible.length,
                            itemBuilder: (context, i) {
                              final p = visible[i];
                              final amt = (p['amount'] as num?)?.toDouble() ?? 0;
                              return ListRowCard(
                                leading: const InitialAvatar(text: '₹', color: successGreen),
                                title: currency.format(amt),
                                subtitle: '${p['payment_method'] ?? ''} · ${p['payment_date'] ?? ''}',
                                onTap: () => _paymentSheet(existing: p),
                                trailingTop: StatusPill(p['payment_status']?.toString() ?? ''),
                                trailingBottom: RecordMenu(onEdit: () => _paymentSheet(existing: p), onDelete: () => _deletePayment(p)),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ---------------- EXPENSES ----------------

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});
  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('expenses').select().order('expense_date', ascending: false).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _expenseSheet({Map<String, dynamic>? existing}) async {
    if (_submitting) return;
    final category = TextEditingController(text: existing?['category']?.toString() ?? '');
    final desc = TextEditingController(text: existing?['description']?.toString() ?? '');
    final amount = TextEditingController(text: existing?['amount']?.toString() ?? '');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(existing == null ? 'Add Expense' : 'Edit Expense', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(controller: category, decoration: const InputDecoration(labelText: 'Category *', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: desc, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount *', border: OutlineInputBorder())),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: brandBlue),
                  onPressed: () {
                    if (category.text.trim().isEmpty || parsePositiveAmount(amount.text) == null) {
                      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a category and a valid amount')));
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Save'),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {'category': category.text.trim(), 'description': desc.text.trim(), 'amount': double.tryParse(amount.text.trim()) ?? 0};
      _submitting = true;
      try {
        if (existing == null) {
          await crm.from('expenses').insert(payload);
        } else {
          await crm.from('expenses').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      } finally {
        _submitting = false;
      }
    }
  }

  Future<void> _deleteExpense(Map<String, dynamic> e) async {
    if (!await confirmDelete(context, 'expense')) return;
    try {
      await crm.from('expenses').delete().eq('id', e['id']);
      _load();
    } catch (err) {
      if (mounted) _showError(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expenses'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _expenseSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? const _EmptyState(icon: Icons.receipt_long_outlined, text: 'No expenses recorded yet.')
                  : ListView.builder(
                      padding: const EdgeInsets.only(top: 12, bottom: 90),
                      itemCount: _rows.length,
                      itemBuilder: (context, i) {
                        final e = _rows[i];
                        final amt = (e['amount'] as num?)?.toDouble() ?? 0;
                        return ListRowCard(
                          leading: const InitialAvatar(text: '-', color: dangerRed),
                          title: e['category']?.toString() ?? '',
                          subtitle: '${e['description'] ?? ''} · ${e['expense_date'] ?? ''}',
                          onTap: () => _expenseSheet(existing: e),
                          trailingTop: Text(currency.format(amt), style: const TextStyle(color: dangerRed, fontWeight: FontWeight.w700, fontSize: 14)),
                          trailingBottom: RecordMenu(onEdit: () => _expenseSheet(existing: e), onDelete: () => _deleteExpense(e)),
                        );
                      },
                    ),
            ),
    );
  }
}

// ---------------- STAFF (read-only) ----------------

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('profiles').select().order('created_at', ascending: false);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _addStaffSheet() async {
    final name = TextEditingController();
    final email = TextEditingController();
    final phone = TextEditingController();
    String role = 'telecaller';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        // 30 Dec 2026: owner found these sheets' Save/Apply button sitting
        // right under the phone's own back/home/recents bar -- viewInsets
        // only accounts for the keyboard, never the system nav bar, so add
        // MediaQuery's bottom padding (the safe-area/gesture-bar inset)
        // too, plus a little breathing room.
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 16, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Add Staff', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text('Creates a real login. Only an active super_admin or manager can do this.', style: TextStyle(fontSize: 11.5, color: textMuted)),
                const SizedBox(height: 12),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Full name *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(labelText: 'Role', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'telecaller', child: Text('Telecaller')),
                    DropdownMenuItem(value: 'operations', child: Text('Operations')),
                    DropdownMenuItem(value: 'accounts', child: Text('Accounts')),
                    DropdownMenuItem(value: 'manager', child: Text('Manager')),
                    DropdownMenuItem(value: 'super_admin', child: Text('Super Admin')),
                  ],
                  onChanged: (v) => setSheet(() => role = v ?? 'telecaller'),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      if (name.text.trim().isEmpty || email.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Name and email are required')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Create login'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    if (!mounted) return;
    showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
    try {
      // Calls the create-staff Supabase Edge Function — it holds the
      // service-role key server-side and re-checks the caller's own
      // role itself, so this client never sees or needs that key.
      final res = await supabase.functions.invoke('create-staff', body: {
        'full_name': name.text.trim(),
        'email': email.text.trim(),
        'phone': phone.text.trim(),
        'role': role,
      });
      if (mounted) Navigator.pop(context); // close spinner
      final data = res.data;
      if (res.status != 200 || data == null || data['temp_password'] == null) {
        final err = (data is Map ? data['error']?.toString() : null) ?? 'Could not create the staff login (status ${res.status}).';
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err), backgroundColor: Colors.red));
        return;
      }
      _load();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Staff login created'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${data['full_name']} (${data['email']})'),
              const SizedBox(height: 8),
              const Text('One-time temporary password — share it securely and have them change it after first login:', style: TextStyle(fontSize: 12, color: textMuted)),
              const SizedBox(height: 6),
              SelectableText(data['temp_password'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: brandBlue)),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
        ),
      );
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop(); // close spinner if still open
        _showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Staff'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: _addStaffSheet, child: const Icon(Icons.person_add_alt_1, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.only(top: 12, bottom: 24),
                children: [
                  if (_rows.isEmpty)
                    const _EmptyState(icon: Icons.badge_outlined, text: 'No staff found.')
                  else
                    ...List.generate(_rows.length, (i) {
                      final s = _rows[i];
                      final active = s['active'] == true;
                      return ListRowCard(
                        leading: InitialAvatar(text: s['full_name']?.toString() ?? '?', color: active ? successGreen : neutralGrey),
                        title: s['full_name']?.toString() ?? '',
                        subtitle: s['email']?.toString(),
                        trailingTop: StatusPill((s['role']?.toString() ?? '').replaceAll('_', ' '), color: brandBlue),
                        trailingBottom: StatusPill(active ? 'Active' : 'Inactive', color: active ? successGreen : neutralGrey),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}

// ---------------- DOCUMENTS / KYC ----------------

const documentTypes = [
  'owner_aadhaar',
  'owner_pan',
  'tenant_aadhaar',
  'tenant_pan',
  'property_document',
  'supporting_document',
  'agreement_draft',
  'registered_agreement',
];

String documentTypeLabel(String t) {
  switch (t) {
    case 'owner_aadhaar':
      return 'Owner Aadhaar';
    case 'owner_pan':
      return 'Owner PAN';
    case 'tenant_aadhaar':
      return 'Tenant Aadhaar';
    case 'tenant_pan':
      return 'Tenant PAN';
    case 'property_document':
      return 'Property Document';
    case 'supporting_document':
      return 'Supporting Document';
    case 'agreement_draft':
      return 'Agreement Draft';
    case 'registered_agreement':
      return 'Registered Agreement';
    default:
      return t;
  }
}

class CustomerPickerScreen extends StatefulWidget {
  const CustomerPickerScreen({super.key});
  @override
  State<CustomerPickerScreen> createState() => _CustomerPickerScreenState();
}

class _CustomerPickerScreenState extends State<CustomerPickerScreen> {
  List<Map<String, dynamic>> _all = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await crm.from('customers').select('id, full_name, mobile, customer_type').order('full_name').limit(500);
      setState(() {
        _all = List<Map<String, dynamic>>.from(data);
        _filtered = _all;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  void _filter(String q) {
    setState(() {
      _filtered = _all.where((c) {
        final name = (c['full_name'] ?? '').toString().toLowerCase();
        final mobile = (c['mobile'] ?? '').toString();
        return name.contains(q.toLowerCase()) || mobile.contains(q);
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Select Customer'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                AppSearchField(hint: 'Search by name or mobile', onChanged: _filter),
                const SizedBox(height: 8),
                Expanded(
                  child: _filtered.isEmpty
                      ? const _EmptyState(icon: Icons.people_outline, text: 'No customers found.')
                      : ListView.builder(
                          padding: const EdgeInsets.only(top: 4, bottom: 24),
                          itemCount: _filtered.length,
                          itemBuilder: (context, i) {
                            final c = _filtered[i];
                            return ListRowCard(
                              leading: InitialAvatar(text: c['full_name']?.toString() ?? '?'),
                              title: c['full_name']?.toString() ?? '',
                              subtitle: '${c['mobile'] ?? ''} · ${c['customer_type'] ?? ''}',
                              trailingTop: const Icon(Icons.chevron_right, color: textMuted),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => CustomerDocumentsScreen(customerId: c['id'].toString(), customerName: c['full_name']?.toString() ?? '')),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class CustomerDocumentsScreen extends StatefulWidget {
  final String customerId;
  final String customerName;
  const CustomerDocumentsScreen({super.key, required this.customerId, required this.customerName});
  @override
  State<CustomerDocumentsScreen> createState() => _CustomerDocumentsScreenState();
}

class _CustomerDocumentsScreenState extends State<CustomerDocumentsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('documents').select().eq('customer_id', widget.customerId).order('created_at', ascending: false);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    String type = documentTypes.first;
    final chosenType = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Document type', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  items: documentTypes.map((t) => DropdownMenuItem(value: t, child: Text(documentTypeLabel(t)))).toList(),
                  onChanged: (v) => setSheet(() => type = v ?? documentTypes.first),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(style: FilledButton.styleFrom(backgroundColor: brandBlue), onPressed: () => Navigator.pop(ctx, type), child: const Text('Continue')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosenType == null || !mounted) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.camera_alt), title: const Text('Take photo'), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
            ListTile(leading: const Icon(Icons.photo_library), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final picked = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 70);
      if (picked == null) return;
      setState(() => _uploading = true);
      final bytes = await picked.readAsBytes();
      final path = '${widget.customerId}/${chosenType}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await supabase.storage.from('documents').uploadBinary(path, Uint8List.fromList(bytes), fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
      await crm.from('documents').insert({
        'customer_id': widget.customerId,
        'document_type': chosenType,
        'storage_path': path,
        'verification_status': 'pending',
        'uploaded_by': supabase.auth.currentUser?.id,
      });
      setState(() => _uploading = false);
      _load();
    } catch (e) {
      setState(() => _uploading = false);
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _view(Map<String, dynamic> d) async {
    try {
      final url = await supabase.storage.from('documents').createSignedUrl(d['storage_path'].toString(), 3600);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => DocumentViewerScreen(url: url, title: documentTypeLabel(d['document_type']?.toString() ?? ''))));
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> d) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: ['pending', 'verified', 'rejected']
              .map((s) => ListTile(title: Text(s), trailing: d['verification_status'] == s ? const Icon(Icons.check, color: brandBlue) : null, onTap: () => Navigator.pop(ctx, s)))
              .toList(),
        ),
      ),
    );
    if (chosen != null && chosen != d['verification_status']) {
      try {
        await crm.from('documents').update({'verification_status': chosen}).eq('id', d['id']);
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  Future<void> _delete(Map<String, dynamic> d) async {
    if (!await confirmDelete(context, 'document')) return;
    try {
      await supabase.storage.from('documents').remove([d['storage_path'].toString()]);
      await crm.from('documents').delete().eq('id', d['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.customerName), backgroundColor: brandBlue, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton(
        backgroundColor: brandBlue,
        onPressed: _uploading ? null : _upload,
        child: _uploading ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.upload_file, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? const _EmptyState(icon: Icons.folder_shared_outlined, text: 'No documents yet. Tap the upload button to add Aadhaar, PAN or property papers.')
                  : ListView.builder(
                      padding: const EdgeInsets.only(top: 12, bottom: 90),
                      itemCount: _rows.length,
                      itemBuilder: (context, i) {
                        final d = _rows[i];
                        final status = d['verification_status']?.toString() ?? 'pending';
                        return ListRowCard(
                          leading: const InitialAvatar(text: 'D', color: brandBlue),
                          title: documentTypeLabel(d['document_type']?.toString() ?? ''),
                          subtitle: d['created_at'] != null ? dfmt.format(DateTime.parse(d['created_at']).toLocal()) : null,
                          onTap: () => _view(d),
                          trailingTop: GestureDetector(onTap: () => _setStatus(d), child: StatusPill(status)),
                          trailingBottom: IconButton(
                            icon: const Icon(Icons.delete_outline, color: dangerRed, size: 20),
                            onPressed: () => _delete(d),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

class DocumentViewerScreen extends StatelessWidget {
  final String url;
  final String title;
  const DocumentViewerScreen({super.key, required this.url, required this.title});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), backgroundColor: brandBlue, foregroundColor: Colors.white),
      backgroundColor: Colors.black,
      body: Center(
        child: InteractiveViewer(
          child: Image.network(
            url,
            loadingBuilder: (ctx, child, progress) => progress == null ? child : const CircularProgressIndicator(color: Colors.white),
            errorBuilder: (ctx, err, st) => const Padding(padding: EdgeInsets.all(24), child: Text('Could not load this document.', style: TextStyle(color: Colors.white))),
          ),
        ),
      ),
    );
  }
}

// ---------------- REPORTS (basic) ----------------

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  bool _loading = true;
  Map<String, dynamic> _r = {};
  List<MapEntry<String, int>> _leadsByStatus = [];
  List<MapEntry<String, int>> _leadsByLocality = [];
  List<MapEntry<String, double>> _collectionByMethod = [];
  String _reportText = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final todayStr = DateTime.now().toIso8601String().substring(0, 10);
      final monthStart = DateTime(DateTime.now().year, DateTime.now().month, 1).toIso8601String().substring(0, 10);

      final newLeadsToday = await crm.from('leads').select('id').gte('created_at', todayStr).count(CountOption.exact);
      final convertedTotal = await crm.from('leads').select('id').eq('status', 'Converted').count(CountOption.exact);
      final totalLeads = await crm.from('leads').select('id').count(CountOption.exact);

      final leadRows = List<Map<String, dynamic>>.from(
        await crm.from('leads').select('status, customers(locality)'),
      );
      final paymentsRows = List<Map<String, dynamic>>.from(
        await crm.from('payments').select('amount, payment_status, payment_date, payment_method'),
      );
      final expensesRows = List<Map<String, dynamic>>.from(await crm.from('expenses').select('amount, expense_date'));

      double todayCollection = 0, monthCollection = 0, monthExpense = 0, todayExpense = 0;
      final methodCollection = <String, double>{};
      for (final p in paymentsRows) {
        if (p['payment_status'] != 'paid') continue;
        final amt = (p['amount'] as num?)?.toDouble() ?? 0;
        final d = p['payment_date']?.toString() ?? '';
        if (d == todayStr) todayCollection += amt;
        if (d.compareTo(monthStart) >= 0) {
          monthCollection += amt;
          final method = (p['payment_method']?.toString().trim().isEmpty ?? true) ? 'Not specified' : p['payment_method'].toString();
          methodCollection[method] = (methodCollection[method] ?? 0) + amt;
        }
      }
      for (final e in expensesRows) {
        final amt = (e['amount'] as num?)?.toDouble() ?? 0;
        final d = e['expense_date']?.toString() ?? '';
        if (d == todayStr) todayExpense += amt;
        if (d.compareTo(monthStart) >= 0) monthExpense += amt;
      }

      final statusCounts = <String, int>{};
      final localityCounts = <String, int>{};
      for (final l in leadRows) {
        final st = (l['status']?.toString() ?? 'Unknown');
        statusCounts[st] = (statusCounts[st] ?? 0) + 1;
        final customerData = l['customers'];
        final loc = (customerData is Map ? customerData['locality']?.toString().trim() : null) ?? '';
        if (loc.isNotEmpty) localityCounts[loc] = (localityCounts[loc] ?? 0) + 1;
      }
      final leadsByStatus = statusCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final leadsByLocality = localityCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final collectionByMethod = methodCollection.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

      final summary = {
        'New leads today': newLeadsToday.count,
        'Lead conversion rate': totalLeads.count == 0 ? '0%' : '${(convertedTotal.count * 100 / totalLeads.count).toStringAsFixed(0)}%',
        "Today's collection": currency.format(todayCollection),
        "Today's expenses": currency.format(todayExpense),
        'This month collection': currency.format(monthCollection),
        'This month expenses': currency.format(monthExpense),
        'This month profit': currency.format(monthCollection - monthExpense),
      };

      final buf = StringBuffer();
      buf.writeln('Rento — Business Report');
      buf.writeln(DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now()));
      buf.writeln('');
      buf.writeln('SUMMARY');
      for (final e in summary.entries) {
        buf.writeln('${e.key}: ${e.value}');
      }
      buf.writeln('');
      buf.writeln('LEADS BY STATUS');
      for (final e in leadsByStatus) {
        buf.writeln('${e.key}: ${e.value}');
      }
      if (leadsByLocality.isNotEmpty) {
        buf.writeln('');
        buf.writeln('LEADS BY LOCALITY (top areas)');
        for (final e in leadsByLocality.take(10)) {
          buf.writeln('${e.key}: ${e.value}');
        }
      }
      if (collectionByMethod.isNotEmpty) {
        buf.writeln('');
        buf.writeln('THIS MONTH COLLECTION BY PAYMENT METHOD');
        for (final e in collectionByMethod) {
          buf.writeln('${e.key}: ${currency.format(e.value)}');
        }
      }

      setState(() {
        _r = summary;
        _leadsByStatus = leadsByStatus;
        _leadsByLocality = leadsByLocality;
        _collectionByMethod = collectionByMethod;
        _reportText = buf.toString();
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _shareReport() async {
    if (_reportText.isEmpty) return;
    await SharePlus.instance.share(ShareParams(text: _reportText, subject: 'Rento Report'));
  }

  Widget _sectionCard(String title, List<Widget> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: cardBorder)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: textMuted)),
          const SizedBox(height: 8),
          ...rows,
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(k, style: const TextStyle(fontSize: 13.5, color: textDark, fontWeight: FontWeight.w500))),
            Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: brandBlue)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        backgroundColor: brandBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Share report',
            onPressed: _loading ? null : _shareReport,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _sectionCard('SUMMARY', _r.entries.map((e) => _kv(e.key, '${e.value}')).toList()),
                  _sectionCard('LEADS BY STATUS', _leadsByStatus.map((e) => _kv(e.key, '${e.value}')).toList()),
                  _sectionCard('LEADS BY LOCALITY (TOP AREAS)', _leadsByLocality.take(10).map((e) => _kv(e.key, '${e.value}')).toList()),
                  _sectionCard(
                    'THIS MONTH COLLECTION BY PAYMENT METHOD',
                    _collectionByMethod.map((e) => _kv(e.key, currency.format(e.value))).toList(),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Tap the share icon (top-right) to send this full report via WhatsApp, email, or any app.',
                    style: TextStyle(color: textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
    );
  }
}

// ---------------- MORE ----------------

/// 30 Dec 2026: owner asked for "More"'s options to come out of the bottom
/// tab bar and live behind a hamburger icon at the top-left instead, so the
/// bottom bar only has the 4 screens he actually switches between. Same
/// tile list and same destinations as MoreScreen below (kept as-is,
/// unused for now, in case a full-page version is wanted again) -- this is
/// just that same list wrapped as a Drawer, opened from the hamburger icon
/// every Scaffold with a drawer gets automatically on its AppBar.
class AppDrawer extends StatefulWidget {
  const AppDrawer({super.key});
  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends State<AppDrawer> {
  String _versionLabel = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _versionLabel = 'App version v${info.version} (build ${info.buildNumber})');
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String label, Widget destination, {bool danger = false}) {
      final color = danger ? dangerRed : brandBlue;
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: () {
              Navigator.pop(context); // close the drawer first, then open the screen
              Navigator.push(context, instantRoute(destination));
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: cardBorder)),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: danger ? dangerRed : textDark))),
                  if (!danger) const Icon(Icons.chevron_right, color: textMuted),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: Text('Rento', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: brandBlue)),
            ),
            tile(Icons.calculate_outlined, 'Fee Calculator', const FeeCalculatorScreen()),
            tile(Icons.apartment_outlined, 'Properties', const PropertiesScreen()),
            tile(Icons.contacts_outlined, 'Acquisition Contacts', const AcquisitionScreen()),
            tile(Icons.task_alt, 'Tasks', const TasksScreen()),
            tile(Icons.payments, 'Payments', const PaymentsScreen()),
            tile(Icons.receipt_long, 'Expenses', const ExpensesScreen()),
            tile(Icons.folder_shared, 'Documents / KYC', const CustomerPickerScreen()),
            tile(Icons.bar_chart, 'Reports', const ReportsScreen()),
            tile(Icons.chat_bubble_outline, 'WhatsApp Settings', const WhatsAppSettingsScreen()),
            tile(Icons.smart_toy_outlined, 'RENTO AI Settings', const AiSettingsScreen()),
            tile(Icons.ios_share, 'Export All Data', const ExportDataScreen()),
            tile(Icons.upload_file_outlined, 'Bulk Upload', const BulkUploadChooserScreen()),
            const SizedBox(height: 8),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () {
                    Navigator.pop(context);
                    supabase.auth.signOut();
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: cardBorder)),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: dangerRed.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.logout, color: dangerRed, size: 20),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(child: Text('Log out', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: dangerRed))),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_versionLabel.isNotEmpty)
              Center(child: Text(_versionLabel, style: const TextStyle(color: textMuted, fontSize: 11.5))),
          ],
        ),
      ),
    );
  }
}

class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});
  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  String _versionLabel = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _versionLabel = 'App version v${info.version} (build ${info.buildNumber})');
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String label, VoidCallback onTap, {bool danger = false}) {
      final color = danger ? dangerRed : brandBlue;
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: cardBorder)),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: danger ? dangerRed : textDark))),
                  if (!danger) const Icon(Icons.chevron_right, color: textMuted),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: topBar('More'),
      body: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          tile(Icons.calculate_outlined, 'Fee Calculator', () => Navigator.push(context, instantRoute(const FeeCalculatorScreen()))),
          tile(Icons.apartment_outlined, 'Properties', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PropertiesScreen()))),
          tile(Icons.contacts_outlined, 'Acquisition Contacts', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AcquisitionScreen()))),
          tile(Icons.task_alt, 'Tasks', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TasksScreen()))),
          tile(Icons.payments, 'Payments', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PaymentsScreen()))),
          tile(Icons.receipt_long, 'Expenses', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesScreen()))),
          // 28 Dec 2026: owner said he's a single-person user and wants
          // unwanted features off the menu for a simpler workflow -- Staff
          // management is the clearest single-person-irrelevant one (it's
          // for assigning/managing other team members' logins), so hidden
          // here first as the safest, most obvious pick. The screen and its
          // code are untouched, just not reachable from this menu -- easy to
          // bring back with one line if ever needed.
          tile(Icons.folder_shared, 'Documents / KYC', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerPickerScreen()))),
          tile(Icons.bar_chart, 'Reports', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen()))),
          tile(Icons.chat_bubble_outline, 'WhatsApp Settings', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WhatsAppSettingsScreen()))),
          tile(Icons.smart_toy_outlined, 'RENTO AI Settings', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiSettingsScreen()))),
          tile(Icons.ios_share, 'Export All Data', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExportDataScreen()))),
          tile(Icons.upload_file_outlined, 'Bulk Upload', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BulkUploadChooserScreen()))),
          const SizedBox(height: 8),
          tile(Icons.logout, 'Log out', () => supabase.auth.signOut(), danger: true),
          const SizedBox(height: 16),
          if (_versionLabel.isNotEmpty)
            Center(child: Text(_versionLabel, style: const TextStyle(color: textMuted, fontSize: 11.5))),
        ],
      ),
    );
  }
}

// ---------------- EXPORT ALL DATA ----------------

/// Every rent_crm table the app itself reads/writes — kept as one list so
/// a new table added anywhere else in the app is easy to add here too.
const _exportTables = [
  'customers',
  'leads',
  'acquisition_contacts',
  'agreements',
  'properties',
  'payments',
  'expenses',
  'tasks',
  'documents',
  'import_batches',
  'profiles',
  'settings',
  'ai_settings',
  'ai_conversations',
  'ai_messages',
];

/// One-tap "give me everything" export (12 Dec 2026 request — the owner
/// wanted the CRM's full data in a sheet he could copy). Pulls every table
/// above into one .xlsx workbook, one tab per table, and hands it to the
/// phone's normal share sheet (WhatsApp/Gmail/Drive/Save to phone) — no
/// server-side access needed, since it just runs the same reads the rest
/// of the app already does, with the signed-in device's own connection.
class ExportDataScreen extends StatefulWidget {
  const ExportDataScreen({super.key});
  @override
  State<ExportDataScreen> createState() => _ExportDataScreenState();
}

class _ExportDataScreenState extends State<ExportDataScreen> {
  bool _exporting = false;
  String _status = '';

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _status = 'Starting…';
    });
    try {
      final workbook = xls.Excel.createExcel();
      final skipped = <String>[];

      for (final table in _exportTables) {
        if (mounted) setState(() => _status = 'Reading $table…');
        List<Map<String, dynamic>> rows;
        try {
          rows = List<Map<String, dynamic>>.from(await crm.from(table).select());
        } catch (e) {
          skipped.add(table);
          continue;
        }

        // Excel sheet names can't exceed 31 characters — every one of our
        // table names is already short, but guard anyway in case a table
        // is renamed/added later.
        final sheetName = table.length > 31 ? table.substring(0, 31) : table;
        final sheet = workbook[sheetName];

        if (rows.isEmpty) {
          sheet.appendRow([xls.TextCellValue('(no rows)')]);
          continue;
        }

        // Column order: every key any row actually has, in first-seen
        // order, since not every row in a loosely-typed JSONB-backed table
        // necessarily has identical keys.
        final columns = <String>[];
        for (final row in rows) {
          for (final key in row.keys) {
            if (!columns.contains(key)) columns.add(key);
          }
        }

        sheet.appendRow(columns.map((c) => xls.TextCellValue(c)).toList());
        for (final row in rows) {
          sheet.appendRow(columns.map((c) => xls.TextCellValue(_cellText(row[c]))).toList());
        }
      }

      // The blank starter sheet xls.Excel.createExcel() always includes —
      // drop it so the workbook only shows our own tabs, but only once at
      // least one real table sheet exists (an Excel file can't have zero
      // sheets, so if every single table read failed, leave the blank one
      // in rather than error out on the delete itself).
      if (workbook.sheets.length > 1) {
        for (final name in List<String>.from(workbook.sheets.keys)) {
          if (!_exportTables.contains(name)) workbook.delete(name);
        }
      }

      final bytes = workbook.encode();
      if (bytes == null) throw Exception('Could not build the Excel file');

      if (!mounted) return;
      final dateStamp = DateFormat('dd-MMM-yyyy').format(DateTime.now());
      await Share.shareXFiles(
        [XFile.fromData(Uint8List.fromList(bytes), name: 'RentoCRM-full-export-$dateStamp.xlsx', mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
        text: 'Rento — full data export ($dateStamp)',
      );

      if (mounted) {
        setState(() => _status = skipped.isEmpty ? 'Done — ${_exportTables.length} tables exported.' : 'Done — skipped (no access): ${skipped.join(', ')}');
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _cellText(dynamic value) {
    if (value == null) return '';
    if (value is Map || value is List) return jsonEncode(value);
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Export All Data'),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: bgLight, borderRadius: BorderRadius.circular(12)),
              child: Text(
                'Pulls every table (customers, leads, acquisition contacts, agreements, properties, payments, '
                'expenses, tasks, documents, and more) into one Excel file — one tab per table, every row, every '
                'column exactly as stored. Then opens your phone\'s share sheet — send it to WhatsApp, Gmail, '
                'Google Drive, or just save it — and you (or I, if you send it back here) can copy it into any '
                'spreadsheet.',
                style: const TextStyle(color: textMuted, fontSize: 13, height: 1.4),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: brandBlue, padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: _exporting ? null : _export,
              icon: _exporting
                  ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.ios_share),
              label: Text(_exporting ? 'Exporting…' : 'Export All Data'),
            ),
            if (_status.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(_status, style: const TextStyle(color: textMuted, fontSize: 13)),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------- FEE CALCULATOR ----------------

/// Quick, fully-offline rent agreement fee estimator — same formula as the
/// business's own website calculator (see computeFeeBreakdown in
/// business_logic.dart), so both always agree. Reachable from the Dashboard
/// quick actions and from More, since the owner wants it usable "anywhere,
/// anytime" while talking to a client, with or without signal.
class FeeCalculatorScreen extends StatefulWidget {
  const FeeCalculatorScreen({super.key});
  @override
  State<FeeCalculatorScreen> createState() => _FeeCalculatorScreenState();
}

class _FeeCalculatorScreenState extends State<FeeCalculatorScreen> {
  // Optional, staff-typed only — never auto-filled or guessed, so the
  // shared estimate/PDF never shows a name that wasn't actually given.
  final _customerNameCtrl = TextEditingController();
  // Blank by default (12 Dec 2026 request) — the owner wants to fill in
  // this client's actual rent/deposit and press Calculate, not see a
  // leftover sample figure from the last agreement.
  final _rentCtrl = TextEditingController();
  final _depositCtrl = TextEditingController();
  final _monthsCtrl = TextEditingController(text: '11');
  final _serviceFeeCtrl = TextEditingController(text: '1000');

  // The breakdown/total only ever reflect what was on screen at the last
  // Calculate press (12 Dec 2026 request) — not a live, every-keystroke
  // recalculation. Null until the owner has pressed Calculate at least
  // once; editing a field afterward doesn't hide what's shown, it just
  // goes stale until Calculate is pressed again.
  FeeBreakdown? _calculatedFee;

  // Editable "Estimated Total" (12 Dec 2026 request): the owner often has
  // to match a figure the client has already agreed to pay (e.g. client
  // wants to pay ₹2,600 flat) rather than build up to whatever the normal
  // service fee produces. Typing a new total here backs out the doorstep
  // service fee that makes the breakdown add up to it — government fees
  // (stamp duty/registration/handling) are fixed, so the whole gap/saving
  // is absorbed into the service fee, which is the owner's own profit line.
  // Only applied when the field loses focus/is submitted, so normal typing
  // isn't fought mid-keystroke; kept in sync with the computed total the
  // rest of the time (see build()).
  final _totalCtrl = TextEditingController();
  final _totalFocus = FocusNode();
  bool _multiYear = false;
  int _numYears = 2;
  final List<TextEditingController> _yearRentCtrls = [];
  bool _sharing = false;

  // Duration quick-picks shown as chips next to the Months field — these
  // are the agreement lengths the owner actually books (the standard
  // 11-month leave & license, and a 22-month / 2 x 11-month combined
  // booking). Purely a tap-to-fill convenience; the Months field stays
  // freely editable either way.
  static const _monthQuickPicks = [11, 22];

  // Digits-only input — the simplest reliable way to keep every amount
  // field a valid, non-negative number: there is no keystroke that can
  // produce "-", "abc", or a stray decimal point to begin with, so the
  // calculation below never needs to guess what a malformed value meant.
  static final _digitsOnly = <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly];

  @override
  void initState() {
    super.initState();
    for (final c in [_rentCtrl, _depositCtrl, _monthsCtrl, _serviceFeeCtrl, _customerNameCtrl]) {
      c.addListener(() => setState(() {}));
    }
    // 15 Dec 2026 (second request): owner's own service fee is NOT a fixed
    // number — it's whatever the client actually agrees to pay minus the
    // fixed government fees, and that's his real profit on the job (varies
    // 700/1000/1200 etc. deal to deal). So as he types a new total, he needs
    // to see what that leaves for the doorstep service IMMEDIATELY, not only
    // after tapping away — rebuild on every keystroke here for that.
    _totalCtrl.addListener(() => setState(() {}));
    _syncYearControllers();
    _totalFocus.addListener(() {
      if (_totalFocus.hasFocus) {
        // Select the whole existing number on tap, so the owner's first
        // keystroke replaces it instead of landing in the middle/end and
        // concatenating onto whatever was already there (12 Dec 2026 bug —
        // a stray extra digit while editing silently turned "service fee"
        // into a 7-8 digit garbage amount with no warning).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _totalFocus.hasFocus) {
            _totalCtrl.selection = TextSelection(baseOffset: 0, extentOffset: _totalCtrl.text.length);
          }
        });
      } else {
        _applyTotalOverride();
      }
    });
  }

  // A real total for this business (small doorstep agreement fees) is
  // never going to run into lakhs — this is a sanity ceiling, not a real
  // business limit, purely to catch a mistyped/stuck-key entry (like
  // "24999775") before it silently turns into a giant, obviously-wrong
  // "profit" with no warning. Comfortably above any real total/rent this
  // business actually sees.
  static const _maxSaneTotal = 100000;

  /// Backs out the doorstep service fee from a manually typed total:
  /// serviceFee = enteredTotal − governmentTotal (government fees don't
  /// change with the service fee, so this is always well-defined). If the
  /// owner types a total below the government fees themselves, there's no
  /// valid service fee for it — clamp to ₹0 and tell them, rather than
  /// silently going negative. An implausibly huge entry (typo/stuck key)
  /// is rejected the same way, rather than silently accepted.
  void _applyTotalOverride() {
    // The total field only shows/works once something has been calculated
    // (hidden until then) — nothing to apply against otherwise.
    final current = _calculatedFee;
    if (current == null) return;

    final entered = int.tryParse(_totalCtrl.text.trim());
    if (entered == null) {
      setState(() => _totalCtrl.text = '${current.grandTotal}'); // invalid/empty — revert
      return;
    }
    if (entered > _maxSaneTotal) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_inr(entered)} looks too high for a total — please check and re-enter')),
      );
      setState(() => _totalCtrl.text = '${current.grandTotal}'); // revert, nothing changed
      return;
    }
    final govTotal = current.governmentTotal;
    final newServiceFee = entered - govTotal;
    if (newServiceFee < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Total can\'t be less than government fees (${_inr(govTotal)})')),
      );
      setState(() {
        _serviceFeeCtrl.text = '0';
        _totalCtrl.text = '$govTotal';
        _calculatedFee = FeeBreakdown(
          stampDuty: current.stampDuty,
          registrationFee: current.registrationFee,
          documentHandlingCharges: current.documentHandlingCharges,
          governmentTotal: current.governmentTotal,
          serviceFee: 0,
          grandTotal: govTotal,
        );
      });
      return;
    }
    setState(() {
      _serviceFeeCtrl.text = '$newServiceFee';
      _calculatedFee = FeeBreakdown(
        stampDuty: current.stampDuty,
        registrationFee: current.registrationFee,
        documentHandlingCharges: current.documentHandlingCharges,
        governmentTotal: current.governmentTotal,
        serviceFee: newServiceFee,
        grandTotal: entered,
      );
    });
  }

  /// Runs the calculation from whatever's currently in the Agreement
  /// Details fields and reveals the Fee Breakdown + Estimated Total (12
  /// Dec 2026 request — only on pressing Calculate, not live on every
  /// keystroke). Requires rent/deposit (or each year's rent, for a
  /// multi-year agreement) to actually be filled in first.
  void _calculate() {
    final missingSingle = !_multiYear && _rentCtrl.text.trim().isEmpty;
    final missingMultiYear = _multiYear && _yearRentCtrls.any((c) => c.text.trim().isEmpty);
    if (missingSingle || missingMultiYear || _depositCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rent aur Deposit dono bharo')),
      );
      return;
    }
    // 15 Dec 2026: wrapped in try/catch — if any field somehow holds a value
    // that the math can't handle, show a plain error instead of letting an
    // uncaught exception leave the Fee Breakdown/Total area blank/white with
    // nothing on screen explaining why.
    try {
      final f = _fee;
      setState(() {
        _calculatedFee = f;
        _totalCtrl.text = '${f.grandTotal}';
      });
      // Jump straight into the Total field with the keypad already open and
      // the number pre-selected (15 Dec 2026 request) — one less tap to
      // override the total right after calculating, instead of having to
      // scroll down and tap the ₹ amount first.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) FocusScope.of(context).requestFocus(_totalFocus);
      });
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  void _syncYearControllers() {
    while (_yearRentCtrls.length < _numYears) {
      final c = TextEditingController(text: _rentCtrl.text);
      c.addListener(() => setState(() {}));
      _yearRentCtrls.add(c);
    }
    while (_yearRentCtrls.length > _numYears) {
      _yearRentCtrls.removeLast().dispose();
    }
  }

  @override
  void dispose() {
    _customerNameCtrl.dispose();
    _rentCtrl.dispose();
    _depositCtrl.dispose();
    _monthsCtrl.dispose();
    _serviceFeeCtrl.dispose();
    _totalCtrl.dispose();
    _totalFocus.dispose();
    for (final c in _yearRentCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  double _num(TextEditingController c) => double.tryParse(c.text.trim()) ?? 0;

  /// What the doorstep service fee (the owner's own profit — government fees
  /// are fixed and never his to keep) would be RIGHT NOW if the Total field's
  /// current typed text were committed, given [current]'s government total.
  /// Live — recomputed on every keystroke via the _totalCtrl listener in
  /// initState — so the owner sees his profit update as he types, not only
  /// after he taps away (15 Dec 2026 second request). Clamped at 0 (never
  /// shows a negative "profit"); returns null while the field is empty/not a
  /// number, so the UI can fall back to the last committed service fee.
  int? _liveServiceFeePreview(FeeBreakdown current) {
    final entered = int.tryParse(_totalCtrl.text.trim());
    if (entered == null) return null;
    final preview = entered - current.governmentTotal;
    return preview < 0 ? 0 : preview;
  }

  FeeBreakdown get _fee {
    final deposit = _num(_depositCtrl);
    final serviceFee = _num(_serviceFeeCtrl);
    if (_multiYear) {
      final rents = _yearRentCtrls.map(_num).toList();
      return computeFeeBreakdown(yearlyRents: rents, deposit: deposit, serviceFee: serviceFee);
    }
    final months = int.tryParse(_monthsCtrl.text.trim()) ?? 11;
    return computeFeeBreakdown(yearlyRents: [_num(_rentCtrl)], deposit: deposit, serviceFee: serviceFee, monthsPerYear: months);
  }

  String _inr(int n) {
    final s = n.abs().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final posFromEnd = s.length - i;
      if (i > 0 && posFromEnd == 3) buf.write(',');
      if (i > 0 && posFromEnd > 3 && (posFromEnd - 3) % 2 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return '${n < 0 ? '-' : ''}₹$buf';
  }

  String get _customerLine => _customerNameCtrl.text.trim();

  String get _periodLine => _multiYear
      ? _yearRentCtrls.asMap().entries.map((e) => 'Year ${e.key + 1}: ${_inr(_num(e.value).round())}/mo').join(', ')
      : '${_inr(_num(_rentCtrl).round())}/month × ${_monthsCtrl.text.isEmpty ? '0' : _monthsCtrl.text} months';

  String get _breakdownText {
    // Only called from the WhatsApp/Copy/PDF buttons, which are disabled
    // until Calculate has been pressed at least once — so this is safe.
    final f = _calculatedFee!;
    return 'Rent Agreement Fee Estimate\n'
        '${_customerLine.isNotEmpty ? 'For: $_customerLine\n' : ''}'
        'Rent: $_periodLine\n'
        'Deposit: ${_inr(_num(_depositCtrl).round())}\n\n'
        'Stamp duty: ${_inr(f.stampDuty)}\n'
        'Registration fee: ${_inr(f.registrationFee)}\n'
        'Document handling charges: ${_inr(f.documentHandlingCharges)}\n'
        'Government fees total: ${_inr(f.governmentTotal)}\n'
        'Doorstep service: ${_inr(f.serviceFee)}\n'
        'Estimated total: ${_inr(f.grandTotal)}\n\n'
        '(Estimate — exact government amount confirmed on final draft. Doorstep Rent Agreement Service, Pune — 93562 21329)';
  }

  // ---- actions ----

  Future<void> _shareOnWhatsApp() async {
    // No single phone number belongs to this screen (it isn't tied to one
    // customer record), so this opens WhatsApp's own contact/chat picker
    // with the estimate pre-filled — the standard "share to WhatsApp"
    // pattern — rather than guessing a recipient. Tries WhatsApp Business
    // first, same as every other WhatsApp action in this app.
    setState(() => _sharing = true);
    try {
      final encoded = Uri.encodeComponent(_breakdownText);
      final waBusinessUri = 'whatsapp://send?text=$encoded';
      final waGenericUri = 'https://wa.me/?text=$encoded';
      var opened = false;
      if (Platform.isAndroid) {
        try {
          await AndroidIntent(action: 'action_view', package: whatsappBusinessPackage, data: waBusinessUri).launch();
          opened = true;
        } catch (_) {
          // Business app not installed as a separate app — fall through.
        }
      }
      if (!opened) {
        opened = await launchUrl(Uri.parse(waGenericUri), mode: LaunchMode.externalApplication);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(opened ? 'Opened WhatsApp — nothing is sent until you tap Send there.' : 'Could not open WhatsApp. Is it installed?'),
      ));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _copyBreakdown() async {
    await Clipboard.setData(ClipboardData(text: _breakdownText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied to clipboard')));
  }

  Future<Uint8List> _buildPdfBytes() async {
    // Only called from the PDF button, disabled until Calculate has been
    // pressed at least once — so this is safe.
    final f = _calculatedFee!;
    final doc = pw.Document();
    final blue = PdfColor.fromInt(0xFF2452E8);
    final muted = PdfColor.fromInt(0xFF6B7280);
    final border = PdfColor.fromInt(0xFFE7EAF3);

    pw.Widget feeRow(String label, String value, {bool bold = false}) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: pw.TextStyle(fontSize: bold ? 13 : 11, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
            pw.Text(value, style: pw.TextStyle(fontSize: bold ? 13 : 11, fontWeight: pw.FontWeight.bold, color: bold ? blue : PdfColors.black)),
          ],
        ),
      );
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text('Doorstep Rent Agreement Service', style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: blue)),
                  pw.SizedBox(height: 2),
                  pw.Text('Pune · 93562 21329', style: pw.TextStyle(fontSize: 10, color: muted)),
                ]),
                pw.Text(DateFormat('dd MMM yyyy').format(DateTime.now()), style: pw.TextStyle(fontSize: 10, color: muted)),
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Container(height: 1, color: border),
            pw.SizedBox(height: 18),
            pw.Text('Rent Agreement Fee Estimate', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            if (_customerLine.isNotEmpty) ...[
              feeRow('Customer', _customerLine),
              pw.SizedBox(height: 4),
            ],
            feeRow('Rent', _periodLine),
            feeRow('Deposit', _inr(_num(_depositCtrl).round())),
            pw.SizedBox(height: 14),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: border), borderRadius: pw.BorderRadius.circular(8)),
              child: pw.Column(children: [
                feeRow('Stamp duty', _inr(f.stampDuty)),
                feeRow('Registration fee', _inr(f.registrationFee)),
                feeRow('Document handling charges', _inr(f.documentHandlingCharges)),
                pw.Divider(color: border),
                feeRow('Government fees total', _inr(f.governmentTotal)),
                feeRow('Doorstep service', _inr(f.serviceFee)),
                pw.Divider(color: border),
                feeRow('Estimated total', _inr(f.grandTotal), bold: true),
              ]),
            ),
            pw.SizedBox(height: 18),
            pw.Text(
              'This is an estimate. Stamp duty is 0.25% of (total rent for the period + 10% p.a. notional interest '
              'on the refundable deposit); registration and document handling charges are standard flat government fees. '
              'The exact government amount is confirmed on the final draft/challan.',
              style: pw.TextStyle(fontSize: 9, color: muted),
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  Future<void> _downloadPdf() async {
    setState(() => _sharing = true);
    try {
      final bytes = await _buildPdfBytes();
      await Printing.sharePdf(bytes: bytes, filename: 'rent-agreement-fee-estimate.pdf');
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  // ---- UI pieces ----

  Widget _sectionCard({required String title, IconData? icon, required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: cardBorder)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            if (icon != null) ...[Icon(icon, size: 18, color: brandBlue), const SizedBox(width: 8)],
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: textDark)),
          ]),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _numField(String label, TextEditingController ctrl, {bool enabled = true, String? hintText}) {
    return TextField(
      controller: ctrl,
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(),
      inputFormatters: _digitsOnly,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        isDense: true,
        filled: true,
        fillColor: enabled ? bgLight : cardBorder.withOpacity(0.3),
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false, bool muted = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: muted ? textMuted : textDark, fontSize: bold ? 15.5 : 14)),
          Text(value, style: TextStyle(fontWeight: FontWeight.w800, color: bold ? brandBlue : textDark, fontSize: bold ? 15.5 : 14)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Only what was on screen at the last Calculate press — never a live,
    // every-keystroke recomputation (12 Dec 2026 request). Null until the
    // owner has pressed Calculate at least once.
    final f = _calculatedFee;
    if (f != null && !_totalFocus.hasFocus) {
      final computed = '${f.grandTotal}';
      if (_totalCtrl.text != computed) _totalCtrl.text = computed;
    }
    return Scaffold(
      appBar: topBar('Fee Calculator'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        children: [
          Row(children: [
            const Icon(Icons.wifi_off, size: 14, color: textMuted),
            const SizedBox(width: 6),
            const Text('Works fully offline — no internet needed.', style: TextStyle(color: textMuted, fontSize: 12.5)),
          ]),
          const SizedBox(height: 16),

          _sectionCard(
            title: 'Agreement Details',
            icon: Icons.description_outlined,
            children: [
              TextField(
                controller: _customerNameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Customer name (optional)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                  filled: true,
                  fillColor: bgLight,
                ),
              ),
              const SizedBox(height: 12),
              if (!_multiYear) ...[
                _numField('Monthly rent (₹)', _rentCtrl, hintText: 'e.g. 18000'),
                const SizedBox(height: 12),
                _numField('Security deposit (₹)', _depositCtrl, hintText: 'e.g. 32000'),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 130, child: _numField('Duration (months)', _monthsCtrl)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _monthQuickPicks.map((m) {
                        final isSelected = _monthsCtrl.text.trim() == '$m';
                        return ChoiceChip(
                          label: Text('$m mo', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: isSelected ? Colors.white : textDark)),
                          selected: isSelected,
                          onSelected: (_) => setState(() => _monthsCtrl.text = '$m'),
                          selectedColor: brandBlue,
                          backgroundColor: bgLight,
                          showCheckmark: false,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: cardBorder)),
                        );
                      }).toList(),
                    ),
                  ),
                ]),
              ] else ...[
                _numField('Security deposit (₹)', _depositCtrl),
              ],
              const SizedBox(height: 4),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: const Text('Rent changes every year (multi-year agreement)', style: TextStyle(fontSize: 13.5)),
                value: _multiYear,
                onChanged: (v) => setState(() {
                  _multiYear = v ?? false;
                  _syncYearControllers();
                }),
              ),
              if (_multiYear) ...[
                Row(
                  children: [
                    const Text('Number of years:', style: TextStyle(fontSize: 13.5, color: textMuted)),
                    const SizedBox(width: 8),
                    DropdownButton<int>(
                      value: _numYears,
                      items: [2, 3, 4, 5].map((n) => DropdownMenuItem(value: n, child: Text('$n'))).toList(),
                      onChanged: (v) => setState(() {
                        _numYears = v ?? 2;
                        _syncYearControllers();
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (int i = 0; i < _yearRentCtrls.length; i++) ...[
                  _numField('Year ${i + 1} monthly rent (₹) — 11 months', _yearRentCtrls[i]),
                  const SizedBox(height: 12),
                ],
              ],
              const SizedBox(height: 4),
              _numField('Our doorstep service fee (₹) — editable', _serviceFeeCtrl),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: brandBlue, padding: const EdgeInsets.symmetric(vertical: 13)),
                  onPressed: _calculate,
                  child: const Text('Calculate'),
                ),
              ),
            ],
          ),

          // Fee Breakdown + Estimated Total only appear once Calculate has
          // been pressed at least once (12 Dec 2026 request) — not a live,
          // every-keystroke computation shown before the owner has even
          // finished typing the rent/deposit.
          if (f != null) ...[
            const SizedBox(height: 16),

            _sectionCard(
              title: 'Fee Breakdown',
              icon: Icons.receipt_long_outlined,
              children: [
                _row('Stamp duty', _inr(f.stampDuty)),
                _row('Registration fee', _inr(f.registrationFee)),
                _row('Document handling charges', _inr(f.documentHandlingCharges)),
                const Divider(),
                _row('Government fees total', _inr(f.governmentTotal), muted: true),
                _row('Doorstep service', _inr(f.serviceFee)),
              ],
            ),

            const SizedBox(height: 12),

            // Estimated total — the one number that matters most, called out
            // on its own in a filled brand-colour banner rather than buried
            // as just another row in the breakdown card. Editable (12 Dec
            // 2026 request): type the amount the client actually agreed to
            // pay and the doorstep service fee above auto-adjusts to match —
            // government fees stay fixed, so the whole difference lands in
            // the service fee, which is the owner's own profit.
            //
            // Redesigned 15 Dec 2026: `color: brandBlue` is a solid fallback
            // painted first, with the gradient layered on top — if the
            // gradient ever fails to paint on a particular device/GPU, the
            // banner still shows as solid brand-blue instead of turning
            // blank/white and swallowing the white total text with it (the
            // actual white-screen bug the owner hit). The ₹ amount is now a
            // separate white pill so it visibly reads as an editable field
            // rather than plain banner text, and a one-line note underneath
            // spells out exactly what editing it does.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              decoration: BoxDecoration(
                color: brandBlue,
                gradient: const LinearGradient(colors: [brandBlue, brandBlueDark], begin: Alignment.centerLeft, end: Alignment.centerRight),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: brandBlue.withOpacity(0.25), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Text('Estimated Total', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                      GestureDetector(
                        onTap: () => FocusScope.of(context).requestFocus(_totalFocus),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                          child: IntrinsicWidth(
                            child: TextField(
                              controller: _totalCtrl,
                              focusNode: _totalFocus,
                              textAlign: TextAlign.right,
                              keyboardType: const TextInputType.numberWithOptions(),
                              inputFormatters: _digitsOnly,
                              onSubmitted: (_) => _totalFocus.unfocus(),
                              style: const TextStyle(color: brandBlueDark, fontWeight: FontWeight.w900, fontSize: 22),
                              cursorColor: brandBlueDark,
                              decoration: const InputDecoration(
                                prefixText: '₹',
                                prefixStyle: TextStyle(color: brandBlueDark, fontWeight: FontWeight.w900, fontSize: 22),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Live doorstep-service (= owner's own profit) preview — 15
                  // Dec 2026 second request. This is NOT a fixed number for
                  // this business (varies 700/1000/1200 deal to deal — it's
                  // whatever's left after the fixed government fees), so the
                  // owner needs to see it update AS he types the total the
                  // client agreed to, not only after tapping away. No ₹
                  // symbol here on purpose (owner's own request) — it's
                  // meant as a quick glance-and-read number, the currency is
                  // already obvious from the rest of the screen.
                  Builder(builder: (context) {
                    final preview = _liveServiceFeePreview(f) ?? f.serviceFee;
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.14), borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Doorstep service (your profit)', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                          Text('$preview', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  Row(children: [
                    const Icon(Icons.touch_app_outlined, size: 13, color: Colors.white70),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'Tap ₹ to change the total — profit line above updates as you type.',
                        style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.3),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: bgLight, borderRadius: BorderRadius.circular(12)),
            child: const Text(
              'Stamp duty: 0.25% of (total rent for the period + 10% p.a. notional interest on the refundable deposit). '
              'Registration and document handling charges are standard flat government fees for most residential/commercial cases. '
              'This is an estimate — the exact government amount is confirmed on the final draft/challan.',
              style: TextStyle(color: textMuted, fontSize: 11.5, height: 1.4),
            ),
          ),
          const SizedBox(height: 90), // clears the sticky action bar below
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: cardBorder))),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A), padding: const EdgeInsets.symmetric(vertical: 13)),
                  onPressed: (_sharing || _calculatedFee == null) ? null : _shareOnWhatsApp,
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: const Text('WhatsApp'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
                  onPressed: (_sharing || _calculatedFee == null) ? null : _copyBreakdown,
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copy'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: brandBlue, padding: const EdgeInsets.symmetric(vertical: 13)),
                  onPressed: (_sharing || _calculatedFee == null) ? null : _downloadPdf,
                  icon: _sharing
                      ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('PDF'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- WHATSAPP SETTINGS ----------------

class WhatsAppSettingsScreen extends StatefulWidget {
  const WhatsAppSettingsScreen({super.key});
  @override
  State<WhatsAppSettingsScreen> createState() => _WhatsAppSettingsScreenState();
}

class _WhatsAppSettingsScreenState extends State<WhatsAppSettingsScreen> {
  final _numberCtrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  // Acquisition first-touch template editor (11 Dec 2026 request — "let
  // me change it myself" instead of asking for an app update every time
  // the wording needs a tweak). One controller per language, pre-filled
  // with the owner's own saved version if they've customized it, else
  // the built-in default — see defaultAcquisitionTemplate /
  // getAcquisitionTemplates.
  final _mrTemplateCtrl = TextEditingController();
  final _hiTemplateCtrl = TextEditingController();
  final _enTemplateCtrl = TextEditingController();
  final _bannerTemplateCtrl = TextEditingController();
  bool _savingTemplates = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _numberCtrl.dispose();
    _mrTemplateCtrl.dispose();
    _hiTemplateCtrl.dispose();
    _enTemplateCtrl.dispose();
    _bannerTemplateCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final number = await getBusinessWhatsAppNumber(crm);
    final templates = await getAcquisitionTemplates(crm);
    final bannerTemplate = await getCampaignBannerTemplate(crm);
    if (!mounted) return;
    setState(() {
      _numberCtrl.text = number;
      _mrTemplateCtrl.text = _presentOrDefault(templates['mr'], OutreachLanguage.marathi);
      _hiTemplateCtrl.text = _presentOrDefault(templates['hi'], OutreachLanguage.hindi);
      _enTemplateCtrl.text = _presentOrDefault(templates['en'], OutreachLanguage.english);
      _bannerTemplateCtrl.text = campaignBannerMessage(bannerTemplate);
      _loading = false;
    });
  }

  String _presentOrDefault(String? saved, OutreachLanguage lang) =>
      (saved != null && saved.trim().isNotEmpty) ? saved : defaultAcquisitionTemplate(lang);

  Future<void> _save() async {
    final value = _numberCtrl.text.trim();
    if (value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a number first')));
      return;
    }
    setState(() => _saving = true);
    try {
      await setBusinessWhatsAppNumber(crm, value);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
      }
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveTemplates() async {
    for (final ctrl in [_bannerTemplateCtrl, _mrTemplateCtrl, _hiTemplateCtrl, _enTemplateCtrl]) {
      if (ctrl.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Template can\'t be empty — use Reset if unsure')));
        return;
      }
    }
    setState(() => _savingTemplates = true);
    try {
      await setAcquisitionTemplates(crm, {
        'mr': _mrTemplateCtrl.text,
        'hi': _hiTemplateCtrl.text,
        'en': _enTemplateCtrl.text,
      });
      await setCampaignBannerTemplate(crm, _bannerTemplateCtrl.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Templates saved — used from your very next message')));
      }
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _savingTemplates = false);
    }
  }

  void _resetTemplate(TextEditingController ctrl, String defaultText) {
    setState(() => ctrl.text = defaultText);
  }

  Widget _templateEditor(String label, TextEditingController ctrl, String defaultText) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: textDark)),
              TextButton(
                onPressed: () => _resetTemplate(ctrl, defaultText),
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                child: const Text('Reset to default', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: ctrl,
            minLines: 4,
            maxLines: 8,
            style: const TextStyle(fontSize: 13),
            contextMenuBuilder: (context, state) => const SizedBox.shrink(), // 21 Dec 2026: prevent the floating selection toolbar covering the Save button below
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true, contentPadding: EdgeInsets.all(10)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('WhatsApp Settings'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Business WhatsApp number', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: textDark)),
                const SizedBox(height: 8),
                TextField(
                  controller: _numberCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Mobile number', border: OutlineInputBorder(), prefixText: '+91 '),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: _saving ? null : _save,
                    child: _saving ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Save'),
                  ),
                ),
                const SizedBox(height: 28),
                const Divider(),
                const SizedBox(height: 12),
                const Text('New Year banner template', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: textDark)),
                const SizedBox(height: 4),
                const Text(
                  'Sent from Customers with "Send New Year Banner on WhatsApp". '
                  'Every customer gets exactly this text, without their name.',
                  style: TextStyle(fontSize: 12, color: textMuted, height: 1.35),
                ),
                const SizedBox(height: 12),
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset('assets/images/campaign_banner_new_year.png', height: 260),
                  ),
                ),
                const SizedBox(height: 12),
                _templateEditor('Message with banner', _bannerTemplateCtrl, defaultCampaignBannerTemplate),
                const Divider(),
                const SizedBox(height: 12),
                const Text('Acquisition first-touch templates', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: textDark)),
                const SizedBox(height: 4),
                const Text(
                  'Edit the wording for each language below — change anything you like. '
                  'Keep {name} and {property} somewhere in the text: the app fills those in '
                  'automatically with that lead\'s own name and flat details.',
                  style: TextStyle(fontSize: 12, color: textMuted, height: 1.35),
                ),
                const SizedBox(height: 14),
                _templateEditor('Marathi', _mrTemplateCtrl, defaultAcquisitionTemplate(OutreachLanguage.marathi)),
                _templateEditor('Hindi', _hiTemplateCtrl, defaultAcquisitionTemplate(OutreachLanguage.hindi)),
                _templateEditor('English', _enTemplateCtrl, defaultAcquisitionTemplate(OutreachLanguage.english)),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: _savingTemplates ? null : _saveTemplates,
                    child: _savingTemplates
                        ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Save templates'),
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFDE68A))),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.info_outline, size: 18, color: warningAmber),
                        SizedBox(width: 8),
                        Text('About the two WhatsApp accounts', style: TextStyle(fontWeight: FontWeight.w700, color: textDark)),
                      ]),
                      SizedBox(height: 8),
                      Text(
                        'When you tap the WhatsApp button on a Customer, Lead or Agreement, this app '
                        'tries to open WhatsApp Business directly, so your messages to customers always '
                        'go out from the business number, not your personal one.\n\n'
                        'This works reliably if WhatsApp Business is installed as its own separate app '
                        'alongside your personal WhatsApp.\n\n'
                        'If instead your phone runs two WhatsApp accounts through a "Dual Apps" / "Clone '
                        'apps" feature (two copies of the same app), Android has no way for any app, '
                        'including this one, to tell those two copies apart or target one of them. In '
                        'that case WhatsApp will open its own account picker, or regular WhatsApp may '
                        'open instead of Business — if that happens, just confirm you\'re on the Business '
                        'account before sending.\n\n'
                        'This app never sends a message on its own. It only opens WhatsApp with the chat '
                        'ready — you always tap Send yourself.',
                        style: TextStyle(fontSize: 12.5, color: textMuted, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'The number above is kept for reference and for any future WhatsApp Cloud API setup. '
                  'It is not used as the "from" number for the buttons above — those simply open whichever '
                  'WhatsApp account the phone resolves, per the note above.',
                  style: TextStyle(fontSize: 11.5, color: textMuted),
                ),
              ],
            ),
    );
  }
}

// ---------------- RENTO AI SETTINGS ----------------

class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key});
  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _aiEnabled = false;
  bool _autoReplyEnabled = false;
  int _dailyLimit = 200;
  final _faqCtrl = TextEditingController();
  Map<String, dynamic> _kb = {};
  int _todayAiReplies = 0;
  int _handoverCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final row = await crm.from('ai_settings').select().eq('id', true).maybeSingle();
      final since = DateTime.now();
      final startOfDay = DateTime(since.year, since.month, since.day).toIso8601String();
      final sentToday = await crm.from('ai_messages').select('id').eq('sender', 'ai').gte('created_at', startOfDay).count(CountOption.exact);
      final handovers = await crm.from('ai_conversations').select('id').eq('mode', 'human').count(CountOption.exact);
      if (!mounted) return;
      setState(() {
        if (row != null) {
          _aiEnabled = row['ai_enabled'] == true;
          _autoReplyEnabled = row['auto_reply_enabled'] == true;
          _dailyLimit = (row['daily_message_limit'] as num?)?.toInt() ?? 200;
          _kb = Map<String, dynamic>.from(row['knowledge_base'] ?? {});
          _faqCtrl.text = (_kb['faq_text'] ?? '').toString();
        }
        _todayAiReplies = sentToday.count;
        _handoverCount = handovers.count;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      _kb['faq_text'] = _faqCtrl.text.trim();
      await crm.from('ai_settings').update({
        'ai_enabled': _aiEnabled,
        'auto_reply_enabled': _autoReplyEnabled,
        'daily_message_limit': _dailyLimit,
        'knowledge_base': _kb,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', true);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('RENTO AI Settings'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFBFDBFE))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('AI replies sent today: $_todayAiReplies / $_dailyLimit', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(height: 4),
                        Text('Conversations handed over to staff: $_handoverCount', style: const TextStyle(fontSize: 12.5, color: textMuted)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 18),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('RENTO AI — master switch', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Turn this off to stop RENTO AI completely, instantly.'),
                  value: _aiEnabled,
                  activeTrackColor: brandBlue,
                  onChanged: (v) => setState(() => _aiEnabled = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-reply to customers', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('When off, AI logs messages but a staff member replies manually.'),
                  value: _autoReplyEnabled,
                  activeTrackColor: brandBlue,
                  onChanged: _aiEnabled ? (v) => setState(() => _autoReplyEnabled = v) : null,
                ),
                const SizedBox(height: 8),
                const Text('Daily AI message limit', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                Slider(
                  value: _dailyLimit.toDouble(),
                  min: 20,
                  max: 1000,
                  divisions: 49,
                  label: '$_dailyLimit',
                  activeColor: brandBlue,
                  onChanged: (v) => setState(() => _dailyLimit = v.round()),
                ),
                const SizedBox(height: 12),
                const Text('Approved FAQ / business knowledge (used for every AI reply)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                const SizedBox(height: 6),
                TextField(
                  controller: _faqCtrl,
                  maxLines: 10,
                  contextMenuBuilder: (context, state) => const SizedBox.shrink(), // 21 Dec 2026: prevent the floating selection toolbar covering the Save button below
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'e.g. Service areas: Narhe, Dhayari, Katraj... Documents required: Aadhaar + PAN for owner and tenant...\n'
                        'Only put verified facts here — AI will never say anything outside this text.',
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: _saving ? null : _save,
                    child: _saving ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Save'),
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFDE68A))),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.info_outline, size: 18, color: warningAmber),
                        SizedBox(width: 8),
                        Text('Not live yet', style: TextStyle(fontWeight: FontWeight.w700, color: textDark)),
                      ]),
                      SizedBox(height: 8),
                      Text(
                        'RENTO AI will not actually reply to anyone on WhatsApp until the official '
                        'WhatsApp Business Cloud API is connected in Meta Business Manager (phone number '
                        'verification + access token). The master switch above controls behaviour once '
                        'that one-time setup is done — it does not turn anything on by itself yet.',
                        style: TextStyle(fontSize: 12.5, color: textMuted, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ---------------- BULK UPLOAD (12 Dec 2026 request) ----------------
//
// A landing page for every "add many rows at once" flow in the app. Each
// destination uses the same paste-based pattern as the original Acquisition
// Contacts import (no file-picker dependency, no new Android permission) —
// select+copy rows straight out of Google Sheets/Excel (including a copy of
// the app's own "Export All Data" file) and paste them in.
class BulkUploadChooserScreen extends StatelessWidget {
  const BulkUploadChooserScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String label, String sub, VoidCallback onTap) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: cardBorder)),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: brandBlue.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon, color: brandBlue, size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: textDark)),
                        const SizedBox(height: 2),
                        Text(sub, style: const TextStyle(fontSize: 12, color: textMuted)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: textMuted),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: topBar('Bulk Upload'),
      body: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          tile(
            Icons.contacts_outlined,
            'Acquisition Contacts / Owner Leads',
            'New flat-owner leads to call for the "has this been rented?" outreach',
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AcquisitionImportScreen())),
          ),
          tile(
            Icons.people_outline,
            'Customers',
            'New customers (owners or tenants) collected elsewhere',
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerImportScreen())),
          ),
        ],
      ),
    );
  }
}

const _customerImportFields = ['full_name', 'mobile', 'locality'];

const _customerSampleCsv =
    'full_name,mobile,locality\n'
    'Rajesh Kumar,9876543210,Sinhagad Road\n'
    'Priya Sharma,9823456789,Narhe';

/// Bulk-adds new Customers (owners or tenants) — the one table that's safe
/// to generic-import without touching anything else, since (unlike Leads,
/// Agreements, Payments, etc.) it has no foreign key to another table that
/// first needs to exist. Same paste → auto-map → duplicate-check-by-mobile
/// → insert flow as AcquisitionImportScreen.
class CustomerImportScreen extends StatefulWidget {
  const CustomerImportScreen({super.key});
  @override
  State<CustomerImportScreen> createState() => _CustomerImportScreenState();
}

class _CustomerImportScreenState extends State<CustomerImportScreen> {
  final _pasteCtrl = TextEditingController();
  final _labelCtrl = TextEditingController(text: 'Customers import ${DateTime.now().toString().split(' ').first}');
  String _customerType = 'owner'; // applied to every row unless the pasted data has its own customer_type column
  List<String> _headers = [];
  List<List<String>> _rows = [];
  final Map<String, int?> _mapping = {for (final f in _customerImportFields) f: null};
  bool _parsed = false;
  bool _checked = false;
  bool _importing = false;
  List<int> _invalidRows = [];
  List<int> _duplicateRows = [];
  List<int> _validNewRows = [];

  List<String> _splitLine(String line) {
    final delim = line.contains('\t') ? '\t' : ',';
    return line.split(delim).map((c) => c.trim()).toList();
  }

  void _parse() {
    final text = _pasteCtrl.text.trim();
    if (text.isEmpty) return;
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return;
    final headers = _splitLine(lines.first);
    final rows = lines.skip(1).map(_splitLine).toList();
    setState(() {
      _headers = headers;
      _rows = rows;
      _parsed = true;
      _checked = false;
      for (final f in _customerImportFields) {
        final idx = headers.indexWhere((h) => h.toLowerCase().replaceAll(' ', '_').contains(f.split('_').first));
        _mapping[f] = idx >= 0 ? idx : null;
      }
    });
  }

  Future<void> _checkDuplicates() async {
    final mobileCol = _mapping['mobile'];
    if (mobileCol == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Map the Mobile column first')));
      return;
    }
    setState(() => _importing = true);
    try {
      final existing = await crm.from('customers').select('mobile');
      final existingSet = List<Map<String, dynamic>>.from(existing).map((r) => (r['mobile'] ?? '').toString().trim()).toSet();
      final seenInBatch = <String>{};
      final invalid = <int>[];
      final dup = <int>[];
      final validNew = <int>[];
      for (var i = 0; i < _rows.length; i++) {
        final row = _rows[i];
        final mobile = mobileCol < row.length ? row[mobileCol].trim() : '';
        if (mobile.isEmpty) {
          invalid.add(i);
        } else if (existingSet.contains(mobile) || seenInBatch.contains(mobile)) {
          dup.add(i);
        } else {
          seenInBatch.add(mobile);
          validNew.add(i);
        }
      }
      setState(() {
        _invalidRows = invalid;
        _duplicateRows = dup;
        _validNewRows = validNew;
        _checked = true;
        _importing = false;
      });
    } catch (e) {
      setState(() => _importing = false);
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _import() async {
    setState(() => _importing = true);
    try {
      final label = _labelCtrl.text.trim().isEmpty ? 'Customers import ${DateTime.now().toIso8601String()}' : _labelCtrl.text.trim();
      final customerTypeCol = _mapping['customer_type']; // not in _customerImportFields, but harmless if absent
      final toInsert = _validNewRows.map((i) {
        final row = _rows[i];
        String val(String field) {
          final idx = _mapping[field];
          if (idx == null || idx >= row.length) return '';
          return row[idx].trim();
        }
        final rowCustomerType = (customerTypeCol != null && customerTypeCol < row.length) ? row[customerTypeCol].trim() : '';
        return {
          'full_name': val('full_name').isEmpty ? 'Unnamed (${val('mobile')})' : val('full_name'),
          'mobile': val('mobile'),
          'locality': val('locality').isEmpty ? null : val('locality'),
          'customer_type': rowCustomerType.isEmpty ? _customerType : rowCustomerType,
        };
      }).toList();

      if (toInsert.isNotEmpty) {
        await crm.from('customers').insert(toInsert);
      }
      await crm.from('import_batches').insert({
        'batch_label': label,
        'total_rows': _rows.length,
        'inserted_rows': toInsert.length,
        'duplicate_rows': _duplicateRows.length,
        'invalid_rows': _invalidRows.length,
        'column_mapping': _mapping.map((k, v) => MapEntry(k, v)),
        'invalid_row_report': {
          'invalid_row_indexes': _invalidRows.take(200).toList(),
          'duplicate_row_indexes': _duplicateRows.take(200).toList(),
        },
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported ${toInsert.length} new customers (skipped ${_duplicateRows.length} duplicates, ${_invalidRows.length} invalid)')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  void dispose() {
    _pasteCtrl.dispose();
    _labelCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Import Customers'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Copy rows (with a header row) from Google Sheets or Excel, then paste them below. '
            'Existing mobile numbers are automatically skipped — nothing gets imported twice.',
            style: TextStyle(fontSize: 12.5, color: textMuted),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.copy_all_outlined, size: 18),
              label: const Text('Copy sample format'),
              onPressed: () {
                Clipboard.setData(const ClipboardData(text: _customerSampleCsv));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sample format copied — paste it in Google Sheets/Excel as a starting template')));
              },
            ),
          ),
          const SizedBox(height: 14),
          const Text('Import these as', style: TextStyle(fontSize: 12.5, color: textMuted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'owner', label: Text('Owner')),
              ButtonSegment(value: 'tenant', label: Text('Tenant')),
            ],
            selected: {_customerType},
            onSelectionChanged: (s) => setState(() => _customerType = s.first),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _pasteCtrl,
            maxLines: 8,
            contextMenuBuilder: (context, state) => const SizedBox.shrink(), // 21 Dec 2026: prevent the floating selection toolbar covering the button below (right after pasting, cursor sits near the field's bottom edge)
            decoration: const InputDecoration(
              labelText: 'Paste rows here (header row first)',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brandBlue),
              onPressed: _parse,
              child: const Text('Parse pasted rows'),
            ),
          ),
          if (_parsed) ...[
            const SizedBox(height: 16),
            Text('${_rows.length} rows found. Map each column:', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ..._customerImportFields.map((f) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(width: 110, child: Text(f, style: const TextStyle(fontSize: 12.5, color: textMuted))),
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          value: _mapping[f],
                          isExpanded: true,
                          decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('— not mapped —')),
                            ..._headers.asMap().entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))),
                          ],
                          onChanged: (v) => setState(() => _mapping[f] = v),
                        ),
                      ),
                    ],
                  ),
                )),
            const SizedBox(height: 10),
            TextField(controller: _labelCtrl, decoration: const InputDecoration(labelText: 'Batch label (for your own records)', border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _importing ? null : _checkDuplicates,
                child: _importing && !_checked ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Check for duplicates'),
              ),
            ),
            if (_checked) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: bgLight, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  '${_validNewRows.length} new · ${_duplicateRows.length} already exist · ${_invalidRows.length} missing a mobile number',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
                  onPressed: (_importing || _validNewRows.isEmpty) ? null : _import,
                  child: _importing
                      ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('Import ${_validNewRows.length} new customers'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------- ACQUISITION — REUSABLE CSV IMPORT ----------------
//
// Paste-based import (no native file-picker dependency, so it needs no new
// Android permission and nothing untested on a real device). The owner can
// select+copy rows straight out of Google Sheets/Excel and paste them here.

const _acqImportFields = [
  'owner_name', 'phone', 'property_type', 'society_name', 'flat_no', 'floor', 'road',
  'property_description', 'locality', 'pincode', 'bhk', 'sqft', 'price_text', 'remarks',
];

// Sample format for the "Copy sample format" button below — header row matches
// _acqImportFields exactly (so column auto-mapping on paste works perfectly),
// plus 2 example rows showing what each column should look like. Owner can
// copy this into Google Sheets/Excel as a starting template, fill in real
// data, then copy+paste those rows back into the import box above.
const _acqSampleCsv =
    'owner_name,phone,property_type,society_name,flat_no,floor,road,property_description,locality,pincode,bhk,sqft,price_text,remarks\n'
    'Rajesh Kumar,9876543210,Residential,Shree Sai Apartments,A-304,3rd Floor,Sinhagad Road,2BHK flat near market,Sinhagad Road,411041,2,850,13500,Interested in long term tenant\n'
    'Priya Sharma,9823456789,Residential,Om Sai Residency,B-12,1st Floor,Narhe Gaon Road,1BHK newly renovated,Narhe,411041,1,550,10000,Called once no response';

class AcquisitionImportScreen extends StatefulWidget {
  const AcquisitionImportScreen({super.key});
  @override
  State<AcquisitionImportScreen> createState() => _AcquisitionImportScreenState();
}

class _AcquisitionImportScreenState extends State<AcquisitionImportScreen> {
  final _pasteCtrl = TextEditingController();
  final _labelCtrl = TextEditingController(text: 'Import ${DateTime.now().toString().split(' ').first}');
  List<String> _headers = [];
  List<List<String>> _rows = [];
  final Map<String, int?> _mapping = {for (final f in _acqImportFields) f: null};
  bool _parsed = false;
  bool _checked = false;
  bool _importing = false;
  List<int> _invalidRows = [];
  List<int> _duplicateRows = [];
  List<int> _validNewRows = [];

  List<String> _splitLine(String line) {
    final delim = line.contains('\t') ? '\t' : ',';
    return line.split(delim).map((c) => c.trim()).toList();
  }

  void _parse() {
    final text = _pasteCtrl.text.trim();
    if (text.isEmpty) return;
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return;
    final headers = _splitLine(lines.first);
    final rows = lines.skip(1).map(_splitLine).toList();
    setState(() {
      _headers = headers;
      _rows = rows;
      _parsed = true;
      _checked = false;
      // Best-effort auto-map by matching header names.
      for (final f in _acqImportFields) {
        final idx = headers.indexWhere((h) => h.toLowerCase().replaceAll(' ', '_').contains(f.split('_').first));
        _mapping[f] = idx >= 0 ? idx : null;
      }
    });
  }

  // 18 Dec 2026 fix: the old dedup check compared raw `phone` strings
  // ("9876543210" vs "+91 9876543210" vs "09876543210" all looked
  // different to it), which is exactly how 40 numbers ended up with 3
  // copies each in the table. Now compares the same normalized last-10-
  // digits form the DB's own generated `phone_digits` column uses, so a
  // number already in the system in ANY format is caught as a duplicate.
  static String _last10Digits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    return digits.length <= 10 ? digits : digits.substring(digits.length - 10);
  }

  Future<void> _checkDuplicates() async {
    final phoneCol = _mapping['phone'];
    if (phoneCol == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Map the Phone column first')));
      return;
    }
    setState(() => _importing = true);
    try {
      final existing = await crm.from('acquisition_contacts').select('phone_digits');
      final existingSet = List<Map<String, dynamic>>.from(existing).map((r) => (r['phone_digits'] ?? '').toString().trim()).toSet();
      final seenInBatch = <String>{};
      final invalid = <int>[];
      final dup = <int>[];
      final validNew = <int>[];
      for (var i = 0; i < _rows.length; i++) {
        final row = _rows[i];
        final rawPhone = phoneCol < row.length ? row[phoneCol].trim() : '';
        final phone = _last10Digits(rawPhone);
        if (rawPhone.isEmpty || phone.length < 10) {
          invalid.add(i);
        } else if (existingSet.contains(phone) || seenInBatch.contains(phone)) {
          dup.add(i);
        } else {
          seenInBatch.add(phone);
          validNew.add(i);
        }
      }
      setState(() {
        _invalidRows = invalid;
        _duplicateRows = dup;
        _validNewRows = validNew;
        _checked = true;
        _importing = false;
      });
    } catch (e) {
      setState(() => _importing = false);
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _import() async {
    setState(() => _importing = true);
    try {
      final label = _labelCtrl.text.trim().isEmpty ? 'Import ${DateTime.now().toIso8601String()}' : _labelCtrl.text.trim();
      final toInsert = _validNewRows.map((i) {
        final row = _rows[i];
        String val(String field) {
          final idx = _mapping[field];
          if (idx == null || idx >= row.length) return '';
          return row[idx].trim();
        }
        return {
          'owner_name': val('owner_name').isEmpty ? null : val('owner_name'),
          'phone': val('phone'),
          'property_type': val('property_type').isEmpty ? 'Residential' : val('property_type'),
          'society_name': val('society_name').isEmpty ? null : val('society_name'),
          'flat_no': val('flat_no').isEmpty ? null : val('flat_no'),
          'floor': val('floor').isEmpty ? null : val('floor'),
          'road': val('road').isEmpty ? null : val('road'),
          'property_description': val('property_description').isEmpty ? null : val('property_description'),
          'locality': val('locality').isEmpty ? null : val('locality'),
          'pincode': val('pincode').isEmpty ? null : val('pincode'),
          'bhk': val('bhk').isEmpty ? null : val('bhk'),
          'sqft': val('sqft').isEmpty ? null : val('sqft'),
          'price_text': val('price_text').isEmpty ? null : val('price_text'),
          'remarks': val('remarks').isEmpty ? null : val('remarks'),
          'import_batch': label,
          'import_source': 'app_paste_import',
          'acquisition_status': 'Daily Data',
          'consent_status': 'unknown',
        };
      }).toList();

      if (toInsert.isNotEmpty) {
        await crm.from('acquisition_contacts').insert(toInsert);
      }
      await crm.from('import_batches').insert({
        'batch_label': label,
        'total_rows': _rows.length,
        'inserted_rows': toInsert.length,
        'duplicate_rows': _duplicateRows.length,
        'invalid_rows': _invalidRows.length,
        'column_mapping': _mapping.map((k, v) => MapEntry(k, v)),
        'invalid_row_report': {
          'invalid_row_indexes': _invalidRows.take(200).toList(),
          'duplicate_row_indexes': _duplicateRows.take(200).toList(),
        },
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported ${toInsert.length} new leads (skipped ${_duplicateRows.length} duplicates, ${_invalidRows.length} invalid)')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString();
        if (msg.contains('acquisition_contacts_phone_digits_unique') || msg.contains('duplicate key')) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Is batch mein koi number already CRM mein aa chuka hai (dusri jagah se) — poora batch cancel ho gaya, kuch insert nahi hua. Dobara "Check for duplicates" dabao, fir import karo.')));
        } else {
          _showError(context, e);
        }
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Import Leads'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Copy rows (with a header row) from Google Sheets or Excel, then paste them below. '
            'Existing phone numbers are automatically skipped — nothing gets imported twice.',
            style: TextStyle(fontSize: 12.5, color: textMuted),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.copy_all_outlined, size: 18),
              label: const Text('Copy sample format'),
              onPressed: () async {
                await Clipboard.setData(const ClipboardData(text: _acqSampleCsv));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Sample format copied — paste it into Google Sheets/Excel as a template'),
                  ));
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          TextField(controller: _labelCtrl, decoration: const InputDecoration(labelText: 'Batch label', border: OutlineInputBorder(), isDense: true)),
          const SizedBox(height: 12),
          TextField(
            controller: _pasteCtrl,
            maxLines: 8,
            contextMenuBuilder: (context, state) => const SizedBox.shrink(), // 21 Dec 2026: prevent the floating selection toolbar covering the button below (right after pasting, cursor sits near the field's bottom edge)
            decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Paste CSV/TSV data here, first row = column headers'),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(onPressed: _parse, child: const Text('Preview & map columns')),
          ),
          if (_parsed) ...[
            const SizedBox(height: 16),
            Text('${_rows.length} data rows detected, ${_headers.length} columns', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            ..._acqImportFields.map((f) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DropdownButtonFormField<int?>(
                    value: _mapping[f],
                    decoration: InputDecoration(labelText: f == 'phone' ? 'phone *' : f, isDense: true, border: const OutlineInputBorder()),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('(not mapped)')),
                      ..._headers.asMap().entries.map((e) => DropdownMenuItem<int?>(value: e.key, child: Text(e.value))),
                    ],
                    onChanged: (v) => setState(() => _mapping[f] = v),
                  ),
                )),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(onPressed: _importing ? null : _checkDuplicates, child: const Text('Check duplicates & validate')),
            ),
            if (_checked) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFBBF7D0))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('New & valid: ${_validNewRows.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('Duplicates (already in database): ${_duplicateRows.length}', style: const TextStyle(color: textMuted)),
                  Text('Invalid (no phone number): ${_invalidRows.length}', style: const TextStyle(color: textMuted)),
                ]),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: brandBlue),
                  onPressed: (_importing || _validNewRows.isEmpty) ? null : _import,
                  child: _importing
                      ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('Import ${_validNewRows.length} new leads'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
