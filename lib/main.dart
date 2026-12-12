// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';

import 'api/mobile_api_client.dart';

void main() => runApp(const FishLandingApp());

const ink = Color(0xFF173B40);
const sea = Color(0xFF0D7776);
const mist = Color(0xFFF3F7F5);
const amber = Color(0xFFF2B54A);

class FishLandingApp extends StatelessWidget {
  const FishLandingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Landing Ledger',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: mist,
        colorScheme: ColorScheme.fromSeed(seedColor: sea).copyWith(
          primary: sea,
          onPrimary: Colors.white,
          secondary: amber,
          surface: Colors.white,
        ),
        fontFamily: 'Roboto',
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF7F9F8),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 15,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Color(0xFFE3EBE8)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Color(0xFFE3EBE8)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: sea, width: 1.5),
          ),
        ),
      ),
      home: const ListerShell(),
    );
  }
}

const deviceServices = MethodChannel('listlink/device');

enum SaleType { wholesale, retail }

class Buyer {
  const Buyer(this.id, this.name, this.area, {this.creditVerified = false});
  final String id;
  final String name;
  final String area;
  final bool creditVerified;
}

class Listing {
  const Listing({
    required this.receiptNo,
    required this.buyer,
    required this.type,
    required this.fish,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.seller,
    required this.createdAt,
    this.requestedPaymentType = 'cash',
    this.demo = true,
  });

  factory Listing.fromHistory(Map<String, dynamic> row) => Listing(
        receiptNo: requiredText(row, 'receipt_number'),
        buyer: Buyer(requiredText(row, 'buyer_id'),
            requiredText(row, 'buyer_name'), row['address'] as String,
            creditVerified: row['credit_verified'] as bool),
        type: SaleType.values.byName(requiredText(row, 'sale_type')),
        fish: requiredText(row, 'fish'),
        quantity: (row['quantity'] as num).toDouble(),
        unit: requiredText(row, 'unit'),
        unitPrice: (row['unit_price'] as num).toDouble(),
        seller: row['seller_source'] == 'terminal'
            ? 'Terminal stock'
            : 'Byahedor — ${row['byahedor_id']}',
        createdAt: DateTime.parse(requiredText(row, 'saved_at')).toLocal(),
        requestedPaymentType: row['requested_payment_type'] as String? ?? 'cash',
        demo: false,
      );

  final String receiptNo;
  final Buyer buyer;
  final SaleType type;
  final String fish;
  final double quantity;
  final String unit;
  final double unitPrice;
  final String seller;
  final DateTime createdAt;
  final String requestedPaymentType;
  final bool demo;
  double get amount => quantity * unitPrice;
}

class ListerShell extends StatefulWidget {
  const ListerShell({super.key});

  @override
  State<ListerShell> createState() => _ListerShellState();
}

class _ListerShellState extends State<ListerShell> {
  final MobileApiClient _api = MobileApiClient();
  List<ApiBuyer> _buyers = const [];
  List<ApiFishItem> _fishItems = const [];
  bool _catalogBusy = false;
  Timer? _connectionRetry;
  String? _catalogError;
  int _tab = 0;
  final List<Listing> _listings = [];

  @override
  void initState() {
    super.initState();
    _loadCatalogs();
  }

  @override
  void dispose() {
    _connectionRetry?.cancel();
    _api.close();
    super.dispose();
  }

  Future<void> _loadCatalogs() async {
    _connectionRetry?.cancel();
    if (_catalogBusy) return;
    if (!_api.isConfigured) {
      setState(
        () => _catalogError =
            'Start the connected demo on the cashier PC to pair this app and load buyers and fish.',
      );
      return;
    }
    setState(() {
      _catalogBusy = true;
      _catalogError = null;
    });
    try {
      final data = await Future.wait([
        _api.loadBuyers(),
        _api.loadFishItems(),
        _api.loadHistory(Listing.fromHistory)
      ]);
      if (!mounted) return;
      setState(() {
        _buyers = data[0] as List<ApiBuyer>;
        _fishItems = data[1] as List<ApiFishItem>;
        _listings
          ..clear()
          ..addAll(data[2] as List<Listing>);
        _catalogBusy = false;
        _catalogError = _buyers.isEmpty || _fishItems.isEmpty
            ? 'DAD returned an empty buyer or fish catalog.'
            : null;
      });
    } on MobileApiException catch (error) {
      if (mounted) {
        setState(() {
          _catalogBusy = false;
          _catalogError = error.message;
        });
        _connectionRetry = Timer(const Duration(seconds: 5), _loadCatalogs);
      }
    }
  }

  int _historyRevision = 0;

