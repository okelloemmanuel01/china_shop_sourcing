import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../../theme/pikup_colors.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../utils/password_strength.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _referralCtrl = TextEditingController();
  bool _loading = false;
  bool _obscurePass = true;
  bool _obscureConfirm = true;
  String _passwordText = '';

  late final AnimationController _entranceCtrl;
  late final Animation<double> _headerFade;
  late final Animation<double> _headerScale;
  late final Animation<Offset> _formSlide;
  late final Animation<double> _formFade;

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

    _headerFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _entranceCtrl, curve: const Interval(0.0, 0.5, curve: Curves.easeOut)),
    );
    _headerScale = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(parent: _entranceCtrl, curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack)),
    );
    _formSlide = Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero).animate(
      CurvedAnimation(parent: _entranceCtrl, curve: const Interval(0.2, 0.85, curve: Curves.easeOutCubic)),
    );
    _formFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _entranceCtrl, curve: const Interval(0.2, 0.75, curve: Curves.easeOut)),
    );

    _entranceCtrl.forward();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _referralCtrl.dispose();
    _entranceCtrl.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final result = await context.read<AuthProvider>().register(
          _nameCtrl.text.trim(),
          _emailCtrl.text.trim(),
          _passCtrl.text,
          _phoneCtrl.text.trim(),
          role: 'user',
          referralCode: _referralCtrl.text.trim().isEmpty
              ? null
              : _referralCtrl.text.trim(),
        );
    if (!mounted) return;
    setState(() => _loading = false);
    if (result.success) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Row(children: [
          Icon(Icons.check_circle_outline_rounded, color: Colors.white, size: 18),
          SizedBox(width: 8),
          Text('Account created! Welcome to China Shop Sourcing.'),
        ]),
        backgroundColor: Colors.green.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(12),
      ));
      return;
    }

    // Failed register/login access → return to login with a clear reason.
    final reason = result.displayMessage;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(reason);
      return;
    }
    Navigator.of(context).pushReplacementNamed('/login', arguments: reason);
  }

  Future<void> _googleSignIn() async {
    setState(() => _loading = true);
    final error = await context.read<AuthProvider>().signInWithGoogle();
    if (!mounted) return;
    setState(() => _loading = false);
    if (error == null) return;

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(error);
      return;
    }
    Navigator.of(context).pushReplacementNamed('/login', arguments: error);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Gradient header background
          FadeTransition(
            opacity: _headerFade,
            child: Container(
              height: 210,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [c.accent, c.heroEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // ── Top bar ───────────────────────────────────────
                FadeTransition(
                  opacity: _headerFade,
                  child: ScaleTransition(
                    scale: _headerScale,
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(children: [
                        Material(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: () => Navigator.pop(context),
                            borderRadius: BorderRadius.circular(12),
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
                            ),
                          ),
                        ),
                        const Spacer(),
                        const Text(
                          'Create Account',
                          style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        const SizedBox(width: 44),
                      ]),
                    ),
                  ),
                ),

                // ── Scrollable body ───────────────────────────────
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      children: [
                        // Logo + tagline
                        FadeTransition(
                          opacity: _headerFade,
                          child: ScaleTransition(
                            scale: _headerScale,
                            child: Column(children: [
                              const SizedBox(height: 10),
                              Container(
                                width: 72, height: 72,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(36),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.2),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(36),
                                  child: Image.asset(
                                    'assets/images/logo.png',
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(36),
                                      ),
                                      child: const Icon(Icons.public, size: 36, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Join China Shop Sourcing',
                                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Global Procurement Solutions',
                                style: TextStyle(color: Colors.white.withOpacity(0.72), fontSize: 12),
                              ),
                              const SizedBox(height: 20),
                            ]),
                          ),
                        ),

                        // ── Form card ─────────────────────────────
                        SlideTransition(
                          position: _formSlide,
                          child: FadeTransition(
                            opacity: _formFade,
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 16),
                              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.08),
                                    blurRadius: 28,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Badge
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: c.accent.withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: c.accent.withOpacity(0.18)),
                                      ),
                                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                                        Icon(Icons.verified_user_rounded, size: 13, color: c.accent),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Customer Account',
                                          style: TextStyle(color: c.accent, fontSize: 12, fontWeight: FontWeight.w600),
                                        ),
                                      ]),
                                    ),
                                    const SizedBox(height: 20),

                                    _AnimatedField(
                                      controller: _nameCtrl,
                                      label: 'Full name',
                                      icon: Icons.person_outline_rounded,
                                      textInputAction: TextInputAction.next,
                                      validator: (v) => (v == null || v.trim().length < 2)
                                          ? 'Enter your full name' : null,
                                    ),
                                    const SizedBox(height: 14),
                                    _AnimatedField(
                                      controller: _emailCtrl,
                                      label: 'Email address',
                                      icon: Icons.email_outlined,
                                      keyboardType: TextInputType.emailAddress,
                                      textInputAction: TextInputAction.next,
                                      validator: (v) => (v == null || !v.contains('@'))
                                          ? 'Enter a valid email' : null,
                                    ),
                                    const SizedBox(height: 14),
                                    _AnimatedField(
                                      controller: _phoneCtrl,
                                      label: 'Phone number',
                                      icon: Icons.phone_outlined,
                                      keyboardType: TextInputType.phone,
                                      textInputAction: TextInputAction.next,
                                      validator: (v) => (v == null || v.trim().length < 10)
                                          ? 'Enter a valid phone number' : null,
                                    ),
                                    const SizedBox(height: 14),
                                    _AnimatedField(
                                      controller: _referralCtrl,
                                      label: 'Referral code (optional)',
                                      icon: Icons.card_giftcard_outlined,
                                      textInputAction: TextInputAction.next,
                                      validator: (v) {
                                        if (v == null || v.trim().isEmpty) {
                                          return null;
                                        }
                                        if (v.trim().length < 4) {
                                          return 'Enter a valid referral code';
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 14),
                                    _AnimatedField(
                                      controller: _passCtrl,
                                      label: 'Password',
                                      icon: Icons.lock_outline_rounded,
                                      obscure: _obscurePass,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (v) => setState(() => _passwordText = v),
                                      suffix: _VisibilityToggle(
                                        obscure: _obscurePass,
                                        onTap: () => setState(() => _obscurePass = !_obscurePass),
                                      ),
                                      validator: PasswordStrength.validateStrong,
                                    ),
                                    _PasswordStrengthBar(password: _passwordText),
                                    const SizedBox(height: 14),
                                    _AnimatedField(
                                      controller: _confirmCtrl,
                                      label: 'Confirm password',
                                      icon: Icons.lock_outline_rounded,
                                      obscure: _obscureConfirm,
                                      textInputAction: TextInputAction.done,
                                      onFieldSubmitted: (_) => _register(),
                                      suffix: _VisibilityToggle(
                                        obscure: _obscureConfirm,
                                        onTap: () => setState(() => _obscureConfirm = !_obscureConfirm),
                                      ),
                                      validator: (v) => v != _passCtrl.text ? 'Passwords do not match' : null,
                                    ),
                                    const SizedBox(height: 24),

                                    _AnimatedPrimaryButton(
                                      label: 'Create Account',
                                      loading: _loading,
                                      onPressed: _register,
                                    ),
                                    const SizedBox(height: 20),

                                    const _Divider(label: 'or sign up with'),
                                    const SizedBox(height: 16),

                                    _AnimatedSocialButton(
                                      onTap: _loading ? null : _googleSignIn,
                                      logo: const _GoogleLogo(),
                                      label: 'Continue with Google',
                                    ),
                                    if (!kIsWeb &&
                                        defaultTargetPlatform ==
                                            TargetPlatform.iOS) ...[
                                      const SizedBox(height: 10),
                                      _AnimatedSocialButton(
                                        onTap: _loading
                                            ? null
                                            : () async {
                                                setState(() => _loading = true);
                                                final ok = await context.read<AuthProvider>().signInWithApple();
                                                if (!mounted) return;
                                                setState(() => _loading = false);
                                                if (ok) return;
                                                const msg = 'Apple sign-in failed or was cancelled.';
                                                if (Navigator.of(context).canPop()) {
                                                  Navigator.of(context).pop(msg);
                                                  return;
                                                }
                                                Navigator.of(context).pushReplacementNamed('/login', arguments: msg);
                                              },
                                        logo: const Icon(Icons.apple, size: 22, color: Colors.black87),
                                        label: 'Continue with Apple',
                                      ),
                                    ],
                                    const SizedBox(height: 22),

                                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                      Text(
                                        'Already have an account?  ',
                                        style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                                      ),
                                      GestureDetector(
                                        onTap: () => Navigator.pop(context),
                                        child: Text(
                                          'Sign In',
                                          style: TextStyle(
                                            color: c.accent,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                    ]),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Password Strength Bar ─────────────────────────────────────────────────────

class _PasswordStrengthBar extends StatelessWidget {
  final String password;
  const _PasswordStrengthBar({required this.password});

  double get _strength => PasswordStrength.score(password);

  Color get _color {
    final s = _strength;
    if (s <= 0.25) return const Color(0xFFEF5350);
    if (s <= 0.5) return const Color(0xFFFF9800);
    if (s <= 0.75) return const Color(0xFFFFB300);
    return const Color(0xFF43A047);
  }

  String get _label => PasswordStrength.labelFor(_strength);

  @override
  Widget build(BuildContext context) {
    if (password.isEmpty) return const SizedBox.shrink();
    final s = _strength;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: s),
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOut,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation(_color),
                    minHeight: 4,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                _label,
                key: ValueKey(_label),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _color),
              ),
            ),
          ]),
          if (!PasswordStrength.isStrong(password)) ...[
            const SizedBox(height: 6),
            Text(
              PasswordStrength.strongRequirementMessage,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600, height: 1.3),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Shared Widgets ────────────────────────────────────────────────────────────

class _AnimatedField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType? keyboardType;
  final bool obscure;
  final Widget? suffix;
  final String? Function(String?)? validator;
  final TextInputAction? textInputAction;
  final void Function(String)? onFieldSubmitted;
  final void Function(String)? onChanged;

  const _AnimatedField({
    required this.controller,
    required this.label,
    required this.icon,
    this.keyboardType,
    this.obscure = false,
    this.suffix,
    this.validator,
    this.textInputAction,
    this.onFieldSubmitted,
    this.onChanged,
  });

  @override
  State<_AnimatedField> createState() => _AnimatedFieldState();
}

