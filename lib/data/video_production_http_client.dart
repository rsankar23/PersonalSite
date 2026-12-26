import 'package:http/http.dart' as http;

import 'video_production_http_client_stub.dart'
    if (dart.library.js_interop) 'video_production_http_client_web.dart'
    as implementation;

http.Client createCredentialedHttpClient() =>
    implementation.createCredentialedHttpClient();
