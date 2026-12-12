import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:bench_shim/bench_shim.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'bench.dart';
import 'theme.dart';

// ---------------------------------------------------------------------------
// Sort: xorshift32, 1,000,000 values, standard library sort.

const int kSortCount = 1000000;
const int kSortSeed = 2463534242;

List<int> generateXorshift32() {
  final values = <int>[];
  var x = kSortSeed;
  for (var i = 0; i < kSortCount; i++) {
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    values.add(x);
  }
  return values;
}

String checksum(List<int> sorted) =>
    '${sorted[0]} / ${sorted[500000]} / ${sorted[999999]}';

/// Runs in a background isolate: generate (untimed), then sort (timed).
/// Returns the checksum and the wall-clock microsecond timestamp at which the
/// sort started, so the UI can include the hop back in the timing.
Future<(String, int)> _sortInBackground(RootIsolateToken token) async {
  BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  final values = generateXorshift32();
  await BenchShim.beginInterval('lab_sort_bg');
  final start = DateTime.now().microsecondsSinceEpoch;
  values.sort();
  return (checksum(values), start);
}

/// Top-level so the closure sent to the isolate captures only the token
/// (a closure created inside a State method can capture the State itself).
Future<(String, int)> runBackgroundSort(RootIsolateToken token) =>
    Isolate.run(() => _sortInBackground(token));

// ---------------------------------------------------------------------------
// Filter: Gaussian blur sigma 10 then sepia, at 4000 × 3000, on the GPU.

const List<double> kSepia = <double>[
  0.393, 0.769, 0.189, 0, 0, //
  0.349, 0.686, 0.168, 0, 0, //
  0.272, 0.534, 0.131, 0, 0, //
  0, 0, 0, 1, 0, //
];

class LabScreen extends StatefulWidget {
  const LabScreen({super.key});

  @override
  State<LabScreen> createState() => _LabScreenState();
}

class _LabScreenState extends State<LabScreen> {
  // Filter
  ui.Image? _source;
  ui.Image? _output;
  bool _filtering = false;
  String _filterResult = 'Filter: not run';

  // Sort
  bool _sorting = false;
  String _sortResult = 'Sort: not run';

  // Chart
  WebSocket? _socket;
  Timer? _chartTimer;
  final List<FlSpot> _spots = <FlSpot>[];
  final List<double> _values = <double>[];
  int _received = 0;
  int _drawn = 0;
  int _newestSeq = -1;
  int _lastDrawnSeq = -1;
  bool _chartStarted = false;
  bool _chartRunning = false;
  String _chartResult = 'Chart: not run';

  @override
  void initState() {
    super.initState();
    _decodeSource();
  }

  @override
  void dispose() {
    _chartTimer?.cancel();
    _socket?.close();
    super.dispose();
  }

  Future<void> _decodeSource() async {
    final data = await rootBundle.load('assets/lab/lab-12mp.jpg');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    if (mounted) setState(() => _source = frame.image);
  }

