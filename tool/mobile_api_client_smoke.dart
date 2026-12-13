import 'dart:convert';
import 'dart:io';

import '../lib/api/mobile_api_client.dart';
import '../lib/transaction_amounts.dart';

Future<void> main() async {
  assert(parseTransactionNumber('1,234.125', 3) == 1234.125);
  assert(parseTransactionNumber('.125', 3) == 0.125);
  assert(parseTransactionNumber('1,23', 2) == null);
  assert(parseTransactionNumber('1e2', 2) == null);
  assert(parseTransactionNumber('1.2345', 3) == null);
  assert(lineCents(0.125, 1) * 2 == 26);
  assert(lineCents(0.001, 0.01) == 0);
  final requests = <HttpRequest>[];
  var malformed = false;
  var replay = false;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final serving = server.listen((request) async {
    requests.add(request);
    if (request.headers.value('X-ListLink-Api-Key') != 'demo-key') {
      request.response.statusCode = HttpStatus.unauthorized;
      await request.response.close();
      return;
    }
    if (malformed) {
      await request.drain();
      request.response.write(request.method == 'GET'
          ? '[{"name":"No ID"}]'
          : '{"status":"saved","receipt_number":"TEST"}');
    } else if (request.uri.path == '/api/v1/mobile/buyers') {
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
          body['seller_source'] != 'terminal' ||
          body['payment_plan'] != 'credit' ||
          (body['items'] as List).length != 2) {
        request.response.statusCode = HttpStatus.badRequest;
        request.response.write('Invalid payload');
      } else {
        request.response.statusCode =
            replay ? HttpStatus.ok : HttpStatus.created;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'receipt_number': 'CF-TEST-0001',
          'saved_at': '2026-12-08T10:00:00Z',
          'status': 'saved',
        }));
      }
    } else if (request.uri.path == '/api/v1/mobile/listings' &&
        request.uri.queryParameters['lister'] == 'STAFF-L01') {
      request.response
          .write('[{"receipt_number":"CF-TEST-0001","quantity":3}]');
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
    Future<SavedListing> submit() => client.submit(
          clientTransactionId: 'ad393895-28e1-456c-88c6-a59657a2a606',
          buyerId: buyers.single.id,
          saleType: 'wholesale',
          paymentPlan: 'credit',
          items: [
            ListingItemInput(
                fishItemId: fish.single.id,
                quantity: 2,
                unit: 'tub',
                unitPrice: 1850),
            ListingItemInput(
                fishItemId: fish.single.id,
                quantity: 1,
                unit: 'tub',
                unitPrice: 1850),
          ],
        );
    final saved = await submit();
    if (saved.replayed ||
        saved.receiptNumber != 'CF-TEST-0001' ||
        saved.savedAt.year != 2026) {
      throw StateError('Server confirmation was not parsed.');
    }
    if (requests.length != 3)
      throw StateError('Expected two catalog calls and one POST.');
    replay = true;
    final retry = await submit();
    final history = await client.loadHistory((row) => row);
    if (!retry.replayed ||
        retry.receiptNumber != saved.receiptNumber ||
        history.single['receipt_number'] != retry.receiptNumber ||
        history.single['quantity'] != 3) {
      throw StateError(
          'Retry did not resolve to the corrected cashier receipt.');
    }
    malformed = true;
    for (final operation in <Future<dynamic> Function()>[
      client.loadBuyers,
      () => client.submit(
              clientTransactionId: 'test',
              buyerId: 'test',
              saleType: 'retail',
              items: const [
                ListingItemInput(
                    fishItemId: 'test', quantity: 1, unit: 'kg', unitPrice: 1)
              ]),
    ]) {
      try {
        await operation();
        throw StateError('Accepted incomplete server response');
      } on MobileApiException {
        /* The UI can display the failure and re-enable retry. */
      }
    }
    client.close();
    stdout.writeln(
        'MAD API client smoke test passed (catalog IDs, auth header, wholesale units, confirmed receipt).');
  } finally {
    await server.close(force: true);
    await serving.cancel();
  }
}
