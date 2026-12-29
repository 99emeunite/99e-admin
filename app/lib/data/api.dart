import 'dart:convert';
import 'dart:typed_data';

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

  /// A file sent leaves a phone slowly, and the server passes it on.
  static const uploadTimeout = Duration(seconds: 90);

  Future<http.Response> _send(
    Future<http.Response> Function() call, [
    Duration within = timeout,
  ]) async {
    try {
      return await call().timeout(within);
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

  Future<dynamic> get(String path, [Duration within = timeout]) async =>
      _decode(
        await _send(() => _client.get(_uri(path), headers: _headers()), within),
      );

  /// The bytes of the file at [path].
  Future<Uint8List> getBytes(String path, [Duration within = timeout]) async {
    final res = await _send(
      () => _client.get(_uri(path), headers: _headers()),
      within,
    );
    if (res.statusCode >= 400) _decode(res);
    return res.bodyBytes;
  }

  Future<dynamic> post(
    String path, [
    Object? body,
    Duration within = timeout,
  ]) async => _decode(
    await _send(
      () => _client.post(
        _uri(path),
        headers: _headers(json: body != null),
        body: body == null ? null : jsonEncode(body),
      ),
      within,
    ),
  );

  Future<dynamic> patch(
    String path,
    Object body, [
    Duration within = timeout,
  ]) async => _decode(
    await _send(
      () => _client.patch(
        _uri(path),
        headers: _headers(json: true),
        body: jsonEncode(body),
      ),
      within,
    ),
  );

  /// A write the server does once, however often it receives it under [key]: it is sent again when
  /// its answer was lost with the connection.
  Future<dynamic> write(
    String method,
    String path, {
    Object? body,
    required String key,
    Duration within = timeout,
  }) async {
    final request = http.Request(method, _uri(path))
      ..headers.addAll({
        ..._headers(json: body != null),
        'Idempotency-Key': key,
      });
    if (body != null) request.body = jsonEncode(body);
    return _decode(
      await _send(
        () async => http.Response.fromStream(await _client.send(request)),
        within,
      ),
    );
  }

  Future<dynamic> delete(String path) async => _decode(
    await _send(() => _client.delete(_uri(path), headers: _headers())),
  );
}
