import 'dart:convert';
import 'dart:io';

typedef Json = Map<String, dynamic>;
typedef Request = Future<Json> Function(Uri url);

Future<Json> request(Uri url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final req = await client.getUrl(url);
    final response = await req.close().timeout(const Duration(seconds: 45));
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 15));
    final data = jsonDecode(body) as Json;
    if (response.statusCode != 200) {
      throw ApiError(
        data['detail'] is String
            ? data['detail']
            : 'Проверьте параметры запроса.',
      );
    }
    return data;
  } finally {
    client.close(force: true);
  }
}

class ApiError implements Exception {
  final String message;
  ApiError(this.message);
}

String message(Object e) => e is ApiError
    ? e.message
    : e is HandshakeException
    ? 'Не удалось установить защищённое соединение. Проверьте адрес и сеть.'
    : 'Нет ответа RadMonitor. Проверьте адрес сервера и подключение к интернету.';

String day(DateTime value) => value.toIso8601String().substring(0, 10);
String date(String iso) => iso.substring(0, 10).split('-').reversed.join('.');
String dose(num x, [int digits = 5]) =>
    x.toStringAsFixed(digits).replaceAll('.', ',');
