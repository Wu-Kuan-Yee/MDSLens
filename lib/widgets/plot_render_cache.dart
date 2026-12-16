import 'dart:collection';

import 'package:fl_chart/fl_chart.dart';

import '../models/app_state.dart';

int plotRenderPointBudget(double pixels) {
  if (!pixels.isFinite || pixels <= 0) return 256;
  return pixels.ceil().clamp(64, 4096) * 4;
}

/// Immutable geometry derived from one waveform series for chart rendering.
class PlotSeriesRenderData {
  final List<FlSpot> spots;
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;

  const PlotSeriesRenderData({
    required this.spots,
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
  });
}

class _CacheEntry {
  final Object source;
  final int pointCount;
  final int maxPoints;
  final double? minX;
  final double? maxX;
  final PlotSeriesRenderData renderData;

  const _CacheEntry({
    required this.source,
    required this.pointCount,
    required this.maxPoints,
    required this.minX,
    required this.maxX,
    required this.renderData,
  });
}

/// Retains expensive MinMax decimation results while a series is unchanged.
///
/// Crosshair and theme notifications rebuild every visible plot. Waveforms are
/// replaced, rather than mutated, when a fetch completes, so identity plus the
/// point count is a cheap cache key for normal application use.
class PlotRenderCache {
  final Map<SeriesData, _CacheEntry> _entries =
      HashMap<SeriesData, _CacheEntry>.identity();

  PlotSeriesRenderData render(
    SeriesData series, {
    int maxPoints = 2000,
    double? minX,
    double? maxX,
  }) {
    final points = series.points;
    final interleaved = series.interleavedPoints;
    final uniform = series.uniformY;
    final source = points?.isNotEmpty == true
        ? points!
        : interleaved?.isNotEmpty == true
            ? interleaved!
            : uniform;
    if (source == null || series.pointCount == 0) {
      throw ArgumentError.value(source, 'series', 'must not be empty');
    }

    final existing = _entries[series];
    if (existing != null &&
        identical(existing.source, source) &&
        existing.pointCount == series.pointCount &&
        existing.maxPoints == maxPoints &&
        existing.minX == minX &&
        existing.maxX == maxX) {
      return existing.renderData;
    }

    final visible = identical(source, uniform)
        ? _visibleUniformRange(series, minX, maxX)
        : _visibleRange(series, minX, maxX);
    final spots =
        _envelope(series, maxPoints, visible.$1, visible.$2, minX, maxX);
    var renderedMinX = spots.first.x;
    var renderedMaxX = spots.first.x;
    var minY = spots.first.y;
    var maxY = spots.first.y;
    for (var i = 1; i < spots.length; i++) {
      final spot = spots[i];
      if (spot.x < renderedMinX) renderedMinX = spot.x;
      if (spot.x > renderedMaxX) renderedMaxX = spot.x;
      if (spot.y < minY) minY = spot.y;
      if (spot.y > maxY) maxY = spot.y;
    }

    final renderData = PlotSeriesRenderData(
      spots: spots,
      minX: renderedMinX,
      maxX: renderedMaxX,
      minY: minY,
      maxY: maxY,
    );
    _entries[series] = _CacheEntry(
      source: source,
      pointCount: series.pointCount,
      maxPoints: maxPoints,
      minX: minX,
      maxX: maxX,
      renderData: renderData,
    );
    return renderData;
  }

  (int, int) _visibleRange(
    SeriesData series,
    double? minX,
    double? maxX,
  ) {
    final count = series.pointCount;
    if (minX == null ||
        maxX == null ||
        !minX.isFinite ||
        !maxX.isFinite ||
        minX >= maxX ||
        count < 2) {
      return (0, count);
    }
    final ascending = series.pointXAt(0) <= series.pointXAt(count - 1);
    bool before(double value) => ascending ? value < minX : value > maxX;
    bool through(double value) => ascending ? value <= maxX : value >= minX;

    var low = 0;
    var high = count;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (before(series.pointXAt(middle))) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    final start = (low - 1).clamp(0, count - 1);
    low = start;
    high = count;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (through(series.pointXAt(middle))) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return (start, (low + 1).clamp(start + 1, count));
  }

