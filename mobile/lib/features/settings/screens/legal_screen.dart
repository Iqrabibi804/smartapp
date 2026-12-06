import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/legal/legal_document.dart';
import '../../../core/theme/design_tokens.dart';

enum LegalKind {
  privacy('Privacy Policy', 'assets/legal/privacy_policy.txt', 'privacy'),
  terms('Terms of Use', 'assets/legal/terms.txt', 'terms');

  const LegalKind(this.title, this.asset, this.webPage);
  final String title;
  final String asset;
  final String webPage;
}

/// Shows a bundled legal document. It works offline because the text ships
/// inside the app; the website copy is offered when a backend is configured.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.kind});

  final LegalKind kind;

  @override
  Widget build(BuildContext context) {
    final webUrl = ApiConstants.legalUrl(kind.webPage);
    return Scaffold(
      backgroundColor: AppTokens.dashboardBg,
      appBar: AppBar(title: Text(kind.title)),
      body: FutureBuilder<String>(
        future: rootBundle.loadString(kind.asset),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError || !snap.hasData) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Could not load this document. Please restart the app and try again.'),
              ),
            );
          }
          final blocks = LegalDocument.parse(snap.data!, supportEmail: ApiConstants.supportEmail);
          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                for (final b in blocks) _block(context, b),
                if (webUrl != null) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => launchUrl(Uri.parse(webUrl), mode: LaunchMode.externalApplication),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Open the website version'),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _block(BuildContext context, LegalBlock b) {
    switch (b.type) {
      case LegalBlockType.title:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(b.text, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        );
      case LegalBlockType.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 6),
          child: Semantics(
            header: true,
            child: Text(b.text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ),
        );
      case LegalBlockType.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(b.text, style: const TextStyle(fontSize: 15, height: 1.5)),
        );
      case LegalBlockType.bullet:
        return Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•  ', style: TextStyle(fontSize: 15, height: 1.5)),
              Expanded(child: Text(b.text, style: const TextStyle(fontSize: 15, height: 1.5))),
            ],
          ),
        );
    }
  }
}
