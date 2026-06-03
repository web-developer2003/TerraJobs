import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'config.dart';
import 'token_store.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;
  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Thin HTTP wrapper that attaches the JWT and transparently refreshes it once
/// on a 401 before retrying the request.
class ApiClient {
  ApiClient(this.tokens);
  final TokenStore tokens;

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
      _send(() => http.get(_uri(path, query), headers: _headers()));

  Future<dynamic> post(String path, {Object? body}) => _send(
        () => http.post(_uri(path),
            headers: _headers(), body: jsonEncode(body ?? {})),
      );

  Future<dynamic> patch(String path, {Object? body}) => _send(
        () => http.patch(_uri(path),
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
    final streamed = await request.send();
    final resp = await http.Response.fromStream(streamed);
    return _decode(resp);
  }

  Future<dynamic> _send(Future<http.Response> Function() request) async {
    var resp = await request();
    if (resp.statusCode == 401 && await _refresh()) {
      resp = await request();
    }
    return _decode(resp);
  }

  dynamic _decode(http.Response resp) {
    final ok = resp.statusCode >= 200 && resp.statusCode < 300;
    final body = resp.body.isEmpty ? null : jsonDecode(resp.body);
    if (!ok) {
      final msg = body is Map && body['detail'] != null
          ? body['detail'].toString()
          : resp.body;
      throw ApiException(resp.statusCode, msg);
    }
    return body;
  }

  Future<bool> _refresh() async {
    if (tokens.refreshToken == null) return false;
    final resp = await http.post(
      _uri('/auth/token/refresh/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'refresh': tokens.refreshToken}),
    );
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body);
      await tokens.save(
        access: data['access'],
        refresh: tokens.refreshToken!,
      );
      return true;
    }
    await tokens.clear();
    return false;
  }
}
