/// Settings pane: paths, editor, download proxy.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import '../../model/settings.dart';
import '../../service/autostart.dart';
import '../../service/core_updater.dart';
import '../../service/downloader.dart';
import '../../util/format.dart';
import '../../service/paths.dart';
import '../../term/keys.dart';
import '../../term/style.dart';
import '../../term/width.dart';
import '../../version.dart';
import '../theme.dart';
import '../app_context.dart';
import '../list_state.dart';
import '../overlay.dart';
import '../painter.dart';
import 'view.dart';

class SettingsView extends View {
  final ListState _list = ListState();

  String? _query;
  int _beforeSearch = 0;

  @override
  bool get editingText => _query != null;

  void _filter(String? query) {
    if (_query == null) _beforeSearch = _list.selected;
    _query = query;
    _list.reset();
    if (query == null) _list.selected = _beforeSearch;
  }

  @override
  String get label => '设置';

  @override
  String get title => '设置';

  @override
  List<KeyHint> hints(AppContext app) => editingText
      ? const [
          KeyHint('Esc', '清除搜索'),
          KeyHint('上下', '选择'),
          KeyHint('Enter', '执行')
        ]
      : const [
          KeyHint('/', '搜索'),
          KeyHint('上下', '选择'),
          KeyHint('Enter', '打开'),
          KeyHint('d', '自动检测核心'),
          KeyHint('i', '关于'),
        ];

  List<_Row> _rows(AppContext app) {
    final settings = app.settings;
    final rows = [
      _Row(
        'mihomo 可执行文件',
        settings.mihomoBin ?? '自动检测',
        '留空则从 PATH / 程序目录 / 常见路径自动查找',
        editable: true,
        onEdit: (value) => _apply(
            app,
            settings.copyWith(
              mihomoBin: value,
              clearMihomoBin: value.isEmpty,
            )),
      ),
      _Row(
        'mihomo 配置目录',
        settings.mihomoHome ?? app.paths.mihomoHome,
        '启动核心时使用 -d 指定的目录，config.yaml 会写在这里',
        editable: true,
        onEdit: (value) => _apply(
            app,
            settings.copyWith(
              mihomoHome: value,
              clearMihomoHome: value.isEmpty,
            )),
      ),
      _Row(
        '编辑器',
        settings.editor ?? AppPaths.defaultEditor,
        '编辑订阅与自定义规则时使用，留空默认 nano',
        editable: true,
        onEdit: (value) => _apply(
            app,
            settings.copyWith(
              editor: value,
              clearEditor: value.isEmpty,
            )),
      ),
      _Row(
        '更新内核',
        app.coreStatus?.version ?? '未安装',
        '从 GitHub 官方获取与当前平台/架构匹配的内核（${CoreUpdater.platformLabel}）',
        action: true,
        onActivate: () => unawaited(app.updateCore()),
      ),
      _Row(
        '更新 GEO 数据库',
        app.geoUnavailable ?? 'GeoSite / GeoIP',
        '按核心配置更新 GeoSite 域名和 GeoIP 地址库，供自定义规则使用',
        action: true,
        onActivate: () => unawaited(app.updateGeo()),
      ),
      _Row(
        '下载镜像',
        _mirrorValue(app),
        '选择更新内核的下载源，打开后可看到各镜像的连通性',
        action: true,
        onActivate: app.showMirrorPicker,
      ),
      _Row(
        '下载代理',
        settings.downloadProxy ?? _defaultProxy(),
        '留空则使用环境变量 http_proxy/https_proxy',
        editable: true,
        onEdit: (value) => _apply(
            app,
            settings.copyWith(
              downloadProxy: value,
              clearDownloadProxy: value.isEmpty,
            )),
      ),
      _Row(
        '主题色',
        Theme.accentLabel(settings.accent ?? 'blue'),
        '回车切换强调色（蓝 / 紫 / 绿 / 橙 / 青 / 玫红）',
        action: true,
        onActivate: () => unawaited(app.cycleThemeAccent()),
      ),
      _Row(
        '明暗模式',
        switch (settings.colorMode ?? 'auto') {
          'light' => '亮色',
          'dark' => '暗色',
          _ => '跟随终端',
        },
        '终端深浅色不同，可强制指定；自动模式读取 OSC 11 / COLORFGBG',
        action: true,
        onActivate: () => unawaited(app.cycleColorMode()),
      ),
      _Row(
        '开机自启',
        _autostartLabel(app),
        '随登录自动启动 mihomo（Linux: systemd 用户服务；Windows: 注册表 Run）',
        action: true,
        onActivate: () => unawaited(app.toggleAutostart()),
      ),
      _Row(
        '导出数据',
        '导出为 zip',
        '设置 + 订阅索引 + 所有配置文件，导出到主目录',
        action: true,
        onActivate: () => app.confirm(
          title: '导出数据',
          message: '将设置、订阅索引（data.json）与全部配置文件打包为 zip。',
          detail: const ['默认保存在主目录，文件名带时间戳。'],
          confirmLabel: '导出',
          onConfirm: () => unawaited(app.exportData()),
        ),
      ),
      _Row('数据目录', app.paths.configDir, '订阅配置、日志与运行状态',
          action: true, onActivate: () => _openPath(app, app.paths.configDir)),
      _Row('订阅目录', app.paths.profilesDir, '每个订阅保存为 <名称>.yaml',
          action: true,
          onActivate: () => _openPath(app, app.paths.profilesDir)),
      _Row('日志文件', app.paths.logFile, 'mihomo 的 stdout/stderr 输出',
          action: true,
          onActivate: () => _openPath(app,
              app.core.hasLogFile ? app.paths.logFile : app.paths.logsDir)),
      _Row(
        '检测核心',
        app.coreStatus?.binaryPath == null
            ? '未找到'
            : app.coreStatus!.binaryPath!,
        '重新扫描 mihomo 可执行文件',
        action: true,
        onActivate: () => unawaited(app.refresh()),
      ),
      _Row('关于', '$appName $appVersion', '终端界面 | 鼠标与键盘均可操作',
          action: true, onActivate: () => _about(app)),
    ];
    final query = _query?.trim().toLowerCase() ?? '';
    if (query.isEmpty) return rows;
    return rows
        .where((row) =>
            '${row.label} ${row.description}'.toLowerCase().contains(query))
        .toList();
  }