  Future<void> _openTab(int index) async {
    setState(() => _tab = index);
    if (index == 1 && _api.isConfigured && !_catalogBusy) {
      await _loadCatalogs();
      return;
    }
    if (index != 2 || !_api.isConfigured || _catalogBusy) return;
    final revision = ++_historyRevision;
    try {
      final listings = await _api.loadHistory(Listing.fromHistory);
      if (mounted && revision == _historyRevision) {
        setState(() => _listings
          ..clear()
          ..addAll(listings));
      }
    } on MobileApiException catch (error) {
      if (mounted && _tab == 2)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  void _addListing(Listing listing) {
    _historyRevision++;
    setState(() {
      _listings.removeWhere((item) => item.receiptNo == listing.receiptNo);
      _listings.insert(0, listing);
    });
    setState(() => _tab = 0);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(
        listings: _listings,
        onNew: () => setState(() => _tab = 1),
        connected: _catalogError == null && !_catalogBusy,
      ),
      NewListingPage(
        listings: _listings,
        onSaved: _addListing,
        api: _api,
        buyers: _buyers,
        fishItems: _fishItems,
        catalogError: _catalogError,
        catalogBusy: _catalogBusy,
        onRefreshCatalog: _loadCatalogs,
      ),
      RecordsPage(listings: _listings),
      AccountPage(
          connectionStatus: _catalogError ??
              (_catalogBusy
                  ? 'Connecting to the cashier PC…'
                  : 'Connected to the cashier database')),
    ];
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: _tab, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _openTab,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFDCEFEB),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline_rounded),
            label: 'New list',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_rounded),
            label: 'Records',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            label: 'Account',
          ),
        ],
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.listings,
    required this.onNew,
    required this.connected,
  });
  final List<Listing> listings;
  final VoidCallback onNew;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final todayCount =
        listings.where((l) => _sameDay(l.createdAt, DateTime.now())).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
      children: [
        const _TopBar(),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: ink,
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              colors: [Color(0xFF164B4D), Color(0xFF0A7774)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.waves_rounded,
                    color: Color(0xFFB6E4D9),
                    size: 18,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    _todayLabel(),
                    style: const TextStyle(
                      color: Color(0xFFD4E8E2),
                      fontSize: 13,
                    ),
                  ),
                  const Spacer(),
                  const _DemoBadge(inverse: true),
                ],
              ),
              const SizedBox(height: 23),
              const Text(
                'Good morning, Jay',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Ready to record a sale?',
                style: TextStyle(color: Color(0xFFD4E8E2), fontSize: 14),
              ),
              const SizedBox(height: 21),
              Row(
                children: [
                  _HeroMetric(value: '$todayCount', label: 'listings today'),
                  Container(
                    width: 1,
                    height: 40,
                    color: Colors.white24,
                    margin: const EdgeInsets.symmetric(horizontal: 18),
                  ),
                  _HeroMetric(value: '1:00–7:00', label: 'duty hours'),
                  const Spacer(),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFC963),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.arrow_forward_rounded, color: ink),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: onNew,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Create a listing'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
          ),
        ),
        const SizedBox(height: 20),
        _ConnectionNote(connected: connected),
        const SizedBox(height: 24),
        Row(
          children: [
            const Expanded(
              child: _SectionTitle(
                title: 'Recent listings',
                subtitle: 'Confirmed by the DAD desktop database',
              ),
            ),
            TextButton(onPressed: onNew, child: const Text('New sale')),
          ],
        ),
        const SizedBox(height: 6),
        if (listings.isEmpty)
          const _EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No listings yet',
            detail: 'Your submitted sales will appear here.',
          )
        else
          ...listings.take(4).map((listing) => _ListingTile(listing: listing)),
      ],
    );
  }
}

class NewListingPage extends StatefulWidget {
  const NewListingPage({
    super.key,
    required this.listings,
    required this.onSaved,
    required this.api,
    required this.buyers,
    required this.fishItems,
    required this.catalogError,
    required this.catalogBusy,
    required this.onRefreshCatalog,
  });
  final List<Listing> listings;
  final ValueChanged<Listing> onSaved;
  final MobileApiClient api;
  final List<ApiBuyer> buyers;
  final List<ApiFishItem> fishItems;
  final String? catalogError;
  final bool catalogBusy;
  final VoidCallback onRefreshCatalog;

  @override
  State<NewListingPage> createState() => _NewListingPageState();
}

