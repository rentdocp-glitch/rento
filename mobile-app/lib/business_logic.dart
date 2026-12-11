// Pure business-logic helpers used by the screens in main.dart.
//
// These are deliberately free of any Flutter widget / Supabase dependency
// so they can be exercised directly by `flutter test` without a device,
// an emulator, or a live database connection. Each function here mirrors
// logic that used to live inline inside a State class — moved out as-is
// (same inputs, same outputs) so the UI/UX redesign and this refactor
// introduce zero behavior change; only the call sites were updated to
// delegate to these.

/// Days remaining until [endDate], relative to [now] (defaults to the
/// current moment). Returns null when there is no end date to compare.
/// A negative value means the agreement has already expired.
int? daysUntilExpiry(DateTime? endDate, [DateTime? now]) {
  if (endDate == null) return null;
  return endDate.difference(now ?? DateTime.now()).inDays;
}

/// Mirrors AgreementsScreen._isExpiringSoon: true when the agreement is
/// not cancelled, has an end date, and that end date is within 30 days
/// (inclusive) of [now], including already-expired agreements.
bool isAgreementExpiringSoon({
  required String? status,
  required DateTime? endDate,
  DateTime? now,
}) {
  if (status == 'Cancelled' || endDate == null) return false;
  final days = daysUntilExpiry(endDate, now);
  return days != null && days <= 30;
}

/// Mirrors AgreementsScreen._expiryChip's label/severity logic, without
/// the widget-building part. Returns null when no chip should be shown.
({String label, bool severe})? agreementExpiryChipInfo({
  required String? status,
  required DateTime? endDate,
  DateTime? now,
}) {
  if (status == 'Cancelled' || endDate == null) return null;
  final days = daysUntilExpiry(endDate, now);
  if (days == null) return null;
  if (days < 0) return (label: 'Expired', severe: true);
  if (days <= 7) return (label: 'Expires in $days d', severe: true);
  if (days <= 30) return (label: 'Expires in $days d', severe: false);
  return null;
}

/// Mirrors TasksScreen._isOverdue: a task is overdue when it isn't done,
/// has a due date, and that due date is before [now].
bool isTaskOverdue({
  required String? status,
  required DateTime? dueDate,
  DateTime? now,
}) {
  if (status == 'done' || dueDate == null) return false;
  return dueDate.isBefore(now ?? DateTime.now());
}

/// Mirrors AgreementsScreen's duration -> end date computation used when
/// saving an agreement (start date + N months, same day-of-month).
DateTime computeAgreementEndDate(DateTime startDate, int durationMonths) {
  return DateTime(startDate.year, startDate.month + durationMonths, startDate.day);
}

/// Mirrors LeadsScreen/AgreementsScreen/TasksScreen/CustomersScreen's
/// case-insensitive "contains" search-box filter.
bool matchesSearch(String query, Iterable<String?> fields) {
  if (query.trim().isEmpty) return true;
  final q = query.toLowerCase();
  return fields.any((f) => (f ?? '').toLowerCase().contains(q));
}

/// Parses a money amount typed into a form field and validates it is a
/// real, strictly-positive number. Used by Payments and Expenses before
/// saving a record — a QA pass on 06-Dec-2026 found both screens only
/// checked `double.tryParse(...) == null`, which let a blank-looking
/// amount like "0" or "-500" through as a "valid" payment/expense and
/// corrupt the Dashboard's financial totals. Returns null for anything
/// that isn't a real positive number (unparsable, zero, or negative) so
/// the caller can show one consistent "Enter a valid amount" message.
double? parsePositiveAmount(String text) {
  final value = double.tryParse(text.trim());
  if (value == null || value <= 0) return null;
  return value;
}