  String _mirrorValue(AppContext app) {
    final current = mirrorById(app.settings.mirror);
    if (app.isMirrorProbing(current.id)) return '${current.label}（检测中~）';
    final probe = app.mirrorProbes[current.id];
    if (probe == null) return current.label;
    return '${current.label}（${probe.label}）';
  }

  String _autostartLabel(AppContext app) => switch (app.autostartState) {
        AutostartState.enabled => '已启用',
        AutostartState.disabled => '未启用',
        AutostartState.unsupported => '当前平台不支持 / 未找到内核',
        AutostartState.unknown => '检测中~',
      };

  String _defaultProxy() {
    final proxy = Downloader.envProxy();
    return proxy ?? '未设置（走直连）';
  }

  @override
  void draw(
    AppContext app,
    Painter painter,
    Rect area, {
    required bool focused,
  }) {
    final theme = app.theme;
    final rows = _rows(app);
    final inner = area.inset(1, 1);
    if (inner.height < 1 || inner.width < 12) return;
    final detailHeight = inner.height >= 7 ? 3 : 0;
    final searchHeight = inner.height >= 4 ? 1 : 0;
    final capacity = inner.height - detailHeight - searchHeight;
    _list.bind(total: rows.length, visible: capacity);
    _list.ensureVisible();
    final muted = Style(fg: theme.muted, bg: theme.panel);
    final accent = Style(fg: theme.accent, bg: theme.panel, bold: true);
    if (searchHeight > 0) {
      final search = editingText ? '搜索  $_query▏' : '/ 搜索设置';
      painter.text(inner.x + 1, inner.y, truncate(search, inner.width - 9),
          editingText ? accent : muted);
      painter.hit(Rect(inner.x, inner.y, inner.width - 8, 1),
          id: 'searchSettings', onPress: () {
        if (!editingText) _filter('');
      });
      if (editingText) {
        painter.text(inner.right - 8, inner.y, '清除 ×', accent);
        painter.hit(Rect(inner.right - 8, inner.y, 8, 1),
            id: 'clearSettings', onPress: () => _filter(null));
      }
    }
    final start = inner.y + searchHeight;
    final labelWidth = math.min(22, inner.width ~/ 2);
    final visible = math.min(capacity, rows.length - _list.scroll);
    if (rows.isEmpty) {
      painter.text(inner.x + 1, start, '无匹配项，按 Esc 清除搜索', muted,
          maxWidth: inner.width - 2);
    }
    for (var row = 0; row < visible; row++) {
      final index = _list.scroll + row;
      final entry = rows[index];
      final selected = index == _list.selected;
      final y = start + row;
      final rect = Rect(inner.x, y, inner.width, 1);
      final bg = selected ? theme.selection : theme.panel;
      if (selected) {
        painter.fill(rect, Style(bg: bg));
        painter.text(inner.x, y, '▸', Style(fg: theme.accent, bg: bg));
      }
      painter.text(inner.x + 2, y, truncate(entry.label, labelWidth - 1),
          Style(fg: theme.text, bg: bg, bold: selected));
      painter.text(
          inner.x + 2 + labelWidth,
          y,
          truncate(entry.value, inner.width - labelWidth - 5),
          Style(
              fg: selected || entry.editable ? theme.accentSoft : theme.muted,
              bg: bg));
      if (entry.action) {
        painter.text(inner.right - 2, y, '›', Style(fg: theme.accent, bg: bg));
      }
      painter.hit(rect,
          id: 'setting$index',
          onHover: () => _list.select(index),
          onWheel: _list.wheel,
          onPress: () {
            _list.select(index);
            _activate(app, entry);
          });
    }
    if (detailHeight > 0 && rows.isNotEmpty) {
      final entry = rows[_list.selected];
      painter.text(inner.x, inner.bottom - 3, '─' * inner.width,
          Style(fg: theme.border, bg: theme.panel));
      final lines = wrapText(entry.description, inner.width - 2);
      for (var i = 0; i < math.min(2, lines.length); i++) {
        painter.text(inner.x + 1, inner.bottom - 2 + i, lines[i], muted,
            maxWidth: inner.width - 2);
      }
    }
    final position = rows.isEmpty ? 0 : _list.selected + 1;
    painter.drawBox(area,
        focused: focused, title: '设置  $position/${rows.length}');
  }

