import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/design_tokens.dart';
import '../../auth/services/auth_providers.dart';
import '../../reviews/services/blocked_users_provider.dart';
import 'blocked_users_screen.dart';
import 'legal_screen.dart';

/// Privacy, terms, blocked users, support and account deletion in one place.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Future<void> _contactSupport(BuildContext context) async {
    final email = ApiConstants.supportEmail;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launchUrl(Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {'subject': 'SmartMap Punjab support'},
    ));
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text('No email app found. Write to $email.')));
    }
  }

  void _showSources(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Data sources'),
        content: const Text(
          'Place and facility data: © OpenStreetMap contributors (ODbL). '
          'This is community map data and does not show live opening status.\n\n'
          'Maps: Google Maps.\nDirections: OSRM (OpenStreetMap-based routing).\n\n'
          'SmartMap Punjab is an independent guide and is not affiliated with any government department.',
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    );
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (deleted == true) {
      navigator.popUntil((route) => route.isFirst);
      messenger.showSnackBar(const SnackBar(content: Text('Your account and data were deleted.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final blockedCount = ref.watch(blockedUsersProvider).length;

    Widget section(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
          child: Semantics(
            header: true,
            child: Text(title.toUpperCase(),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: AppTokens.textSecondary)),
          ),
        );

    return Scaffold(
      backgroundColor: AppTokens.dashboardBg,
      appBar: AppBar(title: const Text('Settings & privacy')),
      body: SafeArea(
        child: ListView(
          children: [
            if (user != null) ...[
              section('Account'),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(user.name),
                subtitle: Text(user.email),
              ),
              ListTile(
                key: const ValueKey('delete-account'),
                leading: const Icon(Icons.delete_forever_outlined, color: Colors.red),
                title: const Text('Delete account', style: TextStyle(color: Colors.red)),
                subtitle: const Text('Permanently remove your account and data'),
                onTap: () => _deleteAccount(context),
              ),
            ],
            section('Safety'),
            ListTile(
              leading: const Icon(Icons.block_outlined),
              title: const Text('Blocked users'),
              subtitle: Text(blockedCount == 0 ? 'No one blocked' : '$blockedCount blocked'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, const BlockedUsersScreen()),
            ),
            section('Legal'),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Privacy Policy'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, const LegalScreen(kind: LegalKind.privacy)),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Terms of Use'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, const LegalScreen(kind: LegalKind.terms)),
            ),
            ListTile(
              leading: const Icon(Icons.public),
              title: const Text('Data sources & credits'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showSources(context),
            ),
            section('Help'),
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: const Text('Contact support'),
              subtitle: Text(ApiConstants.supportEmail.isEmpty
                  ? 'Contact details are on our Google Play page'
                  : ApiConstants.supportEmail),
              enabled: ApiConstants.supportEmail.isNotEmpty,
              onTap: () => _contactSupport(context),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Asks for the password, deletes the account on the server, then reports back.
/// Wrong password or network problems are shown inline and nothing is lost.
class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog();

  @override
  ConsumerState<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Enter your password to confirm.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).deleteAccount(_password.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete your account?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This permanently deletes your account, reviews, saved places, lists, trips and business listings. It cannot be undone.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _password,
              obscureText: _hide,
              enabled: !_busy,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Enter your password to confirm',
                errorText: _error,
                errorMaxLines: 3,
                suffixIcon: IconButton(
                  tooltip: _hide ? 'Show password' : 'Hide password',
                  icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
              onSubmitted: (_) => _busy ? null : _delete(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: _busy ? null : _delete,
          child: _busy
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Delete permanently'),
        ),
      ],
    );
  }
}