  (int, int) _visibleUniformRange(
    SeriesData series,
    double? minX,
    double? maxX,
  ) {
    final count = series.uniformY!.length;
    if (minX == null ||
        maxX == null ||
        !minX.isFinite ||
        !maxX.isFinite ||
        minX >= maxX ||
        count < 2) {
      return (0, count);
    }
    final step = series.uniformStep;
    if (step == 0 || !step.isFinite) return (0, count);
    final first = ((minX - series.uniformStart) / step).floor();
    final last = ((maxX - series.uniformStart) / step).ceil();
    if (step > 0) {
      return (
        (first - 1).clamp(0, count - 1),
        (last + 2).clamp(1, count),
      );
    }
    return (
      (last - 1).clamp(0, count - 1),
      (first + 2).clamp(1, count),
    );
  }

  void retain(Iterable<SeriesData> activeSeries) {
    final active = HashSet<SeriesData>.identity()..addAll(activeSeries);
    _entries.removeWhere((series, _) => !active.contains(series));
  }

  // Emit real samples in acquisition order, never synthetic vertical pairs.
  List<FlSpot> _envelope(SeriesData s, int budget, int start, int end,
      double? minX, double? maxX) {
    final count = end - start;
    final values = s.uniformY;
    final uniform = values != null &&
        s.points?.isNotEmpty != true &&
        s.interleavedPoints?.isNotEmpty != true;
    FlSpot spot(int i) => FlSpot(s.pointXAt(i), s.pointYAt(i));
    if (count <= budget || count <= 4) {
      return List.unmodifiable(List.generate(count, (i) => spot(start + i)));
    }
    final columns = (budget ~/ 4).clamp(1, count);
    final firstX = s.pointXAt(start);
    final lastX = s.pointXAt(end - 1);
    final ascending = firstX <= lastX;
    final bounded = minX != null &&
        maxX != null &&
        minX.isFinite &&
        maxX.isFinite &&
        minX < maxX;
    final left = bounded ? (ascending ? minX : maxX) : firstX;
    final right = bounded ? (ascending ? maxX : minX) : lastX;
    final dx = (right - left) / columns;
    final spots = <FlSpot>[];
    final mins = s.minYBlocks;
    final maxs = s.maxYBlocks;
    final block = s.minMaxBlockSize;
    final indexed = uniform &&
        block > 0 &&
        mins != null &&
        maxs != null &&
        mins.length == maxs.length;
    var begin = start;
    for (var col = 1; col <= columns && begin < end; col++) {
      var stop = end;
      if (col != columns && dx.isFinite && dx != 0) {
        final edge = left + col * dx;
        if (uniform && s.uniformStep != 0) {
          stop = ((edge - s.uniformStart) / s.uniformStep)
              .ceil()
              .clamp(begin, end);
        } else {
          var low = begin;
          while (low < stop) {
            final mid = (low + stop) ~/ 2;
            final x = s.pointXAt(mid);
            if (ascending ? x < edge : x > edge) {
              low = mid + 1;
            } else {
              stop = mid;
            }
          }
        }
      }
      if (stop <= begin) continue;
      var lo = -1, hi = -1;
      var lowY = double.infinity, highY = double.negativeInfinity;
      var i = begin;
      // Rust stores values, not indices. Resolve only the winning blocks.
      var lowBlock = false, highBlock = false;
      while (i < stop) {
        final whole = indexed &&
            i + block <= stop &&
            i % block == 0 &&
            i ~/ block < mins.length;
        final y = whole
            ? mins[i ~/ block]
            : uniform
                ? values[i]
                : s.pointYAt(i);
        final z = whole ? maxs[i ~/ block] : y;
        if (y.isFinite && y < lowY) {
          lowY = y;
          lo = i;
          lowBlock = whole;
        }
        if (z.isFinite && z > highY) {
          highY = z;
          hi = i;
          highBlock = whole;
        }
        i += whole ? block : 1;
      }
      if (lowBlock) {
        final limit = lo + block;
        while (lo + 1 < limit && values![lo] != lowY) {
          lo++;
        }
      }
      if (highBlock) {
        final limit = hi + block;
        while (hi + 1 < limit && values![hi] != highY) {
          hi++;
        }
      }
      if (lo > hi) {
        final swap = lo;
        lo = hi;
        hi = swap;
      }
      void emit(int index) {
        final point = spot(index);
        if (point.x.isFinite && point.y.isFinite) spots.add(point);
      }

      emit(begin);
      if (lo > begin && lo < stop - 1) emit(lo);
      if (hi > begin && hi != lo && hi < stop - 1) emit(hi);
      if (stop > begin + 1) emit(stop - 1);
      begin = stop;
    }
    return List.unmodifiable(spots.isEmpty ? [spot(start)] : spots);
  }
}
