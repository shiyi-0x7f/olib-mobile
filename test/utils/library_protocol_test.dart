import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';

class _Transport implements HttpClientAdapter {
  int status = 200;
  String body = '';
  String type = 'text/html';
  late RequestOptions last;
  String sent = '';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    last = options;
    sent = stream == null ? '' : await utf8.decoder.bind(stream).join();
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: [type],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _login =
    '{"success":1,"user":{"id":7,"name":"test","email":"test@example.invalid","remix_userkey":"fixture"}}';
void main() {
  test('health check requires HTTP 200 and numeric success', () async {
    for (final (status, body, expected) in [
      (200, '{"success": 1}', true),
      (200, '{"success":0}', false),
      (200, '<html></html>', false),
      (200, '{"success":true}', false),
      (201, '{"success":1}', false),
      (503, '{"success":1}', false),
    ]) {
      final transport = _Transport()
        ..status = status
        ..body = body;
      final result = await ZLibraryApi.probeDomain(
        'example.invalid',
        adapter: transport,
      );
      expect(result != null, expected);
      expect(transport.last.uri.path.endsWith('/ok'), isTrue);
    }
  });

  test('login only accepts a complete response and sends multipart', () async {
    final transport = _Transport()..body = _login;
    final api = ZLibraryApi.inMemory(transport);
    expect((await api.login('test', 'fixture')).data?.id, '7');
    expect(transport.last.contentType, startsWith('multipart/form-data'));
    expect(transport.sent, contains('name="email"'));
    expect(api.isLoggedIn, isTrue);
    for (final invalid in [
      _login.replaceFirst('"fixture"', '""'),
      _login.replaceFirst('"id":7', '"id":null'),
      '{"success":1,"user":{}}',
      '{"success":true,"user":{}}',
    ]) {
      transport.body = invalid;
      expect((await api.login('test', 'fixture')).error, 'protocol_error');
      expect(api.isLoggedIn, isFalse);
    }
    transport
      ..body = _login
      ..status = 500;
    expect((await api.login('test', 'fixture')).success, isFalse);
    expect(api.isLoggedIn, isFalse);
  });

  test(
    'JSON search sends exact only when enabled, repeated formats and years',
    () async {
      final t = _Transport()..body = '{"success":1,"books":[]}';
      final api = ZLibraryApi.inMemory(t);
      await api.search(
        message: 'abc',
        exact: true,
        yearFrom: 2000,
        yearTo: 2020,
        extensions: ['pdf', 'epub'],
      );
      final query = Uri.parse(
        'https://example.invalid/?${t.sent}',
      ).queryParametersAll;
      expect(query['extensions[]'], ['PDF', 'EPUB']);
      expect(query['e'], ['1']);
      expect(query['yearFrom'], ['2000']);
      await api.search(message: 'abc', exact: false);
      expect(Uri.splitQueryString(t.sent).containsKey('e'), isFalse);
    },
  );
}
