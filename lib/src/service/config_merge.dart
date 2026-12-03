/// Merging a user "override" YAML on top of a subscription config.
///
/// The override file survives subscription updates: rules/proxies are appended
/// (or prepended) and everything else is deep-merged, so custom rules stay in
/// effect after `update`.
library;

import 'package:yaml/yaml.dart';

/// Converts a YAML node tree into plain Dart maps/lists/scalars.
Object? toPlain(Object? node) {
  if (node is YamlMap) {
    return <String, Object?>{
      for (final entry in node.entries) '${entry.key}': toPlain(entry.value),
    };
  }
  if (node is Map) {
    return <String, Object?>{
      for (final entry in node.entries) '${entry.key}': toPlain(entry.value),
    };
  }
  if (node is YamlList) return node.map(toPlain).toList();
  if (node is List) return node.map(toPlain).toList();
  return node;
}

const Map<String, String> _appendKeys = {
  'rules': 'rules',
  'proxies': 'proxies',
  'proxy-groups': 'proxy-groups',
  'prepend-rules': 'rules',
  'prepend-proxies': 'proxies',
  'prepend-proxy-groups': 'proxy-groups',
};

/// Merges [override] into [base] (both plain maps) and returns a new map.
///
/// - `rules` / `proxies` / `proxy-groups`: appended to the subscription list
/// - `prepend-rules` / `prepend-proxies` / `prepend-proxy-groups`: prepended
/// - nested maps: merged recursively
/// - anything else: the override value wins
Map<String, Object?> mergeConfig(
  Map<String, Object?> base,
  Map<String, Object?> override,
) {
  final merged = <String, Object?>{...base};
  for (final entry in override.entries) {
    final key = entry.key;
    final value = entry.value;
    final target = _appendKeys[key];
    if (target != null) {
      final existing = merged[target];
      final list = existing is List ? [...existing] : <Object?>[];
      final add = value is List ? value : [value];
      if (key.startsWith('prepend-')) {
        merged[target] = [...add, ...list];
      } else {
        merged[target] = [...list, ...add];
      }
      continue;
    }
    final current = merged[key];
    if (current is Map<String, Object?> && value is Map) {
      merged[key] = mergeConfig(current, value.cast<String, Object?>());
    } else {
      merged[key] = value;
    }
  }
  return merged;
}

/// Applies [overrideYaml] to [baseYaml] and returns the merged YAML document.
///
/// Throws [FormatException] when either document is not a YAML mapping.
String applyOverride(String baseYaml, String overrideYaml) {
  final base = toPlain(loadYaml(baseYaml));
  if (base is! Map<String, Object?>) {
    throw const FormatException('订阅配置不是合法的 YAML 映射');
  }
  final override = toPlain(loadYaml(overrideYaml));
  if (override is! Map<String, Object?>) {
    throw const FormatException('自定义规则文件不是合法的 YAML 映射');
  }
  return emitYaml(mergeConfig(base, override));
}

// ---------------------------------------------------------------- YAML output

const Set<String> _yamlReserved = {
  'true',
  'false',
  'null',
  'yes',
  'no',
  'on',
  'off',
  '~',
};

bool _needsQuotes(String value) {
  if (value.isEmpty) return true;
  if (value.trim() != value) return true;
  if (_yamlReserved.contains(value.toLowerCase())) return true;
  if (num.tryParse(value) != null) return true;
  if (value.contains(': ') ||
      value.contains(' #') ||
      value.contains('\n') ||
      value.contains('\t') ||
      value.contains('"') ||
      value.contains("'") ||
      value.endsWith(':')) {
    return true;
  }
  const specialStart = r'-?:,[]{}#&*!|>%@`';
  if (specialStart.contains(value[0])) return true;
  return false;
}

String _scalar(Object? value) {
  if (value == null) return 'null';
  if (value is bool) return value ? 'true' : 'false';
  if (value is num) return value.toString();
  final text = '$value';
  if (_needsQuotes(text)) {
    final escaped = text
        .replaceAll('\\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\n', r'\n')
        .replaceAll('\r', r'\r')
        .replaceAll('\t', r'\t');
    return '"$escaped"';
  }
  return text;
}

String _key(String key) => _needsQuotes(key) ? '"$key"' : key;

/// Emits a plain Dart structure as a YAML document.
String emitYaml(Object? node) {
  final buffer = StringBuffer();
  _write(buffer, node, 0, root: true);
  return buffer.toString();
}

void _write(StringBuffer out, Object? node, int indent, {bool root = false}) {
  final pad = ' ' * indent;
  if (node is Map) {
    if (node.isEmpty) {
      out.writeln('$pad{}');
      return;
    }
    for (final entry in node.entries) {
      final key = _key('${entry.key}');
      final value = entry.value;
      if (value is Map && value.isNotEmpty) {
        out.writeln('$pad$key:');
        _write(out, value, indent + 2);
      } else if (value is List && value.isNotEmpty) {
        out.writeln('$pad$key:');
        _write(out, value, indent + 2);
      } else if (value is Map) {
        out.writeln('$pad$key: {}');
      } else if (value is List) {
        out.writeln('$pad$key: []');
      } else {
        out.writeln('$pad$key: ${_scalar(value)}');
      }
    }
    return;
  }
  if (node is List) {
    if (node.isEmpty) {
      if (!root) out.writeln('$pad[]');
      return;
    }
    for (final item in node) {
      if (item is Map && item.isNotEmpty) {
        final entries = item.entries.toList();
        final first = entries.first;
        final firstValue = first.value;
        if (firstValue is Map || firstValue is List) {
          out.writeln('$pad- ${_key('${first.key}')}:');
          _write(out, firstValue, indent + 4);
        } else {
          out.writeln('$pad- ${_key('${first.key}')}: ${_scalar(firstValue)}');
        }
        for (final entry in entries.skip(1)) {
          if (entry.value is Map && (entry.value as Map).isNotEmpty) {
            out.writeln('$pad  ${_key('${entry.key}')}:');
            _write(out, entry.value, indent + 4);
          } else if (entry.value is List && (entry.value as List).isNotEmpty) {
            out.writeln('$pad  ${_key('${entry.key}')}:');
            _write(out, entry.value, indent + 4);
          } else if (entry.value is Map) {
            out.writeln('$pad  ${_key('${entry.key}')}: {}');
          } else if (entry.value is List) {
            out.writeln('$pad  ${_key('${entry.key}')}: []');
          } else {
            out.writeln(
                '$pad  ${_key('${entry.key}')}: ${_scalar(entry.value)}');
          }
        }
      } else if (item is List) {
        // Nested sequences are rare in mihomo configs; emit inline.
        out.writeln('$pad- ${_scalar(item.toString())}');
      } else {
        out.writeln('$pad- ${_scalar(item)}');
      }
    }
    return;
  }
  out.writeln('$pad${_scalar(node)}');
}
