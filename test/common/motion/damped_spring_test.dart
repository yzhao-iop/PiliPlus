import 'package:PiliPlus/common/motion/damped_spring.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('critically damped spring settles without overshoot', () {
    final spring = DampedSpring(
      dampingRatio: 1.0,
      stiffness: 1000,
      visibilityThreshold: 0.001,
      initial: 0,
    )..animateTo(1);
    var maxValue = 0.0;
    var frames = 0;
    while (spring.isRunning && frames < 600) {
      spring.step(1 / 120);
      maxValue = maxValue > spring.value ? maxValue : spring.value;
      frames++;
    }
    expect(spring.value, 1.0);
    expect(spring.velocity, 0.0);
    expect(maxValue, lessThanOrEqualTo(1.0));
    expect(frames, lessThan(120));
  });

  test('underdamped spring overshoots and rings back', () {
    final spring = DampedSpring(
      dampingRatio: 0.5,
      stiffness: 300,
      visibilityThreshold: 0.01,
      initial: 0,
    )..animateTo(1);
    var maxValue = 0.0;
    var minAfterPeak = 1.0;
    var sawPeak = false;
    for (var i = 0; i < 600 && spring.isRunning; i++) {
      spring.step(1 / 120);
      if (spring.value > maxValue) {
        maxValue = spring.value;
        sawPeak = true;
      } else if (sawPeak && spring.value < minAfterPeak) {
        minAfterPeak = spring.value;
      }
    }
    expect(maxValue, greaterThan(1.1));
    expect(minAfterPeak, lessThan(1.0));
    expect(spring.value, 1.0);
  });

  test('retargeting preserves value and momentum', () {
    final spring = DampedSpring(
      dampingRatio: 1.0,
      stiffness: 1000,
      visibilityThreshold: 0.001,
      initial: 0,
    )..animateTo(2);
    for (var i = 0; i < 10; i++) {
      spring.step(1 / 120);
    }
    final value = spring.value;
    final velocity = spring.velocity;
    expect(value, greaterThan(0));
    expect(velocity, greaterThan(0));
    spring.animateTo(1);
    expect(spring.value, value);
    expect(spring.velocity, velocity);
    expect(spring.target, 1);
  });

  test('large frame steps are clamped and sub-stepped stably', () {
    final spring =
        DampedSpring(
            dampingRatio: 1.0,
            stiffness: 1000,
            visibilityThreshold: 0.001,
            initial: 0,
          )
          ..animateTo(1)
          ..step(2.0);
    expect(spring.value.isFinite, isTrue);
    expect(spring.value, lessThanOrEqualTo(1.0));
    expect(spring.value, greaterThan(0.3));
  });

  test('retune softens retraction without jumping value or velocity', () {
    final spring = DampedSpring(
      dampingRatio: 1.0,
      stiffness: 1000,
      visibilityThreshold: 0.001,
      initial: 0,
    )..animateTo(1);
    for (var i = 0; i < 30; i++) {
      spring.step(1 / 120);
    }
    final value = spring.value;
    final velocity = spring.velocity;
    spring.retune(dampingRatio: 0.72, stiffness: 140);
    expect(spring.value, value);
    expect(spring.velocity, velocity);
    expect(spring.dampingRatio, 0.72);
    expect(spring.stiffness, 140);
    spring.animateTo(0);
    var frames = 0;
    while (spring.isRunning && frames < 300) {
      spring.step(1 / 120);
      frames++;
    }
    expect(spring.value, 0);
    expect(frames, greaterThan(20));
  });

  test('snapTo stops motion immediately', () {
    final spring =
        DampedSpring(
            dampingRatio: 0.5,
            stiffness: 300,
            visibilityThreshold: 0.01,
            initial: 0,
          )
          ..animateTo(1)
          ..step(1 / 60)
          ..snapTo(0.25);
    expect(spring.value, 0.25);
    expect(spring.target, 0.25);
    expect(spring.velocity, 0);
    expect(spring.isRunning, isFalse);
    expect(spring.step(1 / 60), isFalse);
  });
}
