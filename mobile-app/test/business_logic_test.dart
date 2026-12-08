// Unit tests for the pure business logic extracted into
// lib/business_logic.dart — expiry calculations, overdue detection,
// agreement end-date math, and search filtering. These run with
// `flutter test`, need no device/emulator/network, and are wired into
// CI as a gate before the release APK is built (see
// .github/workflows/build-mobile-app.yml).
import 'package:flutter_test/flutter_test.dart';
import 'package:rento_crm/business_logic.dart';

void main() {
  group('daysUntilExpiry', () {
    test('returns null when there is no end date', () {
      expect(daysUntilExpiry(null), isNull);
    });

    test('counts whole days remaining', () {
      final now = DateTime(2026, 12, 1);
      final end = DateTime(2026, 12, 31);
      expect(daysUntilExpiry(end, now), 30);
    });

    test('is negative once the end date has passed', () {
      final now = DateTime(2026, 12, 10);
      final end = DateTime(2026, 12, 1);
      expect(daysUntilExpiry(end, now), lessThan(0));
    });
  });

  group('isAgreementExpiringSoon', () {
    final now = DateTime(2026, 12, 1);

    test('false when cancelled, even if the end date is near', () {
      expect(
        isAgreementExpiringSoon(status: 'Cancelled', endDate: DateTime(2026, 12, 5), now: now),
        isFalse,
      );
    });

    test('false when there is no end date', () {
      expect(isAgreementExpiringSoon(status: 'Agreement Completed', endDate: null, now: now), isFalse);
    });

    test('true within 30 days', () {
      expect(
        isAgreementExpiringSoon(status: 'Document Delivered', endDate: DateTime(2026, 12, 25), now: now),
        isTrue,
      );
    });

    test('true when already expired (negative days still counts as "soon")', () {
      expect(
        isAgreementExpiringSoon(status: 'Registration In Process', endDate: DateTime(2026, 11, 1), now: now),
        isTrue,
      );
    });

    test('false beyond 30 days', () {
      expect(
        isAgreementExpiringSoon(status: 'Registration In Process', endDate: DateTime(2027, 3, 1), now: now),
        isFalse,
      );
    });
  });

  group('agreementExpiryChipInfo', () {
    final now = DateTime(2026, 12, 15);

    test('null when cancelled or no end date', () {
      expect(agreementExpiryChipInfo(status: 'Cancelled', endDate: DateTime(2026, 12, 20), now: now), isNull);
      expect(agreementExpiryChipInfo(status: 'New Enquiry', endDate: null, now: now), isNull);
    });

    test('"Expired" and severe when end date has passed', () {
      final info = agreementExpiryChipInfo(status: 'Draft Prepared', endDate: DateTime(2026, 12, 10), now: now);
      expect(info, isNotNull);
      expect(info!.label, 'Expired');
      expect(info.severe, isTrue);
    });

    test('severe (red) at 7 days or fewer remaining', () {
      final info = agreementExpiryChipInfo(status: 'Draft Prepared', endDate: DateTime(2026, 12, 20), now: now);
      expect(info, isNotNull);
      expect(info!.label, 'Expires in 5 d');
      expect(info.severe, isTrue);
    });

    test('not severe (amber) between 8 and 30 days remaining', () {
      final info = agreementExpiryChipInfo(status: 'Draft Prepared', endDate: DateTime(2027, 1, 10), now: now);
      expect(info, isNotNull);
      expect(info!.label, 'Expires in 26 d');
      expect(info.severe, isFalse);
    });

    test('null beyond 30 days remaining', () {
      expect(agreementExpiryChipInfo(status: 'Draft Prepared', endDate: DateTime(2027, 3, 1), now: now), isNull);
    });
  });

  group('isTaskOverdue', () {
    final now = DateTime(2026, 12, 15);

    test('false when done', () {
      expect(isTaskOverdue(status: 'done', dueDate: DateTime(2026, 12, 1), now: now), isFalse);
    });

    test('false when no due date', () {
      expect(isTaskOverdue(status: 'open', dueDate: null, now: now), isFalse);
    });

    test('true when due date is in the past and not done', () {
      expect(isTaskOverdue(status: 'open', dueDate: DateTime(2026, 12, 1), now: now), isTrue);
    });

    test('false when due date is in the future', () {
      expect(isTaskOverdue(status: 'in_progress', dueDate: DateTime(2026, 12, 31), now: now), isFalse);
    });
  });

  group('computeAgreementEndDate', () {
    test('adds whole months, keeping the day-of-month', () {
      final end = computeAgreementEndDate(DateTime(2026, 1, 15), 11);
      expect(end, DateTime(2026, 12, 15));
    });

    test('rolls over the year boundary', () {
      final end = computeAgreementEndDate(DateTime(2026, 6, 10), 11);
      expect(end, DateTime(2027, 5, 10));
    });

    test('rolls an out-of-range day into the next month (Dart Date behavior)', () {
      // Jan 31 + 1 month -> Dart normalizes "Feb 31" to Mar 3 (2027 is not
      // a leap year). This test documents the actual, existing behavior
      // (unchanged by this refactor) rather than an assumption.
      final end = computeAgreementEndDate(DateTime(2027, 1, 31), 1);
      expect(end, DateTime(2027, 3, 3));
    });
  });

  group('parsePositiveAmount', () {
    test('accepts a normal positive amount', () {
      expect(parsePositiveAmount('1500'), 1500);
      expect(parsePositiveAmount('1500.50'), 1500.50);
    });

    test('trims surrounding whitespace', () {
      expect(parsePositiveAmount('  2000  '), 2000);
    });

    test('rejects zero — a QA finding: this used to be accepted as "valid"', () {
      expect(parsePositiveAmount('0'), isNull);
    });

    test('rejects a negative amount — a QA finding: this used to be accepted as "valid"', () {
      expect(parsePositiveAmount('-500'), isNull);
    });

    test('rejects empty or non-numeric text', () {
      expect(parsePositiveAmount(''), isNull);
      expect(parsePositiveAmount('   '), isNull);
      expect(parsePositiveAmount('abc'), isNull);
    });
  });

  group('matchesSearch', () {
    test('empty query matches everything', () {
      expect(matchesSearch('', ['Ramesh Kulkarni']), isTrue);
      expect(matchesSearch('   ', [null]), isTrue);
    });

    test('is case-insensitive and matches any field', () {
      expect(matchesSearch('ramesh', ['Ramesh Kulkarni', '9876543210']), isTrue);
      expect(matchesSearch('9876', [null, '9876543210']), isTrue);
      expect(matchesSearch('xyz', ['Ramesh Kulkarni', '9876543210']), isFalse);
    });
  });

  group('parseReleaseTag', () {
    test('parses the exact shape CI publishes', () {
      final parsed = parseReleaseTag('v2.9.0+900012');
      expect(parsed, isNotNull);
      expect(parsed!.versionName, '2.9.0');
      expect(parsed.versionCode, 900012);
    });

    test('accepts the tag without a leading "v" too', () {
      final parsed = parseReleaseTag('2.9.0+900012');
      expect(parsed!.versionCode, 900012);
    });

    test('rejects the old opaque run-id tag format (pre-this-session)', () {
      expect(parseReleaseTag('native-build-47990543682'), isNull);
    });

    test('rejects a tag with no versionCode suffix', () {
      expect(parseReleaseTag('v2.9.0'), isNull);
    });

    test('rejects garbage without throwing', () {
      expect(parseReleaseTag(''), isNull);
      expect(parseReleaseTag('not-a-tag-at-all'), isNull);
    });
  });

  group('isSameDayAs', () {
    final now = DateTime(2026, 12, 8, 17, 30);

    test('true for a plain date string matching today', () {
      expect(isSameDayAs('2026-12-08', now), isTrue);
    });

    test('true for a full timestamp on today', () {
      expect(isSameDayAs('2026-12-08T09:15:00+05:30', now), isTrue);
    });

    test('false for yesterday or tomorrow', () {
      expect(isSameDayAs('2026-12-07', now), isFalse);
      expect(isSameDayAs('2026-12-09', now), isFalse);
    });

    test('false for null or blank — a lead with no follow-up date is never "due today"', () {
      expect(isSameDayAs(null, now), isFalse);
      expect(isSameDayAs('', now), isFalse);
    });
  });
}
