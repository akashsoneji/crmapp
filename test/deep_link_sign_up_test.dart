import 'package:flutter_test/flutter_test.dart';

import 'package:crm_app/services/deep_link_service.dart';

const _invite = 'https://app.tenaxcode.com/invite/acme';

DeepLinkIntent _parse(String query) =>
    DeepLinkService.parse(Uri.parse('$_invite$query'))!;

void main() {
  group('DeepLinkService.parseSignUpLink (TenaxNew)', () {
    DeepLinkIntent? signUp(String pathAndQuery) =>
        DeepLinkService.parseSignUpLink(
          Uri.parse('https://app.tenaxcode.com$pathAndQuery'),
        );

    test('reads the code, programme, UTM and landing link', () {
      const link =
          '/register?ref=IBMDGGACBZ&utm_source=facebook&utm_medium=ad&utm_campaign=t1';
      final intent = signUp(link)!;
      expect(intent.referralCode, 'IBMDGGACBZ');
      expect(intent.isIbm, isTrue);
      expect(intent.utm['utm_campaign'], 't1');
      expect(intent.landingUrl, 'https://app.tenaxcode.com$link');
    });

    test('legacy shapes', () {
      for (final (link, code) in [
        ('/referral?sponsorcode=IB_1', 'IB_1'),
        ('/user/invite/aB3kZ9pQx1', 'aB3kZ9pQx1'),
        ('/?sponsorcode=IB_2', 'IB_2'),
        ('/register?br=dubai', 'dubai'),
      ]) {
        final intent = signUp(link)!;
        expect(intent.referralCode, code, reason: link);
        expect(intent.isIbm, isFalse, reason: link);
      }
    });

    test('a sign-up link without a code still opens sign-up', () {
      expect(signUp('/register?utm_source=x')!.referralCode, isNull);
    });

    test('other links are ignored', () {
      expect(signUp('/'), isNull);
      expect(signUp('/login'), isNull);
      expect(signUp('/invite/acme?ref=X'), isNull);
      expect(
        DeepLinkService.parseSignUpLink(
          Uri.parse('https://evil.com/register?ref=X'),
        ),
        isNull,
      );
    });
  });

  group('DeepLinkService.parse', () {
    test('ref, ibm_link_code and ibm_ref_code are new partner codes', () {
      for (final query in [
        '?ref=AB12CD34EF',
        '?ibm_link_code=AB12CD34EF',
        '?ibm_ref_code=AB12CD34EF',
      ]) {
        final intent = _parse(query);
        expect(intent.referralCode, 'AB12CD34EF', reason: query);
        expect(intent.isIbm, isTrue, reason: query);
      }
    });

    test('other codes are old partner / employee / branch codes', () {
      for (final (query, code) in [
        ('?refcode=aB3kZ9pQx1', 'aB3kZ9pQx1'),
        ('?sponsorcode=IB_482913', 'IB_482913'),
        ('?ib_affiliate_refcode=IB_1', 'IB_1'),
        ('?br=dubai-office', 'dubai-office'),
        ('?invite=EMP1', 'EMP1'),
      ]) {
        final intent = _parse(query);
        expect(intent.referralCode, code, reason: query);
        expect(intent.isIbm, isFalse, reason: query);
      }
    });

    test('empty or invalid values are skipped', () {
      expect(_parse('?ref=&refcode=X1').referralCode, 'X1');
      expect(_parse('?ref=%20%20&sponsorcode=%20IB_1%20').referralCode, 'IB_1');
      expect(_parse('?ref=bad%20code').referralCode, isNull);
    });

    test('keeps broker, UTM, click id and the full link', () {
      const query =
          '?ref=AB12&utm_source=facebook&utm_medium=ad&utm_campaign=dec&click_id=c1';
      final intent = _parse(query);
      expect(intent.brokerSlug, 'acme');
      expect(intent.clickId, 'c1');
      expect(intent.utm, {
        'utm_source': 'facebook',
        'utm_medium': 'ad',
        'utm_campaign': 'dec',
      });
      expect(intent.landingUrl, '$_invite$query');
    });

    test('custom scheme links still work', () {
      final intent = DeepLinkService.parse(
        Uri.parse('tenax://invite/acme?sponsorcode=IB_9'),
      )!;
      expect(intent.brokerSlug, 'acme');
      expect(intent.referralCode, 'IB_9');
      expect(intent.isIbm, isFalse);
    });

    test('non-invite links are ignored', () {
      expect(
        DeepLinkService.parse(Uri.parse('https://app.tenaxcode.com/login')),
        isNull,
      );
      expect(
        DeepLinkService.parse(Uri.parse('https://evil.com/invite/acme?ref=X')),
        isNull,
      );
    });
  });

  test('stored intent round-trips, including old saves with only ref', () {
    final intent = _parse('?sponsorcode=IB_1&utm_campaign=dec');
    final restored = DeepLinkIntent.fromParams(intent.toJson())!;
    expect(restored.referralCode, 'IB_1');
    expect(restored.isIbm, isFalse);
    expect(restored.utm, {'utm_campaign': 'dec'});
    expect(restored.landingUrl, intent.landingUrl);

    final old = DeepLinkIntent.fromParams({
      'broker_slug': 'acme',
      'ref': 'AB12',
    })!;
    expect(old.referralCode, 'AB12');
    expect(old.isIbm, isTrue);
  });

  group('mergedOnto (last link wins)', () {
    test('a newer code replaces the older one and its programme', () {
      final merged = _parse(
        '?sponsorcode=EMP9',
      ).mergedOnto(_parse('?ref=AB12'));
      expect(merged.referralCode, 'EMP9');
      expect(merged.isIbm, isFalse);
      expect(merged.landingUrl, '$_invite?sponsorcode=EMP9');
    });

    test('a link without code or UTM keeps the saved ones', () {
      final first = _parse('?ref=AB12&utm_campaign=dec');
      final merged = _parse('?click=1').mergedOnto(first);
      expect(merged.referralCode, 'AB12');
      expect(merged.isIbm, isTrue);
      expect(merged.utm, {'utm_campaign': 'dec'});
      expect(merged.landingUrl, first.landingUrl);
    });

    test('a different broker does not inherit the older code', () {
      final older = DeepLinkService.parse(
        Uri.parse('https://app.tenaxcode.com/invite/other?ref=AB12'),
      );
      expect(_parse('').mergedOnto(older).referralCode, isNull);
    });
  });

  group('registrationFieldsFor', () {
    test('partner link sends only ibm_link_code, UTM and landing_url', () {
      final intent = _parse('?ref=AB12&utm_source=fb&utm_medium=ad');
      final fields = DeepLinkService.registrationFieldsFor(intent, 'AB12');
      expect(fields['ibm_link_code'], 'AB12');
      expect(fields.containsKey('ib_affiliate_refcode'), isFalse);
      expect(fields['referral_source'], 'link');
      expect(fields['utm_source'], 'fb');
      expect(fields['utm_medium'], 'ad');
      expect(fields['landing_url'], intent.landingUrl);
    });

    test('legacy link sends ib_affiliate_refcode', () {
      final intent = _parse('?sponsorcode=IB_1');
      final fields = DeepLinkService.registrationFieldsFor(intent, 'IB_1');
      expect(fields['ib_affiliate_refcode'], 'IB_1');
      expect(fields.containsKey('ibm_link_code'), isFalse);
    });

    test('a code the user typed goes as ib_affiliate_refcode', () {
      final intent = _parse('?ref=AB12&utm_source=fb');
      final fields = DeepLinkService.registrationFieldsFor(intent, 'TYPED1');
      expect(fields['ib_affiliate_refcode'], 'TYPED1');
      expect(fields.containsKey('ibm_link_code'), isFalse);
      expect(fields.containsKey('referral_source'), isFalse);
      expect(fields['utm_source'], 'fb');
    });

    test('no invite and no code sends nothing', () {
      expect(DeepLinkService.registrationFieldsFor(null, ''), isEmpty);
      expect(DeepLinkService.registrationFieldsFor(null, ' X1 '), {
        'ib_affiliate_refcode': 'X1',
      });
    });
  });
}