class _NewListingPageState extends State<NewListingPage> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _priceController = TextEditingController();
  ApiBuyer? _buyer;
  String? _fishId;
  ApiFishItem? get _fish =>
      widget.fishItems.where((item) => item.id == _fishId).firstOrNull;
  SaleType _type = SaleType.wholesale;
  String _requestedPaymentType = 'cash';
  String _seller = 'Terminal stock';
  bool _busy = false;

  @override
  void dispose() {
    _quantityController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  double get _quantity => double.tryParse(_quantityController.text) ?? 0;
  double get _price => double.tryParse(_priceController.text) ?? 0;
  double get _amount => _quantity * _price;
  String get _unit => _type == SaleType.wholesale ? 'tub' : 'kg';

  Future<void> _chooseBuyer() async {
    final selected = await showModalBottomSheet<ApiBuyer>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (context) =>
          _BuyerPicker(selected: _buyer, buyers: widget.buyers),
    );
    if (selected != null) setState(() => _buyer = selected);
  }

  Future<void> _reviewAndSave() async {
    if (!_formKey.currentState!.validate()) return;
    if (_buyer == null || _fish == null) {
      _toast(_buyer == null
          ? 'Choose a buyer before continuing.'
          : 'Choose a fish item before continuing.');
      return;
    }
    final matches = widget.listings
        .where(
          (item) =>
              item.buyer.id == _buyer!.id &&
              item.fish == _fish!.name &&
              item.type == _type &&
              DateTime.now().difference(item.createdAt).inMinutes < 15,
        )
        .toList();
    final proceed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (context) => _ReviewSheet(
        buyer: Buyer(
          _buyer!.id,
          _buyer!.name,
          _buyer!.address,
          creditVerified: _buyer!.creditVerified,
        ),
        fish: _fish!.name,
        type: _type,
        quantity: _quantity,
        unit: _unit,
        unitPrice: _price,
        amount: _amount,
        requestedPaymentType: _requestedPaymentType,
        seller: _seller,
        possibleDuplicate: matches.isNotEmpty,
      ),
    );
    if (proceed != true || !mounted) return;
    final source = _seller == 'Terminal stock' ? 'terminal' : 'byahedor';
    final byahedorId =
        source == 'byahedor' ? _seller.replaceFirst('Byahedor — ', '') : null;
    final payloadKey = jsonEncode([
      widget.api.baseUrl,
      widget.api.listerId,
      _buyer!.id,
      _type.name,
      _requestedPaymentType,
      _fish!.id,
      _quantity,
      _price,
      source,
      byahedorId
    ]);
    setState(() => _busy = true);
    try {
      final retryId = await deviceServices
          .invokeMethod<String>('reserve', {'payload': payloadKey});
      if (retryId == null)
        throw const MobileApiException(
            'Could not reserve a retry ID on this device.');
      final saved = await widget.api.submit(
        clientTransactionId: retryId,
        buyerId: _buyer!.id,
        saleType: _type.name,
        requestedPaymentType: _requestedPaymentType,
        fishItemId: _fish!.id,
        quantity: _quantity,
        unitPrice: _price,
        sellerSource: source,
        byahedorId: byahedorId,
      );
      if (!mounted) return;
      final Listing listing;
      if (saved.replayed) {
        final history = await widget.api.loadHistory(Listing.fromHistory);
        final matching =
            history.where((row) => row.receiptNo == saved.receiptNumber);
        if (matching.isEmpty)
          throw const MobileApiException(
              'Could not retrieve the confirmed receipt. Retry to reload it.');
        listing = matching.first;
      } else {
        listing = Listing(
          receiptNo: saved.receiptNumber,
          buyer: Buyer(
            _buyer!.id,
            _buyer!.name,
            _buyer!.address,
            creditVerified: _buyer!.creditVerified,
          ),
          type: _type,
          fish: _fish!.name,
          quantity: _quantity,
          unit: _unit,
          unitPrice: _price,
          seller: _seller,
          createdAt: saved.savedAt,
          requestedPaymentType: _requestedPaymentType,
          demo: false,
        );
      }
      if (!mounted) return;
      widget.onSaved(listing);
      try {
        await deviceServices.invokeMethod<void>(
            'confirm', {'payload': payloadKey, 'id': retryId});
      } on PlatformException {
        if (mounted)
          _toast(
              'Saved on the cashier. Retry confirmation will reuse this receipt.');
      }
      if (!mounted) return;
      setState(() => _busy = false);
      _showReceipt(listing);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(
            error.message ?? 'Device storage unavailable. Retry the listing.');
      }
    } on MobileApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(
        'Not confirmed by DAD. Your listing was not marked saved. ${error.message}',
      );
    }
  }

  void _showReceipt(Listing listing) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (context) =>
          SingleChildScrollView(child: _ReceiptSheet(listing: listing)),
    );
  }

  void _toast(String message) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
      children: [
        _TopBar(),
        const SizedBox(height: 25),
        const _SectionTitle(
          title: 'New listing',
          subtitle: 'Capture the sale while it is fresh.',
        ),
        const SizedBox(height: 15),
        if (widget.catalogError != null)
          _DemoStrip(text: widget.catalogError!)
        else if (widget.catalogBusy)
          const _DemoStrip(text: 'Loading buyers and fish from the cashier PC…')
        else
          const _DemoStrip(
            text:
                'Connected to the DAD demo database · server confirms each save',
          ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: widget.catalogBusy ? null : widget.onRefreshCatalog,
            icon: widget.catalogBusy
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
            label: Text(widget.catalogError == null
                ? 'Refresh buyer and fish list'
                : 'Retry connection'),
          ),
        ),
        const SizedBox(height: 20),
        AbsorbPointer(
            absorbing: _busy,
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _FieldLabel('SALE TYPE'),
                  const SizedBox(height: 8),
                  _SaleTypeToggle(
                    value: _type,
                    onChanged: (value) => setState(() => _type = value),
                  ),
                  const SizedBox(height: 20),
                  const _FieldLabel('BUYER'),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: widget.buyers.isEmpty ? null : _chooseBuyer,
                    borderRadius: BorderRadius.circular(15),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 13,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F9F8),
                        border: Border.all(
                          color: _buyer == null
                              ? const Color(0xFFE3EBE8)
                              : const Color(0xFFB8D9D2),
                        ),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCEFEB),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: const Icon(
                              Icons.person_search_rounded,
                              color: sea,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _buyer?.name ?? 'Select buyer',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: _buyer == null
                                        ? const Color(0xFF768480)
                                        : ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _buyer == null
                                      ? 'Search by name or buyer ID'
                                      : '${_buyer!.id}${_buyer!.address.isEmpty ? '' : '  ·  ${_buyer!.address}'}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF71817C),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.expand_more_rounded, color: sea),
                        ],
                      ),
                    ),
                  ),
                  if (_buyer != null) ...[
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Icon(
                          _buyer!.creditVerified
                              ? Icons.verified_rounded
                              : Icons.info_outline_rounded,
                          size: 15,
                          color: _buyer!.creditVerified
                              ? sea
                              : const Color(0xFFB27A22),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _buyer!.creditVerified
                                ? 'Buyer identity selected · credit eligibility verified'
                                : 'Buyer identity selected · credit eligibility not verified',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF65736F),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  const _FieldLabel('FISH ITEM'),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _fish?.id,
                    key: ValueKey(
                      widget.fishItems.map((item) => item.id).join(','),
                    ),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.set_meal_outlined),
                    ),
                    items: widget.fishItems
                        .map(
                          (fish) => DropdownMenuItem(
                              value: fish.id, child: Text(fish.name)),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => _fishId = value),
                  ),
                  const SizedBox(height: 20),
                  const _FieldLabel('QUANTITY AND PRICE'),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _quantityController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Quantity',
                            suffixText: _unit,
                            prefixIcon: const Icon(Icons.scale_outlined),
                          ),
                          validator: (value) {
                            final n = double.tryParse(value ?? '');
                            return n == null || !n.isFinite || n <= 0
                                ? 'Enter a valid quantity'
                                : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: TextFormField(
                          controller: _priceController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Price / unit',
                            prefixText: '₱ ',
                            prefixIcon: Icon(Icons.payments_outlined),
                          ),
                          validator: (value) {
                            final n = double.tryParse(value ?? '');
                            if (n == null || !n.isFinite || n <= 0)
                              return 'Enter a price';
                            return double.parse(n.toStringAsFixed(2)) != n
                                ? 'Use up to 2 decimal places'
                                : null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  _AmountPreview(amount: _amount, unit: _unit),
                  const SizedBox(height: 20),
                  const _FieldLabel('BUYER PAYMENT REQUEST'),
                  const SizedBox(height: 5),
                  const Text('This is a request only. The cashier confirms the final payment decision.', style: TextStyle(fontSize: 12, color: Color(0xFF71817C))),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'cash', label: Text('Cash'), icon: Icon(Icons.payments_outlined)),
                      ButtonSegment(value: 'credit', label: Text('Customer credit'), icon: Icon(Icons.account_balance_wallet_outlined)),
                    ],
                    selected: {_requestedPaymentType},
                    onSelectionChanged: (value) => setState(() => _requestedPaymentType = value.first),
                  ),
                  const SizedBox(height: 20),
                  const _FieldLabel('SELLER SOURCE'),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _seller,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.storefront_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Terminal stock',
                        child: Text('Terminal stock'),
                      ),
                      DropdownMenuItem(
                        value: 'Byahedor — Mila Santos',
                        child: Text('Byahedor — Mila Santos'),
                      ),
                      DropdownMenuItem(
                        value: 'Byahedor — Jun Reyes',
                        child: Text('Byahedor — Jun Reyes'),
                      ),
                      DropdownMenuItem(
                        value: 'Byahedor — Nena Flores',
                        child: Text('Byahedor — Nena Flores'),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => _seller = value ?? 'Terminal stock'),
                  ),
                  const SizedBox(height: 12),
                  const _InfoCard(
                    icon: Icons.info_outline_rounded,
                    text:
                        'Payment is handled by the cashier. The buyer takes this receipt to the cashier for cash or credit recording.',
                  ),
                  const SizedBox(height: 23),
                  FilledButton.icon(
                    onPressed: _busy ||
                            widget.catalogBusy ||
                            widget.catalogError != null
                        ? null
                        : _reviewAndSave,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.fact_check_outlined),
                    label: Text(_busy ? 'Submitting…' : 'Review listing'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(17),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Center(
                    child: Text(
                      'Listing is recorded only after server confirmation.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: Color(0xFF70817C)),
                    ),
                  ),
                ],
              ),
            )),
      ],
    );
  }
}

