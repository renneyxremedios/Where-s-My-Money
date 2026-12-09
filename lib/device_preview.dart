import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:material_ui/material_ui.dart';

const devicePreviewEnabled =
    !kReleaseMode && bool.fromEnvironment('MONEY_DEVICE_PREVIEW');

enum DeviceViewport {
  actual('Actual size'),
  androidCompact('Android · Compact', Size(360, 800), 24, 24),
  androidTall('Android · Tall', Size(412, 915), 24, 24),
  iosCompact('iOS · Compact', Size(375, 667), 20),
  iosTall('iOS · Tall', Size(393, 852), 59, 34);

  const DeviceViewport(this.label, [this.size, this.top = 0, this.bottom = 0]);

  final String label;
  final Size? size;
  final double top, bottom;

  String? get dimensions {
    final frame = size;
    if (frame == null) return null;
    final ratio = (frame.height / frame.width).toStringAsFixed(2);
    return '${frame.width.toInt()} × ${frame.height.toInt()} · 1:$ratio';
  }
}

class DevicePreviewFrame extends StatelessWidget {
  const DevicePreviewFrame({
    super.key,
    required this.viewport,
    required this.child,
  });

  final DeviceViewport viewport;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = viewport.size;
    if (size == null) return child;
    final media = MediaQuery.of(context);
    final padding = EdgeInsets.only(top: viewport.top, bottom: viewport.bottom);
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox.fromSize(
            size: size,
            child: ClipRect(
              child: MediaQuery(
                data: media.copyWith(
                  size: size,
                  viewPadding: padding,
                  padding: media.viewInsets.bottom > 0
                      ? padding.copyWith(bottom: 0)
                      : padding,
                  displayFeatures: const [],
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