class _AnimatedFieldState extends State<_AnimatedField> with SingleTickerProviderStateMixin {
  late final FocusNode _focus;
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _focus = FocusNode();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
    _focus.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (_focus.hasFocus) {
      _ctrl.forward();
    } else {
      _ctrl.reverse();
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        return TextFormField(
          controller: widget.controller,
          focusNode: _focus,
          keyboardType: widget.keyboardType,
          obscureText: widget.obscure,
          textInputAction: widget.textInputAction,
          onFieldSubmitted: widget.onFieldSubmitted,
          onChanged: widget.onChanged,
          style: const TextStyle(fontSize: 15, color: Colors.black87),
          decoration: InputDecoration(
            labelText: widget.label,
            labelStyle: TextStyle(
              color: Color.lerp(Colors.grey.shade500, c.accent, t),
              fontSize: 14,
            ),
            prefixIcon: Icon(
              widget.icon,
              color: Color.lerp(Colors.grey.shade400, c.accent, t),
              size: 20,
            ),
            suffixIcon: widget.suffix,
            filled: true,
            fillColor: Color.lerp(Colors.grey.shade50, c.accent.withOpacity(0.06), t),
            contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.grey.shade200),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.grey.shade200),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: c.accent, width: 1.8),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.red.shade300),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.red.shade400, width: 1.8),
            ),
          ),
          validator: widget.validator,
        );
      },
    );
  }
}

