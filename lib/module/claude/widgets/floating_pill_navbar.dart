import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../app_theme.dart';

/// Floating navigation with equal tab slots and screen-relative side margins.
/// Tab order, labels and callbacks are shared by embedded and standalone chat.
class FloatingPillNavbar extends StatelessWidget {
  final List<Widget> icons;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const FloatingPillNavbar({
    super.key,
    required this.icons,
    required this.currentIndex,
    required this.onTap,
  }) : assert(icons.length == 5, 'icons harus 5 item');

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    const labels = ['Chat', 'Prompt', 'Ruang Kreasi', 'Server', 'Pengaturan'];
    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = MediaQuery.sizeOf(context).width;
        // Use screen margins once, not again when the parent is already inset.
        // A tablet still gets a compact, centered navigation surface.
        final double pillWidth = AppDims.floatingBarWidth(
          screenWidth,
          constraints.maxWidth,
        );
        final double slotWidth = pillWidth / icons.length;
        final double iconSize = (slotWidth * 0.38).clamp(24.0, 26.0);
        final double indicatorWidth = math.min(64, slotWidth - 4);
        return Center(
          child: SizedBox(
            key: const ValueKey('floating-nav-surface'),
            width: pillWidth,
            height: AppDims.pillHeight,
            child: GlassContainer(
              // Permukaan kaca menggantikan pill polos. Lapisan own-layer
              // dipakai karena navbar adalah chrome mengambang, bukan kartu
              // di dalam konten.
              useOwnLayer: true,
              quality: GlassQuality.premium,
              settings: const LiquidGlassSettings(
                blur: 12,
                thickness: 28,
                refractiveIndex: 1.5,
              ),
              shape: LiquidRoundedSuperellipse(
                borderRadius: AppDims.pillHeight / 2,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: AppDims.animNav,
                    // Overshoot ringan menyerupai jelly iOS saat pill berpindah.
                    curve: Curves.easeOutBack,
                    left: currentIndex * slotWidth +
                        (slotWidth - indicatorWidth) / 2,
                    top: (AppDims.pillHeight - AppDims.indicatorDiameter) / 2,
                    child: IgnorePointer(
                      child: Container(
                        key: const ValueKey('floating-nav-indicator'),
                        width: indicatorWidth,
                        height: AppDims.indicatorDiameter,
                        decoration: ShapeDecoration(
                          color: c.indicatorBg,
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: List.generate(icons.length, (i) {
                      return Expanded(
                        child: SizedBox(
                          height: AppDims.pillHeight,
                          child: Center(
                            child: Semantics(
                              selected: i == currentIndex,
                              child: IconButton(
                                // The pill already paints a selected capsule.
                                // A second pressed ink circle looked like a
                                // duplicate shadow on top of that indicator.
                                style: ButtonStyle(
                                  overlayColor:
                                      MaterialStateProperty.resolveWith<Color>(
                                    (states) =>
                                        states.contains(MaterialState.focused)
                                            ? c.accent.withOpacity(0.14)
                                            : Colors.transparent,
                                  ),
                                  splashFactory: NoSplash.splashFactory,
                                  elevation: MaterialStateProperty.all(0),
                                  shadowColor: MaterialStateProperty.all(
                                      Colors.transparent),
                                  foregroundColor:
                                      MaterialStateProperty.all(c.navIcon),
                                ),
                                tooltip: labels[i],
                                splashColor: Colors.transparent,
                                highlightColor: Colors.transparent,
                                hoverColor: Colors.transparent,
                                focusColor: c.accent.withOpacity(0.14),
                                color: c.navIcon,
                                constraints: const BoxConstraints.tightFor(
                                  width: 48,
                                  height: 48,
                                ),
                                padding: EdgeInsets.zero,
                                onPressed: () => onTap(i),
                                icon: SizedBox.square(
                                  dimension: iconSize,
                                  child: icons[i],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
