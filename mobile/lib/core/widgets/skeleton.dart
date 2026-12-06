import 'package:flutter/material.dart';

/// Grey placeholder rows shown while a list loads, instead of a blank screen
/// or a lone spinner. Pulses gently unless the device asks to reduce motion.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.itemCount = 6, this.semanticsLabel = 'Loading'});

  final int itemCount;
  final String semanticsLabel;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    Widget row() => Container(
          height: 84,
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFE2E8F0),
            borderRadius: BorderRadius.circular(14),
          ),
        );
    return Semantics(
      label: widget.semanticsLabel,
      liveRegion: true,
      child: ExcludeSemantics(
        child: ListView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          itemCount: widget.itemCount,
          itemBuilder: (_, __) => reduceMotion
              ? row()
              : FadeTransition(opacity: Tween<double>(begin: 0.45, end: 1).animate(_controller), child: row()),
        ),
      ),
    );
  }
}
