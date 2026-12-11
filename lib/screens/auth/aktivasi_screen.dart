import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/api_service.dart';
import '../../widgets/custom_popups.dart';

/// Tampilkan judul & teks bantuan field email.
/// Set `false` lewat `--dart-define=SHOW_MAIL_HINT=false` saat presentasi.
const bool kShowMailHint = bool.fromEnvironment(
  'SHOW_MAIL_HINT',
  defaultValue: true,
);

class AktivasiScreen extends StatefulWidget {
  const AktivasiScreen({super.key});

  @override
  State<AktivasiScreen> createState() => _AktivasiScreenState();
}

class _AktivasiScreenState extends State<AktivasiScreen> {
  /// 0 = verifikasi NIM, 1 = konfirmasi & buat password, 2 = menunggu verifikasi email
  int _step = 0;

  final _nimController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  /// Email tujuan tautan verifikasi setelah aktivasi berhasil.
  String _pendingEmail = '';
  String _emailVerification = '';

  final _nimFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  /// Nama ter-mask dari server, dipakai sebagai petunjuk konfirmasi di langkah 2.
  String _maskedName = '';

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

  Future<void> _handleCheckNim() async {
    final nim = _nimController.text.trim();
    if (nim.isEmpty) {
      CustomPopups.showError(context, 'NIM wajib diisi.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final res = await ApiService.checkNim(nim);
      if (!mounted) return;

      if (res['success'] == true) {
        final data = res['data'] as Map<String, dynamic>? ?? {};
        setState(() {
          _maskedName = (data['maskedName'] ?? '').toString();
          _step = 1;
        });
      } else {
        CustomPopups.showError(
          context,
          res['message'] ?? 'NIM tidak dapat diverifikasi.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      CustomPopups.showError(context, 'Terjadi kesalahan: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleAktivasi() async {
    final nim = _nimController.text.trim();
    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      CustomPopups.showError(
        context,
        'Nama Lengkap, Email, dan Password wajib diisi.',
      );
      return;
    }

    if (!email.contains('@')) {
      CustomPopups.showError(context, 'Format email tidak valid.');
      return;
    }

    if (password.length < 6) {
      CustomPopups.showError(context, 'Password minimal harus 6 karakter.');
      return;
    }

    if (password != confirmPassword) {
      CustomPopups.showError(context, 'Konfirmasi password tidak sesuai.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final res = await ApiService.activateMahasiswa(
        nim: nim,
        name: name,
        email: email,
        password: password,
      );

      if (!mounted) return;

      if (res['success'] == true) {
        // Jangan arahkan ke login: akun belum bisa dipakai sebelum email
        // diverifikasi lewat tautan yang baru dikirim.
        final data = res['data'] as Map<String, dynamic>? ?? {};
        final mhs = data['mahasiswa'] as Map<String, dynamic>? ?? {};
        setState(() {
          _pendingEmail = (mhs['email'] ?? email).toString();
          _emailVerification = (data['emailVerification'] ?? '').toString();
          _step = 2;
        });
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
                const Icon(
                  Icons.mark_email_unread_outlined,
                  color: Color(0xFF1D6AE5),
                  size: 24,
                ),
                const SizedBox(width: 8),
                Text(
                  'Cek Email Anda',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            content: Text(
              (res['message'] ??
                      'Aktivasi berhasil. Buka tautan verifikasi yang kami kirim ke email Anda, lalu login.')
                  .toString(),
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
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(
                  'Mengerti',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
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

  Future<void> _handleResendVerification() async {
    if (_pendingEmail.isEmpty) {
      CustomPopups.showError(context, 'Email akun tidak ditemukan. Silakan coba aktivasi lagi.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final result = await ApiService.resendVerification(
        nim: _nimController.text.trim(),
        password: _passwordController.text.trim(),
      );
      if (!mounted) return;

      if (result['success'] == true) {
        final data = result['data'] as Map<String, dynamic>? ?? {};
        setState(() {
          _emailVerification = (data['emailVerification'] ?? _emailVerification).toString();
        });
        CustomPopups.showSuccess(
          context,
          result['message'] ?? 'Tautan verifikasi berhasil dikirim ulang.',
        );
      } else {
        CustomPopups.showError(
          context,
          result['message'] ?? 'Tautan verifikasi gagal dikirim.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      CustomPopups.showError(context, 'Terjadi kesalahan: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _backToStepOne() {
    setState(() => _step = 0);
  }

  @override
  Widget build(BuildContext context) {
    const bgTop = Color(0xFF5BB8C4);
    const bgBottom = Color(0xFF0B2545);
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new,
                        color: Colors.white,
                        size: 20,
                      ),
                      onPressed: () {
                        if (_step == 1) {
                          _backToStepOne();
                        } else {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                    Expanded(
                      child: Text(
                        'Aktivasi Akun Mahasiswa',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(
                                22,
                                20,
                                22,
                                24,
                              ),
                              decoration: BoxDecoration(
                                color: glassWhite,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: glassBorder,
                                  width: 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _StepIndicator(step: _step),
                                  const SizedBox(height: 18),
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 220),
                                    child: _step == 0
                                        ? _buildStepOne()
                                        : _step == 1
                                        ? _buildStepTwo()
                                        : _buildStepThree(),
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

  // ── Langkah 1: verifikasi NIM ────────────────────────────────────────────
  Widget _buildStepOne() {
    const accent = Color(0xFF1D6AE5);

    return Column(
      key: const ValueKey('step-nim'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InfoNotice(
          text: 'Masukkan NIM Anda. Sistem akan mencocokkan NIM dengan data akademik kampus sebelum Anda membuat email dan password.',
        ),
        const SizedBox(height: 18),

        _FieldLabel(text: 'Nomor Induk Mahasiswa (NIM)'),
        const SizedBox(height: 5),
        _GlassInput(
          controller: _nimController,
          focusNode: _nimFocus,
          hintText: 'Contoh: 25314070*******',
          keyboardType: TextInputType.text,
          onSubmitted: (_) => _handleCheckNim(),
        ),
        const SizedBox(height: 24),

        SizedBox(
          height: 50,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _handleCheckNim,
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
                    'Lanjutkan',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  // ── Langkah 2: konfirmasi nama, email, password ──────────────────────────
  Widget _buildStepTwo() {
    const accent = Color(0xFF1D6AE5);

    return Column(
      key: const ValueKey('step-data'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_maskedName.isNotEmpty)
          _InfoNotice(
            text:
                'NIM ditemukan. Nama terdaftar: $_maskedName. Ketik nama lengkap Anda untuk konfirmasi.',
          ),
        if (_maskedName.isNotEmpty) const SizedBox(height: 18),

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

        // email
        if (kShowMailHint) ...[
          _FieldLabel(text: 'Email'),
          const SizedBox(height: 5),
        ],
        _GlassInput(
          controller: _emailController,
          focusNode: _emailFocus,
          hintText: 'contoh: budi.santoso@gmail.com',
          keyboardType: TextInputType.emailAddress,
          onSubmitted: (_) =>
              FocusScope.of(context).requestFocus(_passwordFocus),
        ),
        if (kShowMailHint) ...[
          const SizedBox(height: 5),
          Text(
            'Gunakan email kampus',
            style: GoogleFonts.inter(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.6),
              height: 1.3,
            ),
          ),
        ],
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
              _obscurePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              color: Colors.white.withValues(alpha: 0.6),
              size: 20,
            ),
            onPressed: () =>
                setState(() => _obscurePassword = !_obscurePassword),
          ),
          onSubmitted: (_) =>
              FocusScope.of(context).requestFocus(_confirmPasswordFocus),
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
              _obscureConfirmPassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              color: Colors.white.withValues(alpha: 0.6),
              size: 20,
            ),
            onPressed: () => setState(
              () => _obscureConfirmPassword = !_obscureConfirmPassword,
            ),
          ),
          onSubmitted: (_) => _handleAktivasi(),
        ),
        const SizedBox(height: 24),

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
    );
  }

  // ── Langkah 3: menunggu verifikasi email ──────────────────────────────────
  Widget _buildStepThree() {
    const accent = Color(0xFF1D6AE5);
    final isDevMode = _emailVerification == 'dev-mode';

    return Column(
      key: const ValueKey('step-verify'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InfoNotice(
          text:
              'Akun Anda sudah dibuat, tetapi belum bisa dipakai login. '
              'Klik tautan verifikasi yang kami kirim ke email terdaftar, '
              'baru setelah itu Anda dapat masuk.',
        ),
        const SizedBox(height: 18),

        _FieldLabel(text: 'Email tujuan'),
        const SizedBox(height: 5),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: Text(
            _pendingEmail.isEmpty ? '-' : _pendingEmail,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Tautan berlaku 24 jam. Periksa juga folder spam.',
          style: GoogleFonts.inter(
            fontSize: 11,
            color: Colors.white.withValues(alpha: 0.6),
            height: 1.3,
          ),
        ),

        if (isDevMode) ...[
          const SizedBox(height: 14),
          _InfoNotice(
            text:
                'SMTP di server belum dikonfigurasi, jadi email verifikasi '
                'tidak terkirim. Hubungi admin agar pengiriman email aktif.',
          ),
        ],

        const SizedBox(height: 24),

        SizedBox(
          height: 50,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _handleResendVerification,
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
                    'Kirim Ulang Tautan Verifikasi',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Sudah verifikasi? Ke Halaman Login',
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ),
      ],
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _dot(active: true, done: step > 0, label: '1'),
        _line(step > 0),
        _dot(active: step >= 1, done: step > 1, label: '2'),
        _line(step > 1),
        _dot(active: step >= 2, done: false, label: '3'),
      ],
    );
  }

  Widget _line(bool filled) {
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        color: filled
            ? const Color(0xFF1D6AE5)
            : Colors.white.withValues(alpha: 0.2),
      ),
    );
  }

  Widget _dot({
    required bool active,
    required bool done,
    required String label,
  }) {
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active
            ? const Color(0xFF1D6AE5)
            : Colors.white.withValues(alpha: 0.15),
        border: Border.all(
          color: active
              ? const Color(0xFF1D6AE5)
              : Colors.white.withValues(alpha: 0.3),
        ),
      ),
      child: done
          ? const Icon(Icons.check, size: 14, color: Colors.white)
          : Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: active ? 1 : 0.6),
              ),
            ),
    );
  }
}

class _InfoNotice extends StatelessWidget {
  const _InfoNotice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Color(0xFF93C5FD), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.9),
                height: 1.3,
              ),
            ),
          ),
        ],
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