  Future<void> _runFilter() async {
    final src = _source;
    if (src == null || _filtering) return;
    setState(() => _filtering = true);
    await BenchShim.beginInterval('lab_filter').catchError((Object _) {});
    final sw = Stopwatch()..start();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      // Blur first, then the sepia colour matrix.
      ..imageFilter = ui.ImageFilter.compose(
        outer: const ColorFilter.matrix(kSepia),
        inner: ui.ImageFilter.blur(
          sigmaX: 10,
          sigmaY: 10,
          tileMode: TileMode.clamp,
        ),
      );
    canvas.drawImage(src, Offset.zero, paint);
    final picture = recorder.endRecording();
    final output = await picture.toImage(4000, 3000);
    picture.dispose();
    // toImage resolves once the GPU work is queued, not finished. Reading the
    // full-size pixels back waits for the GPU and leaves the output in memory,
    // like CIContext.createCGImage (SwiftUI) and makeNonTextureImage (React Native).
    await output.toByteData(format: ui.ImageByteFormat.rawRgba);

    if (!mounted) return;
    final old = _output;
    setState(() => _output = output);
    old?.dispose();
    // Same end point as the other stacks: the first vsync after the frame that
    // shows the output was committed (post-frame of that frame, then the next
    // frame callback), so the raster thread has drawn it.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      SchedulerBinding.instance.scheduleFrameCallback((_) {
        sw.stop();
        signpost(() => BenchShim.endInterval('lab_filter'));
        if (mounted) {
          setState(() {
            _filtering = false;
            _filterResult = 'Filter: ${sw.elapsedMilliseconds} ms';
          });
        }
      });
      SchedulerBinding.instance.scheduleFrame();
    });
  }

  Future<void> _sortUI() async {
    if (_sorting) return;
    setState(() => _sorting = true);
    // Let the button state paint before blocking the UI isolate.
    await SchedulerBinding.instance.endOfFrame;
    final values = generateXorshift32();
    await BenchShim.beginInterval('lab_sort_ui').catchError((Object _) {});
    final sw = Stopwatch()..start();
    values.sort();
    sw.stop();
    signpost(() => BenchShim.endInterval('lab_sort_ui'));
    setState(() {
      _sorting = false;
      _sortResult =
          'Sort (UI): ${sw.elapsedMilliseconds} ms · ${checksum(values)}';
    });
  }

  Future<void> _sortBackground() async {
    if (_sorting) return;
    setState(() => _sorting = true);
    String text;
    try {
      final (sum, start) = await runBackgroundSort(RootIsolateToken.instance!);
      final ms = (DateTime.now().microsecondsSinceEpoch - start) ~/ 1000;
      signpost(() => BenchShim.endInterval('lab_sort_bg'));
      text = 'Sort (background): $ms ms · $sum';
    } catch (e) {
      text = 'Sort (background): failed ($e)';
    }
    if (!mounted) return;
    setState(() {
      _sorting = false;
      _sortResult = text;
    });
  }

  Future<void> _startChart() async {
    if (_chartRunning) return;
    final wsUrl = LaunchConfig.current.baseURL.replaceFirst(
      RegExp(r'^http'),
      'ws',
    );
    setState(() {
      _chartRunning = true;
      _chartStarted = false;
      _received = 0;
      _drawn = 0;
      _newestSeq = -1;
      _lastDrawnSeq = -1;
      _values.clear();
      _spots.clear();
      _chartResult = 'Chart: connecting';
    });
    try {
      _socket = await WebSocket.connect('$wsUrl/ticks');
    } catch (_) {
      setState(() {
        _chartRunning = false;
        _chartResult = "Chart: couldn't connect";
      });
      return;
    }
    _chartTimer = Timer(const Duration(seconds: 30), _stopChart);
    _socket!.listen(
      (dynamic message) {
        final m = jsonDecode(message as String) as Map<String, dynamic>;
        _received++;
        _newestSeq = m['seq'] as int;
        _values.add((m['v'] as num).toDouble());
        if (_values.length > 300) _values.removeAt(0);
        if (mounted) setState(() {});
      },
      onDone: () {
        if (_chartRunning) _stopChart();
      },
    );
  }

  Future<void> _stopChart() async {
    if (!_chartRunning) return;
    _chartRunning = false;
    _chartTimer?.cancel();
    await _socket?.close();
    _socket = null;
    if (_chartStarted) signpost(() => BenchShim.endInterval('lab_chart'));
    if (mounted)
      setState(
        () => _chartResult = 'Chart: received $_received · drawn $_drawn',
      );
  }

  /// Called after every frame that rendered the chart with a given newest seq.
  void _chartRendered(int seq) {
    if (seq < 0 || seq == _lastDrawnSeq) return;
    _lastDrawnSeq = seq;
    _drawn++;
    if (!_chartStarted && _chartRunning) {
      _chartStarted = true;
      signpost(() => BenchShim.beginInterval('lab_chart', animation: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = LensColors.of(context);
    final titleStyle = LensText.title.copyWith(color: colors.textPrimary);
    final bodyStyle = LensText.body.copyWith(color: colors.textPrimary);
    final hintStyle = LensText.caption.copyWith(color: colors.textSecondary);

    _spots
      ..clear()
      ..addAll([
        for (var i = 0; i < _values.length; i++)
          FlSpot(i.toDouble(), _values[i]),
      ]);
    final seqAtBuild = _newestSeq;
    if (_chartRunning && seqAtBuild >= 0) {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => _chartRendered(seqAtBuild),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Lab')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // Filter --------------------------------------------------------
          Text('Filter', style: titleStyle),
          const SizedBox(height: 8),
          Text(_source == null ? 'Decoding image…' : 'Ready', style: hintStyle),
          const SizedBox(height: 8),
          _LabButton(
            id: 'lab_filter_run',
            label: 'Run filter',
            enabled: _source != null && !_filtering,
            onPressed: _runFilter,
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 300,
            child: _output == null
                ? ColoredBox(color: colors.surface)
                : RawImage(image: _output, fit: BoxFit.contain),
          ),
          const SizedBox(height: 8),
          Semantics(
            identifier: 'lab_filter_result',
            container: true,
            child: Text(_filterResult, style: bodyStyle),
          ),
          const SizedBox(height: 32),

          // Sort ----------------------------------------------------------
          Text('Sort', style: titleStyle),
          const SizedBox(height: 8),
          _LabButton(
            id: 'lab_sort_ui_run',
            label: 'Sort on UI thread',
            enabled: !_sorting,
            onPressed: _sortUI,
          ),
          const SizedBox(height: 8),
          _LabButton(
            id: 'lab_sort_bg_run',
            label: 'Sort in background',
            enabled: !_sorting,
            onPressed: _sortBackground,
          ),
          const SizedBox(height: 8),
          Semantics(
            identifier: 'lab_sort_result',
            container: true,
            child: Text(_sortResult, style: bodyStyle),
          ),
          const SizedBox(height: 32),

          // Live chart ----------------------------------------------------
          Text('Live chart', style: titleStyle),
          const SizedBox(height: 8),
          _LabButton(
            id: 'lab_chart_start',
            label: 'Start chart',
            enabled: !_chartRunning,
            onPressed: _startChart,
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: 299,
                minY: 0,
                maxY: 1,
                lineTouchData: const LineTouchData(enabled: false),
                gridData: const FlGridData(show: false),
                titlesData: const FlTitlesData(show: false),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: colors.separator),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: List<FlSpot>.of(_spots),
                    isCurved: false,
                    color: colors.accent,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                  ),
                ],
              ),
              duration: Duration.zero,
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            identifier: 'lab_chart_result',
            container: true,
            child: Text(
              _chartRunning
                  ? 'Chart: received $_received · drawn $_drawn'
                  : _chartResult,
              style: bodyStyle,
            ),
          ),
        ],
      ),
    );
  }
}

class _LabButton extends StatelessWidget {
  const _LabButton({
    required this.id,
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String id;
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: id,
      container: true,
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}
