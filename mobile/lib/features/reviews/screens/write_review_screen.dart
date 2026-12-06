import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/legal/terms_acceptance.dart';
import '../../../core/services/api_client.dart';
import '../../settings/screens/legal_screen.dart';
import '../services/reviews_service.dart';

/// Rating + optional comment. Nothing here claims verification: the server
/// only checks that you are logged in. If posting fails the form keeps the
/// person's text and says why, instead of pretending it was saved.
class WriteReviewScreen extends ConsumerStatefulWidget {
  final String placeId;
  final String placeName;

  const WriteReviewScreen({super.key, required this.placeId, required this.placeName});

  @override
  ConsumerState<WriteReviewScreen> createState() => _WriteReviewScreenState();
}

class _WriteReviewScreenState extends ConsumerState<WriteReviewScreen> {
  double _rating = 0;
  final _commentController = TextEditingController();
  bool _submitting = false;
  late final bool _termsAlreadyAccepted = TermsAcceptance.isAccepted;
  late bool _termsChecked = _termsAlreadyAccepted;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Rebuild so the "unsaved changes" guard follows what has been typed.
    _commentController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  bool get _hasInput => _rating > 0 || _commentController.text.trim().isNotEmpty;

  Future<void> _confirmDiscard() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard this review?'),
        content: const Text('What you wrote will be lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _submit() async {
    if (_rating == 0) {
      setState(() => _error = 'Please choose a star rating.');
      return;
    }
    if (!_termsChecked) {
      setState(() => _error = 'Please accept the Terms of Use to post a review.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(reviewsServiceProvider).submit(
            placeId: widget.placeId,
            rating: _rating,
            comment: _commentController.text.trim(),
          );
      if (!_termsAlreadyAccepted) await TermsAcceptance.accept();
      ref.invalidate(placeReviewsProvider(widget.placeId));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thanks! Your review was posted.')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      // Keep the form exactly as it is so nothing the person typed is lost.
      if (!mounted) return;
      setState(() => _error = friendlyErrorMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_hasInput || _submitting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(title: Text('Review ${widget.placeName}')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Your rating', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 8),
                Row(
                  children: List.generate(5, (i) {
                    final starValue = i + 1;
                    return IconButton(
                      tooltip: 'Rate $starValue ${starValue == 1 ? 'star' : 'stars'}',
                      onPressed: _submitting ? null : () => setState(() => _rating = starValue.toDouble()),
                      icon: Icon(
                        _rating >= starValue ? Icons.star : Icons.star_border,
                        color: Colors.amber,
                        size: 32,
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 16),
                const Text('Your review (optional)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 8),
                TextField(
                  controller: _commentController,
                  enabled: !_submitting,
                  maxLines: 4,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Share details of your experience. Please do not include phone numbers or addresses.',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                if (!_termsAlreadyAccepted) ...[
                  const SizedBox(height: 4),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _termsChecked,
                    onChanged: _submitting ? null : (v) => setState(() => _termsChecked = v ?? false),
                    title: const Text(
                      'I agree to the Terms of Use and will not post abusive, fake or private content.',
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const LegalScreen(kind: LegalKind.terms)),
                      ),
                      child: const Text('Read the Terms of Use'),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline, size: 18, color: Color(0xFFB91C1C)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(_error!, style: const TextStyle(fontSize: 14, color: Color(0xFF991B1B))),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F172A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _submitting ? null : _submit,
                    icon: _submitting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      _submitting ? 'Posting…' : (_error != null ? 'Try again' : 'Post review'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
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
