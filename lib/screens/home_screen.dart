import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../services/auth_api.dart';

const _rupiahPerPoint = 100;

Future<Position> _getCurrentPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw StateError(
        'Aktifkan layanan lokasi/GPS di perangkat terlebih dahulu.');
  }

  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied) {
    throw StateError(
        'Izin lokasi ditolak. Izinkan lokasi untuk mencari tempat sekitar.');
  }
  if (permission == LocationPermission.deniedForever) {
    throw StateError(
      'Izin lokasi ditolak permanen. Aktifkan izin lokasi JemputPilah di setelan aplikasi.',
    );
  }

  return Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 20),
    ),
  );
}

Future<void> _openGoogleMaps(Uri uri) async {
  final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!opened) {
    throw StateError('Google Maps atau browser tidak dapat dibuka.');
  }
}

Uri _nearbyPlacesUri(String query, Position position) {
  return Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': query,
    'center': '${position.latitude},${position.longitude}',
    'zoom': '14',
  });
}

Uri _directionsUri({
  required String destination,
}) {
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': destination,
    'travelmode': 'driving',
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.authToken,
    required this.onLogout,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final String authToken;
  final VoidCallback onLogout;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  bool _showHomeTips = true;
  bool _showAiPromptHint = true;
  final List<_PickupRequest> _pickupRequests = [];
  final Map<String, int> _cart = {};
  int _pointsBalance = 0;
  List<_RecycledProduct> _marketplaceProducts = [];
  String? _customerDataError;

  @override
  void initState() {
    super.initState();
    _loadCustomerData();
  }

  Future<void> _loadCustomerData() async {
    try {
      final results = await Future.wait([
        AuthApi.get('auth/me', token: widget.authToken),
        AuthApi.get('products'),
        AuthApi.get('pickups/mine', token: widget.authToken),
      ]);
      final user = results[0]['user'];
      final products = results[1]['products'];
      final pickups = results[2]['pickups'];
      if (user is! Map<String, dynamic> ||
          products is! List ||
          pickups is! List) {
        throw const AuthApiException('Data akun atau marketplace tidak valid.');
      }
      if (!mounted) return;
      setState(() {
        _pointsBalance = user['points'] as int? ?? 0;
        _marketplaceProducts = products
            .whereType<Map<String, dynamic>>()
            .map(_RecycledProduct.fromApi)
            .toList();
        _pickupRequests
          ..clear()
          ..addAll(
            pickups
                .whereType<Map<String, dynamic>>()
                .map(_PickupRequest.fromApi),
          );
        _customerDataError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _customerDataError = error.toString());
    }
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  Future<void> _addPickup(_PickupRequest request) async {
    final result = await AuthApi.post(
      'pickups',
      token: widget.authToken,
      body: {
        'wasteType': request.type.name,
        'estimatedWeight': request.weightKg,
        'address': request.address,
        'latitude': request.latitude,
        'longitude': request.longitude,
        'scheduledAt': request.scheduledAt.toUtc().toIso8601String(),
      },
    );
    final pickup = result['pickup'];
    if (pickup is! Map<String, dynamic>) {
      throw const AuthApiException('Data jadwal dari server tidak valid.');
    }
    setState(() {
      _pickupRequests.insert(0, _PickupRequest.fromApi(pickup));
      _customerDataError = null;
    });
  }

  void _addToCart(_RecycledProduct product) {
    setState(() =>
        _cart.update(product.id, (count) => count + 1, ifAbsent: () => 1));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${product.name} ditambahkan ke keranjang.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showCart() {
    var selectedPayment = _PaymentMethod.cash;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setCartState) {
            final cartItems = _marketplaceProducts
                .where((product) => _cart.containsKey(product.id));
            final cartList = cartItems.toList();
            if (cartList.isEmpty) {
              return const SafeArea(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('Keranjangmu masih kosong.')),
                ),
              );
            }

            final totalRupiah = cartList.fold<int>(
              0,
              (sum, product) => sum + product.price * _cart[product.id]!,
            );
            final totalPoints = (totalRupiah / _rupiahPerPoint).ceil();
            final canPayWithPoints = _pointsBalance >= totalPoints;
            return SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  4,
                  20,
                  MediaQuery.of(context).viewInsets.bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Keranjang',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    for (final product in cartItems)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(product.icon),
                        title: Text(product.name),
                        subtitle: Text(
                          '${_cart[product.id]} x ${_formatRupiah(product.price)}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Hapus dari keranjang',
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () {
                            setState(() {
                              final count = _cart[product.id]!;
                              if (count <= 1) {
                                _cart.remove(product.id);
                              } else {
                                _cart[product.id] = count - 1;
                              }
                            });
                            setCartState(() {});
                            if (_cart.isEmpty) Navigator.pop(context);
                          },
                        ),
                      ),
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Total belanja'),
                      trailing: Text(
                        _formatRupiah(totalRupiah),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.stars_rounded),
                      title: const Text('Saldo poin'),
                      trailing: Text('$_pointsBalance poin'),
                    ),
                    DropdownButtonFormField<_PaymentMethod>(
                      initialValue: selectedPayment,
                      decoration: const InputDecoration(
                        labelText: 'Metode pembayaran',
                        border: OutlineInputBorder(),
                      ),
                      items: _PaymentMethod.values
                          .map(
                            (method) => DropdownMenuItem(
                              value: method,
                              child: Text(method.label),
                            ),
                          )
                          .toList(),
                      onChanged: (method) {
                        if (method == null) return;
                        selectedPayment = method;
                        setCartState(() {});
                      },
                    ),
                    if (selectedPayment == _PaymentMethod.points) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Total: $totalPoints poin (1 poin = ${_formatRupiah(_rupiahPerPoint)}).',
                      ),
                      if (!canPayWithPoints)
                        Text(
                          'Poin belum cukup. Kamu masih perlu ${totalPoints - _pointsBalance} poin.',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                    const Text(
                      'Pembayaran ini masih simulasi; belum ada transaksi atau transfer uang sungguhan.',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: selectedPayment == _PaymentMethod.points &&
                                !canPayWithPoints
                            ? null
                            : () {
                                setState(() {
                                  if (selectedPayment ==
                                      _PaymentMethod.points) {
                                    _pointsBalance -= totalPoints;
                                  }
                                  _cart.clear();
                                });
                                Navigator.pop(context);
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      selectedPayment == _PaymentMethod.points
                                          ? 'Pesanan demo dibuat. $totalPoints poin digunakan.'
                                          : 'Pesanan demo dibuat dengan ${selectedPayment.label}. Pembayaran belum diproses.',
                                    ),
                                  ),
                                );
                              },
                        child: const Text('Konfirmasi pesanan demo'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showAiBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AiChatSheet(
        showPromptHint: _showAiPromptHint,
        authToken: widget.authToken,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      'JemputPilah',
      'Jadwalkan Jemput',
      'Edukasi Organik',
      'Marketplace Anorganik',
      'Pengaturan'
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_selectedIndex]),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Keluar',
            onPressed: widget.onLogout,
          ),
          if (_selectedIndex == 1 || _selectedIndex == 3)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Muat ulang data akun',
              onPressed: _loadCustomerData,
            ),
          if (_selectedIndex == 0)
            IconButton(
              icon: const Icon(Icons.auto_awesome),
              tooltip: 'Asisten AI',
              onPressed: () => _showAiBottomSheet(context),
            ),
          if (_selectedIndex == 3)
            IconButton(
              icon: Badge(
                isLabelVisible: _cart.isNotEmpty,
                label: Text(
                  '${_cart.values.fold<int>(0, (sum, count) => sum + count)}',
                ),
                child: const Icon(Icons.shopping_bag_outlined),
              ),
              tooltip: 'Keranjang',
              onPressed: _showCart,
            ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _HomePage(
            onOpenAi: () => _showAiBottomSheet(context),
            showTips: _showHomeTips,
            onNavigate: _onItemTapped,
            pickupCount: _pickupRequests.length,
            pointsBalance: _pointsBalance,
          ),
          _PickupPage(
            requests: _pickupRequests,
            onCreateRequest: _addPickup,
            dataError: _customerDataError,
            onRefresh: _loadCustomerData,
          ),
          const _OrganicEducationPage(),
          _MarketplacePage(
            products: _marketplaceProducts,
            onAddToCart: _addToCart,
            pointsBalance: _pointsBalance,
            dataError: _customerDataError,
          ),
          _SettingsPage(
            themeMode: widget.themeMode,
            onThemeModeChanged: widget.onThemeModeChanged,
            showHomeTips: _showHomeTips,
            onShowHomeTipsChanged: (value) =>
                setState(() => _showHomeTips = value),
            showAiPromptHint: _showAiPromptHint,
            onShowAiPromptHintChanged: (value) =>
                setState(() => _showAiPromptHint = value),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onItemTapped,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.recycling_outlined),
            selectedIcon: Icon(Icons.recycling),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            selectedIcon: Icon(Icons.local_shipping),
            label: 'Jemput',
          ),
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront),
            label: 'Edukasi',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_bag_outlined),
            selectedIcon: Icon(Icons.shopping_bag),
            label: 'Pasar',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Pengaturan',
          ),
        ],
      ),
    );
  }
}

