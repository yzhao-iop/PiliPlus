import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Regression for the liquid-glass settings sliders: the package slider only
/// registered a horizontal drag recognizer, so a plain tap on the visible
/// track did nothing at all (the thumb enlarged and snapped back). Flutter's
/// Slider seeks to the tapped position; the glass slider must too.
void main() {
  const sliderWidth = 400.0;
  const sliderHeight = 60.0;
  const thumbRadius = 14.0;
  const trackWidth = sliderWidth - thumbRadius * 2;
  const globalLeft = (800.0 - sliderWidth) / 2;
  const globalTop = (600.0 - sliderHeight) / 2;
  // Track geometry is thumb-centred, exactly like the widget's painter.
  double xForFraction(double f) => globalLeft + thumbRadius + trackWidth * f;
  const y = globalTop + sliderHeight / 2;

  Future<({List<double> starts, List<double> changes, List<double> ends})>
  pumpSlider(
    WidgetTester tester, {
    double initial = 1.0,
    double min = 0.3,
    double max = 1.0,
    int? divisions = 14,
  }) async {
    var value = initial;
    final starts = <double>[];
    final changes = <double>[];
    final ends = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: sliderWidth,
              height: sliderHeight,
              child: StatefulBuilder(
                builder: (context, setState) => GlassSlider(
                  value: value,
                  min: min,
                  max: max,
                  divisions: divisions,
                  trackHeight: 6,
                  thumbRadius: thumbRadius,
                  onChangeStart: starts.add,
                  onChangeEnd: ends.add,
                  onChanged: (next) {
                    changes.add(next);
                    setState(() => value = next);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return (starts: starts, changes: changes, ends: ends);
  }

  testWidgets('tapping the glass track seeks to that position', (tester) async {
    final calls = await pumpSlider(tester);
    expect(calls.changes, isEmpty);

    // Opacity popover range is 0.30..1.00 with 14 divisions (step 0.05).
    // Mid-track is 0.65; the old drag-only recognizer left it at 1.00.
    await tester.tapAt(Offset(xForFraction(.5), y));
    await tester.pump();

    expect(calls.starts, [1.0]);
    expect(calls.changes, hasLength(1));
    expect(calls.changes.single, closeTo(.65, 1e-9));
    expect(calls.ends, hasLength(1));
    expect(calls.ends.single, closeTo(.65, 1e-9));

    // A second tap elsewhere keeps adjusting, toward the low end of the range.
    await tester.tapAt(Offset(xForFraction(.2), y));
    await tester.pump();
    expect(calls.starts.last, closeTo(.65, 1e-9));
    expect(calls.changes.last, closeTo(.45, 1e-9));
    expect(calls.ends.last, closeTo(.45, 1e-9));
  });

  testWidgets('taps at either end clamp to min and max', (tester) async {
    final calls = await pumpSlider(tester);
    await tester.tapAt(const Offset(globalLeft + 1, y));
    await tester.pump();
    expect(calls.changes.last, closeTo(.3, 1e-9));

    await tester.tapAt(const Offset(globalLeft + sliderWidth - 1, y));
    await tester.pump();
    expect(calls.changes.last, closeTo(1.0, 1e-9));
  });

  testWidgets('continuous frost slider snaps taps to its divisions', (
    tester,
  ) async {
    final calls = await pumpSlider(
      tester,
      initial: .9,
      min: 0,
      max: 1,
      divisions: 20,
    );
    // Frost range is 0..1 with 20 divisions (step 0.05); half track -> 0.50.
    await tester.tapAt(Offset(xForFraction(.5), y));
    await tester.pump();
    expect(calls.changes.last, closeTo(.5, 1e-9));
    expect(calls.ends.last, closeTo(.5, 1e-9));
  });

  testWidgets('horizontal dragging still adjusts after adding tap support', (
    tester,
  ) async {
    final calls = await pumpSlider(tester);
    // Start on the 100% thumb and drag left halfway along the thumb travel.
    await tester.dragFrom(
      Offset(xForFraction(1), y),
      const Offset(-trackWidth * .5, 0),
    );
    await tester.pump();
    expect(calls.changes, isNotEmpty);
    expect(calls.changes.last, closeTo(.65, .02));
    expect(calls.ends, isNotEmpty);
    expect(calls.ends.last, calls.changes.last);
  });
}
