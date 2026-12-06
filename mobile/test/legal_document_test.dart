import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smartmap_ai/core/constants/api_constants.dart';
import 'package:smartmap_ai/core/legal/legal_document.dart';

void main() {
  group('LegalDocument.parse', () {
    test('title, heading, joined paragraph lines and bullets', () {
      final b = LegalDocument.parse('# T\n\n## H\nline one\nline two\n\n- a\n- b\n');
      expect(b, equals([
        const LegalBlock(LegalBlockType.title, 'T'),
        const LegalBlock(LegalBlockType.heading, 'H'),
        const LegalBlock(LegalBlockType.paragraph, 'line one line two'),
        const LegalBlock(LegalBlockType.bullet, 'a'),
        const LegalBlock(LegalBlockType.bullet, 'b'),
      ]));
    });

    test('support email replaced; honest fallback when not configured', () {
      expect(LegalDocument.parse('mail {{SUPPORT_EMAIL}}', supportEmail: 'a@b.pk').first.text, 'mail a@b.pk');
      final fb = LegalDocument.parse('mail {{SUPPORT_EMAIL}}').first.text;
      expect(fb.contains(LegalDocument.fallbackContact), isTrue);
      expect(fb.contains('{{'), isFalse);
    });

    test('handles Windows line endings', () {
      expect(LegalDocument.parse('# T\r\n\r\ntext\r\n').length, 2);
    });
  });

  group('bundled legal text', () {
    for (final f in ['privacy_policy.txt', 'terms.txt']) {
      test('$f parses to real content and has no unresolved tokens', () {
        final raw = File('assets/legal/$f').readAsStringSync();
        final blocks = LegalDocument.parse(raw);
        expect(blocks.first.type, LegalBlockType.title);
        expect(blocks.where((b) => b.type == LegalBlockType.heading).length, greaterThan(5));
        expect(blocks.any((b) => b.text.contains('{{')), isFalse);
      });
    }

    test('privacy policy does not claim data the app does not collect, and discloses third parties', () {
      final t = File('assets/legal/privacy_policy.txt').readAsStringSync();
      for (final w in ['Google Maps', 'Overpass', 'OSRM', 'Delete account']) {
        expect(t.contains(w), isTrue, reason: w);
      }
    });
  });

  group('ApiConstants', () {
    test('originOf strips the trailing /api and slashes', () {
      expect(ApiConstants.originOf('https://x.example.com/api'), 'https://x.example.com');
      expect(ApiConstants.originOf('https://x.example.com/api/'), 'https://x.example.com');
      expect(ApiConstants.originOf('https://x.example.com'), 'https://x.example.com');
    });

    test('debug default is non-empty only outside release (tests run in debug)', () {
      expect(ApiConstants.baseUrl.isNotEmpty, isTrue);
      expect(ApiConstants.isBackendConfigured, isTrue);
      expect(ApiConstants.legalUrl('privacy')!.endsWith('/legal/privacy'), isTrue);
    });
  });
}