class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key, required this.listings});
  final List<Listing> listings;

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final results = widget.listings.where((item) {
      final q = _query.toLowerCase();
      return item.buyer.name.toLowerCase().contains(q) ||
          item.receiptNo.toLowerCase().contains(q) ||
          item.fish.toLowerCase().contains(q);
    }).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
      children: [
        _TopBar(),
        const SizedBox(height: 25),
        const _SectionTitle(
          title: 'Records',
          subtitle: 'Find a listing by buyer, fish, or receipt.',
        ),
        const SizedBox(height: 18),
        TextField(
          onChanged: (value) => setState(() => _query = value),
          decoration: const InputDecoration(
            hintText: 'Search records',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 13),
        const _DemoStrip(
          text: 'Confirmed listings from the cashier database',
        ),
        const SizedBox(height: 16),
        if (results.isEmpty)
          const _EmptyState(
            icon: Icons.search_off_rounded,
            title: 'No matching listings',
            detail: 'Try another buyer name or receipt number.',
          )
        else
          ...results.map(
            (listing) => _ListingTile(
              listing: listing,
              onTap: () => _showRecord(context, listing),
            ),
          ),
      ],
    );
  }
}

void _showRecord(BuildContext context, Listing listing) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    isScrollControlled: true,
    builder: (context) =>
        SingleChildScrollView(child: _RecordDetail(listing: listing)),
  );
}