enum _WasteType { anorganik, residu }

enum _PaymentMethod {
  cash('Tunai saat barang diterima (demo)'),
  bankTransfer('Transfer bank (demo)'),
  qris('QRIS (demo)'),
  points('Poin JemputPilah');

  const _PaymentMethod(this.label);

  final String label;
}

class _PickupRequest {
  const _PickupRequest({
    required this.id,
    required this.type,
    required this.weightKg,
    required this.address,
    required this.scheduledAt,
    required this.status,
    required this.pointsEarned,
    this.latitude,
    this.longitude,
  });

  factory _PickupRequest.fromApi(Map<String, dynamic> json) {
    final wasteType = json['waste_type'] == 'residu'
        ? _WasteType.residu
        : _WasteType.anorganik;
    final weight =
        json['verified_weight'] as num? ?? json['estimated_weight'] as num;
    return _PickupRequest(
      id: json['id'] as int,
      type: wasteType,
      weightKg: weight.toDouble(),
      address: json['address'] as String,
      scheduledAt: DateTime.parse(json['scheduled_at'] as String).toLocal(),
      status: json['status'] as String,
      pointsEarned: json['points_awarded'] as int? ?? 0,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }

  final int id;
  final _WasteType type;
  final double weightKg;
  final String address;
  final DateTime scheduledAt;
  final String status;
  final int pointsEarned;
  final double? latitude;
  final double? longitude;
}

class _RecycledProduct {
  const _RecycledProduct({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.unit,
    required this.icon,
  });