/// Parses a GitHub release tag published by CI in the form
/// "v<versionName>+<versionCode>" (e.g. "v2.9.0+900012") into its parts.
/// Mirrors the regex used by checkForAppUpdate() in main.dart. Returns
/// null for anything that doesn't match this exact shape, so a malformed
/// or unrelated release can never crash the update checker or be
/// mistaken for a parsable version.
({String versionName, int versionCode})? parseReleaseTag(String tag) {
  final m = RegExp(r'^v?([\d.]+)\+(\d+)$').firstMatch(tag.trim());
  if (m == null) return null;
  final code = int.tryParse(m.group(2)!);
  if (code == null) return null;
  return (versionName: m.group(1)!, versionCode: code);
}

/// Normalizes a typed/pasted phone search query for matching against phone
/// numbers that are stored as plain 10-digit strings with no country code
/// (e.g. "7972833302"). A number copied from Contacts or WhatsApp usually
/// comes as "+91 79728 33302" — spaces and the country code included — which
/// would never match a raw substring search against the stored digits.
///
/// Strips everything but digits, then, if there are more than 10 digits
/// (a leading country code like 91, or a leading trunk "0"), keeps only the
/// last 10 — the actual mobile number. A query with no digits at all (a
/// name or locality search) is returned unchanged, so this only changes
/// behaviour for phone-like searches.
String normalizedPhoneSearchTerm(String query) {
  final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return query;
  if (digits.length > 10) return digits.substring(digits.length - 10);
  return digits;
}

/// A Maharashtra Leave & License rent agreement fee breakdown, as computed
/// by [computeFeeBreakdown]. All amounts are in rupees, already rounded.
class FeeBreakdown {
  final int stampDuty;
  final int registrationFee;
  final int documentHandlingCharges;
  final int governmentTotal;
  final int serviceFee;
  final int grandTotal;
  const FeeBreakdown({
    required this.stampDuty,
    required this.registrationFee,
    required this.documentHandlingCharges,
    required this.governmentTotal,
    required this.serviceFee,
    required this.grandTotal,
  });
}

/// Computes the stamp duty, registration fee, document handling charges and
/// total for a Leave & License agreement, per the Bombay Stamp Act (Article
/// 36A): stamp duty is 0.25% of (total rent for the period + 10% per annum
/// notional interest on the refundable deposit). Registration (₹1,000) and
/// document handling charges (₹300) are the standard flat government fees
/// used for this business's typical residential/commercial cases.
///
/// [yearlyRents] lists the monthly rent for each 11-month year of a
/// multi-year agreement (e.g. [29000, 31000] for a 2-year deal with a rent
/// increase); pass a single value for a simple one-period agreement. Each
/// year is treated as 11 months, matching how such agreements are normally
/// registered in Maharashtra. [serviceFee] is the business's own doorstep
/// fee, not a government charge, so it is a plain parameter rather than a
/// fixed constant — the owner may vary it per client.
///
/// This mirrors (and must be kept in sync with) the identical formula used
/// in the website's own fee calculator and in FeeCalculatorScreen in
/// main.dart, so all three always agree on the same number for the same
/// inputs.
FeeBreakdown computeFeeBreakdown({
  required List<double> yearlyRents,
  required double deposit,
  required double serviceFee,
  int monthsPerYear = 11,
}) {
  double totalRent = 0;
  var totalMonths = 0;
  for (final rent in yearlyRents) {
    totalRent += rent * monthsPerYear;
    totalMonths += monthsPerYear;
  }
  final notionalInterest = deposit * 0.10 * (totalMonths / 12);
  final stampDutyBase = totalRent + notionalInterest;
  final stampDuty = (stampDutyBase * 0.0025).round();
  const registrationFee = 1000;
  const documentHandlingCharges = 300;
  final governmentTotal = stampDuty + registrationFee + documentHandlingCharges;
  final grandTotal = governmentTotal + serviceFee.round();
  return FeeBreakdown(
    stampDuty: stampDuty,
    registrationFee: registrationFee,
    documentHandlingCharges: documentHandlingCharges,
    governmentTotal: governmentTotal,
    serviceFee: serviceFee.round(),
    grandTotal: grandTotal,
  );
}