class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.connectionStatus});
  final String connectionStatus;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
        children: [
          _TopBar(),
          const SizedBox(height: 25),
          const _SectionTitle(
            title: 'Lister account',
            subtitle: 'Access for authorized terminal staff.',
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCEFEB),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(Icons.person_rounded, size: 28, color: sea),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Jay Lister',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Lister · Bagontaas terminal',
                        style:
                            TextStyle(color: Color(0xFF71817C), fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.verified_user_outlined, color: sea),
              ],
            ),
          ),
          const SizedBox(height: 15),
          const _InfoCard(
            icon: Icons.cloud_done_outlined,
            text:
                'Listings need an internet connection. Offline entry is disabled to prevent unconfirmed sales from appearing saved.',
          ),
          const SizedBox(height: 12),
          const _InfoCard(
            icon: Icons.lock_outline_rounded,
            text:
                'A saved listing is read-only for listers. Submit a correction request; an administrator reviews and audits approved changes.',
          ),
          const SizedBox(height: 20),
          const _SectionTitle(
            title: 'Integration status',
            subtitle: 'Current build setup',
          ),
          const SizedBox(height: 11),
          _SettingRow(
            icon: Icons.phone_android_rounded,
            title: 'Android app',
            value: 'Flutter · Dart',
          ),
          _SettingRow(
            icon: Icons.api_rounded,
            title: 'Transport',
            value: 'HTTP · JSON · local demo',
          ),
          _SettingRow(
            icon: Icons.storage_rounded,
            title: 'Test backend',
            value: 'C# API · SQLite database',
          ),
          const SizedBox(height: 13),
          _DemoStrip(text: connectionStatus),
        ],
      );
}

class _BuyerPicker extends StatefulWidget {
  const _BuyerPicker({required this.selected, required this.buyers});
  final ApiBuyer? selected;
  final List<ApiBuyer> buyers;

  @override
  State<_BuyerPicker> createState() => _BuyerPickerState();
}