  factory _RecycledProduct.fromApi(Map<String, dynamic> json) =>
      _RecycledProduct(
        id: '${json['id']}',
        name: json['name'] as String,
        description: json['description'] as String,
        price: json['price'] as int,
        unit: 'Stok ${json['stock']}',
        icon: Icons.recycling,
      );

  final String id;
  final String name;
  final String description;
  final int price;
  final String unit;
  final IconData icon;
}

String _pickupStatusLabel(String status) => switch (status) {
      'open' => 'Menunggu mitra mengambil jadwal',
      'accepted' => 'Mitra menerima jadwal',
      'completed' => 'Penjemputan selesai',
      'cancelled' => 'Jadwal dibatalkan',
      _ => status,
    };

String _formatRupiah(int amount) {
  final digits = amount.toString();
  final formatted = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return 'Rp$formatted';
}

String _formatDateTime(DateTime value) {
  const days = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final day = days[value.weekday - 1];
  final month = months[value.month - 1];
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  return '$day, ${value.day} $month ${value.year} • $hour:$minute';
}

class _HomePage extends StatelessWidget {
  const _HomePage({
    required this.onOpenAi,
    required this.showTips,
    required this.onNavigate,
    required this.pickupCount,
    required this.pointsBalance,
  });

  final VoidCallback onOpenAi;
  final bool showTips;
  final ValueChanged<int> onNavigate;
  final int pickupCount;
  final int pointsBalance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1F7049), Color(0xFF43A66B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(26),
          ),
          child: Stack(
            children: [
              const Positioned(
                right: -12,
                top: -18,
                child: _EcoIllustration(size: 144),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 94),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: const Text(
                        'PILAH • JEMPUT • OLAH',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Sampahmu,\njadi lebih berarti.',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Mulai langkah kecil untuk lingkungan yang lebih bersih.',
                      style: TextStyle(
                        color: Color(0xFFE5F5E9),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Card(
          elevation: 0,
          color: const Color(0xFFEAF4E9),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFFD4EACF),
              child: Icon(Icons.stars_rounded, color: Color(0xFF287A52)),
            ),
            title: const Text(
              'Poin JemputPilah',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('10 poin untuk setiap 1 kg sampah dijemput'),
            trailing: Text(
              '$pointsBalance',
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                'Pilih jenis sampah',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              '3 kategori',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _WasteTypeCard(
          icon: Icons.eco_outlined,
          color: Colors.green,
          title: 'Organik',
          examples: 'Sisa sayur, kulit buah, dan daun kering',
          action: 'Pelajari cara mengolah sendiri',
          onTap: () => onNavigate(2),
        ),
        const SizedBox(height: 10),
        _WasteTypeCard(
          icon: Icons.recycling,
          color: const Color(0xFF3376A8),
          title: 'Anorganik',
          examples: 'Botol plastik, kertas, kardus, dan logam',
          action: 'Jadwalkan penjemputan',
          onTap: () => onNavigate(1),
        ),
        const SizedBox(height: 10),
        _WasteTypeCard(
          icon: Icons.delete_outline,
          color: const Color(0xFFB36B28),
          title: 'Residu',
          examples: 'Sampah yang tidak dapat didaur ulang atau dikomposkan',
          action: 'Jadwalkan penjemputan',
          onTap: () => onNavigate(1),
        ),
        const SizedBox(height: 24),
        const SizedBox(height: 4),
        Card(
          color: theme.colorScheme.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: theme.colorScheme.primaryContainer,
              foregroundColor: theme.colorScheme.primary,
              child: const Icon(Icons.local_shipping_outlined),
            ),
            title: const Text(
              'Penjemputan saya',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              pickupCount == 0
                  ? 'Belum ada jadwal penjemputan'
                  : '$pickupCount jadwal tercatat di perangkat ini',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onNavigate(1),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          color: const Color(0xFFEAF4E9),
          child: InkWell(
            onTap: onOpenAi,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.auto_awesome,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Butuh bantuan memilah?',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text('Tanya Asisten AI JemputPilah'),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward),
                ],
              ),
            ),
          ),
        ),
        if (showTips) ...[
          const SizedBox(height: 12),
          Text(
            'Tips memilah',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Card(
            child: ListTile(
              leading: Icon(Icons.tips_and_updates_outlined),
              title: Text('Bersihkan dan pisahkan sampah'),
              subtitle: Text(
                'Sampah anorganik yang bersih lebih mudah diproses kembali.',
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WasteTypeCard extends StatelessWidget {
  const _WasteTypeCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.examples,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String examples;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          foregroundColor: color,
          child: Icon(icon),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(examples),
              const SizedBox(height: 6),
              Text(
                action,
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        isThreeLine: true,
        trailing: Icon(Icons.arrow_forward_ios,
            size: 16, color: theme.colorScheme.primary),
        onTap: onTap,
      ),
    );
  }
}

class _EcoIllustration extends StatelessWidget {
  const _EcoIllustration({this.size = 176});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.88,
            height: size * 0.88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.12),
            ),
          ),
          Container(
            width: size * 0.65,
            height: size * 0.65,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.12),
            ),
          ),
          Icon(
            Icons.energy_savings_leaf_rounded,
            size: size * 0.56,
            color: const Color(0xFFE4F4C8),
          ),
          Positioned(
            bottom: size * 0.13,
            left: size * 0.05,
            child: _IllustrationBubble(
              icon: Icons.compost_rounded,
              size: size * 0.32,
            ),
          ),
          Positioned(
            top: size * 0.1,
            right: size * 0.02,
            child: _IllustrationBubble(
              icon: Icons.spa_rounded,
              size: size * 0.28,
            ),
          ),
          Positioned(
            top: size * 0.31,
            left: size * 0.02,
            child: Icon(
              Icons.auto_awesome,
              size: size * 0.12,
              color: const Color(0xFFFFE79A),
            ),
          ),
        ],
      ),
    );
  }
}

