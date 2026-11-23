import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/api_service.dart';
import '../../widgets/custom_popups.dart';

class AktivasiScreen extends StatefulWidget {
  const AktivasiScreen({super.key});

  @override
  State<AktivasiScreen> createState() => _AktivasiScreenState();
}

class _AktivasiScreenState extends State<AktivasiScreen> {
  final _nimController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _nimFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nimFocus.addListener(() => setState(() {}));
    _nameFocus.addListener(() => setState(() {}));
    _emailFocus.addListener(() => setState(() {}));
    _passwordFocus.addListener(() => setState(() {}));
    _confirmPasswordFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nimController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();

    _nimFocus.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  Future<void> _handleAktivasi() async {
    final nim = _nimController.text.trim();
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    if (nim.isEmpty || name.isEmpty || password.isEmpty) {
      CustomPopups.showError(
        context,
        'NIM, Nama Lengkap, dan Password Baru wajib diisi.',
      );
      return;
    }

    if (password.length < 6) {
      CustomPopups.showError(
        context,
        'Password minimal harus 6 karakter.',
      );
      return;
    }

    if (password != confirmPassword) {
      CustomPopups.showError(
        context,
        'Konfirmasi password tidak sesuai.',
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final res = await ApiService.activateMahasiswa(
        nim: nim,
        name: name,
        email: email.isNotEmpty ? email : null,
        password: password,
      );

      if (!mounted) return;

      if (res['success'] == true) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF0F263B),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                const Icon(Icons.check_circle, color: Color(0xFF059669), size: 24),
                const SizedBox(width: 8),
                Text(
                  'Aktivasi Berhasil!',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            content: Text(
              'Akun mahasiswa Anda berhasil diaktivasi. Silakan login menggunakan NIM dan password baru Anda.',
              style: GoogleFonts.inter(color: Colors.white70, fontSize: 13),
            ),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1D6AE5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).pop(); // Kembali ke halaman Login
                },
                child: Text(
                  'Ke Halaman Login',
                  style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        );
      } else {
        CustomPopups.showError(
          context,
          res['message'] ?? 'Aktivasi akun gagal.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      CustomPopups.showError(context, 'Terjadi kesalahan: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const bgTop = Color(0xFF5BB8C4);
    const bgBottom = Color(0xFF0B2545);
    const accent = Color(0xFF1D6AE5);
    const glassWhite = Color(0x26FFFFFF);
    const glassBorder = Color(0x33FFFFFF);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [bgTop, bgBottom],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top Bar with Back Button
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Text(
                      'Aktivasi Akun Mahasiswa',
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
                              decoration: BoxDecoration(
                                color: glassWhite,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: glassBorder, width: 1),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Info notice
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.2),
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.info_outline, color: Color(0xFF93C5FD), size: 18),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'NIM dan Nama Lengkap akan diverifikasi dengan data resmi akademik kampus.',
                                            style: GoogleFonts.inter(
                                              fontSize: 11.5,
                                              color: Colors.white.withValues(alpha: 0.9),
                                              height: 1.3,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),

                                  // NIM
                                  _FieldLabel(text: 'Nomor Induk Mahasiswa (NIM)'),
                                  const SizedBox(height: 5),
                                  _GlassInput(
                                    controller: _nimController,
                                    focusNode: _nimFocus,
                                    hintText: 'Contoh: 253140701111002',
                                    keyboardType: TextInputType.text,
                                    onSubmitted: (_) => FocusScope.of(context).requestFocus(_nameFocus),
                                  ),
                                  const SizedBox(height: 14),

                                  // Nama Lengkap
                                  _FieldLabel(text: 'Nama Lengkap (Sesuai SIAKAD)'),
                                  const SizedBox(height: 5),
                                  _GlassInput(
                                    controller: _nameController,
                                    focusNode: _nameFocus,
                                    hintText: 'Nama lengkap resmi Anda',
                                    textCapitalization: TextCapitalization.words,
                                    onSubmitted: (_) => FocusScope.of(context).requestFocus(_emailFocus),
                                  ),
                                  const SizedBox(height: 14),

                                  // Email (Opsional)
                                  _FieldLabel(text: 'Email Mahasiswa (Opsional)'),
                                  const SizedBox(height: 5),
                                  _GlassInput(
                                    controller: _emailController,
                                    focusNode: _emailFocus,
                                    hintText: 'nama@mhs.satpamo.ac.id',
                                    keyboardType: TextInputType.emailAddress,
                                    onSubmitted: (_) => FocusScope.of(context).requestFocus(_passwordFocus),
                                  ),
                                  const SizedBox(height: 14),

                                  // Password Baru
                                  _FieldLabel(text: 'Password Baru (Min. 6 Karakter)'),
                                  const SizedBox(height: 5),
                                  _GlassInput(
                                    controller: _passwordController,
                                    focusNode: _passwordFocus,
                                    hintText: '••••••••',
                                    obscureText: _obscurePassword,
                                    suffix: IconButton(
                                      icon: Icon(
                                        _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                        color: Colors.white.withValues(alpha: 0.6),
                                        size: 20,
                                      ),
                                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                    ),
                                    onSubmitted: (_) => FocusScope.of(context).requestFocus(_confirmPasswordFocus),
                                  ),
                                  const SizedBox(height: 14),

                                  // Konfirmasi Password
                                  _FieldLabel(text: 'Konfirmasi Password'),
                                  const SizedBox(height: 5),
                                  _GlassInput(
                                    controller: _confirmPasswordController,
                                    focusNode: _confirmPasswordFocus,
                                    hintText: '••••••••',
                                    obscureText: _obscureConfirmPassword,
                                    suffix: IconButton(
                                      icon: Icon(
                                        _obscureConfirmPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                        color: Colors.white.withValues(alpha: 0.6),
                                        size: 20,
                                      ),
                                      onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                                    ),
                                    onSubmitted: (_) => _handleAktivasi(),
                                  ),
                                  const SizedBox(height: 24),

                                  // Tombol Aktivasi
                                  SizedBox(
                                    height: 50,
                                    child: ElevatedButton(
                                      onPressed: _isLoading ? null : _handleAktivasi,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: accent,
                                        foregroundColor: Colors.white,
                                        disabledBackgroundColor: accent.withValues(alpha: 0.55),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        elevation: 0,
                                      ),
                                      child: _isLoading
                                          ? const SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: CircularProgressIndicator(
                                                color: Colors.white,
                                                strokeWidth: 2.5,
                                              ),
                                            )
                                          : Text(
                                              'Aktivasi Akun Mahasiswa',
                                              style: GoogleFonts.inter(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: 0.2,
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: Colors.white.withValues(alpha: 0.85),
      ),
    );
  }
}

class _GlassInput extends StatelessWidget {
  const _GlassInput({
    required this.controller,
    required this.focusNode,
    required this.hintText,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.onSubmitted,
    this.suffix,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final bool obscureText;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final isFocused = focusNode.hasFocus;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: isFocused
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isFocused
              ? Colors.white.withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        obscureText: obscureText,
        autocorrect: false,
        style: GoogleFonts.inter(fontSize: 13.5, color: Colors.white),
        onSubmitted: onSubmitted,
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: GoogleFonts.inter(
            fontSize: 13.5,
            color: Colors.white.withValues(alpha: 0.38),
          ),
          suffixIcon: suffix,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
        ),
      ),
    );
  }
}
