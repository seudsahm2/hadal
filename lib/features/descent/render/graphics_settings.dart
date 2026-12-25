import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'frame_policy.dart';

class GraphicsSettings {
  static const _historyKey = 'shelf_race_reports_v1';
  static List<String> get reports =>
      (_store.readMap(_historyKey)?['recent'] as List?)
          ?.whereType<String>()
          .toList() ??
      [];
  static Future<void> remember(String summary) async {
    final recent = [summary, ...reports.take(5)];
    await _store.writeMap(_historyKey, {'recent': recent});
  }

  static const key = 'shelf_graphics_v1';
  static final _store = HadalStorageService.instance;
  static GraphicsPreference get mode {
    final name = _store.readMap(key)?['mode'];
    return GraphicsPreference.values.firstWhere(
      (v) => v.name == name,
      orElse: () => GraphicsPreference.auto,
    );
  }

  static Future<void> select(GraphicsPreference value) =>
      _store.writeMap(key, {'mode': value.name});
  static String slot(double aspect) =>
      'shelf_v1_${aspect > 2 ? 'wide' : 'regular'}';
  static FramePolicy create(double aspect) {
    final last = _store.readMap(slot(aspect))?['level'];
    return FramePolicy(mode: mode, initial: last is int ? last : 1);
  }

  static Future<void> save(FramePolicy policy, double aspect) async {
    if (policy.windows < 12 || policy.mode != GraphicsPreference.auto) return;
    final key = slot(aspect);
    final level = policy.loadLevel.clamp(0, 3);
    if (_store.readMap(key)?['level'] != level) {
      await _store.writeMap(key, {'level': level});
    }
  }
}
