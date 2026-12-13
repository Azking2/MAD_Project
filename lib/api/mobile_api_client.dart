import 'dart:async';
import 'dart:convert';
import 'dart:io';

String requiredText(Map<String, dynamic> json, String field) {
  final value = json[field];
  if (value is! String || value.trim().isEmpty) {
    throw MobileApiException('DAD returned an invalid $field.');
  }
  return value;
}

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
        id: requiredText(json, 'buyer_id'),
        name: requiredText(json, 'name'),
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

  // Catalog refreshes create new objects; dropdown selections should remain
  // stable when the same fish ID is returned again.
  @override
  bool operator ==(Object other) => other is ApiFishItem && other.id == id;

  @override
  int get hashCode => id.hashCode;

  factory ApiFishItem.fromJson(Map<String, dynamic> json) => ApiFishItem(
        id: requiredText(json, 'fish_item_id'),
        name: requiredText(json, 'name'),
        pricePerKg: (json['price_per_kg'] as num).toDouble(),
        pricePerTub: (json['price_per_tub'] as num).toDouble(),
      );
}

class ListingItemInput {
  const ListingItemInput(
      {required this.fishItemId,
      required this.quantity,
      required this.unit,
      required this.unitPrice});
  final String fishItemId;
  final double quantity;
  final String unit;
  final double unitPrice;
  Map<String, dynamic> toJson() => {
        'fish_item_id': fishItemId,
        'quantity': quantity,
        'unit': unit,
        'unit_price': double.parse(unitPrice.toStringAsFixed(2))
      };
}

class SavedListing {
  const SavedListing(
      {required this.receiptNumber,
      required this.savedAt,
      required this.replayed});
  final bool replayed;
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
      _rows('/api/v1/mobile/buyers', ApiBuyer.fromJson);

  Future<List<ApiFishItem>> loadFishItems() async =>
      _rows('/api/v1/mobile/fish-items', ApiFishItem.fromJson);

  Future<
      List<
          T>> loadHistory<T>(T Function(Map<String, dynamic>) parse) => _rows(
      '/api/v1/mobile/listings?lister=${Uri.encodeQueryComponent(listerId)}',
      parse);

  Future<List<T>> _rows<T>(
      String path, T Function(Map<String, dynamic>) parse) async {
    final rows = await _get(path);
    try {
      return rows.cast<Map<String, dynamic>>().map(parse).toList();
    } on TypeError {
      throw const MobileApiException(
          'DAD returned an incomplete record. Retry after checking the cashier.');
    } on ArgumentError {
      throw const MobileApiException('DAD returned an unknown record type.');
    } on FormatException {
      throw const MobileApiException('DAD returned an invalid record.');
    }
  }

  Future<void> requestCorrection(
      String receipt, String field, String replacement, String reason,
      {int? itemId}) async {
    final response = await _request('POST', '/api/v1/mobile/corrections',
        body: jsonEncode({
          'receipt': receipt,
          'lister': listerId,
          'field': field,
          'replacement': replacement,
          'reason': reason,
          if (itemId != null) 'transactionItemId': itemId,
        }));
    final result = _parseObject(response.body);
    if (result['id'] is! int || result['status'] != 'Pending') {
      throw const MobileApiException(
          'DAD did not confirm the correction request.');
    }
  }

  Future<SavedListing> submit({
    required String clientTransactionId,
    required String buyerId,
    required String saleType,
    required List<ListingItemInput> items,
    String? paymentPlan,
    double? plannedCash,
  }) async {
    final payload = <String, dynamic>{
      'client_transaction_id': clientTransactionId,
      'buyer_id': buyerId,
      'lister_id': listerId,
      'sale_type': saleType,
      'fish_item_id': items.first.fishItemId,
      'quantity': items.first.quantity,
      'unit': items.first.unit,
      'unit_price': items.first.toJson()['unit_price'],
      'seller_source': 'terminal',
      if (paymentPlan != null) 'payment_plan': paymentPlan,
      if (plannedCash != null) 'planned_cash': plannedCash,
      'items': items.map((item) => item.toJson()).toList(),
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
    final savedAt = DateTime.tryParse(requiredText(json, 'saved_at'));
    if (savedAt == null)
      throw const MobileApiException('DAD returned an invalid save timestamp.');
    return SavedListing(
      replayed: response.statusCode == HttpStatus.ok,
      receiptNumber: requiredText(json, 'receipt_number'),
      savedAt: savedAt.toLocal(),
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
      var uri = Uri.parse('$baseUrl$path');
      // The Android emulator exposes the PC's loopback interface at 10.0.2.2.
      // Keep baseUrl stable because pending sales use it to identify the cashier.
      if (const bool.fromEnvironment('LISTLINK_ANDROID_EMULATOR') &&
          Platform.isAndroid &&
          uri.host == '127.0.0.1') {
        uri = uri.replace(host: '10.0.2.2');
      }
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
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = _errorMessage(text) ??
            'DAD API returned HTTP ${response.statusCode}.';
        throw MobileApiException(message);
      }
      return HttpClientResponseBody(text, response.statusCode);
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
  const HttpClientResponseBody(this.body, this.statusCode);
  final int statusCode;
  final String body;
}

class MobileApiException implements Exception {
  const MobileApiException(this.message);
  final String message;
  @override
  String toString() => message;
}
