import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:personal_site/data/video_production.dart';
import 'package:personal_site/data/video_production_client.dart';

class RecordingClient extends http.BaseClient {
  RecordingClient(this.handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest request)
  handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

http.StreamedResponse response(int status, Object body) =>
    http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      headers: const {'content-type': 'application/json'},
    );

Map<String, dynamic> contractJob() =>
    (jsonDecode(
              File(
                'test/fixtures/video_agent_contract.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>)['job']
        as Map<String, dynamic>;

void main() {
  test('normalizes only http and https base URLs', () {
    expect(
      HttpVideoProductionClient(
        baseUrl: ' https://agent.example.com/// ',
      ).baseUrl,
      'https://agent.example.com',
    );
    expect(
      HttpVideoProductionClient(baseUrl: 'ftp://agent.example.com').configured,
      isFalse,
    );
    expect(HttpVideoProductionClient(baseUrl: '').configured, isFalse);
  });

  test(
    'redacts unavailable transport failures and sends no secret headers',
    () async {
      final client = HttpVideoProductionClient(
        baseUrl: 'https://agent.example.com',
        httpClient: RecordingClient((request) async {
          expect(request.headers.keys, isNot(contains('x-api-key')));
          expect(request.headers.keys, isNot(contains('authorization')));
          throw Exception('secret response body');
        }),
      );
      await expectLater(
        client.listJobs(),
        throwsA(isA<VideoProductionException>()),
      );
      try {
        await client.listJobs();
      } on VideoProductionException catch (error) {
        expect(error.message, 'Could not reach the video production service.');
        expect(error.message, isNot(contains('secret')));
      }
    },
  );

  test('creates multipart reference jobs with expected fields', () async {
    late http.BaseRequest sent;
    final client = HttpVideoProductionClient(
      baseUrl: 'https://agent.example.com/',
      requestSender: (request) async {
        sent = request;
        return response(201, {'job': contractJob()});
      },
    );
    final job = await client.createJob(
      prompt: 'Create a short',
      format: VideoFormat.short,
      references: const [
        VideoReference(
          name: 'frame.png',
          bytes: [1, 2],
          contentType: 'image/png',
        ),
      ],
    );
    expect(job.id, contractJob()['id']);
    final request = sent as http.MultipartRequest;
    expect(request.url.path, '/v1/jobs');
    expect(request.fields, {'prompt': 'Create a short', 'format': 'short'});
    expect(request.files.single.field, 'references');
    expect(request.files.single.filename, 'frame.png');
  });
}