class _VisibilityToggle extends StatelessWidget {
  final bool obscure;
  final VoidCallback onTap;
  const _VisibilityToggle({required this.obscure, required this.onTap});

  @override
  Widget build(BuildContext context) => IconButton(
        icon: Icon(
          obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          color: Colors.grey.shade400,
          size: 20,
        ),
        onPressed: onTap,
      );
}

class _AnimatedPrimaryButton extends StatefulWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  const _AnimatedPrimaryButton({required this.label, required this.loading, this.onPressed});

  @override
  State<_AnimatedPrimaryButton> createState() => _AnimatedPrimaryButtonState();
}

class _AnimatedPrimaryButtonState extends State<_AnimatedPrimaryButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 80),
      reverseDuration: const Duration(milliseconds: 160),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;

    if (widget.loading) {
      return Container(
        width: double.infinity,
        height: 52,
        decoration: BoxDecoration(
          color: c.accent.withOpacity(0.7),
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: const SizedBox(
          width: 22, height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
        ),
      );
    }

    return GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (_) {
        _ctrl.reverse();
        widget.onPressed?.call();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;
          return Transform.scale(
            scale: 1.0 - (t * 0.03),
            child: Container(
              width: double.infinity,
              height: 52,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [c.accent, c.heroEnd],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: c.accent.withOpacity(0.38 - t * 0.15),
                    blurRadius: 14 - t * 8,
                    offset: Offset(0, 5 - t * 3),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AnimatedSocialButton extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget logo;
  final String label;
  const _AnimatedSocialButton({required this.onTap, required this.logo, required this.label});

  @override
  State<_AnimatedSocialButton> createState() => _AnimatedSocialButtonState();
}

class _AnimatedSocialButtonState extends State<_AnimatedSocialButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 80),
      reverseDuration: const Duration(milliseconds: 160),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDisabled = widget.onTap == null;
    return GestureDetector(
      onTapDown: isDisabled ? null : (_) => _ctrl.forward(),
      onTapUp: isDisabled
          ? null
          : (_) {
              _ctrl.reverse();
              widget.onTap!();
            },
      onTapCancel: isDisabled ? null : () => _ctrl.reverse(),
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) => Transform.scale(
          scale: 1.0 - (_ctrl.value * 0.025),
          child: Opacity(opacity: isDisabled ? 0.55 : 1.0, child: child),
        ),
        child: Container(
          width: double.infinity,
          height: 50,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              widget.logo,
              const SizedBox(width: 10),
              Text(
                widget.label,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  final String label;
  const _Divider({required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(child: Divider(color: Colors.grey.shade200)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(label, style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
      ),
      Expanded(child: Divider(color: Colors.grey.shade200)),
    ]);
  }
}

class _GoogleLogo extends StatelessWidget {
  const _GoogleLogo();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22, height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: Colors.grey.shade200, blurRadius: 3, offset: const Offset(0, 1)),
        ],
      ),
      alignment: Alignment.center,
      child: const Text(
        'G',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: Color(0xFF4285F4),
          height: 1,
        ),
      ),
    );
  }
}
