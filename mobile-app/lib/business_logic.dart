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

/// True when [isoDate] (a date/timestamp string, possibly null or blank)
/// falls on the same calendar day as [now]. Mirrors LeadsScreen's
/// "Follow-ups Today" filter and the Dashboard's "Messaged Today" check.
bool isSameDayAs(String? isoDate, DateTime now) {
  if (isoDate == null || isoDate.isEmpty) return false;
  final todayStr = now.toIso8601String().substring(0, 10);
  return isoDate.startsWith(todayStr);
}
