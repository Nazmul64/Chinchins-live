import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/services/country_service.dart';
import '../../../core/services/customer_profile_icon_service.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/services/profile_api_service.dart';
import '../../../core/services/platform_engagement_api_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../navigation/screens/main_navigation_screen.dart';
import '../../me/screens/terms_of_service_screen.dart';
import '../../me/screens/privacy_policy_screen.dart';
import '../services/auth_api_service.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/country_picker_bottom_sheet.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  // Required Fields
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // State: Default country is ALWAYS Bangladesh 🇧🇩 (+880) as requested
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _agreeToTerms = true;
  bool _isLoading = false;
  String _selectedCountry = CountryService.defaultCountry.name;
  String _countryCode = CountryService.defaultCountry.dialCode;
  String _countryFlag = CountryService.defaultCountry.flag;

  // Dynamic App Languages loaded from Admin Panel (/api/app-languages)
  List<Map<String, dynamic>> _appLanguages = [];
  Map<String, dynamic>? _selectedLanguage;

  // Dynamic Currencies loaded from Admin Panel (/api/currencies)
  List<Map<String, dynamic>> _currencies = [];
  Map<String, dynamic>? _selectedCurrency;

  @override
  void initState() {
    super.initState();
    _loadAppLanguages();
    _loadCurrencies();
    // ⚡ Pre-warm Home Feed, Nav Icons & Profile Icons silently while user fills the registration form!
    unawaited(_prewarmAssetsWhileTyping());
  }

  Future<void> _prewarmAssetsWhileTyping() async {
    await Future.wait([
      ProfileApiService.prefetchHomeFeedNow(),
      LiveSyncService.instance.pollNow(),
      CustomerProfileIconService.syncIconsBackground(),
    ], eagerError: false);
    if (!mounted) return;
    final feed = ProfileApiService.getCachedHomeFeed();
    unawaited(LiveSyncService.instance.precacheButtonIcons(context));
    unawaited(CustomerProfileIconService.precacheAllIcons(context));
    if (feed.isNotEmpty) {
      unawaited(CachedImageLoader.precacheUrls(
        context,
        feed.take(10).map((m) => m.avatarUrl),
        limit: 10,
        memCacheWidth: 480,
      ));
    }
  }

  Future<void> _loadCurrencies() async {
    final list = await PlatformEngagementApiService.getCurrencies();
    if (!mounted || list.isEmpty) return;
    final def = list.firstWhere((c) => c['is_default'] == true, orElse: () => list.first);
    setState(() {
      _currencies = list;
      _selectedCurrency = def;
    });
  }

  void _showCurrencyPicker() {
    if (_currencies.isEmpty) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF15112A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => ListView.builder(
        shrinkWrap: true,
        padding: const EdgeInsets.all(14),
        itemCount: _currencies.length,
        itemBuilder: (_, i) {
          final c = _currencies[i];
          final isSel = _selectedCurrency?['code'] == c['code'];
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: const Color(0xFF7C3AED).withValues(alpha: 0.25),
              child: Text(
                c['symbol']?.toString() ?? '৳',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            title: Text(
              '${c['name']} (${c['code']})',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Symbol: ${c['symbol']}',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            trailing: isSel ? const Icon(Icons.check_circle, color: AppColors.neonPink) : null,
            onTap: () {
              setState(() => _selectedCurrency = c);
              Navigator.pop(ctx);
            },
          );
        },
      ),
    );
  }

  Future<void> _loadAppLanguages() async {
    final langs = await PlatformEngagementApiService.getAppLanguages();
    if (!mounted || langs.isEmpty) return;
    final def = langs.firstWhere((l) => l['is_default'] == true, orElse: () => langs.first);
    setState(() {
      _appLanguages = langs;
      _selectedLanguage = def;
    });
  }

  void _showLanguagePicker() {
    if (_appLanguages.isEmpty) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF15112A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => ListView.builder(
        shrinkWrap: true,
        padding: const EdgeInsets.all(14),
        itemCount: _appLanguages.length,
        itemBuilder: (_, i) {
          final l = _appLanguages[i];
          final flagUrl = l['flag_icon_url']?.toString() ?? '';
          final isSel = _selectedLanguage?['code'] == l['code'];
          return ListTile(
            leading: flagUrl.isNotEmpty
                ? ClipOval(child: Image.network(flagUrl, width: 30, height: 30, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.language, color: Colors.white)))
                : const Icon(Icons.language, color: Colors.white),
            title: Text('${l['title']} (${l['localized_title'] ?? l['code']})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            trailing: isSel ? const Icon(Icons.check_circle, color: AppColors.neonPink) : null,
            onTap: () {
              setState(() => _selectedLanguage = l);
              Navigator.pop(ctx);
            },
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _showCountryPicker() {
    CountryPickerBottomSheet.show(
      context,
      initialSelectedCountry: _selectedCountry,
      onSelect: (Country country) {
        setState(() {
          _selectedCountry = country.name;
          _countryCode = country.dialCode;
          _countryFlag = country.flag;
        });
      },
    );
  }

  void _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    if (!_agreeToTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.cardDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppColors.badgePink),
          ),
          content: const Text(
            'Please agree to the Terms of Service & Privacy Policy',
            style: TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    // Format phone number
    String phoneInput = _phoneController.text.trim();
    if (phoneInput.startsWith('0')) {
      phoneInput = phoneInput.substring(1);
    }
    final fullPhone = phoneInput.startsWith('+')
        ? phoneInput
        : (_countryCode == '+' ? phoneInput : '$_countryCode$phoneInput');

    final emailInput = _emailController.text.trim();

    final result = await AuthApiService.register(
      firstName: _firstNameController.text.trim(),
      lastName: _lastNameController.text.trim(),
      phone: fullPhone,
      email: emailInput.isNotEmpty ? emailInput : null,
      password: _passwordController.text,
      passwordConfirmation: _confirmPasswordController.text,
      country: _selectedCountry,
      currencyCode: _selectedCurrency?['code']?.toString(),
      currencySymbol: _selectedCurrency?['symbol']?.toString(),
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result['success'] == true) {
      final user = result['user'];
      final name = user != null
          ? (user['first_name'] ?? user['name'] ?? _firstNameController.text.trim())
          : _firstNameController.text.trim();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.surfaceDark,
          duration: const Duration(seconds: 3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.onlineGreen, width: 1),
          ),
          content: Row(
            children: [
              const Icon(Icons.celebration_rounded, color: AppColors.onlineGreen, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Welcome, $name! Account created successfully.',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      );

      // ⚡ Instant Global Auth Token Injection
      final dynamic token = result['token'];
      if (token != null) {
        AuthApiService.setBearerToken(token.toString());
      }

      // ⚡ Instant AJAX handoff (0ms wait — Home loads asynchronously via AJAX without blocking!)
      unawaited(ProfileApiService.prefetchHomeFeedNow());
      unawaited(LiveSyncService.instance.pollNow());
      Future.delayed(const Duration(milliseconds: 600), () {
        AuthApiService.prefetchPostAuthEssentials();
      });

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const MainNavigationScreen(refreshOnStart: true)),
        (route) => false,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF2A1520),
          duration: const Duration(seconds: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.badgePink, width: 1),
          ),
          content: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: AppColors.badgePink, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  result['message'] ?? 'Registration failed',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Back Button
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.cardDark,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                const Text(
                  'Create Account',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Join Chinchins Live to chat, stream and meet amazing hosts',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textMuted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),

                // Name Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AuthTextField(
                        label: 'First Name',
                        hintText: 'John',
                        controller: _firstNameController,
                        prefixIcon: Icons.person_outline_rounded,
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'First name required';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: AuthTextField(
                        label: 'Last Name',
                        hintText: 'Doe',
                        controller: _lastNameController,
                        prefixIcon: Icons.person_outline_rounded,
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Last name required';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Country / Region Field (with dedicated label & spacing)
                if (_appLanguages.isNotEmpty) ...[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'Preferred Language',
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      InkWell(
                        onTap: _showLanguagePicker,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          height: 52,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: AppColors.cardDark.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.cardBorder, width: 1),
                          ),
                          child: Row(
                            children: [
                              if ((_selectedLanguage?['flag_icon_url'] ?? '').toString().isNotEmpty)
                                ClipOval(
                                  child: Image.network(
                                    _selectedLanguage!['flag_icon_url'].toString(),
                                    width: 26,
                                    height: 26,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(Icons.language, color: Colors.white, size: 22),
                                  ),
                                )
                              else
                                const Icon(Icons.language, color: Colors.white, size: 22),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  '${_selectedLanguage?['title'] ?? 'English'} (${_selectedLanguage?['localized_title'] ?? 'EN'})',
                                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textMuted),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(left: 4, bottom: 8),
                      child: Text(
                        'Country / Region',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: _showCountryPicker,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 54,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: AppColors.cardDark.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.cardBorder, width: 1),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(_countryFlag, style: const TextStyle(fontSize: 20)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _selectedCountry,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.neonPink.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _countryCode,
                                style: const TextStyle(
                                  color: AppColors.neonPink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textMuted, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                // Dynamic Currency Picker (Active Currencies from Admin Panel)
                if (_currencies.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'Preferred Currency',
                          style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      InkWell(
                        onTap: _showCurrencyPicker,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceDark,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.cardBorder, width: 1.2),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: const Color(0xFF7C3AED).withValues(alpha: 0.25),
                                child: Text(
                                  _selectedCurrency?['symbol']?.toString() ?? '৳',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  '${_selectedCurrency?['name'] ?? 'Currency'} (${_selectedCurrency?['code'] ?? 'BDT'})',
                                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500),
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textMuted, size: 20),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 18),

                // Phone Number Field
                AuthTextField(
                  label: 'Phone Number',
                  hintText: 'Enter phone number',
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  prefixWidget: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _countryCode,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const SizedBox(
                          height: 20,
                          child: VerticalDivider(
                            color: AppColors.cardBorder,
                            thickness: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Please enter phone number';
                    }
                    if (val.trim().length < 6) {
                      return 'Enter valid phone number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                // Email Address
                AuthTextField(
                  label: 'Email Address (Optional)',
                  hintText: 'name@example.com',
                  controller: _emailController,
                  prefixIcon: Icons.alternate_email_rounded,
                  keyboardType: TextInputType.emailAddress,
                  validator: (val) {
                    if (val != null && val.trim().isNotEmpty) {
                      if (!val.contains('@') || !val.contains('.')) {
                        return 'Please enter a valid email';
                      }
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                // Password
                AuthTextField(
                  label: 'Password',
                  hintText: 'Create strong password (min 6 chars)',
                  controller: _passwordController,
                  prefixIcon: Icons.lock_outline_rounded,
                  obscureText: _obscurePassword,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      color: AppColors.textMuted,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  validator: (val) {
                    if (val == null || val.length < 6) {
                      return 'Password must be at least 6 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                // Confirmation Password
                AuthTextField(
                  label: 'Confirmation Password',
                  hintText: 'Re-enter your password',
                  controller: _confirmPasswordController,
                  prefixIcon: Icons.lock_reset_rounded,
                  obscureText: _obscureConfirmPassword,
                  textInputAction: TextInputAction.done,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureConfirmPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      color: AppColors.textMuted,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                  ),
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return 'Please confirm your password';
                    }
                    if (val != _passwordController.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),

                // Terms of Service
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 24,
                      width: 24,
                      child: Checkbox(
                        value: _agreeToTerms,
                        activeColor: AppColors.neonPink,
                        checkColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                        side: const BorderSide(color: AppColors.cardBorder, width: 1.5),
                        onChanged: (val) => setState(() => _agreeToTerms = val ?? false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          text: 'I agree to Chinchins Live ',
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, height: 1.4),
                          children: [
                            TextSpan(
                              text: 'Terms of Service',
                              style: const TextStyle(
                                color: AppColors.neonPink,
                                fontWeight: FontWeight.bold,
                                decoration: TextDecoration.underline,
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (context) => const TermsOfServiceScreen()),
                                  );
                                },
                            ),
                            const TextSpan(text: ' and '),
                            TextSpan(
                              text: 'Privacy Policy',
                              style: const TextStyle(
                                color: AppColors.neonPink,
                                fontWeight: FontWeight.bold,
                                decoration: TextDecoration.underline,
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (context) => const PrivacyPolicyScreen()),
                                  );
                                },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),

                // Submit Button
                SizedBox(
                  width: double.infinity,
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.neonPink,
                          ),
                        )
                      : GradientButton(
                          text: 'Create Account',
                          height: 52,
                          borderRadius: 16,
                          fontSize: 16,
                          icon: Icons.person_add_rounded,
                          onTap: _handleRegister,
                        ),
                ),
                const SizedBox(height: 24),

                // Footer
                Center(
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: RichText(
                      text: const TextSpan(
                        text: 'Already have an account? ',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 14,
                        ),
                        children: [
                          TextSpan(
                            text: 'Sign In',
                            style: TextStyle(
                              color: AppColors.neonPink,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
