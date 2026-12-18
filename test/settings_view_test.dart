import 'package:mihomo_tui/src/model/settings.dart';
import 'package:mihomo_tui/src/service/autostart.dart';
import 'package:mihomo_tui/src/service/core_updater.dart';
import 'package:mihomo_tui/src/service/mihomo_core.dart';
import 'package:mihomo_tui/src/service/paths.dart';
import 'package:mihomo_tui/src/term/keys.dart';
import 'package:mihomo_tui/src/term/screen.dart';
import 'package:mihomo_tui/src/ui/app_context.dart';
import 'package:mihomo_tui/src/ui/painter.dart';
import 'package:mihomo_tui/src/ui/theme.dart';
import 'package:mihomo_tui/src/ui/views/settings_view.dart';
import 'package:test/test.dart';

class _Context implements AppContext {
  @override
  final theme = Theme.dark;
  @override
  final settings = const Settings(downloadProxy: 'direct');
  @override
  final paths = AppPaths(
      configDir: 'mock', mihomoHome: 'mock', mihomoBin: null, editor: 'mock');
  @override
  CoreStatus? coreStatus = const CoreStatus(running: true, pidFromFile: true);
  @override
  bool apiOnline = true;
  @override
  final autostartState = AutostartState.disabled;
  @override
  bool isMirrorProbing(String id) => false;
  @override
  final mirrorProbes = <String, MirrorProbe>{};
  int updates = 0;
  @override
  Future<void> updateGeo() async {
    updates++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('GEO availability follows process ownership and controller state', () {
    final app = _Context();
    expect(app.geoUnavailable, isNull);
    app.apiOnline = false;
    expect(app.geoUnavailable, contains('未连接'));
    app.apiOnline = true;
    app.coreStatus = const CoreStatus(running: true);
    expect(app.geoUnavailable, contains('外部核心'));
    app.coreStatus = null;
    expect(app.geoUnavailable, contains('未运行'));
  });

  for (final width in [36, 96]) {
    test('settings search, activation and empty state at width $width', () {
      final app = _Context();
      final view = SettingsView();
      Painter draw() {
        final painter = Painter(Screen(width, 12), app.theme);
        view.draw(app, painter, Rect(0, 0, width, 12), focused: true);
        return painter;
      }

      void type(String text) {
        for (final char in text.split('')) {
          expect(view.onKey(app, KeyEvent(KeyKind.char, char: char)), isTrue);
        }
      }

      type('/GeoIP');
      final filtered = draw();
      final text = String.fromCharCodes(filtered.screen.cells
          .where((c) => !c.continuation)
          .map((c) => c.rune));
      expect(text, contains('更新 GEO 数据库'));
      filtered.hits
          .singleWhere((hit) => hit.id.startsWith('setting'))
          .onPress!();
      view.onKey(app, const KeyEvent(KeyKind.enter));
      expect(app.updates, 2);
      type('qh1');
      expect(draw().hits.where((hit) => hit.id.startsWith('setting')), isEmpty);
      view.onKey(app, const KeyEvent(KeyKind.enter));
      expect(app.updates, 2);
      view.onKey(app, const KeyEvent(KeyKind.escape));
      expect(view.editingText, isFalse);
      expect(draw().hits.length, greaterThan(3));
    });
  }
}
