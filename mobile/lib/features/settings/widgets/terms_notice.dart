import 'package:flutter/material.dart';

import '../screens/legal_screen.dart';

/// "By signing up you agree to our Terms of Use and Privacy Policy" with both
/// documents one tap away. Links keep a 44 dp touch height.
class TermsNotice extends StatelessWidget {
  const TermsNotice({super.key, required this.action, this.color});

  /// e.g. "signing up" or "logging in".
  final String action;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: 13, color: color ?? Theme.of(context).hintColor);
    Widget link(String label, LegalKind kind) => TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => LegalScreen(kind: kind)),
          ),
          child: Text(label, style: const TextStyle(fontSize: 13, decoration: TextDecoration.underline)),
        );

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('By $action you agree to our ', style: base),
        link('Terms of Use', LegalKind.terms),
        Text(' and ', style: base),
        link('Privacy Policy', LegalKind.privacy),
      ],
    );
  }
}