  void _activate(AppContext app, _Row entry) {
    if (entry.onActivate != null) {
      entry.onActivate!();
    } else {
      _edit(app, entry);
    }
  }

  void _edit(AppContext app, _Row row) {
    if (row.onEdit == null) return;
    app.showOverlay(
      FormOverlay(
        onChanged: app.requestFrame,
        title: row.label,
        description: [row.description],
        fields: [
          FormFieldSpec(
            key: 'value',
            label: '新的值',
            hint: row.label.contains('可执行文件') ? '留空则自动检测' : row.value,
            initial: row.value == '自动检测' ? '' : row.value,
          ),
        ],
        onSubmit: (values) => row.onEdit!(values['value']?.trim() ?? ''),
      ),
    );
  }

  Future<void> _apply(AppContext app, Settings next) async {
    await app.applySettings(next);
    app.toast('设置已保存', level: ToastLevel.success);
  }

  void _openPath(AppContext app, String path) {
    final directory = Directory(path);
    final target = directory.existsSync() ? path : File(path).parent.path;
    app.openUrl(target);
  }

  void _about(AppContext app) {
    app.showOverlay(
      InfoOverlay(
        title: '关于 $appName',
        lines: [
          '$appName $appVersion',
          appDescription,
          '',
          '平台      ${platformLabel()}',
          'Dart      ${Platform.version.split(' ').first}',
          '数据目录  ${app.paths.configDir}',
          '配置目录  ${app.paths.mihomoHome}',
          '核心      ${app.coreStatus?.binaryPath ?? '未找到'}',
          '版本      ${app.coreStatus?.version ?? '未知'}',
          '',
          '操作提示',
          '  | 鼠标点击即可选中条目，滚轮可滚动列表',
          '  | Tab 在侧栏与内容区之间切换焦点',
          '  | ? 打开快捷键帮助',
          '',
          'mihomo-tui 是原 clash_tui（python）的 Dart 重写版，',
          '核心改用 mihomo（Clash.Meta），并新增了控制器集成、',
          '鼠标操作与日志查看。',
        ],
      ),
    );
  }

  @override
  bool onKey(AppContext app, KeyEvent event) {
    final query = _query;
    if (query != null) {
      if (event.kind == KeyKind.escape) {
        _filter(null);
        return true;
      }
      if (event.kind == KeyKind.backspace) {
        if (query.isNotEmpty) {
          _filter(String.fromCharCodes(query.runes.toList()..removeLast()));
        }
        return true;
      }
      if (event.kind == KeyKind.char && !event.ctrl && !event.alt) {
        _filter(query + (event.char ?? ''));
        return true;
      }
    } else if (event.isChar('/')) {
      _filter('');
      return true;
    }
    final rows = _rows(app);
    if (event.kind == KeyKind.down || event.isChar('j')) {
      _list.moveBy(1);
      return true;
    }
    if (event.kind == KeyKind.up || event.isChar('k')) {
      _list.moveBy(-1);
      return true;
    }
    if (event.kind == KeyKind.home || event.isCharExact('g')) {
      _list.select(0);
      return true;
    }
    if (event.kind == KeyKind.end || event.isCharExact('G')) {
      _list.select(rows.length - 1);
      return true;
    }
    if (event.kind == KeyKind.pageDown) {
      _list.wheel(math.max(1, _list.visible - 1));
      return true;
    }
    if (event.kind == KeyKind.pageUp) {
      _list.wheel(-math.max(1, _list.visible - 1));
      return true;
    }
    if (event.kind == KeyKind.enter) {
      if (rows.isNotEmpty) _activate(app, rows[_list.selected]);
      return true;
    }
    if (event.isChar('d')) {
      unawaited(app.refresh());
      return true;
    }
    if (event.isChar('i')) {
      _about(app);
      return true;
    }
    return false;
  }
}

class _Row {
  _Row(
    this.label,
    this.value,
    this.description, {
    this.editable = false,
    this.action = false,
    this.onEdit,
    this.onActivate,
  });

  final String label;
  final String value;
  final String description;
  final bool editable;
  final bool action;
  final void Function(String value)? onEdit;
  final void Function()? onActivate;
}
