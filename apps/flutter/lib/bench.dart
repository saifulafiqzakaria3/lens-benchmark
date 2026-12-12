import 'dart:async';

import 'package:bench_shim/bench_shim.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Launch arguments, read once through the bench shim (UserDefaults).
class LaunchConfig {
  LaunchConfig({
    required this.baseURL,
    required this.bench,
    required this.stall,
    required this.overlay,
  });

  final String baseURL;
  final bool bench;
  final bool stall;
  final bool overlay;

  static late LaunchConfig current;

  static Future<LaunchConfig> load() async {
    String baseURL = 'http://localhost:8080';
    bool bench = false, stall = false, overlay = false;
    try {
      baseURL = await BenchShim.launchString('baseURL') ?? baseURL;
      bench = await BenchShim.launchFlag('bench');
      stall = await BenchShim.launchFlag('stall');
      overlay = await BenchShim.launchFlag('overlay');
    } catch (_) {
      // Shim unavailable (for example in widget tests): keep defaults.
    }
    if (baseURL.endsWith('/'))
      baseURL = baseURL.substring(0, baseURL.length - 1);
    return current = LaunchConfig(
      baseURL: baseURL,
      bench: bench,
      stall: stall,
      overlay: overlay,
    );
  }
}

/// Highest feed card index that has been on screen (bench_status `last=`).
final ValueNotifier<int> benchLastIndex = ValueNotifier<int>(-1);

/// True once `feed_ready` has fired; shows the `bench_feed_ready` marker the
/// harness waits for (appears in the frame after the first feed image is drawn).
final ValueNotifier<bool> benchFeedReady = ValueNotifier<bool>(false);

/// Swallows shim errors so a missing shim never breaks the UI.
void signpost(Future<void> Function() call) {
  call().catchError((Object _) {});
}

/// `feed_scroll` animation interval: begins when the offset first changes
/// after being idle, ends when the offset is unchanged for 300 ms.
/// With `-stall 1`, busy-waits 50 ms on the UI isolate once every 1000 ms
/// while the interval is open (calibration only).
class ScrollSignpost {
  bool _open = false;
  Timer? _idle;
  Timer? _stall;

  void onOffsetChanged() {
    if (!_open) {
      _open = true;
      signpost(() => BenchShim.beginInterval('feed_scroll', animation: true));
      if (LaunchConfig.current.stall) {
        _stall = Timer.periodic(const Duration(milliseconds: 1000), (_) {
          final sw = Stopwatch()..start();
          while (sw.elapsedMilliseconds < 50) {}
        });
      }
    }
    _idle?.cancel();
    _idle = Timer(const Duration(milliseconds: 300), _end);
  }

  void _end() {
    if (!_open) return;
    _open = false;
    _stall?.cancel();
    _stall = null;
    signpost(() => BenchShim.endInterval('feed_scroll'));
  }

  void dispose() {
    _idle?.cancel();
    _end();
  }
}

/// `bench_status` text pinned to the top-left safe-area corner (`-bench 1`).
class BenchStatus extends StatefulWidget {
  const BenchStatus({super.key});

  @override
  State<BenchStatus> createState() => _BenchStatusState();
}

class _BenchStatusState extends State<BenchStatus> {
  Timer? _timer;
  int _thermal = 0;
  int _mem = 0;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
  }

  Future<void> _tick() async {
    try {
      final t = await BenchShim.thermalState();
      final m = await BenchShim.memoryFootprintMB();
      if (mounted) {
        setState(() {
          _thermal = t;
          _mem = m;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Profile and release builds both report `release`; only debug reports `debug`.
    const mode = kDebugMode ? 'debug' : 'release';
    return ValueListenableBuilder<int>(
      valueListenable: benchLastIndex,
      builder: (context, last, _) {
        final text =
            'mode=$mode;thermal=$_thermal;last=${last < 0 ? 0 : last};mem=$_mem';
        final status = Semantics(
          identifier: 'bench_status',
          label: text,
          container: true,
          child: Container(
            color: const Color(0xB3000000),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Text(
              text,
              style: LensText.caption.copyWith(
                color: Colors.white,
                fontSize: 10,
              ),
              textScaler: TextScaler.noScaling,
            ),
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            status,
            ValueListenableBuilder<bool>(
              valueListenable: benchFeedReady,
              builder: (context, ready, _) => ready
                  ? Semantics(
                      identifier: 'bench_feed_ready',
                      label: 'feed_ready',
                      container: true,
                      child: Container(
                        color: const Color(0xB3000000),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          'feed_ready',
                          style: LensText.caption.copyWith(
                            color: Colors.white,
                            fontSize: 10,
                          ),
                          textScaler: TextScaler.noScaling,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }
}

/// Debug overlay (`-overlay 1` only): fps from FrameTiming callbacks and mem from the shim.
class DebugOverlay extends StatefulWidget {
  const DebugOverlay({super.key});

  @override
  State<DebugOverlay> createState() => _DebugOverlayState();
}

class _DebugOverlayState extends State<DebugOverlay> {
  static int _frames = 0;
  static bool _registered = false;
  Timer? _timer;
  int _fps = 0;
  int _mem = 0;

  @override
  void initState() {
    super.initState();
    if (!_registered) {
      _registered = true;
      // Counts every frame the framework draws (Flutter's own frame callback).
      SchedulerBinding.instance.addPersistentFrameCallback((_) => _frames++);
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final frames = _frames;
      _frames = 0;
      int mem = _mem;
      try {
        mem = await BenchShim.memoryFootprintMB();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _fps = frames;
        _mem = mem;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color(0xB3000000),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          'fps $_fps\nmem $_mem MB',
          style: LensText.caption.copyWith(color: Colors.white),
        ),
      ),
    );
  }
}
