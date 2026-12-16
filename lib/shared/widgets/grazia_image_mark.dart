import 'package:flutter/material.dart';

/// The white Grazia logo in the bottom-right corner of an AI image as shown in the app. Saved and shared
/// files get the same mark burned in (watermarkRender), so the mark is never doubled on the file itself.
class GraziaImageMark extends StatelessWidget {
  final Widget child;
  final double logoWidth;
  const GraziaImageMark({super.key, required this.child, this.logoWidth = 76});

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          Positioned(
            right: 10,
            bottom: 10,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14)],
                ),
                child: Image.asset('assets/brand/grazia-logo-white.png', width: logoWidth),
              ),
            ),
          ),
        ],
      );
}
