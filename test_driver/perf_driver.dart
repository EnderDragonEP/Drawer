// Runs integration_test/perf_test.dart and keeps a timeline summary per scenario in build/.
import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data == null) return;
    for (final MapEntry(:key, :value) in data.entries) {
      final summary = TimelineSummary.summarize(Timeline.fromJson(value as Map<String, dynamic>));
      await summary.writeTimelineToFile(key, pretty: true);
    }
  },
);
