// Prints the frame times integration_test/perf_test.dart recorded (build/*.timeline*.json),
// and, given the folder of an earlier run, how they changed:
//
//   dart run tool/perf_report.dart [earlier/run/folder]
//
// "passes" is how many GPU render passes Impeller ran per frame. On a phone's tiled GPU every
// pass loads and stores the whole screen, so it is the number that most decides the cost of
// glass, whose blur needs passes of its own; an emulator's desktop GPU hides that cost.
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final now = _read(Directory('build'));
  if (now.isEmpty) {
    stderr.writeln('No results in build/: run integration_test/perf_test.dart first (see its header).');
    exitCode = 1;
    return;
  }
  final before = args.isEmpty ? <String, _Run>{} : _read(Directory(args.first));
  const columns = [
    'frames',
    'build ms',
    'raster ms',
    'p90 raster',
    'p99 raster',
    'janky',
    'encode ms',
    'passes',
    'layers',
  ];
  stdout.writeln('${'scenario'.padRight(20)}${columns.map((c) => c.padLeft(11)).join()}');
  for (final MapEntry(:key, value: run) in now.entries) {
    final was = before[key];
    stdout.writeln(
      '${key.padRight(20)}${[for (final (i, v) in run.values.indexed) _cell(v, was?.values[i])].join()}',
    );
  }
}

String _cell(num v, num? was) {
  final s = v is int ? '$v' : v.toStringAsFixed(1);
  if (was == null || was == 0) return s.padLeft(11);
  final change = (v - was) / was * 100;
  return '$s ${change >= 0 ? '+' : ''}${change.round()}%'.padLeft(11 + 6);
}

class _Run {
  _Run(this.values);
  final List<num> values;
}

Map<String, _Run> _read(Directory dir) {
  final runs = <String, _Run>{};
  if (!dir.existsSync()) return runs;
  final summaries =
      dir.listSync().whereType<File>().where((f) => f.path.endsWith('.timeline_summary.json')).toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in summaries) {
    final name = f.uri.pathSegments.last.replaceAll('.timeline_summary.json', '');
    final s = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    final frames = s['frame_count'] as int;
    var passes = 0.0, layers = 0.0, encode = 0.0;
    final began = <Object?, num>{};
    final timeline = File('${dir.path}/$name.timeline.json');
    if (timeline.existsSync() && frames > 0) {
      final events = (jsonDecode(timeline.readAsStringSync()) as Map)['traceEvents'] as List;
      for (final e in events.cast<Map<String, dynamic>>()) {
        final n = e['name'] as String? ?? '';
        // The frame's drawing turned into GPU commands, without the wait to show it.
        if (n == 'SurfaceFrame::Encode') {
          if (e['ph'] == 'B') began[e['tid']] = e['ts'] as num;
          if (e['ph'] == 'E' && began[e['tid']] != null) encode += (e['ts'] as num) - began.remove(e['tid'])!;
          if (e['ph'] == 'X') encode += e['dur'] as num;
        }
        if (e['ph'] != 'B' && e['ph'] != 'X') continue;
        // One per render pass: RenderPassGLES/RenderPassVK encoding its commands.
        if (n.startsWith('RenderPass') && n.contains('Encode')) passes++;
        if (n == 'Canvas::saveLayer') layers++;
      }
      passes /= frames;
      layers /= frames;
      encode /= frames * 1000;
    }
    runs[name] = _Run([
      frames,
      s['average_frame_build_time_millis'] as num,
      s['average_frame_rasterizer_time_millis'] as num,
      s['90th_percentile_frame_rasterizer_time_millis'] as num,
      s['99th_percentile_frame_rasterizer_time_millis'] as num,
      s['missed_frame_rasterizer_budget_count'] as int,
      encode,
      passes,
      layers,
    ]);
  }
  return runs;
}
