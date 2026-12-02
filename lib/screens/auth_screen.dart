import 'package:material_ui/material_ui.dart';

import '../services/auth_api.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.onAuthenticated});

  final ValueChanged<AuthSession> onAuthenticated;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isRegistering = false;
  bool _isSubmitting = false;
  bool _hidePassword = true;
  String _role = 'customer';
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _message = null;
    });
    try {
      if (_isRegistering) {
        final result = await AuthApi.register(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          role: _role,
        );
        final userData = result['user'];
        if (userData is! Map<String, dynamic>) {
          throw const AuthApiException(
              'Data pendaftaran dari server tidak valid.');
        }
        final user = AuthUser.fromJson(userData);
        final token = result['token'];
        if (token is String && token.isNotEmpty) {
          widget.onAuthenticated(AuthSession(user: user, token: token));
          return;
        }
        setState(() {
          _isRegistering = false;
          _message =
              'Pendaftaran berhasil. Akun ${_roleLabel(user.role)} menunggu persetujuan admin.';
          _messageIsError = false;
        });
      } else {
        final session = await AuthApi.login(
          _emailController.text.trim(),
          _passwordController.text,
        );
        widget.onAuthenticated(session);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error is AuthApiException
            ? error.message
            : 'Tidak dapat terhubung ke backend: $error';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  String _roleLabel(String role) => switch (role) {
        'seller' => 'penjual',
        'partner' => 'mitra penjemput',
        _ => 'pelanggan',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Icon(
                        Icons.recycling_rounded,
                        size: 42,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'JemputPilah',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF173B2A),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isRegistering
                          ? 'Buat akun untuk mulai mengelola sampah bersama.'
                          : 'Masuk dan mulai langkah kecil untuk lingkungan.',
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 28),
                    if (_isRegistering) ...[
                      TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nama lengkap',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) => (value?.trim().length ?? 0) < 2
                            ? 'Masukkan nama minimal 2 karakter.'
                            : null,
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final email = value?.trim() ?? '';
                        return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                .hasMatch(email)
                            ? null
                            : 'Masukkan email yang valid.';
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _hidePassword,
                      autofillHints: _isRegistering
                          ? const [AutofillHints.newPassword]
                          : const [AutofillHints.password],
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        helperText:
                            _isRegistering ? 'Minimal 8 karakter.' : null,
                        suffixIcon: IconButton(
                          tooltip: _hidePassword
                              ? 'Tampilkan password'
                              : 'Sembunyikan password',
                          onPressed: () =>
                              setState(() => _hidePassword = !_hidePassword),
                          icon: Icon(_hidePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                        ),
                      ),
                      validator: (value) {
                        final password = value ?? '';
                        if (_isRegistering && password.length < 8) {
                          return 'Password minimal 8 karakter.';
                        }
                        if (password.isEmpty) return 'Password wajib diisi.';
                        return null;
                      },
                    ),
                    if (_isRegistering) ...[
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        initialValue: _role,
                        decoration: const InputDecoration(
                          labelText: 'Jenis akun',
                          prefixIcon: Icon(Icons.badge_outlined),
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'customer',
                            child: Text('Pelanggan'),
                          ),
                          DropdownMenuItem(
                            value: 'seller',
                            child: Text('Penjual produk daur ulang'),
                          ),
                          DropdownMenuItem(
                            value: 'partner',
                            child: Text('Mitra penjemput'),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _role = value ?? 'customer'),
                      ),
                      if (_role != 'customer') ...[
                        const SizedBox(height: 10),
                        Text(
                          'Akun penjual dan mitra dapat digunakan setelah disetujui admin.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                    if (_message != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _messageIsError
                              ? theme.colorScheme.errorContainer
                              : theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(_message!),
                      ),
                    ],
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _isSubmitting ? null : _submit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(_isRegistering ? 'Buat akun' : 'Masuk'),
                      ),
                    ),
                    TextButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => setState(() {
                                _isRegistering = !_isRegistering;
                                _message = null;
                              }),
                      child: Text(
                        _isRegistering
                            ? 'Sudah punya akun? Masuk'
                            : 'Belum punya akun? Daftar',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Akses admin dibuat melalui konfigurasi backend, bukan pendaftaran publik.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