class _IllustrationBubble extends StatelessWidget {
  const _IllustrationBubble({required this.icon, required this.size});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFF2F7DB),
        borderRadius: BorderRadius.circular(size * 0.35),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Icon(
        icon,
        size: size * 0.55,
        color: const Color(0xFF287A52),
      ),
    );
  }
}

class _EducationTag extends StatelessWidget {
  const _EducationTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(
        icon,
        size: 17,
        color: Theme.of(context).colorScheme.primary,
      ),
      label: Text(label),
      side: BorderSide.none,
      backgroundColor: const Color(0xFFEAF4E9),
      labelStyle: const TextStyle(
        color: Color(0xFF205B3B),
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _MaterialRow extends StatelessWidget {
  const _MaterialRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: const Color(0xFF287A52)),
        const SizedBox(width: 9),
        Expanded(child: Text(text)),
      ],
    );
  }
}

class _OrganicEducationPage extends StatelessWidget {
  const _OrganicEducationPage();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Container(
          height: 224,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF174E39), Color(0xFF39865A)],
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
            ),
            borderRadius: BorderRadius.circular(26),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              const Positioned(
                right: -8,
                bottom: -8,
                child: _EcoIllustration(size: 194),
              ),
              Positioned(
                left: 20,
                top: 20,
                bottom: 20,
                right: 146,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: const Text(
                        'PANDUAN ORGANIK',
                        style: TextStyle(
                          color: Color(0xFFE2F2D8),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Sisa dapur,\njadi nutrisi.',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        height: 1.12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Mulai kompos sederhana di rumah.',
                      style: TextStyle(
                        color: Color(0xFFE2F2D8),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _EducationTag(icon: Icons.schedule, label: 'Mudah dimulai'),
            _EducationTag(icon: Icons.home_outlined, label: 'Bisa di rumah'),
            _EducationTag(icon: Icons.spa_outlined, label: 'Untuk tanaman'),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Kompos rumahan sederhana',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Ubah sisa sayur dan buah menjadi bahan organik yang membantu '
          'menyuburkan tanaman. Siapkan wadah bertutup dengan lubang udara, '
          'lalu letakkan di tempat teduh.',
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.45,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          color: const Color(0xFFEAF4E9),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bahan yang disiapkan',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF205B3B),
                  ),
                ),
                const SizedBox(height: 12),
                const _MaterialRow(
                  icon: Icons.delete_outline,
                  text: 'Sisa sayur, kulit buah, ampas kopi/teh',
                ),
                const SizedBox(height: 8),
                const _MaterialRow(
                  icon: Icons.eco_outlined,
                  text: 'Daun kering atau kardus polos yang disobek',
                ),
                const SizedBox(height: 8),
                const _MaterialRow(
                  icon: Icons.inventory_2_outlined,
                  text: 'Wadah bertutup dengan sirkulasi udara',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Langkah-langkah',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        const _EducationStep(
          number: '1',
          title: 'Pilih dan potong bahan',
          description:
              'Gunakan sisa sayur/buah dan ampas kopi/teh. Potong kecil agar lebih cepat terurai.',
          icon: Icons.content_cut_outlined,
        ),
        const _EducationStep(
          number: '2',
          title: 'Susun lapisan basah dan kering',
          description:
              'Selang-selingkan sisa dapur dengan daun kering atau kardus polos. Tutup lapisan basah dengan bahan kering.',
          icon: Icons.layers_outlined,
        ),
        const _EducationStep(
          number: '3',
          title: 'Jaga lembap, jangan becek',
          description:
              'Rasanya seperti spons yang diperas. Aduk berkala agar udara masuk dan bahan tercampur.',
          icon: Icons.air_outlined,
        ),
        const _EducationStep(
          number: '4',
          title: 'Tunggu sampai matang',
          description:
              'Kompos siap saat warnanya gelap, teksturnya remah, dan aromanya seperti tanah. Waktunya bisa berbeda-beda.',
          icon: Icons.hourglass_bottom,
        ),
        const SizedBox(height: 14),
        Text(
          'Kenali kondisi kompos',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          elevation: 0,
          child: Column(
            children: const [
              ExpansionTile(
                leading: Icon(Icons.water_drop_outlined),
                title: Text('Terlalu basah atau berbau?'),
                childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Text(
                    'Tambahkan daun kering atau kardus polos, aduk, dan pastikan wadah tidak menampung air.',
                  ),
                ],
              ),
              Divider(height: 1, indent: 56),
              ExpansionTile(
                leading: Icon(Icons.bug_report_outlined),
                title: Text('Ada lalat atau hama?'),
                childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Text(
                    'Tutup sisa makanan dengan lapisan bahan kering dan pastikan tutup wadah terpasang baik.',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          color: const Color(0xFFFFF3E2),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.info_outline, color: Color(0xFF9A5A16)),
                    SizedBox(width: 8),
                    Text(
                      'Hindari untuk kompos rumahan',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF75420D),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Jangan masukkan daging, tulang, produk susu, minyak, makanan '
                  'berbumbu, kotoran hewan, atau bahan kimia ke kompos rumahan '
                  'sederhana karena bisa mengundang hama atau menimbulkan bau.',
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Panduan umum: kondisi bahan dan waktu pengomposan dapat berbeda '
          'tergantung cuaca, wadah, dan cara perawatan.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _EducationStep extends StatelessWidget {
  const _EducationStep({
    required this.number,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String number;
  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFEAF4E9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Icon(icon, color: const Color(0xFF287A52)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF287A52),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'LANGKAH $number',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    description,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickupPage extends StatelessWidget {
  const _PickupPage({
    required this.requests,
    required this.onCreateRequest,
    required this.dataError,
    required this.onRefresh,
  });

  final List<_PickupRequest> requests;
  final Future<void> Function(_PickupRequest) onCreateRequest;
  final String? dataError;
  final Future<void> Function() onRefresh;

  Future<void> _openPickupForm(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PickupRequestForm(onSubmit: onCreateRequest),
    );
  }

  Future<void> _findNearbyTpa(BuildContext context) async {
    try {
      final position = await _getCurrentPosition();
      await _openGoogleMaps(_nearbyPlacesUri('TPA sampah', position));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tidak dapat mencari TPA: $error')),
      );
    }
  }

  Future<void> _openPickupDirections(
    BuildContext context,
    _PickupRequest request,
  ) async {
    final destination = request.latitude != null && request.longitude != null
        ? '${request.latitude},${request.longitude}'
        : request.address;
    try {
      await _openGoogleMaps(_directionsUri(destination: destination));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tidak dapat membuka Google Maps: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (dataError != null)
          Card(
            color: theme.colorScheme.errorContainer,
            child: ListTile(
              title: const Text('Tidak dapat memuat data akun/penjemputan'),
              subtitle: Text(dataError!),
              trailing: IconButton(
                tooltip: 'Coba lagi',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
        Card(
          color: theme.colorScheme.secondaryContainer,
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Layanan jemput saat ini menerima sampah anorganik dan residu. '
                    'Sampah organik tidak dijemput melalui layanan ini karena akan diolah menjadi produk.',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.map_outlined, color: theme.colorScheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'TPA di sekitar',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Cari lokasi dan informasi TPA yang terdaftar di Google Maps, berdasarkan lokasi perangkatmu.',
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _findNearbyTpa(context),
                  icon: const Icon(Icons.location_searching),
                  label: const Text('Cari TPA di Google Maps'),
                ),
                const SizedBox(height: 4),
                Text(
                  'Nama, jam buka, dan nomor kontak bergantung pada data yang tersedia di Google Maps.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _openPickupForm(context),
          icon: const Icon(Icons.add),
          label: const Text('Buat jadwal penjemputan'),
        ),
        const SizedBox(height: 24),
        Text(
          'Jadwal penjemputan',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        if (requests.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(Icons.event_available_outlined, size: 40),
                  SizedBox(height: 8),
                  Text('Belum ada jadwal'),
                  SizedBox(height: 4),
                  Text(
                    'Jadwal yang kamu buat akan muncul di sini.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          for (final request in requests)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          request.type == _WasteType.anorganik
                              ? Icons.recycling
                              : Icons.delete_outline,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            request.type == _WasteType.anorganik
                                ? 'Sampah Anorganik'
                                : 'Sampah Residu',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Chip(
                          label: Text('${request.weightKg} kg'),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(_formatDateTime(request.scheduledAt)),
                    const SizedBox(height: 4),
                    Text(request.address),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.stars_rounded,
                          size: 18,
                          color: Color(0xFF287A52),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          request.status == 'completed'
                              ? '+${request.pointsEarned} poin (berat terverifikasi)'
                              : 'Poin diberikan setelah berat diverifikasi',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    if (request.latitude != null &&
                        request.longitude != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Lokasi GPS: ${request.latitude!.toStringAsFixed(5)}, '
                        '${request.longitude!.toStringAsFixed(5)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.schedule, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(_pickupStatusLabel(request.status)),
                        ),
                        TextButton.icon(
                          onPressed: () =>
                              _openPickupDirections(context, request),
                          icon: const Icon(Icons.directions, size: 18),
                          label: const Text('Peta'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _PickupRequestForm extends StatefulWidget {
  const _PickupRequestForm({required this.onSubmit});

  final Future<void> Function(_PickupRequest) onSubmit;

  @override
  State<_PickupRequestForm> createState() => _PickupRequestFormState();
}

class _PickupRequestFormState extends State<_PickupRequestForm> {
  final _formKey = GlobalKey<FormState>();
  final _addressController = TextEditingController();
  final _weightController = TextEditingController();
  _WasteType _type = _WasteType.anorganik;
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  Position? _pickupPosition;
  bool _isGettingLocation = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _addressController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(DateTime.now())
          ? DateTime.now().add(const Duration(days: 1))
          : _date,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
      helpText: 'Pilih tanggal penjemputan',
    );
    if (date != null) setState(() => _date = date);
  }

  Future<void> _chooseTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'Pilih waktu penjemputan',
    );
    if (time != null) setState(() => _time = time);
  }

  Future<void> _getPickupLocation() async {
    setState(() => _isGettingLocation = true);
    try {
      final position = await _getCurrentPosition();
      if (!mounted) return;
      setState(() => _pickupPosition = position);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lokasi GPS berhasil ditambahkan.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tidak dapat mengambil lokasi: $error')),
      );
    } finally {
      if (mounted) setState(() => _isGettingLocation = false);
    }
  }

  Future<void> _openFormMap() async {
    final position = _pickupPosition;
    final address = _addressController.text.trim();
    try {
      if (position != null) {
        await _openGoogleMaps(
          _directionsUri(
            destination: '${position.latitude},${position.longitude}',
          ),
        );
      } else if (address.isNotEmpty) {
        await _openGoogleMaps(_directionsUri(destination: address));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tidak dapat membuka peta: $error')),
      );
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    final scheduledAt = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _time.hour,
      _time.minute,
    );
    if (scheduledAt.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Waktu penjemputan harus di masa depan.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await widget.onSubmit(
        _PickupRequest(
          id: 0,
          type: _type,
          weightKg: double.parse(
            _weightController.text.trim().replaceAll(',', '.'),
          ),
          address: _addressController.text.trim(),
          scheduledAt: scheduledAt,
          status: 'open',
          pointsEarned: 0,
          latitude: _pickupPosition?.latitude,
          longitude: _pickupPosition?.longitude,
        ),
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jadwal berhasil dikirim ke mitra.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Jadwal tidak dapat disimpan: $error')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Buat jadwal penjemputan',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Pilih anorganik atau residu. Sampah organik dapat diolah mandiri; lihat panduannya di menu Edukasi.',
                ),
                const SizedBox(height: 6),
                const Text(
                  'Jadwal dikirim ke mitra. Poin 10/kg hanya diberikan setelah mitra menyelesaikan penjemputan dan memverifikasi berat aktual.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<_WasteType>(
                  initialValue: _type,
                  decoration: const InputDecoration(
                    labelText: 'Jenis sampah',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.recycling),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: _WasteType.anorganik,
                      child: Text('Anorganik'),
                    ),
                    DropdownMenuItem(
                      value: _WasteType.residu,
                      child: Text('Residu'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _type = value);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _weightController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Perkiraan berat (kg)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.scale_outlined),
                  ),
                  validator: (value) {
                    final weight = double.tryParse(
                      (value ?? '').trim().replaceAll(',', '.'),
                    );
                    if (weight == null || weight <= 0) {
                      return 'Masukkan berat lebih dari 0 kg.';
                    }
                    return null;
                  },
                  onChanged: (value) {
                    final normalized = value.replaceAll(',', '.');
                    if (normalized != value) {
                      _weightController.value = TextEditingValue(
                        text: normalized,
                        selection: TextSelection.collapsed(
                          offset: normalized.length,
                        ),
                      );
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _addressController,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Alamat penjemputan',
                    hintText: 'Nama jalan, nomor rumah, RT/RW, kelurahan',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.location_on_outlined),
                    alignLabelWithHint: true,
                  ),
                  validator: (value) => (value ?? '').trim().length < 8
                      ? 'Masukkan alamat penjemputan yang lengkap.'
                      : null,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isGettingLocation ? null : _getPickupLocation,
                      icon: _isGettingLocation
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location),
                      label: Text(
                        _isGettingLocation
                            ? 'Mengambil lokasi...'
                            : _pickupPosition == null
                                ? 'Gunakan lokasi GPS'
                                : 'Perbarui lokasi GPS',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickupPosition != null ||
                              _addressController.text.trim().isNotEmpty
                          ? _openFormMap
                          : null,
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Buka Google Maps'),
                    ),
                  ],
                ),
                if (_pickupPosition != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Koordinat: ${_pickupPosition!.latitude.toStringAsFixed(5)}, '
                    '${_pickupPosition!.longitude.toStringAsFixed(5)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _chooseDate,
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text(
                          '${_date.day}/${_date.month}/${_date.year}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _chooseTime,
                        icon: const Icon(Icons.access_time),
                        label: Text(_time.format(context)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _submit,
                    icon: const Icon(Icons.check),
                    label: Text(
                      _isSubmitting ? 'Mengirim jadwal...' : 'Simpan jadwal',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MarketplacePage extends StatelessWidget {
  const _MarketplacePage({
    required this.products,
    required this.onAddToCart,
    required this.pointsBalance,
    required this.dataError,
  });

  final List<_RecycledProduct> products;
  final ValueChanged<_RecycledProduct> onAddToCart;
  final int pointsBalance;
  final String? dataError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          color: const Color(0xFFEAF4E9),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFFD4EACF),
              child: Icon(Icons.stars_rounded, color: Color(0xFF287A52)),
            ),
            title: const Text(
              'Saldo poin kamu',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('1 poin setara Rp100 untuk checkout demo'),
            trailing: Text(
              '$pointsBalance',
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: theme.colorScheme.tertiaryContainer,
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.recycling),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Temukan produk yang dibuat dari bahan anorganik daur ulang.',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Produk daur ulang anorganik',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Produk ditawarkan penjual JemputPilah. Checkout dan pembayaran masih simulasi.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        if (dataError != null)
          Card(
            color: theme.colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.cloud_off_outlined),
              title: const Text('Data belum tersambung'),
              subtitle: Text(dataError!),
            ),
          ),
        if (products.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Belum ada produk yang tersedia. Coba lagi setelah penjual menambahkan produk.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        for (final product in products)
          Card(
            clipBehavior: Clip.antiAlias,
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      product.icon,
                      size: 34,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(product.description),
                        const SizedBox(height: 8),
                        Text(
                          '${_formatRupiah(product.price)} • ${product.unit}  |  '
                          '${(product.price / 100).ceil()} poin',
                          style: TextStyle(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => onAddToCart(product),
                          icon: const Icon(Icons.add_shopping_cart),
                          label: const Text('Tambah ke keranjang'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        const Text(
          'Catatan: pilihan uang (tunai/transfer/QRIS) dan poin masih simulasi; '
          'transaksi, stok, pembayaran, dan pengiriman belum terhubung ke server.',
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}

class _SettingsPage extends StatefulWidget {
  const _SettingsPage({
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.showHomeTips,
    required this.onShowHomeTipsChanged,
    required this.showAiPromptHint,
    required this.onShowAiPromptHintChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final bool showHomeTips;
  final ValueChanged<bool> onShowHomeTipsChanged;
  final bool showAiPromptHint;
  final ValueChanged<bool> onShowAiPromptHintChanged;

  @override
  State<_SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<_SettingsPage> {
  bool _isCheckingBackend = false;
  String? _backendStatus;
  bool _backendIsAvailable = false;

  String get _themeLabel => switch (widget.themeMode) {
        ThemeMode.system => 'Ikuti sistem',
        ThemeMode.light => 'Terang',
        ThemeMode.dark => 'Gelap',
      };

  Future<void> _selectTheme() async {
    final selected = await showModalBottomSheet<ThemeMode>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Tema aplikasi',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            for (final option in ThemeMode.values)
              RadioListTile<ThemeMode>(
                value: option,
                groupValue: widget.themeMode,
                title: Text(switch (option) {
                  ThemeMode.system => 'Ikuti sistem',
                  ThemeMode.light => 'Terang',
                  ThemeMode.dark => 'Gelap',
                }),
                onChanged: (value) => Navigator.pop(context, value),
              ),
          ],
        ),
      ),
    );
    if (selected != null) widget.onThemeModeChanged(selected);
  }

  Future<void> _checkBackend() async {
    setState(() {
      _isCheckingBackend = true;
      _backendStatus = null;
    });

    try {
      final healthUri = Uri.parse(backendChatEndpoint).replace(path: '/health');
      final response =
          await http.get(healthUri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw Exception(
            'Server membalas dengan status ${response.statusCode}.');
      }

      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic> || data['status'] != 'ok') {
        throw const FormatException('Respons health check tidak valid.');
      }

      if (!mounted) return;
      setState(() {
        _backendIsAvailable = true;
        _backendStatus = 'Backend terhubung dan siap digunakan.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _backendIsAvailable = false;
        _backendStatus = 'Tidak dapat terhubung: $error';
      });
    } finally {
      if (mounted) setState(() => _isCheckingBackend = false);
    }
  }

  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: 'JemputPilah',
      applicationVersion: '1.0.0',
      applicationLegalese: 'Dibuat dengan Flutter.',
      children: const [
        SizedBox(height: 12),
        Text('Aplikasi sederhana dengan asisten AI.'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Text(
          'Atur aplikasi sesuai kebutuhanmu.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        _SettingsSection(
          title: 'Tampilan',
          children: [
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Tema'),
              subtitle: Text(_themeLabel),
              trailing: const Icon(Icons.chevron_right),
              onTap: _selectTheme,
            ),
          ],
        ),
        _SettingsSection(
          title: 'Preferensi',
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.tips_and_updates_outlined),
              title: const Text('Tips di beranda'),
              subtitle: const Text('Tampilkan pintasan dan petunjuk'),
              value: widget.showHomeTips,
              onChanged: widget.onShowHomeTipsChanged,
            ),
            const Divider(height: 1, indent: 56),
            SwitchListTile(
              secondary: const Icon(Icons.auto_awesome_outlined),
              title: const Text('Petunjuk untuk AI'),
              subtitle: const Text('Tampilkan contoh pertanyaan di asisten'),
              value: widget.showAiPromptHint,
              onChanged: widget.onShowAiPromptHintChanged,
            ),
          ],
        ),
        _SettingsSection(
          title: 'Koneksi',
          children: [
            ListTile(
              leading: const Icon(Icons.dns_outlined),
              title: const Text('Server AI'),
              subtitle: Text(backendChatEndpoint),
            ),
            if (_backendStatus != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _backendIsAvailable
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: _backendIsAvailable
                          ? Colors.green
                          : theme.colorScheme.error,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_backendStatus!)),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: OutlinedButton.icon(
                onPressed: _isCheckingBackend ? null : _checkBackend,
                icon: _isCheckingBackend
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.network_check),
                label: Text(
                  _isCheckingBackend ? 'Memeriksa...' : 'Tes koneksi backend',
                ),
              ),
            ),
          ],
        ),
        _SettingsSection(
          title: 'Tentang',
          children: [
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Tentang aplikasi'),
              subtitle: const Text('Versi 1.0.0'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _showAbout,
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title.toUpperCase(),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.7,
                  ),
            ),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            margin: EdgeInsets.zero,
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

class _AiChatSheet extends StatefulWidget {
  const _AiChatSheet({
    required this.showPromptHint,
    required this.authToken,
  });

  final bool showPromptHint;
  final String authToken;

  @override
  State<_AiChatSheet> createState() => _AiChatSheetState();
}

class _AiChatSheetState extends State<_AiChatSheet> {
  final _controller = TextEditingController();
  bool _isLoading = false;
  String? _answer;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submitPrompt() async {
    final prompt = _controller.text.trim();
    if (prompt.isEmpty || _isLoading) return;

    setState(() {
      _isLoading = true;
      _answer = null;
      _error = null;
    });

    try {
      final response = await http
          .post(
            Uri.parse(backendChatEndpoint),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${widget.authToken}',
            },
            body: jsonEncode({'prompt': prompt}),
          )
          .timeout(const Duration(seconds: 60));

      final Object? data;
      try {
        data = jsonDecode(response.body);
      } on FormatException {
        throw const FormatException(
          'Backend memberi respons yang bukan JSON. Pastikan server backend berjalan.',
        );
      }

      if (data is! Map<String, dynamic>) {
        throw const FormatException('Respons backend tidak valid.');
      }

      if (response.statusCode != 200) {
        throw Exception(data['error'] ?? 'Backend mengembalikan error.');
      }

      final answer = data['answer'];
      if (answer is! String || answer.trim().isEmpty) {
        throw const FormatException('Backend tidak mengirim jawaban AI.');
      }

      if (!mounted) return;
      setState(() => _answer = answer);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _errorMessage(Object error) {
    final details = error.toString();
    if (details.contains('SocketException') ||
        details.contains('ClientException') ||
        details.contains('TimeoutException')) {
      return 'Tidak bisa terhubung ke backend di $backendChatEndpoint.\n\n'
          'Pastikan server berjalan. Jika memakai HP fisik, jalankan ulang '
          'Flutter dengan IP Wi-Fi komputer, bukan 10.0.2.2. '
          'HP dan komputer harus berada di Wi-Fi yang sama.';
    }

    return 'Permintaan AI gagal: $details';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 20,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome, color: Colors.blueAccent),
                      SizedBox(width: 8),
                      Text(
                        'Asisten AI',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'Halo! Ada yang bisa saya bantu di aplikasi ini?',
                style: TextStyle(color: Colors.grey),
              ),
              if (widget.showPromptHint) ...[
                const SizedBox(height: 4),
                const Text(
                  'Contoh: “Jelaskan topik ini dengan sederhana.”',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                'Backend: $backendChatEndpoint',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                enabled: !_isLoading,
                maxLines: 4,
                minLines: 1,
                decoration: InputDecoration(
                  hintText: 'Tanyakan sesuatu atau cari barang...',
                  prefixIcon: const Icon(Icons.chat_bubble_outline),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: Colors.grey[100],
                ),
                onSubmitted: (_) => _submitPrompt(),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _submitPrompt,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                  label: Text(_isLoading ? 'Mengirim...' : 'Kirim'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              if (_answer != null) ...[
                const SizedBox(height: 16),
                const Text(
                  'Jawaban AI',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                SelectableText(_answer!),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class CostumeSearchDelegate extends SearchDelegate<String> {
  final List<String> _dummyData = [
    'item 1',
    'item 2',
    'item 3',
    'item 4',
    'item 5',
    'item 6',
  ];

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.clear),
        onPressed: () {
          query = '';
        },
      ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () {
        close(context, '');
      },
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    final results = _dummyData
        .where((item) => item.toLowerCase().contains(query.toLowerCase()))
        .toList();

    return ListView.builder(
      itemCount: results.length,
      itemBuilder: (context, index) {
        final result = results[index];
        return ListTile(
          title: Text(result),
          onTap: () {
            close(context, result);
          },
        );
      },
    );
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    final suggestions = _dummyData
        .where((item) => item.toLowerCase().contains(query.toLowerCase()))
        .toList();

    return ListView.builder(
      itemCount: suggestions.length,
      itemBuilder: (context, index) {
        final suggestion = suggestions[index];
        return ListTile(
          title: Text(suggestion),
          onTap: () {
            query = suggestion;
            showResults(context);
          },
        );
      },
    );
  }
}
