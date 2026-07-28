import 'dart:async';
import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'api_exception.dart';
import 'config.dart';
import 'token_store.dart';

export 'api_exception.dart';

/// Thin HTTP wrapper that attaches the JWT and transparently refreshes it
/// once on a 401 before retrying the request. Every failure surfaces as a
/// typed [ApiException] subclass (see api_exception.dart).
class ApiClient {
  ApiClient(
    this.tokens, {
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    this.uploadTimeout = const Duration(seconds: 60),
  }) : _client = client ?? http.Client();

  final TokenStore tokens;
  final http.Client _client;

  /// Per-request deadline. Injectable so tests can use a tiny value.
  final Duration timeout;

  /// Deadline for multipart uploads ([uploadFiles]): multi-MB proof photos on
  /// a slow uplink need far longer than the standard request [timeout].
  final Duration uploadTimeout;

  final _authFailures = StreamController<void>.broadcast();

  /// Fires when the refresh token is rejected — the session is dead and the
  /// app must drop to the login screen. AuthProvider listens here.
  Stream<void> get authFailures => _authFailures.stream;

  Map<String, String> _headers({bool json = true}) => {
        if (json) 'Content-Type': 'application/json',
        if (tokens.accessToken != null)
          'Authorization': 'Bearer ${tokens.accessToken}',
      };

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = query?.map((k, v) => MapEntry(k, '$v'));
    return Uri.parse('${AppConfig.apiUrl}$path').replace(queryParameters: q);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _client.get(_uri(path, query), headers: _headers()));

  Future<dynamic> post(String path, {Object? body}) => _send(
        () => _client.post(_uri(path),
            headers: _headers(), body: jsonEncode(body ?? {})),
      );

  Future<dynamic> patch(String path, {Object? body}) => _send(
        () => _client.patch(_uri(path),
            headers: _headers(), body: jsonEncode(body ?? {})),
      );

  Future<dynamic> delete(String path) => _send(
        () => _client.delete(_uri(path), headers: _headers()),
      );

  /// Multipart upload (proof photos). Works on web AND native because XFile
  /// abstracts away the dart:io File and we only use readAsBytes().
  ///
  /// The request is rebuilt inside [_send]'s retry closure because a
  /// MultipartRequest cannot be sent twice — this gives uploads the same
  /// 401-refresh-retry behaviour as every other call.
  Future<dynamic> uploadFiles(
    String path,
    List<XFile> files, {
    String field = 'images',
    Map<String, String>? fields,
  }) async {
    // Read the payload once, up front.
    final parts = <({List<int> bytes, String name, MediaType type})>[];
    for (final f in files) {
      final bytes = await f.readAsBytes();
      // image_picker frequently reports a null mimeType, which used to send
      // application/octet-stream and get rejected by strict server-side
      // checks. Fall back to the file extension so the part is labelled
      // honestly (the server still validates the decoded bytes).
      final mime = f.mimeType ?? _mimeFromName(f.name);
      final split = mime.split('/');
      parts.add((
        bytes: bytes,
        name: f.name,
        type: split.length == 2
            ? MediaType(split[0], split[1])
            : MediaType('application', 'octet-stream'),
      ));
    }

    Future<http.Response> sendOnce() async {
      final request = http.MultipartRequest('POST', _uri(path))
        ..headers.addAll(_headers(json: false)); // fresh token on retry
      fields?.forEach((k, v) => request.fields[k] = v);
      for (final p in parts) {
        request.files.add(http.MultipartFile.fromBytes(
          field,
          p.bytes,
          filename: p.name,
          contentType: p.type,
        ));
      }
      final streamed = await _client.send(request);
      return http.Response.fromStream(streamed);
    }

    return _send(sendOnce, deadline: uploadTimeout);
  }

  /// Maps transport-level failures to typed exceptions. Web-safe: catches
  /// http.ClientException (which wraps SocketException on native) instead
  /// of importing dart:io.
  Future<http.Response> _guard(Future<http.Response> Function() request,
      {Duration? deadline}) async {
    try {
      return await request().timeout(deadline ?? timeout);
    } on TimeoutException {
      throw const ApiTimeoutException('Request timed out');
    } on http.ClientException catch (e) {
      throw NetworkException(e.message);
    } on ApiException {
      rethrow;
    } catch (e) {
      // A stray SocketException (or similar IO error) that escaped the
      // http package — still a connectivity problem.
      if (e is Exception) throw NetworkException('$e');
      rethrow; // programming errors (Error subtypes) must not be masked
    }
  }

  Future<dynamic> _send(Future<http.Response> Function() request,
      {Duration? deadline}) async {
    var resp = await _guard(request, deadline: deadline);
    if (resp.statusCode == 401) {
      if (!await _refresh()) {
        throw const AuthException('Session expired', statusCode: 401);
      }
      resp = await _guard(request, deadline: deadline);
      if (resp.statusCode == 401) {
        throw const AuthException('Session expired', statusCode: 401);
      }
    }
    return _decode(resp);
  }

  dynamic _decode(http.Response resp) {
    final ok = resp.statusCode >= 200 && resp.statusCode < 300;
    dynamic body;
    if (resp.body.isNotEmpty) {
      try {
        body = jsonDecode(resp.body);
      } on FormatException {
        if (ok) return null; // 204-style success with a stray body
        throw ServerException('Server error (${resp.statusCode})',
            statusCode: resp.statusCode);
      }
    }
    if (ok) return body;
    if (resp.statusCode == 401) {
      throw const AuthException('Session expired', statusCode: 401);
    }
    if (resp.statusCode >= 500) {
      throw ServerException('Server error (${resp.statusCode})',
          statusCode: resp.statusCode);
    }
    if (body is Map) {
      final detail = body['detail'];
      if (detail != null) {
        throw ApiRequestException(detail.toString(),
            statusCode: resp.statusCode);
      }
      // DRF validation shape: {"field": ["msg", ...], ...}
      final fieldErrors = <String, List<String>>{};
      body.forEach((key, value) {
        fieldErrors['$key'] =
            value is List ? value.map((v) => '$v').toList() : ['$value'];
      });
      if (fieldErrors.isNotEmpty) {
        final first = fieldErrors.entries.first;
        final message = first.key == 'non_field_errors'
            ? first.value.first
            : '${first.key}: ${first.value.first}';
        throw ValidationException(message,
            fieldErrors: fieldErrors, statusCode: resp.statusCode);
      }
    }
    throw ApiRequestException('Request failed (${resp.statusCode})',
        statusCode: resp.statusCode);
  }

  /// Proactively refresh the JWT pair (e.g. before a websocket reconnect
  /// after the server closed with 4401). Single-flight with the implicit
  /// 401-retry refresh. Returns false when the session is dead.
  Future<bool> refreshTokens() => _refresh();

  Completer<bool>? _refreshCompleter;

  /// Single-flight: concurrent 401s share one in-flight refresh request.
  Future<bool> _refresh() {
    final inFlight = _refreshCompleter;
    if (inFlight != null) return inFlight.future;
    final completer = Completer<bool>();
    _refreshCompleter = completer;
    () async {
      try {
        completer.complete(await _doRefresh());
      } catch (e, st) {
        completer.completeError(e, st);
      } finally {
        _refreshCompleter = null;
      }
    }();
    return completer.future;
  }

  Future<bool> _doRefresh() async {
    final refresh = tokens.refreshToken;
    if (refresh == null) return false;
    // _guard maps a network failure / timeout during refresh to a typed
    // exception which propagates: a transient outage must NOT kill the
    // session.
    final resp = await _guard(() => _client.post(
          _uri('/auth/token/refresh/'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refresh': refresh}),
        ));
    if (resp.statusCode == 200) {
      try {
        final data = jsonDecode(resp.body);
        if (data is! Map) return false;
        final access = data['access'];
        // Guard against non-String access values (e.g. int) that would throw
        // an untyped TypeError on the cast — treat them as a failed refresh.
        if (access is! String) return false;
        final rotated = data['refresh'];
        await tokens.save(
          access: access,
          // SimpleJWT with ROTATE_REFRESH_TOKENS returns a new refresh token;
          // persist it, otherwise keep the current one.
          refresh: rotated is String ? rotated : refresh,
        );
        return true;
      } on FormatException {
        // Malformed body (e.g. proxy HTML on a 200) — treat as failed refresh.
        return false;
      }
    }
    await tokens.clear();
    _authFailures.add(null);
    return false;
  }
}

/// Best-effort MIME from a filename extension, used when the picker gives us
/// no mimeType. Keeps multipart parts honestly labelled instead of the
/// catch-all application/octet-stream.
String _mimeFromName(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.heic') || n.endsWith('.heif')) return 'image/heic';
  if (n.endsWith('.gif')) return 'image/gif';
  return 'application/octet-stream';
}