class _BuyerPickerState extends State<_BuyerPicker> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.buyers
        .where(
          (buyer) =>
              buyer.name.toLowerCase().contains(query.toLowerCase()) ||
              buyer.id.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD4DEDA),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Choose the buyer',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Confirm the name before recording the sale.',
              style: TextStyle(fontSize: 13, color: Color(0xFF71817C)),
            ),
            const SizedBox(height: 15),
            TextField(
              autofocus: true,
              onChanged: (value) => setState(() => query = value),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Name or buyer ID',
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 350),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final buyer = filtered[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFDCEFEB),
                      child: Text(
                        buyer.name.substring(0, 1),
                        style: const TextStyle(
                          color: sea,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(
                      buyer.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${buyer.id}${buyer.address.isEmpty ? '' : ' · ${buyer.address}'}',
                    ),
                    trailing: buyer.creditVerified
                        ? const Icon(
                            Icons.verified_rounded,
                            color: sea,
                            size: 20,
                          )
                        : null,
                    onTap: () => Navigator.pop(context, buyer),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewSheet extends StatelessWidget {
  const _ReviewSheet({
    required this.buyer,
    required this.fish,
    required this.type,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.amount,
    required this.requestedPaymentType,
    required this.seller,
    required this.possibleDuplicate,
  });
  final Buyer buyer;
  final String fish;
  final SaleType type;
  final double quantity;
  final String unit;
  final double unitPrice;
  final double amount;
  final String requestedPaymentType;
  final String seller;
  final bool possibleDuplicate;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD4DEDA),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 19),
              const Text(
                'Review before saving',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Check the buyer and quantity carefully.',
                style: TextStyle(fontSize: 13, color: Color(0xFF71817C)),
              ),
              const SizedBox(height: 16),
              if (possibleDuplicate) ...[
                const _WarningCard(
                  text:
                      'Possible duplicate: a recent listing matches this buyer, sale type, and fish. Review the Records tab before continuing.',
                ),
                const SizedBox(height: 12),
              ],
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F8F6),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    _ReviewRow('Buyer', buyer.name),
                    _ReviewRow('Buyer ID', buyer.id),
                    _ReviewRow(
                      'Sale',
                      type == SaleType.wholesale ? 'Wholesale' : 'Retail',
                    ),
                    _ReviewRow('Buyer requests', requestedPaymentType == 'cash' ? 'Cash' : 'Customer credit'),
                    _ReviewRow('Fish', fish),
                    _ReviewRow('Quantity', '${_number(quantity)} $unit'),
                    _ReviewRow('Price per $unit', _peso(unitPrice)),
                    _ReviewRow('Seller source', seller),
                    const Divider(height: 18),
                    _ReviewRow('TOTAL', _peso(amount), strong: true),
                  ],
                ),
              ),
              const SizedBox(height: 13),
              const _InfoCard(
                icon: Icons.lock_outline_rounded,
                text:
                    'After saving, this listing cannot be edited by a lister. Use a correction request if needed.',
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Submit listing'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Center(child: Text('Go back and change details')),
              ),
            ],
          ),
        ),
      );
}

class _ReceiptSheet extends StatelessWidget {
  const _ReceiptSheet({required this.listing});
  final Listing listing;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD4DEDA),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 17),
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(
                  color: Color(0xFFDDF1E9),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded, color: sea, size: 31),
              ),
              const SizedBox(height: 12),
              const Text(
                'Listing saved',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Confirmed by the DAD desktop database',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF71817C), fontSize: 12),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAFCFB),
                  border: Border.all(color: const Color(0xFFE3EBE8)),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Center(
                      child: Text(
                        'CITY FISH LANDING TERMINAL',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          letterSpacing: 1,
                          color: ink,
                        ),
                      ),
                    ),
                    const Center(
                      child: Text(
                        'Bagontaas · Valencia City',
                        style:
                            TextStyle(fontSize: 11, color: Color(0xFF71817C)),
                      ),
                    ),
                    const Divider(height: 25),
                    _ReviewRow('Receipt no.', listing.receiptNo),
                    _ReviewRow('Buyer', listing.buyer.name),
                    _ReviewRow(
                      'Sale type',
                      listing.type == SaleType.wholesale
                          ? 'Wholesale'
                          : 'Retail',
                    ),
                    _ReviewRow('Item', listing.fish),
                    _ReviewRow(
                      'Quantity',
                      '${_number(listing.quantity)} ${listing.unit}',
                    ),
                    _ReviewRow(
                        'Price / ${listing.unit}', _peso(listing.unitPrice)),
                    _ReviewRow('Seller', listing.seller),
                    const Divider(height: 19),
                    _ReviewRow('AMOUNT DUE', _peso(listing.amount),
                        strong: true),
                    const SizedBox(height: 12),
                    const Center(
                      child: Text(
                        'Take this receipt to the cashier.\nCash or credit payment is recorded separately.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64736E),
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextButton.icon(
                  onPressed: () => _printListing(context, listing),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Print receipt…')),
              const SizedBox(height: 13),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      );
}

class _RecordDetail extends StatelessWidget {
  const _RecordDetail({required this.listing});
  final Listing listing;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD4DEDA),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Listing details',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 14),
              _ReviewRow('Receipt', listing.receiptNo),
              _ReviewRow('Buyer', listing.buyer.name),
              _ReviewRow('Buyer ID', listing.buyer.id),
              _ReviewRow(
                'Sale',
                listing.type == SaleType.wholesale ? 'Wholesale' : 'Retail',
              ),
              _ReviewRow('Fish', listing.fish),
              _ReviewRow(
                'Quantity',
                '${_number(listing.quantity)} ${listing.unit}',
              ),
              _ReviewRow('Price / ${listing.unit}', _peso(listing.unitPrice)),
              _ReviewRow('Total', _peso(listing.amount), strong: true),
              _ReviewRow('Seller source', listing.seller),
              _ReviewRow('Saved', _timeLabel(listing.createdAt)),
              const SizedBox(height: 14),
              const _WarningCard(
                text:
                    'Read-only listing. To fix a mistake, request an administrator-approved correction with a reason.',
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                  onPressed: () => _printListing(context, listing),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Print receipt…')),
              OutlinedButton.icon(
                onPressed: () => _requestCorrection(context, listing),
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Request a correction'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

Future<void> _printListing(BuildContext context, Listing listing) async {
  final lines = [
    'CITY FISH LANDING TERMINAL',
    listing.receiptNo,
    listing.createdAt.toLocal().toString(),
    'Buyer: ${listing.buyer.name} (${listing.buyer.id})',
    '${listing.type.name} · ${listing.fish}',
    '${_number(listing.quantity)} ${listing.unit} × ${_peso(listing.unitPrice)}',
    'Source: ${listing.seller}',
    'Amount due: ${_peso(listing.amount)}',
    'Present this receipt to the cashier.',
    'Classroom demo receipt',
  ];
  try {
    await deviceServices.invokeMethod<void>(
        'print', {'title': listing.receiptNo, 'lines': lines});
  } on PlatformException catch (error) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? 'Printing unavailable.')));
  }
}

