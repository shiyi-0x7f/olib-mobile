import 'package:flutter/material.dart';

/// Two windows on the same landscape. Only the connection indicator changes.
class PairedDevices extends StatelessWidget {
  const PairedDevices({super.key, required this.connected});
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    final rim = night ? const Color(0xff96b1e0) : const Color(0xff23436e);
    final art = night
        ? 'assets/landscape/night.webp'
        : 'assets/landscape/day.webp';
    Widget display(double width, double height, double focus, double radius) =>
        Container(
          width: width,
          height: height,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: rim,
            borderRadius: BorderRadius.circular(radius + 4),
            boxShadow: const [
              BoxShadow(
                blurRadius: 18,
                offset: Offset(0, 9),
                color: Color(0x2611274a),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Image.asset(
              art,
              alignment: Alignment(focus, .15),
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
        );
    return ExcludeSemantics(
      child: SizedBox(
        height: 176,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 300,
            height: 176,
            child: Stack(
              children: [
                Positioned(
                  left: 25,
                  top: 19,
                  child: display(211, 128, -.06, 7),
                ),
                Positioned(
                  left: 10,
                  top: 144,
                  child: Container(
                    width: 241,
                    height: 8,
                    decoration: BoxDecoration(
                      color: rim,
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(10),
                      ),
                    ),
                  ),
                ),
                Positioned(right: 26, top: 56, child: display(59, 106, .65, 8)),
                Positioned(
                  right: 48,
                  top: 60,
                  child: Container(
                    width: 16,
                    height: 4,
                    decoration: BoxDecoration(
                      color: rim,
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(4),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 189,
                  top: 90,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context).colorScheme.primary,
                      border: Border.all(
                        color: night ? const Color(0xff152747) : Colors.white,
                        width: 3,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 250),
                        child: Icon(
                          connected ? Icons.check_rounded : Icons.wifi_rounded,
                          key: ValueKey(connected),
                          color: Theme.of(context).colorScheme.onPrimary,
                          size: 24,
                        ),
                      ),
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
