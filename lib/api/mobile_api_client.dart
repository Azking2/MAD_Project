import 'dart:async';
import 'dart:convert';
import 'dart:io';

class ApiBuyer {
  const ApiBuyer({
    required this.id,
    required this.name,
    required this.address,
    required this.creditVerified,
  });
  final String id;
  final String name;
  final String address;
  final bool creditVerified;

  factory ApiBuyer.fromJson(Map<String, dynamic> json) => ApiBuyer(
        id: json['buyer_id'] as String,
        name: json['name'] as String,
        address: (json['address'] as String?) ?? '',
        creditVerified: json['credit_verified'] == true,
      );
}

class ApiFishItem {
  const ApiFishItem({
    required this.id,
    required this.name,
    required this.pricePerKg,
    required this.pricePerTub,
  });
  final String id;
  final String name;
  final double pricePerKg;
  final double pricePerTub;

  factory ApiFishItem.fromJson(Map<String, dynamic> json) => ApiFishItem(
        id: json['fish_item_id'] as String,
        name: json['name'] as String,
        pricePerKg: (json['price_per_kg'] as num).toDouble(),
        pricePerTub: (json['price_per_tub'] as num).toDouble(),
      );
}

class SavedListing {
  const SavedListing({required this.receiptNumber, required this.savedAt});
  final String receiptNumber;
  final DateTime savedAt;
}

class MobileApiClient {
  MobileApiClient({
    String? baseUrl,
    String? apiKey,
    String? listerId,
    HttpClient? httpClient,
  })  : baseUrl =
            (baseUrl ?? const String.fromEnvironment('LISTLINK_API_BASE_URL'))
                .replaceAll(RegExp(r'/+$'), ''),
        apiKey = apiKey ?? const String.fromEnvironment('LISTLINK_API_KEY'),
        listerId = listerId ??
            const String.fromEnvironment(
              'LISTLINK_LISTER_ID',
              defaultValue: 'STAFF-L01',
            ),
        _http = httpClient ?? HttpClient();

  final String baseUrl;
  final String apiKey;
  final String listerId;
  final HttpClient _http;
  bool get isConfigured =>
      baseUrl.isNotEmpty && apiKey.isNotEmpty && listerId.isNotEmpty;

  void close() => _http.close(force: true);

  Future<List<ApiBuyer>> loadBuyers() async =>
      (await _get('/api/v1/mobile/buyers'))
          .cast<Map<String, dynamic>>()
          .map(ApiBuyer.fromJson)
          .toList();

  Future<List<ApiFishItem>> loadFishItems() async =>
      (await _get('/api/v1/mobile/fish-items'))
          .cast<Map<String, dynamic>>()
          .map(ApiFishItem.fromJson)
          .toList();

  Future<SavedListing> submit({
    required String clientTransactionId,
    required String buyerId,
    required String saleType,
    required String fishItemId,
    required double quantity,
    required double unitPrice,
    required String sellerSource,
    String? byahedorId,
  }) async {
    final payload = <String, dynamic>{
      'client_transaction_id': clientTransactionId,
      'buyer_id': buyerId,
      'lister_id': listerId,
      'sale_type': saleType,
      'fish_item_id': fishItemId,
      'quantity': quantity,
      'unit': saleType == 'wholesale' ? 'tub' : 'kg',
      'unit_price': double.parse(unitPrice.toStringAsFixed(2)),
      'seller_source': sellerSource,
      'byahedor_id': byahedorId,
    };
    final response = await _request(
      'POST',
      '/api/v1/mobile/listings',
      body: jsonEncode(payload),
    );
    final json = _parseObject(response.body);
    if (json['status'] != 'saved' || json['receipt_number'] is! String) {
      throw MobileApiException('DAD returned an unexpected save response.');
    }
    return SavedListing(
      receiptNumber: json['receipt_number'] as String,
      savedAt: DateTime.parse(json['saved_at'] as String).toLocal(),
    );
  }

  Future<List<dynamic>> _get(String path) async {
    final response = await _request('GET', path);
    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const MobileApiException('DAD returned an unreadable catalog.');
    }
    if (decoded is! List)
      throw MobileApiException('DAD returned an invalid catalog.');
    return decoded;
  }

  Future<HttpClientResponseBody> _request(
    String method,
    String path, {
    String? body,
  }) async {
    if (!isConfigured)
      throw MobileApiException(
        'Set LISTLINK_API_BASE_URL and LISTLINK_API_KEY first.',
      );
    try {
      final uri = Uri.parse('$baseUrl$path');
      final request =
          await _http.openUrl(method, uri).timeout(const Duration(seconds: 12));
      request.headers.set('X-ListLink-Api-Key', apiKey);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(body);
      }
      final response = await request.close().timeout(
            const Duration(seconds: 20),
          );
      final text = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = _errorMessage(text) ??
            'DAD API returned HTTP ${response.statusCode}.';
        throw MobileApiException(message);
      }
      return HttpClientResponseBody(text);
    } on MobileApiException {
      rethrow;
    } on TimeoutException {
      throw MobileApiException(
        'DAD did not respond in time. Check the server and network, then retry.',
      );
    } on SocketException catch (error) {
      throw MobileApiException('Cannot reach DAD: ${error.message}');
    } on IOException catch (error) {
      throw MobileApiException('DAD connection failed: $error');
    } on FormatException {
      throw MobileApiException('DAD returned an unreadable response.');
    }
  }

  Map<String, dynamic> _parseObject(String text) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const MobileApiException('DAD returned an unreadable response.');
    }
    if (decoded is! Map<String, dynamic>)
      throw MobileApiException('DAD returned an invalid response.');
    return decoded;
  }

  String? _errorMessage(String text) {
    try {
      final json = _parseObject(text);
      if (json['error'] is String) return json['error'] as String;
      if (json['detail'] is String) return json['detail'] as String;
      if (json['errors'] is Map) {
        final errors = (json['errors'] as Map).values.expand(
              (value) => value as List,
            );
        return errors.join(' ');
      }
    } catch (_) {}
    return null;
  }
}

class HttpClientResponseBody {
  const HttpClientResponseBody(this.body);
  final String body;
}

class MobileApiException implements Exception {
  const MobileApiException(this.message);
  final String message;
  @override
  String toString() => message;
}