Future<void> _requestCorrection(BuildContext context, Listing listing) async {
  var field = 'quantity';
  var replacement = '';
  var reason = '';
  final send = await showDialog<bool>(
    context: context,
    builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
              title: const Text('Request correction'),
              content: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(listing.receiptNo),
                DropdownButtonFormField<String>(
                    initialValue: field,
                    items: const [
                      DropdownMenuItem(
                          value: 'quantity', child: Text('Quantity')),
                      DropdownMenuItem(
                          value: 'unit_price', child: Text('Unit price')),
                      DropdownMenuItem(
                          value: 'buyer_id', child: Text('Buyer ID')),
                      DropdownMenuItem(
                          value: 'fish_item_id', child: Text('Fish item ID')),
                    ],
                    onChanged: (v) => update(() {
                          field = v!;
                          replacement = '';
                        })),
                TextField(
                    key: ValueKey(field),
                    decoration:
                        const InputDecoration(labelText: 'Proposed value'),
                    onChanged: (v) => update(() => replacement = v.trim())),
                TextField(
                    maxLength: 500,
                    decoration: const InputDecoration(labelText: 'Reason'),
                    onChanged: (v) => update(() => reason = v.trim())),
              ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: replacement.isEmpty || reason.isEmpty
                        ? null
                        : () => Navigator.pop(dialog, true),
                    child: const Text('Send request')),
              ],
            )),
  );
  if (send != true || !context.mounted) return;
  final client = MobileApiClient();
  String message;
  try {
    await client.requestCorrection(
        listing.receiptNo, field, replacement, reason);
    message = 'Correction request saved for administrator review.';
  } on MobileApiException catch (error) {
    message = 'Request unconfirmed. ${error.message}';
  } finally {
    client.close();
  }
  if (context.mounted)
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: ink,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.waves_rounded, color: Colors.white),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Landing Ledger',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: ink,
                  ),
                ),
                Text(
                  'CITY FISH TERMINAL',
                  style: TextStyle(
                    fontSize: 9,
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF71817C),
                  ),
                ),
              ],
            ),
          ),
          const _DemoBadge(),
        ],
      );
}

class _DemoBadge extends StatelessWidget {
  const _DemoBadge({this.inverse = false});
  final bool inverse;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: inverse
              ? Colors.white.withValues(alpha: .14)
              : const Color(0xFFFFF3D9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color:
                    inverse ? const Color(0xFFFFD16A) : const Color(0xFFC28720),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              'DEMO',
              style: TextStyle(
                fontSize: 9,
                letterSpacing: .8,
                fontWeight: FontWeight.w800,
                color: inverse ? Colors.white : const Color(0xFF8C6118),
              ),
            ),
          ],
        ),
      );
}

class _DemoStrip extends StatelessWidget {
  const _DemoStrip({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF5E0),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: [
            const Icon(Icons.science_outlined,
                color: Color(0xFF9B6E1E), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: Color(0xFF76571D),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
}

class _ConnectionNote extends StatelessWidget {
  const _ConnectionNote({required this.connected});
  final bool connected;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(17),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFDDF1E9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.wifi_rounded, color: sea, size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    connected
                        ? 'DAD desktop connected'
                        : 'DAD desktop unavailable',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: ink,
                      fontSize: 13,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    connected
                        ? 'Buyer and fish catalogs loaded from DAD.'
                        : 'Connect to the configured DAD API to load live catalogs.',
                    style: TextStyle(color: Color(0xFF71817C), fontSize: 11),
                  ),
                ],
              ),
            ),
            const Icon(Icons.info_outline_rounded, color: sea, size: 19),
          ],
        ),
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w800,
              color: ink,
              letterSpacing: -.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 13, color: Color(0xFF71817C)),
          ),
        ],
      );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(
          fontSize: 10,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w800,
          color: Color(0xFF62736E),
        ),
      );
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({required this.value, required this.label});
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(color: Color(0xFFD4E8E2), fontSize: 11),
          ),
        ],
      );
}

