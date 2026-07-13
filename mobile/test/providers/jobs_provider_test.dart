// mobile/test/providers/jobs_provider_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:handsman/core/api_client.dart';
import 'package:handsman/providers/jobs_provider.dart';

import '../helpers/test_stubs.dart';

/// Captures the outbound POST body so tests can assert exactly what the
/// client sends to `POST /api/jobs/`. Returns a minimal valid Job JSON.
class _CapturingClient extends http.BaseClient {
  String? lastPath;
  Map<String, dynamic>? lastBody;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    lastPath = request.url.path;
    if (request is http.Request && request.body.isNotEmpty) {
      lastBody = jsonDecode(request.body) as Map<String, dynamic>;
    }
    const job =
        '{"id":1,"title":"Fix sink","description":"","city":"Tashkent",'
        '"district":"","days":2,"status":"posted"}';
    return http.StreamedResponse(Stream.value(utf8.encode(job)), 201);
  }
}

void main() {
  late _CapturingClient client;
  late JobsProvider jobs;

  setUp(() {
    client = _CapturingClient();
    jobs = JobsProvider(ApiClient(FakeTokenStore(), client: client));
  });

  test('postJob includes estimated_budget when provided', () async {
    await jobs.postJob(
      title: 'Fix sink',
      description: '',
      categoryId: 1,
      city: 'Tashkent',
      district: '',
      address: '',
      days: 2,
      estimatedBudget: 250000,
    );

    expect(client.lastPath, endsWith('/jobs/'));
    expect(client.lastBody!.containsKey('estimated_budget'), isTrue);
    expect(client.lastBody!['estimated_budget'], 250000);
  });

  test('postJob omits estimated_budget when null', () async {
    await jobs.postJob(
      title: 'Fix sink',
      description: '',
      categoryId: 1,
      city: 'Tashkent',
      district: '',
      address: '',
      days: 2,
    );

    expect(client.lastBody!.containsKey('estimated_budget'), isFalse);
  });
}
