import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.status, this.code, [this.data = const {}]);

  /// 0 when the server could not be reached.
  final int status;
  final String code;
  final Map<String, dynamic> data;

  bool get isNetwork => status == 0;

  @override
  String toString() => 'ApiException($status, $code)';
}

class Api {
  Api({required this.baseUrl, this.token, http.Client? client})
    : _client = client ?? http.Client();

  final String baseUrl;
  String? token;
  final http.Client _client;

  static const timeout = Duration(seconds: 20);

  Uri _uri(String path) =>
      Uri.parse(baseUrl.replaceAll(RegExp(r'/+$'), '') + path);

  Map<String, String> _headers({bool json = false}) => {
    if (json) 'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(timeout);
    } catch (_) {
      throw ApiException(0, 'network');
    }
  }

  dynamic _decode(http.Response res) {
    dynamic data;
    try {
      data = res.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = <String, dynamic>{};
    }
    if (res.statusCode >= 400) {
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      throw ApiException(
        res.statusCode,
        (map['error'] ?? 'generic') as String,
        map,
      );
    }
    return data;
  }

  Future<dynamic> get(String path) async =>
      _decode(await _send(() => _client.get(_uri(path), headers: _headers())));

  Future<dynamic> post(String path, [Object? body]) async => _decode(
    await _send(
      () => _client.post(
        _uri(path),
        headers: _headers(json: body != null),
        body: body == null ? null : jsonEncode(body),
      ),
    ),
  );

  Future<dynamic> patch(String path, Object body) async => _decode(
    await _send(
      () => _client.patch(
        _uri(path),
        headers: _headers(json: true),
        body: jsonEncode(body),
      ),
    ),
  );

  Future<dynamic> delete(String path) async => _decode(
    await _send(() => _client.delete(_uri(path), headers: _headers())),
  );
}
