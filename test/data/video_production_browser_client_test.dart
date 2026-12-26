@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/browser_client.dart';
import 'package:personal_site/data/video_production_http_client.dart';

void main() {
  test('browser requests include the Cloudflare Access session', () {
    final client = createCredentialedHttpClient();
    expect(client, isA<BrowserClient>());
    expect((client as BrowserClient).withCredentials, isTrue);
    client.close();
  });
}
