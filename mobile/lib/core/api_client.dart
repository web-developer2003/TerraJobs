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
  ApiClient(this.tokens, {http.Client? client})
      : _client = client ?? http.Client();

  final TokenStore tokens;
  final http.Client _client;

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

  /// Multipart upload (proof photos). Works on web AND native because XFile
  /// abstracts away the dart:io File and we only use readAsBytes().
  Future<dynamic> uploadFiles(
    String path,
    List<XFile> files, {
    String field = 'images',
    Map<String, String>? fields,
  }) async {
    final request = http.MultipartRequest('POST', _uri(path))
      ..headers.addAll(_headers(json: false));
    fields?.forEach((k, v) => request.fields[k] = v);
    for (final f in files) {
      final bytes = await f.readAsBytes();
      final mime = f.mimeType ?? 'application/octet-stream';
      final parts = mime.split('/');
      request.files.add(http.MultipartFile.fromBytes(
        field,
        bytes,
        filename: f.name,
        contentType: parts.length == 2
            ? MediaType(parts[0], parts[1])
            : MediaType('application', 'octet-stream'),
      ));
    }
    // TODO(task-11): route through _send for 401-refresh-retry
    final resp = await _guard(() async {
      final streamed = await _client.send(request);
      return http.Response.fromStream(streamed);
    });
    return _decode(resp);
  }

  /// Maps transport-level failures to typed exceptions. Web-safe: catches
  /// http.ClientException (which wraps SocketException on native) instead
  /// of importing dart:io.
  Future<http.Response> _guard(
      Future<http.Response> Function() request) async {
    try {
      return await request();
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

  Future<dynamic> _send(Future<http.Response> Function() request) async {
    var resp = await _guard(request);
    if (resp.statusCode == 401) {
      if (!await _refresh()) {
        throw const AuthException('Session expired', statusCode: 401);
      }
      resp = await _guard(request);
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

  Future<bool> _refresh() async {
    if (tokens.refreshToken == null) return false;
    // _guard maps a network failure during refresh to NetworkException,
    // which propagates: a transient outage must NOT kill the session.
    final resp = await _guard(() => _client.post(
          _uri('/auth/token/refresh/'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refresh': tokens.refreshToken}),
        ));
    if (resp.statusCode == 200) {
      try {
        final data = jsonDecode(resp.body);
        final access = data is Map ? data['access'] : null;
        if (access == null) return false;
        await tokens.save(
          access: access as String,
          refresh: tokens.refreshToken!,
        );
        return true;
      } on FormatException {
        // Malformed body (e.g. proxy HTML on a 200) — treat as failed refresh.
        return false;
      }
    }
    await tokens.clear();
    return false;
  }
}
