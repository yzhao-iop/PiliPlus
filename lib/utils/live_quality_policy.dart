import 'package:PiliPlus/models/common/video/base_quality.dart';

/// Pure quality ordering helpers for live adaptive quality.
abstract final class LiveQualityPolicy {
  static LiveQuality? normalize(
    LiveQuality? desired,
    List<LiveQuality> available,
  ) {
    if (desired == null) return null;
    if (available.isEmpty || available.contains(desired)) return desired;
    LiveQuality? lower;
    for (final quality in available) {
      if (quality.code <= desired.code &&
          (lower == null || quality.code > lower.code)) {
        lower = quality;
      }
    }
    if (lower != null) return lower;
    LiveQuality? lowest;
    for (final quality in available) {
      if (lowest == null || quality.code < lowest.code) lowest = quality;
    }
    return lowest ?? desired;
  }

  static LiveQuality? lower(
    LiveQuality current,
    List<LiveQuality> available,
  ) {
    LiveQuality? result;
    for (final quality in available) {
      if (quality.code < current.code &&
          (result == null || quality.code > result.code)) {
        result = quality;
      }
    }
    return result;
  }

  static LiveQuality? higher(
    LiveQuality current,
    LiveQuality ceiling,
    List<LiveQuality> available,
  ) {
    LiveQuality? result;
    for (final quality in available) {
      if (quality.code > current.code &&
          quality.code <= ceiling.code &&
          (result == null || quality.code < result.code)) {
        result = quality;
      }
    }
    return result;
  }
}