/// True when [isoDate] (a date/timestamp string, possibly null or blank)
/// falls on the same calendar day as [now]. Mirrors LeadsScreen's
/// "Follow-ups Today" filter and the Dashboard's "Messaged Today" check.
bool isSameDayAs(String? isoDate, DateTime now) {
  if (isoDate == null || isoDate.isEmpty) return false;
  final todayStr = now.toIso8601String().substring(0, 10);
  return isoDate.startsWith(todayStr);
}

/// Trims [raw] and returns it, or null if it's missing/blank. Small helper
/// so every field-presence check below reads the same way.
String? _presentOrNull(dynamic raw) {
  final s = raw?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

/// Builds the "Flat 204, Floor 2" style fragment from an acquisition
/// contact's flat_no/floor fields. Returns null when neither is present —
/// never invents a flat/floor that isn't on the record.
String? _flatFloorFragment({String? flatNo, String? floor}) {
  final parts = [
    if (flatNo != null) 'Flat $flatNo',
    if (floor != null) 'Floor $floor',
  ];
  return parts.isEmpty ? null : parts.join(', ');
}

/// Builds the one-line "where this property is" phrase used by
/// [acquisitionOutreachMessage], from whichever of society/flat/floor/
/// locality/description this single row actually has. Never pulls from
/// any other row, and never fabricates a part that's missing — it just
/// falls through to the next best thing that's actually on the record,
/// down to returning null when there's nothing to identify the property
/// by (the caller then omits the property-reference line entirely rather
/// than printing something vague or blank).
String? acquisitionPropertyPhrase({
  String? societyName,
  String? flatNo,
  String? floor,
  String? locality,
  String? propertyDescription,
}) {
  final society = _presentOrNull(societyName);
  final flatFloor = _flatFloorFragment(flatNo: _presentOrNull(flatNo), floor: _presentOrNull(floor));
  final loc = _presentOrNull(locality);
  final desc = _presentOrNull(propertyDescription);

  String? societyPart;
  if (society != null) {
    societyPart = flatFloor == null ? society : '$society ($flatFloor)';
  }

  if (societyPart != null) return loc == null ? societyPart : '$societyPart, $loc';
  if (loc != null) return loc;
  if (desc != null) return desc;
  return null;
}

/// The 3 languages the owner can pick between for the acquisition
/// first-touch message (11 Dec 2026 request — a 3-way toggle in the app,
/// so the owner can switch and compare which gets more replies, same
/// spirit as the earlier Marathi-vs-Hinglish A/B test). [code] is what
/// gets persisted in `rent_crm.settings` (see [kOutreachLanguageSettingKey]
/// in whatsapp_helper.dart); [label] is what the toggle button shows.
enum OutreachLanguage {
  marathi('mr', 'Marathi'),
  hindi('hi', 'Hindi'),
  english('en', 'English');

  const OutreachLanguage(this.code, this.label);
  final String code;
  final String label;

  static OutreachLanguage fromCode(String? code) => OutreachLanguage.values.firstWhere(
        (l) => l.code == code,
        orElse: () => OutreachLanguage.marathi,
      );
}

/// Short, yes/no first-touch WhatsApp message for a scraped owner lead (an
/// `acquisition_contacts` row), personalized with this one property's own
/// verified details — never another row's. Fields that aren't on the
/// record (no BHK, no price, no society) are silently left out rather
/// than shown as blank/placeholder text, and nothing here ever states or
/// implies a tenant has been finalized or an agreement is pending — the
/// message only ever asks whether the owner wants the service, with a
/// plain Yes/No reply. Short on purpose: a shorter, clearly personal
/// message is both easier for the owner to answer with one tap and safer
/// against WhatsApp's spam/rate-limit detection than a long templated
/// paragraph (the business has already been 24h-blocked once for
/// identical, rapid-fire long messages).
///
/// [lang] picks which of the 3 wordings to build (11 Dec 2026 request —
/// previously this always returned the Marathi version). Defaults to
/// Marathi so any call site that hasn't been updated yet keeps its
/// existing behavior.
///
/// The app's own "Got a WhatsApp reply?" sheet (AcquisitionScreen) already
/// has big one-tap "Yes, Interested" / "No, Not Interested" buttons that
/// match this message's own Haan/Nahi question — staff tap whichever the
/// owner actually replied, nothing here marks a status automatically.
///
/// [row] is the acquisition_contacts row as loaded by AcquisitionScreen
/// (owner_name, phone, locality, society_name, flat_no, floor,
/// property_description, bhk, sqft, price_text, ...). Only read here,
/// never written — sending/logging stays with the existing
/// WhatsAppActionButton + openWhatsAppChat flow, unchanged.
String acquisitionOutreachMessage(Map<String, dynamic> row, [OutreachLanguage lang = OutreachLanguage.marathi]) {
  final ownerName = _presentOrNull(row['owner_name']);
  final firstName = ownerName?.split(' ').first;

  final propertyPhrase = acquisitionPropertyPhrase(
    societyName: row['society_name']?.toString(),
    flatNo: row['flat_no']?.toString(),
    floor: row['floor']?.toString(),
    locality: row['locality']?.toString(),
    propertyDescription: row['property_description']?.toString(),
  );

  // "2 BHK" / "2 BHK Shree Residency (Flat 204), Narhe" / "Narhe" — each
  // part (owner's own data, Latin script as stored) only appears when
  // this row actually has it; each language's sentence wraps around it.
  final bhk = _presentOrNull(row['bhk']);
  var descriptor = bhk;
  if (propertyPhrase != null) {
    descriptor = descriptor == null ? propertyPhrase : '$descriptor $propertyPhrase';
  }

  switch (lang) {
    case OutreachLanguage.marathi:
      // Devanagari — owner's 10 Dec 2026 live test request. No business-
      // name header (owner asked for it removed), a direct "did this get
      // rented out?" question, a plain "Registered Online Rent Agreement"
      // CTA (kept in English/Latin since it's the formal service name),
      // and a "*Yes*" reply trigger — never implies a tenant is already
      // finalized, never auto-sends.
      final greeting = firstName == null ? 'नमस्कार सर/मॅडम,' : 'नमस्कार $firstName जी,';
      final flatMention = descriptor == null ? 'फ्लॅट' : '$descriptor येथील फ्लॅट';
      return '$greeting तुमचा $flatMention भाड्याने गेला का?\n\n'
          'Registered Online Rent Agreement बनवायचे असल्यास *Yes* असे रिप्लाय करा — '
          'आमची टीम तुमच्या लोकेशनवर येऊन बनवून देईल.\n\n'
          '93562 21329';
    case OutreachLanguage.hindi:
      final greeting = firstName == null ? 'नमस्ते सर/मैडम,' : 'नमस्ते $firstName जी,';
      final flatMention = descriptor == null ? 'फ्लैट' : '$descriptor वाला फ्लैट';
      return '$greeting क्या आपका $flatMention किराए पर चला गया?\n\n'
          'Registered Online Rent Agreement बनवाना हो तो *Yes* लिखकर रिप्लाई करें — '
          'हमारी टीम आपकी लोकेशन पर आकर बना देगी।\n\n'
          '93562 21329';
    case OutreachLanguage.english:
      final greeting = firstName == null ? 'Hello Sir/Madam,' : 'Hello $firstName,';
      final flatMention = descriptor == null ? 'your flat' : 'your $descriptor flat';
      return '$greeting has $flatMention been rented out?\n\n'
          "If you'd like a Registered Online Rent Agreement, reply *Yes* — "
          'our team will come to your location and prepare it.\n\n'
          '93562 21329';
  }
}
