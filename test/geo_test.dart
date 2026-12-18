import 'dart:convert';
import 'dart:io';

import 'package:mihomo_tui/src/service/mihomo_api.dart';
import 'package:test/test.dart';

void main() {
  for (final status in [204, 404, 500]) {
    test('GEO update via mock controller ($status)', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final api =
          MihomoApi(baseUrl: 'http://127.0.0.1:${server.port}', secret: 'test');
      addTearDown(api.dispose);
      final handled = server.first.then((request) async {
        expect(request.method, 'POST');
        expect(request.uri.toString(), '/upgrade/geo');
        expect(request.headers.value('authorization'), 'Bearer test');
        expect(jsonDecode(await utf8.decoder.bind(request).join()),
            {'path': '', 'payload': ''});
        request.response.statusCode = status;
        await request.response.close();
      });
      if (status == 204) {
        await api.updateGeo();
      } else {
        await expectLater(
            api.updateGeo(),
            throwsA(isA<ApiException>()
                .having((e) => e.statusCode, 'status', status)));
      }
      await handled;
    });
  }
}
