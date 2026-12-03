import 'package:mihomo_tui/src/service/config_merge.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

const _base = '''
mixed-port: 7890
mode: rule
proxies:
  - {name: a, type: ss, server: 1.1.1.1, port: 1, cipher: aes-128-gcm, password: x}
rules:
  - MATCH,DIRECT
dns:
  enable: true
  nameserver: [1.1.1.1]
''';

YamlMap _parse(String text) => loadYaml(text) as YamlMap;

void main() {
  test('appends rules and keeps the subscription order', () {
    final merged = _parse(applyOverride(_base, '''
rules:
  - DOMAIN-SUFFIX,custom.com,REJECT
'''));
    final rules = (merged['rules'] as YamlList).cast<String>();
    expect(rules, ['MATCH,DIRECT', 'DOMAIN-SUFFIX,custom.com,REJECT']);
    expect(merged['mixed-port'], 7890);
  });

  test('prepend-rules lands before the subscription rules', () {
    final merged = _parse(applyOverride(_base, '''
prepend-rules:
  - DOMAIN-SUFFIX,first.com,DIRECT
'''));
    final rules = (merged['rules'] as YamlList).cast<String>();
    expect(rules.first, 'DOMAIN-SUFFIX,first.com,DIRECT');
    expect(rules.last, 'MATCH,DIRECT');
  });

  test('scalars are overridden and maps deep-merged', () {
    final merged = _parse(applyOverride(_base, '''
mixed-port: 7891
dns:
  nameserver: [8.8.8.8]
  fallback: [9.9.9.9]
'''));
    expect(merged['mixed-port'], 7891);
    final dns = merged['dns'] as YamlMap;
    expect((dns['nameserver'] as YamlList).cast<String>(), ['8.8.8.8']);
    expect((dns['fallback'] as YamlList).cast<String>(), ['9.9.9.9']);
    expect(dns['enable'], true);
  });

  test('adds proxies / proxy-groups when missing in the base', () {
    const minimal = 'mixed-port: 7890\nmode: rule\n';
    final merged = _parse(applyOverride(minimal, '''
proxies:
  - {name: extra, type: ss, server: 2.2.2.2, port: 2, cipher: aes-128-gcm, password: y}
proxy-groups:
  - {name: 自定义组, type: select, proxies: [extra]}
'''));
    expect((merged['proxies'] as YamlList).length, 1);
    expect((merged['proxy-groups'] as YamlList).length, 1);
  });

  test('rejects non-mapping documents', () {
    expect(() => applyOverride('- a\n- b\n', 'rules: []'),
        throwsA(isA<FormatException>()));
    expect(() => applyOverride(_base, '- a\n- b\n'),
        throwsA(isA<FormatException>()));
  });

  test('emitted yaml re-parses to the same structure', () {
    final merged = applyOverride(_base, '''
mixed-port: 7891
rules:
  - DOMAIN-KEYWORD,广告,REJECT
dns:
  fallback: [9.9.9.9]
extra: "含空格 与冒号: 的值"
''');
    final doc = _parse(merged);
    expect(doc['mixed-port'], 7891);
    expect(doc['extra'], '含空格 与冒号: 的值');
    expect((doc['rules'] as YamlList).length, 2);
    expect((doc['dns'] as YamlMap)['fallback'], isNotEmpty);
  });
}
