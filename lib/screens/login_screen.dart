import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart' show themeModeNotifier;
import '../theme/app_theme.dart';
import '../services/auth_service.dart';
import 'main_shell.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _rememberMe = false;
  bool _obscurePassword = true;
  bool _signingIn = false;
  String? _loginError;
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  void _showForgotPasswordDialog() {
    final resetEmailCtrl = TextEditingController(text: _emailCtrl.text);
    bool sent = false;
    bool sending = false;
    String? errorText;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text(sent ? 'Check Your Email' : 'Reset Password'),
              content: sent
                  ? Text(
                      'If an account exists for ${resetEmailCtrl.text}, '
                      'a password reset link has been sent.',
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Enter your email address and we\'ll send you a '
                          'link to reset your password.',
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: resetEmailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          autofocus: true,
                          enabled: !sending,
                          decoration: InputDecoration(
                            labelText: 'Email',
                            prefixIcon: const Icon(Icons.email_outlined),
                            errorText: errorText,
                          ),
                        ),
                      ],
                    ),
              actions: sent
                  ? [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('CLOSE'),
                      ),
                    ]
                  : [
                      TextButton(
                        onPressed:
                            sending ? null : () => Navigator.pop(dialogContext),
                        child: const Text('CANCEL'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryOrange,
                        ),
                        onPressed: sending
                            ? null
                            : () async {
                                final email = resetEmailCtrl.text.trim();
                                if (email.isEmpty || !email.contains('@')) {
                                  setDialogState(() {
                                    errorText = 'Enter a valid email address';
                                  });
                                  return;
                                }

                                setDialogState(() {
                                  sending = true;
                                  errorText = null;
                                });

                                try {
                                  await FirebaseAuth.instance
                                      .sendPasswordResetEmail(email: email);
                                  setDialogState(() {
                                    sending = false;
                                    sent = true;
                                  });
                                } on FirebaseAuthException catch (e) {
                                  setDialogState(() {
                                    sending = false;
                                    errorText = switch (e.code) {
                                      'invalid-email' =>
                                        'That email address looks invalid.',
                                      'user-not-found' =>
                                        // Note: many apps intentionally show the
                                        // same generic message here instead, so
                                        // they don't reveal which emails are
                                        // registered. Swap this branch out if
                                        // that's a concern for you.
                                        'No account found for that email.',
                                      _ => e.message ??
                                          'Something went wrong. Try again.',
                                    };
                                  });
                                } catch (_) {
                                  setDialogState(() {
                                    sending = false;
                                    errorText =
                                        'Something went wrong. Try again.';
                                  });
                                }
                              },
                        child: sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('SEND RESET LINK'),
                      ),
                    ],
            );
          },
        );
      },
    );
  }

  Future<void> _handleSignIn() async {
    final email = _emailCtrl.text.trim();
    final password = _passCtrl.text;

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _loginError = 'Enter a valid email address');
      return;
    }
    if (password.isEmpty) {
      setState(() => _loginError = 'Enter your password');
      return;
    }

    setState(() {
      _signingIn = true;
      _loginError = null;
    });

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      // "Remember Me" is stored separately from the Firebase session itself.
      // Firebase always persists its session by default; this flag is what
      // SplashScreen checks on the next cold start to decide whether to
      // honor that session (skip to dashboard) or force the user back to
      // the login screen even though Firebase still considers them signed in.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('remember_me', _rememberMe);
      await AuthService.instance.bootstrapAfterSignIn();

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const MainShell()),
      );
    } on FirebaseAuthException catch (e) {
      setState(() {
        _signingIn = false;
        _loginError = switch (e.code) {
          'invalid-email' => 'That email address looks invalid.',
          'user-not-found' ||
          'wrong-password' ||
          'invalid-credential' =>
            'Incorrect email or password.',
          'user-disabled' => 'This account has been disabled.',
          'too-many-requests' =>
            'Too many attempts. Please wait and try again.',
          _ => e.message ?? 'Something went wrong. Try again.',
        };
      });
    } catch (_) {
      setState(() {
        _signingIn = false;
        _loginError = 'Something went wrong. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 32),
                    // Header
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.primaryOrange,
                          ),
                          child: const Center(
                            child: Padding(
                              padding: EdgeInsets.all(9),
                              child: Image(
                                image: AssetImage('assets/images/logo_mark.png'),
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'MSDhaba',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                    Text(
                      'Welcome Back',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Sign in to manage your restaurant',
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.mediumGray,
                      ),
                    ),
                    const SizedBox(height: 40),

                    // Email
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      enabled: !_signingIn,
                      decoration: const InputDecoration(
                        labelText: 'Email / Phone',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Password
                    TextField(
                      controller: _passCtrl,
                      obscureText: _obscurePassword,
                      enabled: !_signingIn,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        errorText: _loginError,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Remember Me + Forgot
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Checkbox(
                              value: _rememberMe,
                              activeColor: AppColors.accentGreen,
                              onChanged: (v) =>
                                  setState(() => _rememberMe = v!),
                            ),
                            Text(
                              'Remember Me',
                              style: TextStyle(
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                        TextButton(
                          onPressed: _showForgotPasswordDialog,
                          child: const Text(
                            'Forgot Password?',
                            style: TextStyle(color: AppColors.primaryOrange),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Login Button
                    FilledButton(
                      onPressed: _signingIn ? null : _handleSignIn,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryOrange,
                        minimumSize: const Size(double.infinity, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _signingIn
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'SIGN IN',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                    const SizedBox(height: 20),

                    // Sign Up link
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          "Don't have an account? ",
                          style: TextStyle(color: theme.colorScheme.onSurface),
                        ),
                        TextButton(
                          onPressed: _signingIn
                              ? null
                              : () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const SignUpScreen(),
                                    ),
                                  );
                                },
                          child: const Text(
                            'Sign Up',
                            style: TextStyle(
                              color: AppColors.primaryOrange,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Dark Mode Toggle
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ValueListenableBuilder<ThemeMode>(
                valueListenable: themeModeNotifier,
                builder: (context, mode, _) {
                  final isDark = mode == ThemeMode.dark;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.light_mode_outlined,
                        color: AppColors.mediumGray,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        value: isDark,
                        activeColor: AppColors.primaryOrange,
                        onChanged: (v) async {
                          themeModeNotifier.value =
                              v ? ThemeMode.dark : ThemeMode.light;
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool('dark_mode', v);
                        },
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.dark_mode_outlined,
                        color: AppColors.mediumGray,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isDark ? 'Dark Mode' : 'Light Mode',
                        style: const TextStyle(color: AppColors.mediumGray),
                      ),
                    ],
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
