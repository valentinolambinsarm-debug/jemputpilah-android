import 'package:material_ui/material_ui.dart';

import '../services/auth_api.dart';

class RoleDashboard extends StatefulWidget {
  const RoleDashboard({
    super.key,
    required this.session,
    required this.onLogout,
  });

  final AuthSession session;
  final VoidCallback onLogout;

  @override
  State<RoleDashboard> createState() => _RoleDashboardState();
}

class _RoleDashboardState extends State<RoleDashboard> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _items = [];

  String get _role => widget.session.user.role;
  String get _token => widget.session.token;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_role == 'seller') {
        final result = await AuthApi.get('seller/products', token: _token);
        _items = _asMaps(result['products']);
      } else if (_role == 'partner') {
        final result = await AuthApi.get('partner/pickups', token: _token);
        _items = _asMaps(result['pickups']);
      } else {
        final results = await Future.wait([
          AuthApi.get('admin/summary', token: _token),
          AuthApi.get('admin/users?status=pending', token: _token),
          AuthApi.get('admin/pickups', token: _token),
        ]);
        _summary = results.first;
        _items = _asMaps(results[1]['users']);
        _summary['recentPickups'] = _asMaps(results[2]['pickups']);
      }
    } catch (error) {
      _error = error.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _asMaps(Object? value) {
    if (value is! List) return [];
    return value.whereType<Map<String, dynamic>>().toList();
  }

  Future<void> _runAction(
    Future<void> Function() action, {
    String? successMessage,
  }) async {
    try {
      await action();
      if (!mounted) return;
      if (successMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(successMessage)),
        );
      }
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _addProduct() async {
    final product = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => const _ProductDialog(),
    );
    if (product == null) return;
    await _runAction(
      () async {
        await AuthApi.post('seller/products', token: _token, body: product);
      },
      successMessage: 'Produk berhasil ditambahkan.',
    );
  }

  Future<void> _editProduct(Map<String, dynamic> current) async {
    final product = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _ProductDialog(product: current),
    );
    if (product == null) return;
    await _runAction(
      () async {
        await AuthApi.patch(
          'seller/products/${current['id']}',
          body: product,
          token: _token,
        );
      },
      successMessage: 'Produk berhasil diperbarui.',
    );
  }

  Future<void> _completePickup(Map<String, dynamic> pickup) async {
    final controller = TextEditingController(
      text: '${pickup['estimated_weight']}',
    );
    final weight = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Konfirmasi berat aktual'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Berat aktual (kg)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final parsed =
                  double.tryParse(controller.text.trim().replaceAll(',', '.'));
              if (parsed != null && parsed > 0) Navigator.pop(context, parsed);
            },
            child: const Text('Selesaikan'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (weight == null) return;
    await _runAction(
      () async {
        await AuthApi.post(
          'partner/pickups/${pickup['id']}/complete',
          token: _token,
          body: {'verifiedWeight': weight},
        );
      },
      successMessage: 'Penjemputan selesai dan poin pelanggan telah diberikan.',
    );
  }

  Future<void> _updateApproval(Map<String, dynamic> user, String status) async {
    await _runAction(
      () async {
        await AuthApi.patch(
          'admin/users/${user['id']}/status',
          token: _token,
          body: {'status': status},
        );
      },
      successMessage: status == 'active'
          ? 'Akun berhasil disetujui.'
          : 'Pengajuan ditolak.',
    );
  }

  String get _title => switch (_role) {
        'seller' => 'Kelola Produk',
        'partner' => 'Jadwal Penjemputan',
        _ => 'Dashboard Admin',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Keluar',
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      floatingActionButton: _role == 'seller'
          ? FloatingActionButton.extended(
              onPressed: _addProduct,
              icon: const Icon(Icons.add),
              label: const Text('Tambah produk'),
            )
          : null,
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
              ? _ErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      _WelcomeCard(
                        name: widget.session.user.name,
                        role: _role,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      if (_role == 'seller') _buildSellerContent(),
                      if (_role == 'partner') _buildPartnerContent(),
                      if (_role == 'admin') _buildAdminContent(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildSellerContent() {
    if (_items.isEmpty) {
      return const _EmptyCard(
        icon: Icons.inventory_2_outlined,
        title: 'Belum ada produk',
        message: 'Tambahkan produk daur ulang agar tampil di marketplace.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Produk saya', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final product in _items)
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.recycling)),
              title: Text('${product['name']}'),
              subtitle: Text(
                'Rp ${product['price']} • Stok ${product['stock']} • '
                '${product['description']}\n'
                '${product['status'] == 'active' ? 'Tayang' : 'Disembunyikan'}',
              ),
              isThreeLine: true,
              trailing: PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'edit') {
                    _editProduct(product);
                  } else if (action == 'visibility') {
                    _runAction(
                      () async {
                        await AuthApi.patch(
                          'seller/products/${product['id']}',
                          token: _token,
                          body: {
                            'status': product['status'] == 'active'
                                ? 'inactive'
                                : 'active',
                          },
                        );
                      },
                      successMessage: 'Status produk diperbarui.',
                    );
                  } else if (action == 'delete') {
                    _runAction(
                      () => AuthApi.delete(
                        'seller/products/${product['id']}',
                        token: _token,
                      ),
                      successMessage: 'Produk berhasil dihapus.',
                    );
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(
                    value: 'visibility',
                    child: Text('Tampilkan/sembunyikan'),
                  ),
                  PopupMenuItem(value: 'delete', child: Text('Hapus')),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPartnerContent() {
    if (_items.isEmpty) {
      return const _EmptyCard(
        icon: Icons.event_available_outlined,
        title: 'Belum ada jadwal',
        message: 'Jadwal baru dari pelanggan akan tampil di sini.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Jadwal tersedia dan tugas saya',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final pickup in _items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${pickup['waste_type']} • ${pickup['estimated_weight']} kg',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text('Pelanggan: ${pickup['customer_name'] ?? '-'}'),
                  Text('Alamat: ${pickup['address']}'),
                  Text('Jadwal: ${pickup['scheduled_at']}'),
                  Text('Status: ${pickup['status']}'),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: pickup['status'] == 'open'
                        ? FilledButton.icon(
                            onPressed: () => _runAction(
                              () async {
                                await AuthApi.post(
                                  'partner/pickups/${pickup['id']}/accept',
                                  token: _token,
                                );
                              },
                              successMessage: 'Jadwal berhasil diambil.',
                            ),
                            icon: const Icon(Icons.check),
                            label: const Text('Ambil jadwal'),
                          )
                        : FilledButton.icon(
                            onPressed: () => _completePickup(pickup),
                            icon: const Icon(Icons.task_alt),
                            label: const Text('Selesaikan'),
                          ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAdminContent() {
    final pickups = _asMaps(_summary['recentPickups']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Ringkasan', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _SummaryTile(label: 'Pengguna', value: _summary['users']),
            _SummaryTile(
              label: 'Menunggu persetujuan',
              value: _summary['pendingApprovals'],
            ),
            _SummaryTile(
                label: 'Mitra aktif', value: _summary['activePartners']),
            _SummaryTile(
                label: 'Penjual aktif', value: _summary['activeSellers']),
            _SummaryTile(
                label: 'Jemputan terbuka', value: _summary['openPickups']),
            _SummaryTile(
                label: 'Produk aktif', value: _summary['activeProducts']),
          ],
        ),
        const SizedBox(height: 24),
        Text('Persetujuan akun', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (_items.isEmpty)
          const _EmptyCard(
            icon: Icons.verified_user_outlined,
            title: 'Tidak ada pengajuan',
            message: 'Pengajuan akun penjual dan mitra akan tampil di sini.',
          ),
        for (final user in _items)
          Card(
            child: ListTile(
              title: Text('${user['name']}'),
              subtitle: Text('${user['email']} • ${user['role']}'),
              isThreeLine: true,
              trailing: PopupMenuButton<String>(
                tooltip: 'Tinjau pengajuan',
                onSelected: (status) => _updateApproval(user, status),
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'active', child: Text('Setujui')),
                  PopupMenuItem(value: 'rejected', child: Text('Tolak')),
                ],
              ),
            ),
          ),
        const SizedBox(height: 24),
        Text('Penjemputan terbaru',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (pickups.isEmpty)
          const _EmptyCard(
            icon: Icons.local_shipping_outlined,
            title: 'Belum ada penjemputan',
            message: 'Data penjemputan pelanggan akan tampil di sini.',
          ),
        for (final pickup in pickups.take(10))
          Card(
            child: ListTile(
              leading: const Icon(Icons.local_shipping_outlined),
              title: Text(
                '${pickup['customer_name']} • ${pickup['waste_type']}',
              ),
              subtitle: Text(
                '${pickup['address']}\nStatus: ${pickup['status']} • '
                'Mitra: ${pickup['partner_name'] ?? 'belum diambil'}',
              ),
              isThreeLine: true,
            ),
          ),
      ],
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.name, required this.role});

  final String name;
  final String role;

  @override
  Widget build(BuildContext context) {
    final roleName = switch (role) {
      'seller' => 'Penjual produk daur ulang',
      'partner' => 'Mitra penjemput',
      _ => 'Administrator',
    };
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            const CircleAvatar(child: Icon(Icons.eco_outlined)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Halo, $name',
                      style: Theme.of(context).textTheme.titleMedium),
                  Text(roleName),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, required this.value});

  final String label;
  final Object? value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 158,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value?.toString() ?? '0',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(icon, size: 38),
              const SizedBox(height: 8),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(message, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 44),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      );
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({this.product});

  final Map<String, dynamic>? product;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _price;
  late final TextEditingController _stock;
  String? _error;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _name = TextEditingController(text: '${product?['name'] ?? ''}');
    _description =
        TextEditingController(text: '${product?['description'] ?? ''}');
    _price = TextEditingController(text: '${product?['price'] ?? ''}');
    _stock = TextEditingController(text: '${product?['stock'] ?? ''}');
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _price.dispose();
    _stock.dispose();
    super.dispose();
  }

  void _save() {
    final price = int.tryParse(_price.text.trim());
    final stock = int.tryParse(_stock.text.trim());
    if (_name.text.trim().length < 2 ||
        _description.text.trim().length < 5 ||
        price == null ||
        price <= 0 ||
        stock == null ||
        stock < 0) {
      setState(() => _error = 'Lengkapi data dengan nilai yang valid.');
      return;
    }
    Navigator.pop(context, {
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      'price': price,
      'stock': stock,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.product == null ? 'Tambah produk' : 'Edit produk'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nama produk'),
              ),
              TextField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Deskripsi'),
              ),
              TextField(
                controller: _price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Harga (Rp)'),
              ),
              TextField(
                controller: _stock,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Stok'),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(onPressed: _save, child: const Text('Simpan')),
        ],
      );
}
