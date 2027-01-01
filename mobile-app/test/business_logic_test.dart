// Unit tests for the pure business logic extracted into
// lib/business_logic.dart — expiry calculations, overdue detection,
// agreement end-date math, and search filtering. These run with
// `flutter test`, need no device/emulator/network, and are wired into
// CI as a gate before the release APK is built (see
// .github/workflows/build-mobile-app.yml).
import 'package:flutter_test/flutter_test.dart';
import 'package:rento_crm/business_logic.dart';

void main() {
  group('followupBucket', () {
    final now = DateTime(2027, 1, 1, 15);
    FollowupBucket b(String? date, [String status = 'Follow-up']) => followupBucket(status: status, followupDate: date, now: now);
    test('buckets by calendar day, across a year boundary', () {
      expect(b('2026-12-31'), FollowupBucket.late);
      expect(b('2027-01-01'), FollowupBucket.today);
      expect(b('2027-01-02'), FollowupBucket.upcoming);
    });
    test('ignores leads with no date or no longer in Follow-up', () {
      expect(b(null), FollowupBucket.none);
      expect(b('2026-12-31', 'Closed'), FollowupBucket.none);
    });
  });

  test('formatFollowupTime shows 12-hour time and rejects junk', () {
    expect(formatFollowupTime('16:00:00'), '4:00 PM');
    expect(formatFollowupTime('00:05:00'), '12:05 AM');
    expect(formatFollowupTime('12:30:00'), '12:30 PM');
    expect(formatFollowupTime(null), isNull);
    expect(formatFollowupTime('xx'), isNull);
  });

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

  group('normalizedPhoneSearchTerm', () {
    test('strips "+91" and spaces from a number copied off Contacts/WhatsApp', () {
      expect(normalizedPhoneSearchTerm('+91 79728 33302'), '7972833302');
    });

    test('strips a leading trunk "0" the same way', () {
      expect(normalizedPhoneSearchTerm('09876543210'), '9876543210');
    });

    test('leaves a plain 10-digit number unchanged', () {
      expect(normalizedPhoneSearchTerm('7972833302'), '7972833302');
    });

    test('leaves a partial, still-being-typed digit sequence unchanged', () {
      expect(normalizedPhoneSearchTerm('797'), '797');
    });

    test('leaves a name/locality search (no digits) unchanged — never matches every row', () {
      expect(normalizedPhoneSearchTerm('Pawan'), 'Pawan');
      expect(normalizedPhoneSearchTerm(''), '');
    });
  });

  group('computeFeeBreakdown', () {
    test('matches the owner\'s own worked example: ₹29,000 rent, ₹60,000 deposit, 11 months', () {
      final fee = computeFeeBreakdown(yearlyRents: [29000], deposit: 60000, serviceFee: 1000);
      expect(fee.stampDuty, 811);
      expect(fee.registrationFee, 1000);
      expect(fee.documentHandlingCharges, 300);
      expect(fee.governmentTotal, 2111);
      expect(fee.serviceFee, 1000);
      expect(fee.grandTotal, 3111);
    });

    test('a custom single-period month count (not 11) still uses that many months', () {
      final fee = computeFeeBreakdown(yearlyRents: [10000], deposit: 20000, serviceFee: 500, monthsPerYear: 6);
      // totalRent = 10000*6 = 60000; notional interest = 20000*0.10*(6/12) = 1000
      // stampDutyBase = 61000; stampDuty = round(61000*0.0025) = round(152.5) = 153 (round-half-up)
      expect(fee.stampDuty, 153);
      expect(fee.governmentTotal, 153 + 1000 + 300);
      expect(fee.grandTotal, 153 + 1000 + 300 + 500);
    });

    test('a multi-year agreement sums rent across every 11-month year', () {
      final fee = computeFeeBreakdown(yearlyRents: [29000, 31000], deposit: 60000, serviceFee: 1000);
      // totalRent = 29000*11 + 31000*11 = 319000 + 341000 = 660000
      // totalMonths = 22; notional interest = 60000*0.10*(22/12) = 11000
      // stampDutyBase = 671000; stampDuty = round(671000*0.0025) = round(1677.5) = 1678
      expect(fee.stampDuty, 1678);
      expect(fee.governmentTotal, 1678 + 1000 + 300);
    });

    test('zero deposit still computes a valid (lower) stamp duty, not a crash', () {
      final fee = computeFeeBreakdown(yearlyRents: [15000], deposit: 0, serviceFee: 1000);
      // stampDutyBase = 15000*11 = 165000; stampDuty = round(165000*0.0025) = round(412.5) = 413 (round-half-up)
      expect(fee.stampDuty, 413);
    });

    test('doorstep service fee is editable per client, not hardcoded', () {
      final cheap = computeFeeBreakdown(yearlyRents: [29000], deposit: 60000, serviceFee: 500);
      final expensive = computeFeeBreakdown(yearlyRents: [29000], deposit: 60000, serviceFee: 1500);
      expect(cheap.grandTotal, expensive.grandTotal - 1000);
      expect(cheap.governmentTotal, expensive.governmentTotal); // government portion never changes with service fee
    });
  });

  group('acquisitionPropertyPhrase', () {
    test('prefers society + flat/floor + locality when all are present', () {
      final phrase = acquisitionPropertyPhrase(
        societyName: 'Shree Residency',
        flatNo: '204',
        floor: '2',
        locality: 'Narhe',
      );
      expect(phrase, 'Shree Residency (Flat 204, Floor 2), Narhe');
    });

    test('drops the flat/floor parenthetical when neither is on the record', () {
      final phrase = acquisitionPropertyPhrase(societyName: 'Shree Residency', locality: 'Narhe');
      expect(phrase, 'Shree Residency, Narhe');
    });

    test('falls back to locality alone when there is no society', () {
      final phrase = acquisitionPropertyPhrase(locality: 'Dhayari');
      expect(phrase, 'Dhayari');
    });

    test('falls back to the free-text property description as a last resort', () {
      final phrase = acquisitionPropertyPhrase(propertyDescription: '2BHK near Katraj chowk');
      expect(phrase, '2BHK near Katraj chowk');
    });

    test('returns null rather than inventing a property reference', () {
      expect(acquisitionPropertyPhrase(), isNull);
    });

    test('blank strings are treated the same as missing fields', () {
      final phrase = acquisitionPropertyPhrase(societyName: '  ', locality: 'Wakad');
      expect(phrase, 'Wakad');
    });
  });

  group('acquisitionOutreachMessage', () {
    test('asks a direct Marathi rented-out question with the property mention', () {
      final msg = acquisitionOutreachMessage({
        'owner_name': 'Suresh Patil',
        'society_name': 'Shree Residency',
        'flat_no': '204',
        'locality': 'Narhe',
        'bhk': '2 BHK',
        'price_text': '₹18,000/month',
      });
      expect(msg, startsWith('नमस्कार Suresh जी,'));
      expect(
        msg,
        contains('तुमचा 2 BHK Shree Residency (Flat 204), Narhe येथील फ्लॅट भाड्याने गेला का?'),
      );
      expect(msg, contains('Registered Online Rent Agreement बनवायचे असल्यास *Yes* असे रिप्लाय करा'));
      expect(msg, contains('93562 21329'));
      expect(msg, isNot(contains('Online Rent Agreement Service'))); // header removed per owner request
      expect(msg, isNot(contains('₹18,000'))); // price dropped in the short version
    });

    test('drops the BHK/property parts the record does not have', () {
      final msg = acquisitionOutreachMessage({'owner_name': 'Suresh Patil', 'locality': 'Narhe'});
      expect(msg, contains('तुमचा Narhe येथील फ्लॅट भाड्याने गेला का?'));
      expect(msg, isNot(contains('Deposit')));
      expect(msg, isNot(contains('null')));
      expect(msg, isNot(contains('N/A')));
    });

    test('falls back to a plain "फ्लॅट" with no property data at all', () {
      final msg = acquisitionOutreachMessage({'phone': '9999999999'});
      expect(msg, startsWith('नमस्कार सर/मॅडम,'));
      expect(msg, contains('तुमचा फ्लॅट भाड्याने गेला का?'));
      expect(msg, contains('Registered Online Rent Agreement बनवायचे असल्यास *Yes*'));
    });

    test('never implies a tenant is finalized or an agreement is pending', () {
      final msg = acquisitionOutreachMessage({'owner_name': 'Anita Deshmukh', 'locality': 'Baner'});
      expect(msg.toLowerCase(), isNot(contains('tenant')));
      expect(msg.toLowerCase(), isNot(contains('agreement is pending')));
      expect(msg.toLowerCase(), isNot(contains('finalized')));
    });

    test('uses only this row\'s own fields, never mixing in another property\'s data', () {
      final rowA = {'owner_name': 'Ravi Kumar', 'society_name': 'Green Park', 'locality': 'Hinjewadi', 'bhk': '1 BHK'};
      final rowB = {'owner_name': 'Meena Joshi', 'society_name': 'Lake View', 'locality': 'Wakad', 'bhk': '3 BHK'};
      final msgA = acquisitionOutreachMessage(rowA);
      final msgB = acquisitionOutreachMessage(rowB);
      expect(msgA, contains('Green Park'));
      expect(msgA, isNot(contains('Lake View')));
      expect(msgA, isNot(contains('Meena')));
      expect(msgB, contains('Lake View'));
      expect(msgB, isNot(contains('Green Park')));
      expect(msgB, isNot(contains('Ravi')));
    });

    test('Hindi variant asks the same question in Hindi wording', () {
      final msg = acquisitionOutreachMessage({
        'owner_name': 'Suresh Patil',
        'society_name': 'Shree Residency',
        'flat_no': '204',
        'locality': 'Narhe',
        'bhk': '2 BHK',
      }, OutreachLanguage.hindi);
      expect(msg, startsWith('नमस्ते Suresh जी,'));
      expect(msg, contains('क्या आपका 2 BHK Shree Residency (Flat 204), Narhe वाला फ्लैट किराए पर चला गया?'));
      expect(msg, contains('Registered Online Rent Agreement बनवाना हो तो *Yes* लिखकर रिप्लाई करें'));
      expect(msg, contains('93562 21329'));
    });

    test('English variant asks the same question in English wording', () {
      final msg = acquisitionOutreachMessage({
        'owner_name': 'Suresh Patil',
        'locality': 'Narhe',
      }, OutreachLanguage.english);
      expect(msg, startsWith('Hello Suresh,'));
      expect(msg, contains('has your Narhe flat been rented out?'));
      expect(msg, contains("reply *Yes*"));
      expect(msg, contains('93562 21329'));
    });

    test('falls back to Marathi when no language is given (unchanged call sites keep working)', () {
      final msg = acquisitionOutreachMessage({'owner_name': 'Suresh Patil'});
      expect(msg, startsWith('नमस्कार Suresh जी,'));
    });

    test('an owner-edited custom template is used instead of the default wording', () {
      final msg = acquisitionOutreachMessage(
        {'owner_name': 'Suresh Patil', 'locality': 'Narhe'},
        OutreachLanguage.english,
        'Hi {name}! Is {property} available for rent? Call 93562 21329.',
      );
      expect(msg, 'Hi Suresh! Is your Narhe flat available for rent? Call 93562 21329.');
    });

    test('an empty/blank custom template falls back to the default wording (owner left it empty)', () {
      final msg = acquisitionOutreachMessage({'owner_name': 'Suresh Patil'}, OutreachLanguage.marathi, '   ');
      expect(msg, startsWith('नमस्कार Suresh जी,'));
    });

    test('defaultAcquisitionTemplate contains both placeholder tokens for every language', () {
      for (final lang in OutreachLanguage.values) {
        final template = defaultAcquisitionTemplate(lang);
        expect(template, contains('{name}'), reason: '${lang.label} template should keep the {name} token');
        expect(template, contains('{property}'), reason: '${lang.label} template should keep the {property} token');
      }
    });
  });

  group('campaignBannerMessage', () {
    test('default wording carries no name or placeholder', () {
      expect(campaignBannerMessage(), startsWith('Hello! '));
      expect(campaignBannerMessage(), isNot(contains('{')));
    });

    test('uses the saved wording, and the default when it is blank', () {
      expect(campaignBannerMessage('Happy New Year!'), 'Happy New Year!');
      expect(campaignBannerMessage(' '), defaultCampaignBannerTemplate);
    });

    test('a saved copy of the old Hinglish default becomes the English one', () {
      const old = 'Namaste ji! 🎉\n\n'
          'Aapko aur aapke parivaar ko naye saal 2027 ki hardik shubhkamnayein!\n\n'
          'Naye saal mein Rent Agreement naya banwana ho ya renew karwana ho, to bas ek message kijiye. '
          'Pune mein hum aapke ghar aakar agreement bana dete hain.\n\n'
          'Doorstep Rent Agreement Service, Pune\n📞 93562 21329\n🌐 doorsteprentagreement.online';
      expect(campaignBannerMessage(old), defaultCampaignBannerTemplate);
    });
  });

  group('OutreachLanguage', () {
    test('fromCode maps known codes and falls back to Marathi for anything else', () {
      expect(OutreachLanguage.fromCode('hi'), OutreachLanguage.hindi);
      expect(OutreachLanguage.fromCode('en'), OutreachLanguage.english);
      expect(OutreachLanguage.fromCode('mr'), OutreachLanguage.marathi);
      expect(OutreachLanguage.fromCode(null), OutreachLanguage.marathi);
      expect(OutreachLanguage.fromCode('xx'), OutreachLanguage.marathi);
    });
  });
}
