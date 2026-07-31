import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/providers/config_provider.dart';

import '../helpers/test_stubs.dart';

/// Scripted ApiClient: answers `/config/` with [response] (or throws when
/// [fail]) and records how many times it was hit.
class _ConfigApi extends ApiClient {
  _ConfigApi()
      : super(FakeTokenStore()
          ..accessToken = 'tok'
          ..refreshToken = 'r');

  Map<String, dynamic> response = {
    'proof_required': true,
    'rating_required': true,
  };
  bool fail = false;
  int calls = 0;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/config/') {
      calls++;
      if (fail) throw const ServerException('boom', statusCode: 500);
      return response;
    }
    return <dynamic>[];
  }
}

void main() {
  test('defaults both flags to true before any refresh', () {
    final p = ConfigProvider(_ConfigApi());
    expect(p.proofRequired, isTrue);
    expect(p.ratingRequired, isTrue);
  });

  test('refresh sets proofRequired/ratingRequired from the response',
      () async {
    final api = _ConfigApi()
      ..response = {'proof_required': false, 'rating_required': false};
    final p = ConfigProvider(api);

    await p.refresh();

    expect(p.proofRequired, isFalse);
    expect(p.ratingRequired, isFalse);
    expect(api.calls, 1);
  });

  test('refresh keeps the previous values on a thrown ApiException',
      () async {
    final api = _ConfigApi()
      ..response = {'proof_required': false, 'rating_required': false};
    final p = ConfigProvider(api);
    await p.refresh();
    expect(p.ratingRequired, isFalse);

    api
      ..fail = true
      ..response = {'proof_required': true, 'rating_required': true};
    await p.refresh(); // must not throw

    expect(p.proofRequired, isFalse,
        reason: 'a failed refresh must keep the last-known value');
    expect(p.ratingRequired, isFalse);
  });

  test('refresh keeps the defaults when the response is not a map',
      () async {
    final p = ConfigProvider(_MalformedConfigApi());

    await p.refresh(); // must not throw despite the unexpected shape

    expect(p.proofRequired, isTrue);
    expect(p.ratingRequired, isTrue);
  });
}

class _MalformedConfigApi extends ApiClient {
  _MalformedConfigApi()
      : super(FakeTokenStore()
          ..accessToken = 'tok'
          ..refreshToken = 'r');

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    return <dynamic>[]; // not a Map — refresh() must tolerate this
  }
}
