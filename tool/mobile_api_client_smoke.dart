import 'dart:convert';
import 'dart:io';

import '../lib/api/mobile_api_client.dart';

Future<void> main() async {
  final requests = <HttpRequest>[];
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final serving = server.listen((request) async {
    requests.add(request);
    if (request.headers.value('X-ListLink-Api-Key') != 'demo-key') {
      request.response.statusCode = HttpStatus.unauthorized;
      await request.response.close();
      return;
    }
    if (request.uri.path == '/api/v1/mobile/buyers') {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode([
        {
          'buyer_id': 'BUY-1042',
          'name': 'Demo Buyer',
          'address': '',
          'credit_verified': true
        },
      ]));
    } else if (request.uri.path == '/api/v1/mobile/fish-items') {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode([
        {
          'fish_item_id': 'FISH-012',
          'name': 'Bangus',
          'price_per_kg': 200,
          'price_per_tub': 1850
        },
      ]));
    } else if (request.uri.path == '/api/v1/mobile/listings' &&
        request.method == 'POST') {
      final body = jsonDecode(await utf8.decoder.bind(request).join())
          as Map<String, dynamic>;
      if (body['buyer_id'] != 'BUY-1042' ||
          body['fish_item_id'] != 'FISH-012' ||
          body['lister_id'] != 'STAFF-L01' ||
          body['unit'] != 'tub' ||
          body['seller_source'] != 'terminal') {
        request.response.statusCode = HttpStatus.badRequest;
        request.response.write('Invalid payload');
      } else {
        request.response.statusCode = HttpStatus.created;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'receipt_number': 'CF-TEST-0001',
          'saved_at': '2026-12-08T10:00:00Z',
          'status': 'saved',
        }));
      }
    } else {
      request.response.statusCode = HttpStatus.notFound;
    }
    await request.response.close();
  });

  try {
    final client = MobileApiClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: 'demo-key',
      listerId: 'STAFF-L01',
    );
    final buyers = await client.loadBuyers();
    final fish = await client.loadFishItems();
    if (buyers.single.id != 'BUY-1042' || fish.single.id != 'FISH-012') {
      throw StateError('Catalog IDs were not parsed.');
    }
    final saved = await client.submit(
      clientTransactionId: 'ad393895-28e1-456c-88c6-a59657a2a606',
      buyerId: buyers.single.id,
      saleType: 'wholesale',
      fishItemId: fish.single.id,
      quantity: 2,
      unitPrice: 1850,
      sellerSource: 'terminal',
    );
    if (saved.receiptNumber != 'CF-TEST-0001' || saved.savedAt.year != 2026) {
      throw StateError('Server confirmation was not parsed.');
    }
    if (requests.length != 3)
      throw StateError('Expected two catalog calls and one POST.');
    client.close();
    stdout.writeln(
        'MAD API client smoke test passed (catalog IDs, auth header, wholesale units, confirmed receipt).');
  } finally {
    await server.close(force: true);
    await serving.cancel();
  }
}