class _SaleTypeToggle extends StatelessWidget {
  const _SaleTypeToggle({required this.value, required this.onChanged});
  final SaleType value;
  final ValueChanged<SaleType> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFE8EFEC),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            _SaleOption(
              title: 'Wholesale',
              unit: 'per tub',
              icon: Icons.inventory_2_outlined,
              selected: value == SaleType.wholesale,
              onTap: () => onChanged(SaleType.wholesale),
            ),
            _SaleOption(
              title: 'Retail',
              unit: 'per kilo',
              icon: Icons.shopping_basket_outlined,
              selected: value == SaleType.retail,
              onTap: () => onChanged(SaleType.retail),
            ),
          ],
        ),
      );
}

class _SaleOption extends StatelessWidget {
  const _SaleOption({
    required this.title,
    required this.unit,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String unit;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 7),
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: ink.withValues(alpha: .07),
                        blurRadius: 9,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : [],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? sea : const Color(0xFF7C8B87),
                ),
                const SizedBox(width: 7),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? ink : const Color(0xFF62736E),
                      ),
                    ),
                    Text(
                      unit,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF81908B),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}

class _AmountPreview extends StatelessWidget {
  const _AmountPreview({required this.amount, required this.unit});
  final double amount;
  final String unit;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: BoxDecoration(
          color: const Color(0xFFE6F2EF),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          children: [
            const Icon(Icons.calculate_outlined, color: sea, size: 19),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Amount  ·  ${_peso(amount)}',
                style: const TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
            Text(
              'per $unit',
              style: const TextStyle(fontSize: 10, color: Color(0xFF65736F)),
            ),
          ],
        ),
      );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F5F3),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: sea),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.45,
                  color: Color(0xFF536661),
                ),
              ),
            ),
          ],
        ),
      );
}

class _WarningCard extends StatelessWidget {
  const _WarningCard({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF5E2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFF3D99F)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: Color(0xFF9A6D19),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.45,
                  color: Color(0xFF79591E),
                ),
              ),
            ),
          ],
        ),
      );
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow(this.label, this.value, {this.strong = false});
  final String label;
  final String value;
  final bool strong;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: strong ? 13 : 12,
                  color: strong ? ink : const Color(0xFF71817C),
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: strong ? 15 : 12,
                  color: ink,
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
}

class _ListingTile extends StatelessWidget {
  const _ListingTile({required this.listing, this.onTap});
  final Listing listing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Colors.white,
        margin: const EdgeInsets.only(bottom: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F2EF),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    listing.type == SaleType.wholesale
                        ? Icons.inventory_2_outlined
                        : Icons.shopping_basket_outlined,
                    color: sea,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing.buyer.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${listing.fish} · ${_number(listing.quantity)} ${listing.unit} · ${listing.receiptNo}',
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFF71817C),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        _timeLabel(listing.createdAt),
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFF87938F),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _peso(listing.amount),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const _SavedPill(),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}

class _SavedPill extends StatelessWidget {
  const _SavedPill();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFE2F2E9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded,
                size: 11, color: Color(0xFF36835B)),
            SizedBox(width: 4),
            Text(
              'Saved',
              style: TextStyle(
                color: Color(0xFF36835B),
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.detail,
  });
  final IconData icon;
  final String title;
  final String detail;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 45),
        child: Column(
          children: [
            Icon(icon, size: 37, color: const Color(0xFF9BAAA5)),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Color(0xFF71817C)),
            ),
          ],
        ),
      );
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    required this.value,
  });
  final IconData icon;
  final String title;
  final String value;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, color: sea, size: 19),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  color: ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              value,
              style: const TextStyle(fontSize: 11, color: Color(0xFF71817C)),
            ),
          ],
        ),
      );
}

String _peso(double value) =>
    '₱${value.toStringAsFixed(2).replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+\.)'), (_) => ',')}';
String _number(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
String _todayLabel() {
  final now = DateTime.now();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[now.month - 1]} ${now.day}, ${now.year}';
}

String _timeLabel(DateTime date) {
  final now = DateTime.now();
  if (_sameDay(date, now)) {
    final difference = now.difference(date).inMinutes;
    if (difference < 1) return 'Just now';
    if (difference < 60) return '${difference}m ago';
    final hour =
        date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    return '${hour}:${date.minute.toString().padLeft(2, '0')} ${date.hour >= 12 ? 'PM' : 'AM'}';
  }
  return '${date.day}/${date.month}/${date.year}';
}
