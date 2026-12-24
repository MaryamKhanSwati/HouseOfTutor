import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:house_of_tutor/LoginScreen.dart';
import 'package:house_of_tutor/MapLocationScreen.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:latlong2/latlong.dart';

class TutorSignupScreen extends StatefulWidget {
  const TutorSignupScreen({super.key});

  @override
  State<TutorSignupScreen> createState() => _TutorSignupScreenState();
}

class _TutorSignupScreenState extends State<TutorSignupScreen> {
  // =====================================================
  // CONTROLLERS
  // =====================================================

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _cnicController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _qualificationController =
      TextEditingController();
  final TextEditingController _radiusController = TextEditingController();
  final TextEditingController _extendedRadiusController =
      TextEditingController();
  final TextEditingController _experienceController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  // =====================================================
  // VARIABLES
  // =====================================================

  bool isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  String? _teachingMode;

  // EXTENDED TEACHING RADIUS (Visiting tutors only):
  // "I Also Teach Outside My Radius". When enabled the tutor must
  // enter a Maximum Extended Radius (KM) greater than the normal
  // radius and agrees to charge DOUBLE the normal teaching fee for
  // students outside the normal radius but within the extended
  // radius. Validated again on the backend.
  bool _teachOutsideRadius = false;

  final Color primaryColor = const Color(0xFF139675);

  // =====================================================
  // DISPOSE
  // =====================================================

  @override
  void dispose() {
    _nameController.dispose();
    _cnicController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _qualificationController.dispose();
    _radiusController.dispose();
    _extendedRadiusController.dispose();
    _experienceController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();

    super.dispose();
  }

  // =====================================================
  // SHOW MESSAGE
  // =====================================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF333333),
        ),
      );
  }

  // =====================================================
  // READ REAL ERROR FROM SERVER
  // Handles both:
  //  - ASP.NET validation: { "errors": { "radius": ["..."] } }
  //  - Controller errors:  { "message": "..." }
  // =====================================================

  String? _extractServerError(String body) {
    try {
      final decoded = jsonDecode(body);

      if (decoded is Map) {
        final errors = decoded['errors'];

        if (errors is Map && errors.isNotEmpty) {
          final messages = errors.values
              .expand((e) => e is List ? e : [e])
              .map((e) => e.toString())
              .toList();

          if (messages.isNotEmpty) {
            return messages.join('\n');
          }
        }

        final message = decoded['message'];

        if (message is String && message.trim().isNotEmpty) {
          return message;
        }
      }
    } catch (_) {}

    return null;
  }

  // =====================================================
  // PASSWORD VALIDATION
  // =====================================================

  String? _validatePassword(String password) {
    if (password.length < 8) {
      return 'Password must contain at least 8 characters.';
    }

    if (!RegExp(r'[A-Z]').hasMatch(password)) {
      return 'Password must contain at least one capital letter.';
    }

    if (!RegExp(r'[a-z]').hasMatch(password)) {
      return 'Password must contain at least one small letter.';
    }

    if (!RegExp(r'[0-9]').hasMatch(password)) {
      return 'Password must contain at least one number.';
    }

    if (!RegExp(r'[^a-zA-Z0-9]').hasMatch(password)) {
      return 'Password must contain at least one special character.';
    }

    return null;
  }

  // =====================================================
  // VALIDATE FORM
  // =====================================================

  bool _validateForm() {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final cnic = _cnicController.text.trim();
    final phone = _phoneController.text.trim();
    final qualification = _qualificationController.text.trim();
    final experienceRaw = _experienceController.text.trim();
    final radiusRaw = _radiusController.text.trim();

    // Do not trim passwords.
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    // NAME
    if (name.isEmpty) {
      _showMessage('Please enter your full name.');
      return false;
    }

    // CNIC
    if (cnic.isEmpty) {
      _showMessage('Please enter your CNIC.');
      return false;
    }

    if (!RegExp(r'^[0-9]{13}$').hasMatch(cnic)) {
      _showMessage('CNIC must contain exactly 13 digits.');
      return false;
    }

    // PHONE
    if (phone.isEmpty) {
      _showMessage('Please enter your phone number.');
      return false;
    }

    if (!RegExp(r'^[0-9]{11}$').hasMatch(phone)) {
      _showMessage('Phone number must contain exactly 11 digits.');
      return false;
    }

    // EMAIL
    if (email.isEmpty) {
      _showMessage('Please enter your email.');
      return false;
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _showMessage('Please enter a valid email address.');
      return false;
    }

    // QUALIFICATION
    if (qualification.isEmpty) {
      _showMessage('Please enter your qualification.');
      return false;
    }

    // TEACHING MODE
    if (_teachingMode == null) {
      _showMessage('Please select Teaching Mode.');
      return false;
    }

    // EXPERIENCE
    if (experienceRaw.isEmpty) {
      _showMessage('Please enter your experience.');
      return false;
    }

    final experience = int.tryParse(experienceRaw);

    if (experience == null || experience < 0) {
      _showMessage('Please enter valid years of experience.');
      return false;
    }

    // RADIUS (only Visiting tutors)
    // Backend DTO uses int?, so radius must be a whole number.
    if (_teachingMode == 'Visiting') {
      if (radiusRaw.isEmpty) {
        _showMessage('Please enter your teaching radius.');
        return false;
      }

      final radius = int.tryParse(radiusRaw);

      if (radius == null || radius <= 0) {
        _showMessage('Radius must be a whole number greater than 0.');
        return false;
      }

      // EXTENDED TEACHING RADIUS (optional, Visiting only)
      // The backend repeats every check below, server-side.
      if (_teachOutsideRadius) {
        final extendedRaw = _extendedRadiusController.text.trim();

        if (extendedRaw.isEmpty) {
          _showMessage(
            'Please enter your Maximum Extended Radius (KM), or uncheck '
            '"I Also Teach Outside My Radius".',
          );
          return false;
        }

        final extendedRadius = int.tryParse(extendedRaw);

        if (extendedRadius == null) {
          _showMessage(
            'Maximum Extended Radius must be a whole number.',
          );
          return false;
        }

        if (extendedRadius <= radius) {
          _showMessage(
            'Maximum Extended Radius must be greater than your normal '
            'radius ($radius KM).',
          );
          return false;
        }
      }
    }

    // PASSWORD
    if (password.isEmpty) {
      _showMessage('Please enter your password.');
      return false;
    }

    final passwordError = _validatePassword(password);

    if (passwordError != null) {
      _showMessage(passwordError);
      return false;
    }

    // CONFIRM PASSWORD
    if (confirmPassword.isEmpty) {
      _showMessage('Please confirm your password.');
      return false;
    }

    if (password != confirmPassword) {
      _showMessage('Passwords do not match.');
      return false;
    }

    return true;
  }

  // =====================================================
  // HANDLE SIGNUP
  // =====================================================

  Future<void> _handleSignup() async {
    if (isLoading) return;

    // STEP 1: VALIDATE FORM
    if (!_validateForm()) return;

    setState(() {
      isLoading = true;
    });

    try {
      // =====================================================
      // STEP 2: SELECT LOCATION (Visiting tutors only)
      // =====================================================

      LatLng? selectedLocation;

      if (_teachingMode == 'Visiting') {
        selectedLocation = await Navigator.push<LatLng>(
          context,
          MaterialPageRoute(
            builder: (_) => const MapLocationScreen(),
          ),
        );

        if (!mounted) return;

        if (selectedLocation == null) {
          _showMessage('Please select your teaching location.');
          return;
        }
      }

      // =====================================================
      // STEP 3: GET FORM VALUES
      // =====================================================

      final String name = _nameController.text.trim();
      final String email = _emailController.text.trim().toLowerCase();
      final String phone = _phoneController.text.trim();
      final String cnic = _cnicController.text.trim();
      final String qualification = _qualificationController.text.trim();
      final int experience = int.parse(_experienceController.text.trim());
      final String password = _passwordController.text;

      // =====================================================
      // STEP 4: PREPARE REGISTRATION BODY
      // =====================================================

      final Map<String, dynamic> registrationBody = {
        'fullName': name,
        'email': email,
        'phone': phone,
        'cnic': cnic,
        'password': password,
        'role': 'Tutor',
        'qualification': qualification,
        'experience': experience,
        'teachingMode': _teachingMode,
      };

      // =====================================================
      // STEP 5: RADIUS + LOCATION (Visiting only)
      // radius MUST be int (backend DTO is int?)
      // location is sent with register because update-location
      // needs a token, and no token exists before login.
      // =====================================================

      if (_teachingMode == 'Visiting' && selectedLocation != null) {
        registrationBody['radius'] =
            int.parse(_radiusController.text.trim());
        registrationBody['latitude'] = selectedLocation.latitude;
        registrationBody['longitude'] = selectedLocation.longitude;

        // EXTENDED TEACHING RADIUS (optional, Visiting only)
        registrationBody['teachOutsideRadius'] = _teachOutsideRadius;
        if (_teachOutsideRadius) {
          registrationBody['maximumExtendedRadius'] =
              int.parse(_extendedRadiusController.text.trim());
        }
      }

      // =====================================================
      // STEP 6: CALL REGISTER API
      // =====================================================

      final reg = await ApiClient.post(
        '/api/Auth/register',
        registrationBody,
        auth: false,
      );

      if (!mounted) return;

      debugPrint('Register Status: ${reg.statusCode}');
      debugPrint('Register Body: ${reg.body}');

      // =====================================================
      // STEP 7: CHECK REGISTRATION RESPONSE
      // =====================================================

      if (reg.statusCode != 200) {
        final message = _extractServerError(reg.body) ??
            ApiClient.messageFromBody(reg.body) ??
            'Registration failed. Please try again.';

        _showMessage(message);
        return;
      }

      // =====================================================
      // STEP 8: PARSE RESPONSE
      // =====================================================

      final dynamic decoded = jsonDecode(
        utf8.decode(reg.bodyBytes),
      );

      if (decoded is! Map<String, dynamic>) {
        _showMessage('Invalid registration response from server.');
        return;
      }

      // =====================================================
      // STEP 9: SUCCESS
      // =====================================================

      _showMessage(
        'Tutor account created successfully. Your account is pending Admin approval.',
      );

      await Future.delayed(const Duration(milliseconds: 900));

      if (!mounted) return;

      // =====================================================
      // STEP 10: GO TO LOGIN
      // =====================================================

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginScreen(),
        ),
        (route) => false,
      );
    } catch (e) {
      debugPrint('Register Exception: $e');

      if (mounted) {
        _showMessage('Network error: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // =====================================================
  // TEACHING MODE OPTION
  // =====================================================

  Widget _buildTeachingModeOption({
    required String title,
    required String subtitle,
    required String value,
  }) {
    final bool selected = _teachingMode == value;

    return RadioListTile<String>(
      value: value,
      groupValue: _teachingMode,
      activeColor: primaryColor,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 8,
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(
          fontSize: 12,
          color: Colors.grey,
        ),
      ),
      onChanged: isLoading
          ? null
          : (newValue) {
              setState(() {
                _teachingMode = newValue;

                if (newValue == 'Non-Visiting') {
                  _radiusController.clear();
                  _extendedRadiusController.clear();
                  _teachOutsideRadius = false;
                }
              });
            },
      selected: selected,
    );
  }

  // =====================================================
  // TEXT FIELD
  // =====================================================

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    int? maxLength,
    bool isPassword = false,
    bool obscureText = false,
    VoidCallback? onToggleVisibility,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: Colors.black87,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            enabled: !isLoading,
            obscureText: isPassword ? obscureText : false,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            maxLength: maxLength,
            textCapitalization: textCapitalization,
            enableSuggestions: !isPassword,
            autocorrect: !isPassword,
            decoration: InputDecoration(
              hintText: hint,
              counterText: '',
              hintStyle: const TextStyle(
                color: Colors.black38,
                fontSize: 14,
              ),
              prefixIcon: Icon(
                icon,
                color: Colors.grey,
              ),
              suffixIcon: isPassword
                  ? IconButton(
                      icon: Icon(
                        obscureText
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: Colors.grey,
                      ),
                      onPressed: onToggleVisibility,
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFFFAFAFA),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 14,
                horizontal: 12,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(
                  color: Color(0xFFE0E0E0),
                  width: 1,
                ),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(
                  color: Color(0xFFE0E0E0),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                  color: primaryColor,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // BUILD UI
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F7),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 12,
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),

              // HEADER
              Column(
                children: [
                  Image.asset(
                    'assets/images/logo.png',
                    height: 70,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Create Tutor Account',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Set up your profile to start teaching on the platform',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // MAIN CARD
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // PERSONAL DETAILS
                    const Text(
                      'PERSONAL DETAILS',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF139675),
                        letterSpacing: 0.5,
                      ),
                    ),

                    const SizedBox(height: 14),

                    _buildField(
                      controller: _nameController,
                      label: 'Full Name',
                      hint: 'Enter your full name',
                      icon: Icons.person_outline,
                      textCapitalization: TextCapitalization.words,
                    ),

                    _buildField(
                      controller: _cnicController,
                      label: 'CNIC',
                      hint: '13 digit CNIC without dashes',
                      icon: Icons.badge_outlined,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      maxLength: 13,
                    ),

                    _buildField(
                      controller: _phoneController,
                      label: 'Phone Number',
                      hint: '03XXXXXXXXX',
                      icon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      maxLength: 11,
                    ),

                    _buildField(
                      controller: _emailController,
                      label: 'Email',
                      hint: 'example@gmail.com',
                      icon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                    ),

                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(
                        color: Color(0xFFEEEEEE),
                      ),
                    ),

                    // TEACHING DETAILS
                    const Text(
                      'TEACHING DETAILS',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF139675),
                        letterSpacing: 0.5,
                      ),
                    ),

                    const SizedBox(height: 14),

                    _buildField(
                      controller: _qualificationController,
                      label: 'Qualification',
                      hint: 'Enter your qualification',
                      icon: Icons.school_outlined,
                      textCapitalization: TextCapitalization.words,
                    ),

                    _buildField(
                      controller: _experienceController,
                      label: 'Experience (years)',
                      hint: 'Enter years of experience',
                      icon: Icons.work_outline,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                    ),

                    // TEACHING MODE
                    const Text(
                      'Teaching Mode',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.black87,
                        fontWeight: FontWeight.w500,
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Material (not Container) so RadioListTile ink
                    // splashes are visible and the warning goes away.
                    Material(
                      color: const Color(0xFFFAFAFA),
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: const BorderSide(
                          color: Color(0xFFE0E0E0),
                        ),
                      ),
                      child: Column(
                        children: [
                          _buildTeachingModeOption(
                            title: 'Visiting',
                            subtitle: 'Tutor can visit the student',
                            value: 'Visiting',
                          ),
                          const Divider(
                            height: 1,
                            color: Color(0xFFEAEAEA),
                          ),
                          _buildTeachingModeOption(
                            title: 'Non-Visiting',
                            subtitle: 'Student goes to tutor / online',
                            value: 'Non-Visiting',
                          ),
                        ],
                      ),
                    ),

                    // VISITING RADIUS
                    if (_teachingMode == 'Visiting') ...[
                      const SizedBox(height: 16),

                      _buildField(
                        controller: _radiusController,
                        label: 'Radius (km)',
                        hint: 'Enter visiting radius (whole number)',
                        icon: Icons.location_on_outlined,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                      ),

                      // EXTENDED TEACHING RADIUS (optional)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: primaryColor,
                        value: _teachOutsideRadius,
                        onChanged: isLoading
                            ? null
                            : (value) {
                                setState(() {
                                  _teachOutsideRadius = value ?? false;
                                  if (!_teachOutsideRadius) {
                                    _extendedRadiusController.clear();
                                  }
                                });
                              },
                        title: const Text(
                          'I Also Teach Outside My Radius',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Students outside your normal radius but within '
                          'your extended radius can find you through Urgent '
                          'Tutor Search. You agree to charge DOUBLE your '
                          'normal teaching fee for them. Within your normal '
                          'radius the normal fee always applies.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),

                      if (_teachOutsideRadius)
                        _buildField(
                          controller: _extendedRadiusController,
                          label: 'Maximum Extended Radius (KM)',
                          hint: 'Must be greater than your normal radius',
                          icon: Icons.bolt_outlined,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                        ),

                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFFAF6),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFD5F0E7),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 20,
                              color: Color(0xFF139675),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'You will select your teaching location on the map before registration.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[700],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // NON-VISITING INFORMATION
                    if (_teachingMode == 'Non-Visiting')
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(top: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 20,
                              color: Colors.grey,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'No radius or map location is required for Non-Visiting tutors.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(
                        color: Color(0xFFEEEEEE),
                      ),
                    ),

                    // SECURITY
                    const Text(
                      'SECURITY',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF139675),
                        letterSpacing: 0.5,
                      ),
                    ),

                    const SizedBox(height: 14),

                    _buildField(
                      controller: _passwordController,
                      label: 'Password',
                      hint: 'Enter password',
                      icon: Icons.lock_outline,
                      isPassword: true,
                      obscureText: _obscurePassword,
                      onToggleVisibility: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),

                    _buildField(
                      controller: _confirmPasswordController,
                      label: 'Confirm Password',
                      hint: 'Confirm password',
                      icon: Icons.lock_outline,
                      isPassword: true,
                      obscureText: _obscureConfirmPassword,
                      onToggleVisibility: () {
                        setState(() {
                          _obscureConfirmPassword = !_obscureConfirmPassword;
                        });
                      },
                    ),

                    // PASSWORD REQUIREMENTS
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F7F7),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Password requirements:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text('• At least 8 characters'),
                          Text('• One uppercase letter (A-Z)'),
                          Text('• One lowercase letter (a-z)'),
                          Text('• One number (0-9)'),
                          Text('• One special character (@, #, !, etc.)'),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // REGISTER BUTTON
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: isLoading ? null : _handleSignup,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          disabledBackgroundColor:
                              primaryColor.withOpacity(0.6),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                height: 23,
                                width: 23,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Register',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // LOGIN
                    Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Already have an account? ',
                            style: TextStyle(
                              color: Colors.black54,
                              fontSize: 14,
                            ),
                          ),
                          GestureDetector(
                            onTap: isLoading
                                ? null
                                : () {
                                    Navigator.pushReplacement(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const LoginScreen(),
                                      ),
                                    );
                                  },
                            child: Text(
                              'Log in',
                              style: TextStyle(
                                color: primaryColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}









































// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:flutter/services.dart';
// import 'package:house_of_tutor/LoginScreen.dart';
// import 'package:house_of_tutor/MapLocationScreen.dart';
// import 'package:house_of_tutor/services/api_client.dart';
// import 'package:latlong2/latlong.dart';

// class TutorSignupScreen extends StatefulWidget {
//   const TutorSignupScreen({super.key});

//   @override
//   State<TutorSignupScreen> createState() => _TutorSignupScreenState();
// }

// class _TutorSignupScreenState extends State<TutorSignupScreen> {
//   // =====================================================
//   // CONTROLLERS
//   // =====================================================

//   final TextEditingController _nameController = TextEditingController();
//   final TextEditingController _cnicController = TextEditingController();
//   final TextEditingController _phoneController = TextEditingController();
//   final TextEditingController _emailController = TextEditingController();
//   final TextEditingController _qualificationController =
//       TextEditingController();
//   final TextEditingController _radiusController = TextEditingController();
//   final TextEditingController _extendedRadiusController =
//       TextEditingController();
//   final TextEditingController _experienceController = TextEditingController();
//   final TextEditingController _passwordController = TextEditingController();
//   final TextEditingController _confirmPasswordController =
//       TextEditingController();

//   // =====================================================
//   // VARIABLES
//   // =====================================================

//   bool isLoading = false;
//   bool _obscurePassword = true;
//   bool _obscureConfirmPassword = true;

//   String? _teachingMode;

//   // EXTENDED TEACHING RADIUS (Visiting tutors only):
//   // "I Also Teach Outside My Radius". When enabled the tutor must
//   // enter a Maximum Extended Radius (KM) greater than the normal
//   // radius and agrees to charge DOUBLE the normal teaching fee for
//   // students outside the normal radius but within the extended
//   // radius. Validated again on the backend.
//   bool _teachOutsideRadius = false;

//   final Color primaryColor = const Color(0xFF139675);

//   // =====================================================
//   // DISPOSE
//   // =====================================================

//   @override
//   void dispose() {
//     _nameController.dispose();
//     _cnicController.dispose();
//     _phoneController.dispose();
//     _emailController.dispose();
//     _qualificationController.dispose();
//     _radiusController.dispose();
//     _extendedRadiusController.dispose();
//     _experienceController.dispose();
//     _passwordController.dispose();
//     _confirmPasswordController.dispose();

//     super.dispose();
//   }

//   // =====================================================
//   // SHOW MESSAGE
//   // =====================================================

//   void _showMessage(String message) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(
//         SnackBar(
//           content: Text(message),
//           behavior: SnackBarBehavior.floating,
//           backgroundColor: const Color(0xFF333333),
//         ),
//       );
//   }

//   // =====================================================
//   // READ REAL ERROR FROM SERVER
//   // Handles both:
//   //  - ASP.NET validation: { "errors": { "radius": ["..."] } }
//   //  - Controller errors:  { "message": "..." }
//   // =====================================================

//   String? _extractServerError(String body) {
//     try {
//       final decoded = jsonDecode(body);

//       if (decoded is Map) {
//         final errors = decoded['errors'];

//         if (errors is Map && errors.isNotEmpty) {
//           final messages = errors.values
//               .expand((e) => e is List ? e : [e])
//               .map((e) => e.toString())
//               .toList();

//           if (messages.isNotEmpty) {
//             return messages.join('\n');
//           }
//         }

//         final message = decoded['message'];

//         if (message is String && message.trim().isNotEmpty) {
//           return message;
//         }
//       }
//     } catch (_) {}

//     return null;
//   }

//   // =====================================================
//   // PASSWORD VALIDATION
//   // =====================================================

//   String? _validatePassword(String password) {
//     if (password.length < 8) {
//       return 'Password must contain at least 8 characters.';
//     }

//     if (!RegExp(r'[A-Z]').hasMatch(password)) {
//       return 'Password must contain at least one capital letter.';
//     }

//     if (!RegExp(r'[a-z]').hasMatch(password)) {
//       return 'Password must contain at least one small letter.';
//     }

//     if (!RegExp(r'[0-9]').hasMatch(password)) {
//       return 'Password must contain at least one number.';
//     }

//     if (!RegExp(r'[^a-zA-Z0-9]').hasMatch(password)) {
//       return 'Password must contain at least one special character.';
//     }

//     return null;
//   }

//   // =====================================================
//   // VALIDATE FORM
//   // =====================================================

//   bool _validateForm() {
//     final name = _nameController.text.trim();
//     final email = _emailController.text.trim();
//     final cnic = _cnicController.text.trim();
//     final phone = _phoneController.text.trim();
//     final qualification = _qualificationController.text.trim();
//     final experienceRaw = _experienceController.text.trim();
//     final radiusRaw = _radiusController.text.trim();

//     // Do not trim passwords.
//     final password = _passwordController.text;
//     final confirmPassword = _confirmPasswordController.text;

//     // NAME
//     if (name.isEmpty) {
//       _showMessage('Please enter your full name.');
//       return false;
//     }

//     // CNIC
//     if (cnic.isEmpty) {
//       _showMessage('Please enter your CNIC.');
//       return false;
//     }

//     if (!RegExp(r'^[0-9]{13}$').hasMatch(cnic)) {
//       _showMessage('CNIC must contain exactly 13 digits.');
//       return false;
//     }

//     // PHONE
//     if (phone.isEmpty) {
//       _showMessage('Please enter your phone number.');
//       return false;
//     }

//     if (!RegExp(r'^[0-9]{11}$').hasMatch(phone)) {
//       _showMessage('Phone number must contain exactly 11 digits.');
//       return false;
//     }

//     // EMAIL
//     if (email.isEmpty) {
//       _showMessage('Please enter your email.');
//       return false;
//     }

//     if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
//       _showMessage('Please enter a valid email address.');
//       return false;
//     }

//     // QUALIFICATION
//     if (qualification.isEmpty) {
//       _showMessage('Please enter your qualification.');
//       return false;
//     }

//     // TEACHING MODE
//     if (_teachingMode == null) {
//       _showMessage('Please select Teaching Mode.');
//       return false;
//     }

//     // EXPERIENCE
//     if (experienceRaw.isEmpty) {
//       _showMessage('Please enter your experience.');
//       return false;
//     }

//     final experience = int.tryParse(experienceRaw);

//     if (experience == null || experience < 0) {
//       _showMessage('Please enter valid years of experience.');
//       return false;
//     }

//     // RADIUS (only Visiting tutors)
//     // Backend DTO uses int?, so radius must be a whole number.
//     if (_teachingMode == 'Visiting') {
//       if (radiusRaw.isEmpty) {
//         _showMessage('Please enter your teaching radius.');
//         return false;
//       }

//       final radius = int.tryParse(radiusRaw);

//       if (radius == null || radius <= 0) {
//         _showMessage('Radius must be a whole number greater than 0.');
//         return false;
//       }

//       // EXTENDED TEACHING RADIUS (optional, Visiting only)
//       // The backend repeats every check below, server-side.
//       if (_teachOutsideRadius) {
//         final extendedRaw = _extendedRadiusController.text.trim();

//         if (extendedRaw.isEmpty) {
//           _showMessage(
//             'Please enter your Maximum Extended Radius (KM), or uncheck '
//             '"I Also Teach Outside My Radius".',
//           );
//           return false;
//         }

//         final extendedRadius = int.tryParse(extendedRaw);

//         if (extendedRadius == null) {
//           _showMessage(
//             'Maximum Extended Radius must be a whole number.',
//           );
//           return false;
//         }

//         if (extendedRadius <= radius) {
//           _showMessage(
//             'Maximum Extended Radius must be greater than your normal '
//             'radius ($radius KM).',
//           );
//           return false;
//         }
//       }
//     }

//     // PASSWORD
//     if (password.isEmpty) {
//       _showMessage('Please enter your password.');
//       return false;
//     }

//     final passwordError = _validatePassword(password);

//     if (passwordError != null) {
//       _showMessage(passwordError);
//       return false;
//     }

//     // CONFIRM PASSWORD
//     if (confirmPassword.isEmpty) {
//       _showMessage('Please confirm your password.');
//       return false;
//     }

//     if (password != confirmPassword) {
//       _showMessage('Passwords do not match.');
//       return false;
//     }

//     return true;
//   }

//   // =====================================================
//   // HANDLE SIGNUP
//   // =====================================================

//   Future<void> _handleSignup() async {
//     if (isLoading) return;

//     // STEP 1: VALIDATE FORM
//     if (!_validateForm()) return;

//     setState(() {
//       isLoading = true;
//     });

//     try {
//       // =====================================================
//       // STEP 2: SELECT LOCATION (Visiting tutors only)
//       // =====================================================

//       LatLng? selectedLocation;

//       if (_teachingMode == 'Visiting') {
//         selectedLocation = await Navigator.push<LatLng>(
//           context,
//           MaterialPageRoute(
//             builder: (_) => const MapLocationScreen(),
//           ),
//         );

//         if (!mounted) return;

//         if (selectedLocation == null) {
//           _showMessage('Please select your teaching location.');
//           return;
//         }
//       }

//       // =====================================================
//       // STEP 3: GET FORM VALUES
//       // =====================================================

//       final String name = _nameController.text.trim();
//       final String email = _emailController.text.trim().toLowerCase();
//       final String phone = _phoneController.text.trim();
//       final String cnic = _cnicController.text.trim();
//       final String qualification = _qualificationController.text.trim();
//       final int experience = int.parse(_experienceController.text.trim());
//       final String password = _passwordController.text;

//       // =====================================================
//       // STEP 4: PREPARE REGISTRATION BODY
//       // =====================================================

//       final Map<String, dynamic> registrationBody = {
//         'fullName': name,
//         'email': email,
//         'phone': phone,
//         'cnic': cnic,
//         'password': password,
//         'role': 'Tutor',
//         'qualification': qualification,
//         'experience': experience,
//         'teachingMode': _teachingMode,
//       };

//       // =====================================================
//       // STEP 5: RADIUS + LOCATION (Visiting only)
//       // radius MUST be int (backend DTO is int?)
//       // location is sent with register because update-location
//       // needs a token, and no token exists before login.
//       // =====================================================

//       if (_teachingMode == 'Visiting' && selectedLocation != null) {
//         registrationBody['radius'] =
//             int.parse(_radiusController.text.trim());
//         registrationBody['latitude'] = selectedLocation.latitude;
//         registrationBody['longitude'] = selectedLocation.longitude;

//         // EXTENDED TEACHING RADIUS (optional, Visiting only)
//         registrationBody['teachOutsideRadius'] = _teachOutsideRadius;
//         if (_teachOutsideRadius) {
//           registrationBody['maximumExtendedRadius'] =
//               int.parse(_extendedRadiusController.text.trim());
//         }
//       }

//       // =====================================================
//       // STEP 6: CALL REGISTER API
//       // =====================================================

//       final reg = await ApiClient.post(
//         '/api/Auth/register',
//         registrationBody,
//         auth: false,
//       );

//       if (!mounted) return;

//       debugPrint('Register Status: ${reg.statusCode}');
//       debugPrint('Register Body: ${reg.body}');

//       // =====================================================
//       // STEP 7: CHECK REGISTRATION RESPONSE
//       // =====================================================

//       if (reg.statusCode != 200) {
//         final message = _extractServerError(reg.body) ??
//             ApiClient.messageFromBody(reg.body) ??
//             'Registration failed. Please try again.';

//         _showMessage(message);
//         return;
//       }

//       // =====================================================
//       // STEP 8: PARSE RESPONSE
//       // =====================================================

//       final dynamic decoded = jsonDecode(
//         utf8.decode(reg.bodyBytes),
//       );

//       if (decoded is! Map<String, dynamic>) {
//         _showMessage('Invalid registration response from server.');
//         return;
//       }

//       // =====================================================
//       // STEP 9: SUCCESS
//       // =====================================================

//       _showMessage(
//         'Tutor account created successfully. Your account is pending Admin approval.',
//       );

//       await Future.delayed(const Duration(milliseconds: 900));

//       if (!mounted) return;

//       // =====================================================
//       // STEP 10: GO TO LOGIN
//       // =====================================================

//       Navigator.pushAndRemoveUntil(
//         context,
//         MaterialPageRoute(
//           builder: (_) => const LoginScreen(),
//         ),
//         (route) => false,
//       );
//     } catch (e) {
//       debugPrint('Register Exception: $e');

//       if (mounted) {
//         _showMessage('Network error: $e');
//       }
//     } finally {
//       if (mounted) {
//         setState(() {
//           isLoading = false;
//         });
//       }
//     }
//   }

//   // =====================================================
//   // TEACHING MODE OPTION
//   // =====================================================

//   Widget _buildTeachingModeOption({
//     required String title,
//     required String subtitle,
//     required String value,
//   }) {
//     final bool selected = _teachingMode == value;

//     return RadioListTile<String>(
//       value: value,
//       groupValue: _teachingMode,
//       activeColor: primaryColor,
//       contentPadding: const EdgeInsets.symmetric(
//         horizontal: 8,
//       ),
//       title: Text(
//         title,
//         style: const TextStyle(
//           fontSize: 14,
//           fontWeight: FontWeight.w600,
//         ),
//       ),
//       subtitle: Text(
//         subtitle,
//         style: const TextStyle(
//           fontSize: 12,
//           color: Colors.grey,
//         ),
//       ),
//       onChanged: isLoading
//           ? null
//           : (newValue) {
//               setState(() {
//                 _teachingMode = newValue;

//                 if (newValue == 'Non-Visiting') {
//                   _radiusController.clear();
//                   _extendedRadiusController.clear();
//                   _teachOutsideRadius = false;
//                 }
//               });
//             },
//       selected: selected,
//     );
//   }

//   // =====================================================
//   // TEXT FIELD
//   // =====================================================

//   Widget _buildField({
//     required TextEditingController controller,
//     required String label,
//     required String hint,
//     required IconData icon,
//     TextInputType? keyboardType,
//     List<TextInputFormatter>? inputFormatters,
//     int? maxLength,
//     bool isPassword = false,
//     bool obscureText = false,
//     VoidCallback? onToggleVisibility,
//     TextCapitalization textCapitalization = TextCapitalization.none,
//   }) {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 16),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             label,
//             style: const TextStyle(
//               fontSize: 13,
//               color: Colors.black87,
//               fontWeight: FontWeight.w500,
//             ),
//           ),
//           const SizedBox(height: 6),
//           TextField(
//             controller: controller,
//             enabled: !isLoading,
//             obscureText: isPassword ? obscureText : false,
//             keyboardType: keyboardType,
//             inputFormatters: inputFormatters,
//             maxLength: maxLength,
//             textCapitalization: textCapitalization,
//             enableSuggestions: !isPassword,
//             autocorrect: !isPassword,
//             decoration: InputDecoration(
//               hintText: hint,
//               counterText: '',
//               hintStyle: const TextStyle(
//                 color: Colors.black38,
//                 fontSize: 14,
//               ),
//               prefixIcon: Icon(
//                 icon,
//                 color: Colors.grey,
//               ),
//               suffixIcon: isPassword
//                   ? IconButton(
//                       icon: Icon(
//                         obscureText
//                             ? Icons.visibility_outlined
//                             : Icons.visibility_off_outlined,
//                         color: Colors.grey,
//                       ),
//                       onPressed: onToggleVisibility,
//                     )
//                   : null,
//               filled: true,
//               fillColor: const Color(0xFFFAFAFA),
//               contentPadding: const EdgeInsets.symmetric(
//                 vertical: 14,
//                 horizontal: 12,
//               ),
//               enabledBorder: OutlineInputBorder(
//                 borderRadius: BorderRadius.circular(10),
//                 borderSide: const BorderSide(
//                   color: Color(0xFFE0E0E0),
//                   width: 1,
//                 ),
//               ),
//               disabledBorder: OutlineInputBorder(
//                 borderRadius: BorderRadius.circular(10),
//                 borderSide: const BorderSide(
//                   color: Color(0xFFE0E0E0),
//                 ),
//               ),
//               focusedBorder: OutlineInputBorder(
//                 borderRadius: BorderRadius.circular(10),
//                 borderSide: BorderSide(
//                   color: primaryColor,
//                   width: 1.5,
//                 ),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =====================================================
//   // BUILD UI
//   // =====================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: const Color(0xFFF7F7F7),
//       body: SafeArea(
//         child: SingleChildScrollView(
//           padding: const EdgeInsets.symmetric(
//             horizontal: 20,
//             vertical: 12,
//           ),
//           child: Column(
//             children: [
//               const SizedBox(height: 10),

//               // HEADER
//               Column(
//                 children: [
//                   Image.asset(
//                     'assets/images/logo.png',
//                     height: 70,
//                   ),
//                   const SizedBox(height: 12),
//                   const Text(
//                     'Create Tutor Account',
//                     style: TextStyle(
//                       fontSize: 22,
//                       fontWeight: FontWeight.bold,
//                       color: Colors.black87,
//                     ),
//                   ),
//                   const SizedBox(height: 6),
//                   const Text(
//                     'Set up your profile to start teaching on the platform',
//                     textAlign: TextAlign.center,
//                     style: TextStyle(
//                       fontSize: 14,
//                       color: Colors.grey,
//                     ),
//                   ),
//                 ],
//               ),

//               const SizedBox(height: 20),

//               // MAIN CARD
//               Container(
//                 padding: const EdgeInsets.all(20),
//                 decoration: BoxDecoration(
//                   color: Colors.white,
//                   borderRadius: BorderRadius.circular(16),
//                   boxShadow: [
//                     BoxShadow(
//                       color: Colors.black.withOpacity(0.05),
//                       blurRadius: 10,
//                       offset: const Offset(0, 4),
//                     ),
//                   ],
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     // PERSONAL DETAILS
//                     const Text(
//                       'PERSONAL DETAILS',
//                       style: TextStyle(
//                         fontSize: 13,
//                         fontWeight: FontWeight.bold,
//                         color: Color(0xFF139675),
//                         letterSpacing: 0.5,
//                       ),
//                     ),

//                     const SizedBox(height: 14),

//                     _buildField(
//                       controller: _nameController,
//                       label: 'Full Name',
//                       hint: 'Enter your full name',
//                       icon: Icons.person_outline,
//                       textCapitalization: TextCapitalization.words,
//                     ),

//                     _buildField(
//                       controller: _cnicController,
//                       label: 'CNIC',
//                       hint: '13 digit CNIC without dashes',
//                       icon: Icons.badge_outlined,
//                       keyboardType: TextInputType.number,
//                       inputFormatters: [
//                         FilteringTextInputFormatter.digitsOnly,
//                       ],
//                       maxLength: 13,
//                     ),

//                     _buildField(
//                       controller: _phoneController,
//                       label: 'Phone Number',
//                       hint: '03XXXXXXXXX',
//                       icon: Icons.phone_outlined,
//                       keyboardType: TextInputType.phone,
//                       inputFormatters: [
//                         FilteringTextInputFormatter.digitsOnly,
//                       ],
//                       maxLength: 11,
//                     ),

//                     _buildField(
//                       controller: _emailController,
//                       label: 'Email',
//                       hint: 'example@gmail.com',
//                       icon: Icons.email_outlined,
//                       keyboardType: TextInputType.emailAddress,
//                     ),

//                     const Padding(
//                       padding: EdgeInsets.symmetric(vertical: 8),
//                       child: Divider(
//                         color: Color(0xFFEEEEEE),
//                       ),
//                     ),

//                     // TEACHING DETAILS
//                     const Text(
//                       'TEACHING DETAILS',
//                       style: TextStyle(
//                         fontSize: 13,
//                         fontWeight: FontWeight.bold,
//                         color: Color(0xFF139675),
//                         letterSpacing: 0.5,
//                       ),
//                     ),

//                     const SizedBox(height: 14),

//                     _buildField(
//                       controller: _qualificationController,
//                       label: 'Qualification',
//                       hint: 'Enter your qualification',
//                       icon: Icons.school_outlined,
//                       textCapitalization: TextCapitalization.words,
//                     ),

//                     _buildField(
//                       controller: _experienceController,
//                       label: 'Experience (years)',
//                       hint: 'Enter years of experience',
//                       icon: Icons.work_outline,
//                       keyboardType: TextInputType.number,
//                       inputFormatters: [
//                         FilteringTextInputFormatter.digitsOnly,
//                       ],
//                     ),

//                     // TEACHING MODE
//                     const Text(
//                       'Teaching Mode',
//                       style: TextStyle(
//                         fontSize: 13,
//                         color: Colors.black87,
//                         fontWeight: FontWeight.w500,
//                       ),
//                     ),

//                     const SizedBox(height: 8),

//                     // Material (not Container) so RadioListTile ink
//                     // splashes are visible and the warning goes away.
//                     Material(
//                       color: const Color(0xFFFAFAFA),
//                       clipBehavior: Clip.antiAlias,
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(10),
//                         side: const BorderSide(
//                           color: Color(0xFFE0E0E0),
//                         ),
//                       ),
//                       child: Column(
//                         children: [
//                           _buildTeachingModeOption(
//                             title: 'Visiting',
//                             subtitle: 'Tutor can visit the student',
//                             value: 'Visiting',
//                           ),
//                           const Divider(
//                             height: 1,
//                             color: Color(0xFFEAEAEA),
//                           ),
//                           _buildTeachingModeOption(
//                             title: 'Non-Visiting',
//                             subtitle: 'Student goes to tutor / online',
//                             value: 'Non-Visiting',
//                           ),
//                         ],
//                       ),
//                     ),

//                     // VISITING RADIUS
//                     if (_teachingMode == 'Visiting') ...[
//                       const SizedBox(height: 16),

//                       _buildField(
//                         controller: _radiusController,
//                         label: 'Radius (km)',
//                         hint: 'Enter visiting radius (whole number)',
//                         icon: Icons.location_on_outlined,
//                         keyboardType: TextInputType.number,
//                         inputFormatters: [
//                           FilteringTextInputFormatter.digitsOnly,
//                         ],
//                       ),

//                       // EXTENDED TEACHING RADIUS (optional)
//                       CheckboxListTile(
//                         contentPadding: EdgeInsets.zero,
//                         controlAffinity: ListTileControlAffinity.leading,
//                         activeColor: primaryColor,
//                         value: _teachOutsideRadius,
//                         onChanged: isLoading
//                             ? null
//                             : (value) {
//                                 setState(() {
//                                   _teachOutsideRadius = value ?? false;
//                                   if (!_teachOutsideRadius) {
//                                     _extendedRadiusController.clear();
//                                   }
//                                 });
//                               },
//                         title: const Text(
//                           'I Also Teach Outside My Radius',
//                           style: TextStyle(
//                             fontSize: 14,
//                             fontWeight: FontWeight.w600,
//                           ),
//                         ),
//                         subtitle: const Text(
//                           'Students outside your normal radius but within '
//                           'your extended radius can find you through Urgent '
//                           'Tutor Search. You agree to charge DOUBLE your '
//                           'normal teaching fee for them. Within your normal '
//                           'radius the normal fee always applies.',
//                           style: TextStyle(fontSize: 12),
//                         ),
//                       ),

//                       if (_teachOutsideRadius)
//                         _buildField(
//                           controller: _extendedRadiusController,
//                           label: 'Maximum Extended Radius (KM)',
//                           hint: 'Must be greater than your normal radius',
//                           icon: Icons.bolt_outlined,
//                           keyboardType: TextInputType.number,
//                           inputFormatters: [
//                             FilteringTextInputFormatter.digitsOnly,
//                           ],
//                         ),

//                       Container(
//                         width: double.infinity,
//                         padding: const EdgeInsets.all(12),
//                         margin: const EdgeInsets.only(bottom: 4),
//                         decoration: BoxDecoration(
//                           color: const Color(0xFFEFFAF6),
//                           borderRadius: BorderRadius.circular(10),
//                           border: Border.all(
//                             color: const Color(0xFFD5F0E7),
//                           ),
//                         ),
//                         child: Row(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             const Icon(
//                               Icons.location_on_outlined,
//                               size: 20,
//                               color: Color(0xFF139675),
//                             ),
//                             const SizedBox(width: 8),
//                             Expanded(
//                               child: Text(
//                                 'You will select your teaching location on the map before registration.',
//                                 style: TextStyle(
//                                   fontSize: 12,
//                                   color: Colors.grey[700],
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//                     ],

//                     // NON-VISITING INFORMATION
//                     if (_teachingMode == 'Non-Visiting')
//                       Container(
//                         width: double.infinity,
//                         padding: const EdgeInsets.all(12),
//                         margin: const EdgeInsets.only(top: 12),
//                         decoration: BoxDecoration(
//                           color: const Color(0xFFF3F4F6),
//                           borderRadius: BorderRadius.circular(10),
//                         ),
//                         child: const Row(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             Icon(
//                               Icons.info_outline,
//                               size: 20,
//                               color: Colors.grey,
//                             ),
//                             SizedBox(width: 8),
//                             Expanded(
//                               child: Text(
//                                 'No radius or map location is required for Non-Visiting tutors.',
//                                 style: TextStyle(
//                                   fontSize: 12,
//                                   color: Colors.black54,
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),

//                     const Padding(
//                       padding: EdgeInsets.symmetric(vertical: 8),
//                       child: Divider(
//                         color: Color(0xFFEEEEEE),
//                       ),
//                     ),

//                     // SECURITY
//                     const Text(
//                       'SECURITY',
//                       style: TextStyle(
//                         fontSize: 13,
//                         fontWeight: FontWeight.bold,
//                         color: Color(0xFF139675),
//                         letterSpacing: 0.5,
//                       ),
//                     ),

//                     const SizedBox(height: 14),

//                     _buildField(
//                       controller: _passwordController,
//                       label: 'Password',
//                       hint: 'Enter password',
//                       icon: Icons.lock_outline,
//                       isPassword: true,
//                       obscureText: _obscurePassword,
//                       onToggleVisibility: () {
//                         setState(() {
//                           _obscurePassword = !_obscurePassword;
//                         });
//                       },
//                     ),

//                     _buildField(
//                       controller: _confirmPasswordController,
//                       label: 'Confirm Password',
//                       hint: 'Confirm password',
//                       icon: Icons.lock_outline,
//                       isPassword: true,
//                       obscureText: _obscureConfirmPassword,
//                       onToggleVisibility: () {
//                         setState(() {
//                           _obscureConfirmPassword = !_obscureConfirmPassword;
//                         });
//                       },
//                     ),

//                     // PASSWORD REQUIREMENTS
//                     Container(
//                       width: double.infinity,
//                       padding: const EdgeInsets.all(12),
//                       decoration: BoxDecoration(
//                         color: const Color(0xFFF7F7F7),
//                         borderRadius: BorderRadius.circular(10),
//                       ),
//                       child: const Column(
//                         crossAxisAlignment: CrossAxisAlignment.start,
//                         children: [
//                           Text(
//                             'Password requirements:',
//                             style: TextStyle(
//                               fontWeight: FontWeight.bold,
//                               fontSize: 12,
//                             ),
//                           ),
//                           SizedBox(height: 6),
//                           Text('• At least 8 characters'),
//                           Text('• One uppercase letter (A-Z)'),
//                           Text('• One lowercase letter (a-z)'),
//                           Text('• One number (0-9)'),
//                           Text('• One special character (@, #, !, etc.)'),
//                         ],
//                       ),
//                     ),

//                     const SizedBox(height: 18),

//                     // REGISTER BUTTON
//                     SizedBox(
//                       width: double.infinity,
//                       height: 50,
//                       child: ElevatedButton(
//                         onPressed: isLoading ? null : _handleSignup,
//                         style: ElevatedButton.styleFrom(
//                           backgroundColor: primaryColor,
//                           disabledBackgroundColor:
//                               primaryColor.withOpacity(0.6),
//                           foregroundColor: Colors.white,
//                           elevation: 0,
//                           shape: RoundedRectangleBorder(
//                             borderRadius: BorderRadius.circular(10),
//                           ),
//                         ),
//                         child: isLoading
//                             ? const SizedBox(
//                                 height: 23,
//                                 width: 23,
//                                 child: CircularProgressIndicator(
//                                   strokeWidth: 2.5,
//                                   color: Colors.white,
//                                 ),
//                               )
//                             : const Text(
//                                 'Register',
//                                 style: TextStyle(
//                                   fontSize: 16,
//                                   fontWeight: FontWeight.bold,
//                                 ),
//                               ),
//                       ),
//                     ),

//                     const SizedBox(height: 16),

//                     // LOGIN
//                     Center(
//                       child: Row(
//                         mainAxisAlignment: MainAxisAlignment.center,
//                         children: [
//                           const Text(
//                             'Already have an account? ',
//                             style: TextStyle(
//                               color: Colors.black54,
//                               fontSize: 14,
//                             ),
//                           ),
//                           GestureDetector(
//                             onTap: isLoading
//                                 ? null
//                                 : () {
//                                     Navigator.pushReplacement(
//                                       context,
//                                       MaterialPageRoute(
//                                         builder: (_) => const LoginScreen(),
//                                       ),
//                                     );
//                                   },
//                             child: Text(
//                               'Log in',
//                               style: TextStyle(
//                                 color: primaryColor,
//                                 fontWeight: FontWeight.bold,
//                                 fontSize: 14,
//                               ),
//                             ),
//                           ),
//                         ],
//                       ),
//                     ),
//                   ],
//                 ),
//               ),

//               const SizedBox(height: 20),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }






























// // import 'dart:convert';

// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/LoginScreen.dart';
// // import 'package:house_of_tutor/MapLocationScreen.dart';
// // import 'package:house_of_tutor/services/api_client.dart';
// // import 'package:latlong2/latlong.dart';

// // class TutorSignupScreen extends StatefulWidget {
// //   const TutorSignupScreen({super.key});

// //   @override
// //   State<TutorSignupScreen> createState() => _TutorSignupScreenState();
// // }

// // class _TutorSignupScreenState extends State<TutorSignupScreen> {

// //   final _nameController = TextEditingController();
// //   final _cnicController = TextEditingController();
// //   final _phoneController = TextEditingController();
// //   final _emailController = TextEditingController();
// //   final _qualificationController = TextEditingController();
// //   final _radiusController = TextEditingController();
// //   final _experienceController = TextEditingController();
// //   final _passwordController = TextEditingController();
// //   final _confirmPasswordController = TextEditingController();

// //   // VARIABLES
// //   bool isLoading = false;
// //   bool _obscurePassword = true;
// //   bool _obscureConfirmPassword = true;

// //   String? _teachingMode;

// //   // DISPOSE
// //   @override
// //   void dispose() {
// //     _nameController.dispose();
// //     _cnicController.dispose();
// //     _phoneController.dispose();
// //     _emailController.dispose();
// //     _qualificationController.dispose();
// //     _radiusController.dispose();
// //     _experienceController.dispose();
// //     _passwordController.dispose();
// //     _confirmPasswordController.dispose();
// //     super.dispose();
// //   }

// //   // =============================================================
// //   // HANDLE SIGNUP
// //   // =============================================================

// //   Future<void> _handleSignup() async {
// //     if (isLoading) return;

// //     // ===========================================================
// //     // GET VALUES
// //     // ===========================================================

// //     final name = _nameController.text.trim();
// //     final email = _emailController.text.trim();
// //     final password = _passwordController.text.trim();
// //     final confirmPassword =
// //         _confirmPasswordController.text.trim();

// //     final phone = _phoneController.text.trim();
// //     final cnic = _cnicController.text.trim();

// //     final qualification =
// //         _qualificationController.text.trim();

// //     final radiusRaw =
// //         _radiusController.text.trim();

// //     final experienceRaw =
// //         _experienceController.text.trim();

// //     // ===========================================================
// //     // BASIC VALIDATION
// //     // ===========================================================

// //     if (name.isEmpty) {
// //       _showMessage('Please enter your full name');
// //       return;
// //     }

// //     if (cnic.isEmpty) {
// //       _showMessage('Please enter your CNIC');
// //       return;
// //     }

// //     if (email.isEmpty) {
// //       _showMessage('Please enter your email');
// //       return;
// //     }

// //     if (password.isEmpty) {
// //       _showMessage('Please enter your password');
// //       return;
// //     }

// //     if (qualification.isEmpty) {
// //       _showMessage('Please enter qualification');
// //       return;
// //     }

// //     // ===========================================================
// //     // TEACHING MODE VALIDATION
// //     // ===========================================================

// //     if (_teachingMode == null) {
// //       _showMessage('Please select Teaching Mode');
// //       return;
// //     }

// //     // ===========================================================
// //     // PASSWORD VALIDATION
// //     // ===========================================================

// //     if (password != confirmPassword) {
// //       _showMessage('Passwords do not match');
// //       return;
// //     }

// //     // ===========================================================
// //     // EXPERIENCE VALIDATION
// //     // ===========================================================

// //     final experience =
// //         int.tryParse(experienceRaw);

// //     if (experience == null || experience < 0) {
// //       _showMessage(
// //         'Please enter valid years of experience',
// //       );
// //       return;
// //     }

// //     // ===========================================================
// //     // RADIUS VALIDATION
// //     //
// //     // ONLY Visiting tutor needs radius.
// //     //
// //     // Non-Visiting:
// //     // Radius is not required.
// //     // Radius is not sent.
// //     // ===========================================================

// //     int? radius;

// //     if (_teachingMode == 'Visiting') {
// //       radius = int.tryParse(radiusRaw);

// //       if (radius == null || radius <= 0) {
// //         _showMessage(
// //           'Please enter a valid radius (km, whole number)',
// //         );
// //         return;
// //       }
// //     }

// //     // ===========================================================
// //     // START LOADING
// //     // ===========================================================

// //     setState(() {
// //       isLoading = true;
// //     });

// //     // ===========================================================
// //     // LOCATION VARIABLE
// //     //
// //     // Only Visiting tutor will use this.
// //     // ===========================================================

// //     LatLng? selectedLocation;

// //     // ===========================================================
// //     // VISITING TUTOR
// //     //
// //     // Open Map Screen.
// //     //
// //     // User selects latitude and longitude.
// //     // ===========================================================

// //     if (_teachingMode == 'Visiting') {
// //       try {
// //         selectedLocation =
// //             await Navigator.push<LatLng>(
// //           context,
// //           MaterialPageRoute(
// //             builder: (_) =>
// //                 const MapLocationScreen(),
// //           ),
// //         );
// //       } catch (e) {
// //         if (mounted) {
// //           setState(() {
// //             isLoading = false;
// //           });

// //           _showMessage(
// //             'Could not open location map: $e',
// //           );
// //         }

// //         return;
// //       }

// //       // =========================================================
// //       // CHECK MAP RESULT
// //       // =========================================================

// //       if (!mounted) return;

// //       if (selectedLocation == null) {
// //         setState(() {
// //           isLoading = false;
// //         });

// //         _showMessage(
// //           'Please select your location',
// //         );

// //         return;
// //       }
// //     }

// //     // ===========================================================
// //     // REGISTER USER
// //     // ===========================================================

// //     try {
// //       // =========================================================
// //       // CREATE REGISTRATION BODY
// //       // =========================================================

// //       final Map<String, dynamic> registrationBody = {
// //         'fullName': name,
// //         'email': email,
// //         'phone': phone.isEmpty ? '—' : phone,
// //         'cnic': cnic,
// //         'password': password,
// //         'role': 'Tutor',

// //         'qualification': qualification,
// //         'experience': experience,

// //         // Backend requires:
// //         // Visiting / Non-Visiting
// //         'teachingMode': _teachingMode,
// //       };

// //       // =========================================================
// //       // IMPORTANT:
// //       //
// //       // Only send radius for Visiting tutor.
// //       //
// //       // Non-Visiting does NOT send radius.
// //       // =========================================================

// //       if (_teachingMode == 'Visiting') {
// //         registrationBody['radius'] = radius;
// //       }

// //       // =========================================================
// //       // CALL REGISTER API
// //       // =========================================================

// //       final reg = await ApiClient.post(
// //         '/api/Auth/register',
// //         registrationBody,
// //         auth: false,
// //       );

// //       if (!mounted) return;

// //       // =========================================================
// //       // CHECK REGISTER RESPONSE
// //       // =========================================================

// //       if (reg.statusCode < 200 ||
// //           reg.statusCode >= 300) {
// //         final msg =
// //             ApiClient.messageFromBody(reg.body) ??
// //                 'Registration failed';

// //         _showMessage(msg);

// //         setState(() {
// //           isLoading = false;
// //         });

// //         return;
// //       }

// //       // =========================================================
// //       // PARSE RESPONSE
// //       // =========================================================

// //       Map<String, dynamic> regData;

// //       try {
// //         regData = jsonDecode(
// //           utf8.decode(reg.bodyBytes),
// //         ) as Map<String, dynamic>;
// //       } catch (e) {
// //         _showMessage(
// //           'Invalid registration response from server',
// //         );

// //         setState(() {
// //           isLoading = false;
// //         });

// //         return;
// //       }

// //       // =========================================================
// //       // GET USER ID
// //       // =========================================================

// //       final userIdValue = regData['userId'];

// //       if (userIdValue == null) {
// //         _showMessage(
// //           'Registration successful, but user ID was not returned.',
// //         );

// //         setState(() {
// //           isLoading = false;
// //         });

// //         return;
// //       }

// //       final int? userId =
// //           int.tryParse(
// //         userIdValue.toString(),
// //       );

// //       if (userId == null || userId <= 0) {
// //         _showMessage(
// //           'Invalid user ID returned by server.',
// //         );

// //         setState(() {
// //           isLoading = false;
// //         });

// //         return;
// //       }

// //       // ===========================================================
// //       // SAVE LOCATION
// //       //
// //       // ONLY FOR VISITING TUTOR
// //       //
// //       // Non-Visiting tutor:
// //       // No location API call.
// //       // Latitude remains NULL.
// //       // Longitude remains NULL.
// //       // Location remains NULL.
// //       // ===========================================================

// //       if (_teachingMode == 'Visiting' &&
// //           selectedLocation != null) {
// //         final locationResponse =
// //             await ApiClient.post(
// //           '/api/Auth/update-location',
// //           {
// //             'userId': userId,
// //             'latitude':
// //                 selectedLocation.latitude,
// //             'longitude':
// //                 selectedLocation.longitude,
// //           },
// //           auth: false,
// //         );

// //         if (!mounted) return;

// //         // =========================================================
// //         // CHECK LOCATION RESPONSE
// //         // =========================================================

// //         if (locationResponse.statusCode < 200 ||
// //             locationResponse.statusCode >= 300) {
// //           final msg =
// //               ApiClient.messageFromBody(
// //                     locationResponse.body,
// //                   ) ??
// //                   'Could not save tutor location';

// //           _showMessage(msg);

// //           setState(() {
// //             isLoading = false;
// //           });

// //           return;
// //         }
// //       }

// //       // ===========================================================
// //       // SUCCESS
// //       // ===========================================================

// //       _showMessage(
// //         'Account created successfully. Please log in.',
// //       );

// //       await Future.delayed(
// //         const Duration(milliseconds: 700),
// //       );

// //       if (!mounted) return;

// //       // ===========================================================
// //       // GO TO LOGIN
// //       // ===========================================================

// //       Navigator.pushAndRemoveUntil(
// //         context,
// //         MaterialPageRoute(
// //           builder: (_) => const LoginScreen(),
// //         ),
// //         (route) => false,
// //       );
// //     } catch (e) {
// //       if (!mounted) return;

// //       _showMessage(
// //         'Network error: $e',
// //       );
// //     } finally {
// //       if (mounted) {
// //         setState(() {
// //           isLoading = false;
// //         });
// //       }
// //     }
// //   }

// //   // =============================================================
// //   // SHOW MESSAGE
// //   // =============================================================

// //   void _showMessage(String message) {
// //     if (!mounted) return;

// //     ScaffoldMessenger.of(context)
// //       ..hideCurrentSnackBar()
// //       ..showSnackBar(
// //         SnackBar(
// //           content: Text(message),
// //           behavior: SnackBarBehavior.floating,
// //         ),
// //       );
// //   }

// //   // =============================================================
// //   // BUILD
// //   // =============================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     const primaryColor =
// //         Color(0xFF139675);

// //     return Scaffold(
// //       backgroundColor:
// //           const Color(0xFFF7F7F7),

// //       body: SafeArea(
// //         child: SingleChildScrollView(
// //           padding:
// //               const EdgeInsets.symmetric(
// //             horizontal: 20,
// //             vertical: 12,
// //           ),

// //           child: Column(
// //             children: [
// //               const SizedBox(height: 10),

// //               // =================================================
// //               // HEADER
// //               // =================================================

// //               Column(
// //                 children: [
// //                   Image.asset(
// //                     'assets/images/logo.png',
// //                     height: 70,
// //                   ),

// //                   const SizedBox(height: 12),

// //                   const Text(
// //                     'Create Tutor Account',
// //                     style: TextStyle(
// //                       fontSize: 22,
// //                       fontWeight:
// //                           FontWeight.bold,
// //                       color: Colors.black87,
// //                     ),
// //                   ),

// //                   const SizedBox(height: 6),

// //                   const Text(
// //                     'Set up your profile to start teaching on the platform',
// //                     textAlign:
// //                         TextAlign.center,
// //                     style: TextStyle(
// //                       fontSize: 14,
// //                       color: Colors.grey,
// //                     ),
// //                   ),
// //                 ],
// //               ),

// //               const SizedBox(height: 20),

// //               // =================================================
// //               // MAIN CARD
// //               // =================================================

// //               Container(
// //                 padding:
// //                     const EdgeInsets.all(20),

// //                 decoration:
// //                     BoxDecoration(
// //                   color: Colors.white,
// //                   borderRadius:
// //                       BorderRadius.circular(16),

// //                   boxShadow: [
// //                     BoxShadow(
// //                       color: Colors.black
// //                           .withOpacity(0.05),
// //                       blurRadius: 10,
// //                       offset:
// //                           const Offset(0, 4),
// //                     ),
// //                   ],
// //                 ),

// //                 child: Column(
// //                   crossAxisAlignment:
// //                       CrossAxisAlignment.start,

// //                   children: [
// //                     // =================================================
// //                     // PERSONAL DETAILS
// //                     // =================================================

// //                     const Text(
// //                       'PERSONAL DETAILS',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight:
// //                             FontWeight.bold,
// //                         color: primaryColor,
// //                         letterSpacing: 0.5,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 14),

// //                     _buildField(
// //                       controller:
// //                           _nameController,
// //                       label: 'Full Name',
// //                       hint: 'Full Name',
// //                       icon:
// //                           Icons.person_outline,
// //                       primaryColor:
// //                           primaryColor,
// //                     ),

// //                     _buildField(
// //                       controller:
// //                           _cnicController,
// //                       label: 'CNIC',
// //                       hint: 'CNIC',
// //                       icon:
// //                           Icons.badge_outlined,
// //                       primaryColor:
// //                           primaryColor,
// //                     ),

// //                     _buildField(
// //                       controller:
// //                           _phoneController,
// //                       label: 'Phone',
// //                       hint: 'Phone',
// //                       icon:
// //                           Icons.phone_outlined,
// //                       primaryColor:
// //                           primaryColor,
// //                       keyboardType:
// //                           TextInputType.phone,
// //                     ),

// //                     _buildField(
// //                       controller:
// //                           _emailController,
// //                       label: 'Email',
// //                       hint: 'Email',
// //                       icon:
// //                           Icons.email_outlined,
// //                       primaryColor:
// //                           primaryColor,
// //                       keyboardType:
// //                           TextInputType
// //                               .emailAddress,
// //                     ),

// //                     const Padding(
// //                       padding:
// //                           EdgeInsets.symmetric(
// //                         vertical: 8,
// //                       ),
// //                       child: Divider(
// //                         color:
// //                             Color(0xFFEEEEEE),
// //                       ),
// //                     ),

// //                     const SizedBox(height: 4),

// //                     // =================================================
// //                     // TEACHING DETAILS
// //                     // =================================================

// //                     const Text(
// //                       'TEACHING DETAILS',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight:
// //                             FontWeight.bold,
// //                         color: primaryColor,
// //                         letterSpacing: 0.5,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 14),

// //                     _buildField(
// //                       controller:
// //                           _qualificationController,
// //                       label: 'Qualification',
// //                       hint: 'Qualification',
// //                       icon:
// //                           Icons.school_outlined,
// //                       primaryColor:
// //                           primaryColor,
// //                     ),

// //                     // =================================================
// //                     // EXPERIENCE
// //                     //
// //                     // Experience is ALWAYS shown.
// //                     // =================================================

// //                     _buildField(
// //                       controller:
// //                           _experienceController,
// //                       label:
// //                           'Experience (years)',
// //                       hint: 'Experience',
// //                       icon:
// //                           Icons.work_outline,
// //                       primaryColor:
// //                           primaryColor,
// //                       keyboardType:
// //                           TextInputType.number,
// //                     ),

// //                     // =================================================
// //                     // TEACHING MODE
// //                     // =================================================

// //                     const Text(
// //                       'Teaching Mode',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         color: Colors.black87,
// //                         fontWeight:
// //                             FontWeight.w500,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 8),

// //                     Container(
// //                       decoration:
// //                           BoxDecoration(
// //                         color:
// //                             const Color(
// //                           0xFFFAFAFA,
// //                         ),
// //                         borderRadius:
// //                             BorderRadius
// //                                 .circular(10),
// //                         border: Border.all(
// //                           color:
// //                               const Color(
// //                             0xFFE0E0E0,
// //                           ),
// //                         ),
// //                       ),

// //                       child: Column(
// //                         children: [
// //                           // =============================================
// //                           // VISITING
// //                           // =============================================

// //                           RadioListTile<String>(
// //                             value: 'Visiting',
// //                             groupValue:
// //                                 _teachingMode,
// //                             activeColor:
// //                                 primaryColor,

// //                             title:
// //                                 const Text(
// //                               'Visiting',
// //                               style:
// //                                   TextStyle(
// //                                 fontSize: 14,
// //                               ),
// //                             ),

// //                             subtitle:
// //                                 const Text(
// //                               'Tutor can visit the student',
// //                               style:
// //                                   TextStyle(
// //                                 fontSize: 12,
// //                                 color:
// //                                     Colors.grey,
// //                               ),
// //                             ),

// //                             onChanged:
// //                                 isLoading
// //                                     ? null
// //                                     : (value) {
// //                                         setState(
// //                                           () {
// //                                             _teachingMode =
// //                                                 value;
// //                                           },
// //                                         );
// //                                       },
// //                           ),

// //                           const Divider(
// //                             height: 1,
// //                             color:
// //                                 Color(0xFFEAEAEA),
// //                           ),

// //                           // =============================================
// //                           // NON-VISITING
// //                           // =============================================

// //                           RadioListTile<String>(
// //                             value:
// //                                 'Non-Visiting',
// //                             groupValue:
// //                                 _teachingMode,
// //                             activeColor:
// //                                 primaryColor,

// //                             title:
// //                                 const Text(
// //                               'Non-Visiting',
// //                               style:
// //                                   TextStyle(
// //                                 fontSize: 14,
// //                               ),
// //                             ),

// //                             subtitle:
// //                                 const Text(
// //                               'Student goes to tutor / online',
// //                               style:
// //                                   TextStyle(
// //                                 fontSize: 12,
// //                                 color:
// //                                     Colors.grey,
// //                               ),
// //                             ),

// //                             onChanged:
// //                                 isLoading
// //                                     ? null
// //                                     : (value) {
// //                                         setState(
// //                                           () {
// //                                             _teachingMode =
// //                                                 value;

// //                                             // =================================================
// //                                             // IMPORTANT:
// //                                             // Clear radius when changing to Non-Visiting.
// //                                             //
// //                                             // This prevents old radius value from
// //                                             // accidentally being used later.
// //                                             // =================================================

// //                                             if (value ==
// //                                                 'Non-Visiting') {
// //                                               _radiusController
// //                                                   .clear();
// //                                             }
// //                                           },
// //                                         );
// //                                       },
// //                           ),
// //                         ],
// //                       ),
// //                     ),

// //                     // =================================================
// //                     // RADIUS
// //                     //
// //                     // ONLY SHOW FOR VISITING
// //                     // =================================================

// //                     if (_teachingMode ==
// //                         'Visiting') ...[
// //                       const SizedBox(height: 16),

// //                       _buildField(
// //                         controller:
// //                             _radiusController,
// //                         label:
// //                             'Radius (km)',
// //                         hint: 'Radius',
// //                         icon: Icons
// //                             .location_on_outlined,
// //                         primaryColor:
// //                             primaryColor,
// //                         keyboardType:
// //                             TextInputType.number,
// //                       ),

// //                       // ===============================================
// //                       // LOCATION INFORMATION
// //                       // ===============================================

// //                       Container(
// //                         width:
// //                             double.infinity,
// //                         padding:
// //                             const EdgeInsets
// //                                 .all(12),
// //                         margin:
// //                             const EdgeInsets
// //                                 .only(
// //                           bottom: 4,
// //                         ),
// //                         decoration:
// //                             BoxDecoration(
// //                           color:
// //                               const Color(
// //                             0xFFEFFAF6,
// //                           ),
// //                           borderRadius:
// //                               BorderRadius
// //                                   .circular(
// //                             10,
// //                           ),
// //                           border:
// //                               Border.all(
// //                             color:
// //                                 const Color(
// //                               0xFFD5F0E7,
// //                             ),
// //                           ),
// //                         ),
// //                         child: Row(
// //                           crossAxisAlignment:
// //                               CrossAxisAlignment
// //                                   .start,
// //                           children: [
// //                             const Icon(
// //                               Icons
// //                                   .location_on_outlined,
// //                               size: 20,
// //                               color:
// //                                   primaryColor,
// //                             ),
// //                             const SizedBox(
// //                               width: 8,
// //                             ),
// //                             Expanded(
// //                               child: Text(
// //                                 'After registration, you will select your teaching location on the map.',
// //                                 style:
// //                                     TextStyle(
// //                                   fontSize: 12,
// //                                   color:
// //                                       Colors.grey[
// //                                           700],
// //                                 ),
// //                               ),
// //                             ),
// //                           ],
// //                         ),
// //                       ),
// //                     ],

// //                     // =================================================
// //                     // SECURITY DIVIDER
// //                     // =================================================

// //                     const Padding(
// //                       padding:
// //                           EdgeInsets.symmetric(
// //                         vertical: 8,
// //                       ),
// //                       child: Divider(
// //                         color:
// //                             Color(0xFFEEEEEE),
// //                       ),
// //                     ),

// //                     const SizedBox(height: 4),

// //                     // =================================================
// //                     // SECURITY
// //                     // =================================================

// //                     const Text(
// //                       'SECURITY',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight:
// //                             FontWeight.bold,
// //                         color: primaryColor,
// //                         letterSpacing: 0.5,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 14),

// //                     // =================================================
// //                     // PASSWORD
// //                     // =================================================

// //                     _buildField(
// //                       controller:
// //                           _passwordController,
// //                       label: 'Password',
// //                       hint: 'Password',
// //                       icon:
// //                           Icons.lock_outline,
// //                       isPassword: true,
// //                       obscureText:
// //                           _obscurePassword,

// //                       onToggleVisibility:
// //                           () {
// //                         setState(() {
// //                           _obscurePassword =
// //                               !_obscurePassword;
// //                         });
// //                       },

// //                       primaryColor:
// //                           primaryColor,
// //                     ),

// //                     // =================================================
// //                     // CONFIRM PASSWORD
// //                     // =================================================

// //                     _buildField(
// //                       controller:
// //                           _confirmPasswordController,
// //                       label:
// //                           'Confirm Password',
// //                       hint:
// //                           'Confirm Password',
// //                       icon:
// //                           Icons.lock_outline,
// //                       isPassword: true,
// //                       obscureText:
// //                           _obscureConfirmPassword,

// //                       onToggleVisibility:
// //                           () {
// //                         setState(() {
// //                           _obscureConfirmPassword =
// //                               !_obscureConfirmPassword;
// //                         });
// //                       },

// //                       primaryColor:
// //                           primaryColor,
// //                     ),

// //                     const SizedBox(height: 10),

// //                     // =================================================
// //                     // REGISTER BUTTON
// //                     // =================================================

// //                     SizedBox(
// //                       width:
// //                           double.infinity,
// //                       height: 50,

// //                       child: isLoading
// //                           ? const Center(
// //                               child:
// //                                   CircularProgressIndicator(
// //                                 valueColor:
// //                                     AlwaysStoppedAnimation<
// //                                         Color>(
// //                                   primaryColor,
// //                                 ),
// //                               ),
// //                             )
// //                           : ElevatedButton(
// //                               onPressed:
// //                                   _handleSignup,

// //                               style:
// //                                   ElevatedButton
// //                                       .styleFrom(
// //                                 backgroundColor:
// //                                     primaryColor,
// //                                 foregroundColor:
// //                                     Colors.white,
// //                                 elevation: 0,

// //                                 shape:
// //                                     RoundedRectangleBorder(
// //                                   borderRadius:
// //                                       BorderRadius
// //                                           .circular(
// //                                     10,
// //                                   ),
// //                                 ),
// //                               ),

// //                               child:
// //                                   const Text(
// //                                 'Register',
// //                                 style:
// //                                     TextStyle(
// //                                   fontSize: 16,
// //                                   fontWeight:
// //                                       FontWeight
// //                                           .bold,
// //                                 ),
// //                               ),
// //                             ),
// //                     ),

// //                     const SizedBox(height: 12),

// //                     // =================================================
// //                     // LOGIN
// //                     // =================================================

// //                     Center(
// //                       child: Row(
// //                         mainAxisAlignment:
// //                             MainAxisAlignment
// //                                 .center,
// //                         children: [
// //                           const Text(
// //                             'Already have an account? ',
// //                             style: TextStyle(
// //                               color:
// //                                   Colors.black54,
// //                               fontSize: 14,
// //                             ),
// //                           ),

// //                           GestureDetector(
// //                             onTap: isLoading
// //                                 ? null
// //                                 : () {
// //                                     Navigator
// //                                         .pushReplacement(
// //                                       context,
// //                                       MaterialPageRoute(
// //                                         builder:
// //                                             (_) =>
// //                                                 const LoginScreen(),
// //                                       ),
// //                                     );
// //                                   },

// //                             child:
// //                                 const Text(
// //                               'Log in',
// //                               style:
// //                                   TextStyle(
// //                                 color:
// //                                     primaryColor,
// //                                 fontWeight:
// //                                     FontWeight
// //                                         .bold,
// //                                 fontSize: 14,
// //                               ),
// //                             ),
// //                           ),
// //                         ],
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),

// //               const SizedBox(height: 20),
// //             ],
// //           ),
// //         ),
// //       ),
// //     );
// //   }

// //   // =============================================================
// //   // TEXT FIELD
// //   // =============================================================

// //   Widget _buildField({
// //     required TextEditingController controller,
// //     required String label,
// //     required String hint,
// //     required IconData icon,

// //     bool isPassword = false,
// //     bool obscureText = false,

// //     VoidCallback? onToggleVisibility,

// //     TextInputType? keyboardType,

// //     required Color primaryColor,
// //   }) {
// //     return Padding(
// //       padding:
// //           const EdgeInsets.only(bottom: 16),

// //       child: Column(
// //         crossAxisAlignment:
// //             CrossAxisAlignment.start,

// //         children: [
// //           Text(
// //             label,
// //             style: const TextStyle(
// //               fontSize: 13,
// //               color: Colors.black87,
// //               fontWeight:
// //                   FontWeight.w500,
// //             ),
// //           ),

// //           const SizedBox(height: 6),

// //           TextField(
// //             controller: controller,

// //             obscureText: isPassword
// //                 ? obscureText
// //                 : false,

// //             keyboardType: keyboardType,

// //             decoration:
// //                 InputDecoration(
// //               hintText: hint,

// //               hintStyle:
// //                   const TextStyle(
// //                 color: Colors.black38,
// //                 fontSize: 14,
// //               ),

// //               prefixIcon: Icon(
// //                 icon,
// //                 color: Colors.grey,
// //               ),

// //               suffixIcon: isPassword
// //                   ? IconButton(
// //                       icon: Icon(
// //                         obscureText
// //                             ? Icons
// //                                 .visibility_outlined
// //                             : Icons
// //                                 .visibility_off_outlined,
// //                         color:
// //                             Colors.grey,
// //                       ),
// //                       onPressed:
// //                           onToggleVisibility,
// //                     )
// //                   : null,

// //               filled: true,

// //               fillColor:
// //                   const Color(0xFFFAFAFA),

// //               contentPadding:
// //                   const EdgeInsets
// //                       .symmetric(
// //                 vertical: 14,
// //                 horizontal: 12,
// //               ),

// //               enabledBorder:
// //                   OutlineInputBorder(
// //                 borderRadius:
// //                     BorderRadius
// //                         .circular(10),

// //                 borderSide:
// //                     const BorderSide(
// //                   color:
// //                       Color(0xFFE0E0E0),
// //                   width: 1,
// //                 ),
// //               ),

// //               focusedBorder:
// //                   OutlineInputBorder(
// //                 borderRadius:
// //                     BorderRadius
// //                         .circular(10),

// //                 borderSide:
// //                     BorderSide(
// //                   color: primaryColor,
// //                   width: 1.5,
// //                 ),
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }
// // }






















// // import 'dart:convert';

// // import 'package:flutter/material.dart';
// // import 'package:flutter/services.dart';
// // import 'package:house_of_tutor/LoginScreen.dart';
// // import 'package:house_of_tutor/MapLocationScreen.dart';
// // import 'package:house_of_tutor/services/api_client.dart';
// // import 'package:latlong2/latlong.dart';

// // class TutorSignupScreen extends StatefulWidget {
// //   const TutorSignupScreen({super.key});

// //   @override
// //   State<TutorSignupScreen> createState() => _TutorSignupScreenState();
// // }

// // class _TutorSignupScreenState extends State<TutorSignupScreen> {
// //   // =====================================================
// //   // CONTROLLERS
// //   // =====================================================

// //   final TextEditingController _nameController = TextEditingController();
// //   final TextEditingController _cnicController = TextEditingController();
// //   final TextEditingController _phoneController = TextEditingController();
// //   final TextEditingController _emailController = TextEditingController();
// //   final TextEditingController _qualificationController =
// //       TextEditingController();
// //   final TextEditingController _radiusController = TextEditingController();
// //   final TextEditingController _experienceController = TextEditingController();
// //   final TextEditingController _passwordController = TextEditingController();
// //   final TextEditingController _confirmPasswordController =
// //       TextEditingController();

// //   // =====================================================
// //   // VARIABLES
// //   // =====================================================

// //   bool isLoading = false;
// //   bool _obscurePassword = true;
// //   bool _obscureConfirmPassword = true;

// //   String? _teachingMode;

// //   final Color primaryColor = const Color(0xFF139675);

// //   // =====================================================
// //   // DISPOSE
// //   // =====================================================

// //   @override
// //   void dispose() {
// //     _nameController.dispose();
// //     _cnicController.dispose();
// //     _phoneController.dispose();
// //     _emailController.dispose();
// //     _qualificationController.dispose();
// //     _radiusController.dispose();
// //     _experienceController.dispose();
// //     _passwordController.dispose();
// //     _confirmPasswordController.dispose();

// //     super.dispose();
// //   }

// //   // =====================================================
// //   // SHOW MESSAGE
// //   // =====================================================

// //   void _showMessage(String message) {
// //     if (!mounted) return;

// //     ScaffoldMessenger.of(context)
// //       ..hideCurrentSnackBar()
// //       ..showSnackBar(
// //         SnackBar(
// //           content: Text(message),
// //           behavior: SnackBarBehavior.floating,
// //           backgroundColor: const Color(0xFF333333),
// //         ),
// //       );
// //   }

// //   // =====================================================
// //   // READ REAL ERROR FROM SERVER
// //   // Handles both:
// //   //  - ASP.NET validation: { "errors": { "radius": ["..."] } }
// //   //  - Controller errors:  { "message": "..." }
// //   // =====================================================

// //   String? _extractServerError(String body) {
// //     try {
// //       final decoded = jsonDecode(body);

// //       if (decoded is Map) {
// //         final errors = decoded['errors'];

// //         if (errors is Map && errors.isNotEmpty) {
// //           final messages = errors.values
// //               .expand((e) => e is List ? e : [e])
// //               .map((e) => e.toString())
// //               .toList();

// //           if (messages.isNotEmpty) {
// //             return messages.join('\n');
// //           }
// //         }

// //         final message = decoded['message'];

// //         if (message is String && message.trim().isNotEmpty) {
// //           return message;
// //         }
// //       }
// //     } catch (_) {}

// //     return null;
// //   }

// //   // =====================================================
// //   // PASSWORD VALIDATION
// //   // =====================================================

// //   String? _validatePassword(String password) {
// //     if (password.length < 8) {
// //       return 'Password must contain at least 8 characters.';
// //     }

// //     if (!RegExp(r'[A-Z]').hasMatch(password)) {
// //       return 'Password must contain at least one capital letter.';
// //     }

// //     if (!RegExp(r'[a-z]').hasMatch(password)) {
// //       return 'Password must contain at least one small letter.';
// //     }

// //     if (!RegExp(r'[0-9]').hasMatch(password)) {
// //       return 'Password must contain at least one number.';
// //     }

// //     if (!RegExp(r'[^a-zA-Z0-9]').hasMatch(password)) {
// //       return 'Password must contain at least one special character.';
// //     }

// //     return null;
// //   }

// //   // =====================================================
// //   // VALIDATE FORM
// //   // =====================================================

// //   bool _validateForm() {
// //     final name = _nameController.text.trim();
// //     final email = _emailController.text.trim();
// //     final cnic = _cnicController.text.trim();
// //     final phone = _phoneController.text.trim();
// //     final qualification = _qualificationController.text.trim();
// //     final experienceRaw = _experienceController.text.trim();
// //     final radiusRaw = _radiusController.text.trim();

// //     // Do not trim passwords.
// //     final password = _passwordController.text;
// //     final confirmPassword = _confirmPasswordController.text;

// //     // NAME
// //     if (name.isEmpty) {
// //       _showMessage('Please enter your full name.');
// //       return false;
// //     }

// //     // CNIC
// //     if (cnic.isEmpty) {
// //       _showMessage('Please enter your CNIC.');
// //       return false;
// //     }

// //     if (!RegExp(r'^[0-9]{13}$').hasMatch(cnic)) {
// //       _showMessage('CNIC must contain exactly 13 digits.');
// //       return false;
// //     }

// //     // PHONE
// //     if (phone.isEmpty) {
// //       _showMessage('Please enter your phone number.');
// //       return false;
// //     }

// //     if (!RegExp(r'^[0-9]{11}$').hasMatch(phone)) {
// //       _showMessage('Phone number must contain exactly 11 digits.');
// //       return false;
// //     }

// //     // EMAIL
// //     if (email.isEmpty) {
// //       _showMessage('Please enter your email.');
// //       return false;
// //     }

// //     if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
// //       _showMessage('Please enter a valid email address.');
// //       return false;
// //     }

// //     // QUALIFICATION
// //     if (qualification.isEmpty) {
// //       _showMessage('Please enter your qualification.');
// //       return false;
// //     }

// //     // TEACHING MODE
// //     if (_teachingMode == null) {
// //       _showMessage('Please select Teaching Mode.');
// //       return false;
// //     }

// //     // EXPERIENCE
// //     if (experienceRaw.isEmpty) {
// //       _showMessage('Please enter your experience.');
// //       return false;
// //     }

// //     final experience = int.tryParse(experienceRaw);

// //     if (experience == null || experience < 0) {
// //       _showMessage('Please enter valid years of experience.');
// //       return false;
// //     }

// //     // RADIUS (only Visiting tutors)
// //     // Backend DTO uses int?, so radius must be a whole number.
// //     if (_teachingMode == 'Visiting') {
// //       if (radiusRaw.isEmpty) {
// //         _showMessage('Please enter your teaching radius.');
// //         return false;
// //       }

// //       final radius = int.tryParse(radiusRaw);

// //       if (radius == null || radius <= 0) {
// //         _showMessage('Radius must be a whole number greater than 0.');
// //         return false;
// //       }
// //     }

// //     // PASSWORD
// //     if (password.isEmpty) {
// //       _showMessage('Please enter your password.');
// //       return false;
// //     }

// //     final passwordError = _validatePassword(password);

// //     if (passwordError != null) {
// //       _showMessage(passwordError);
// //       return false;
// //     }

// //     // CONFIRM PASSWORD
// //     if (confirmPassword.isEmpty) {
// //       _showMessage('Please confirm your password.');
// //       return false;
// //     }

// //     if (password != confirmPassword) {
// //       _showMessage('Passwords do not match.');
// //       return false;
// //     }

// //     return true;
// //   }

// //   // =====================================================
// //   // HANDLE SIGNUP
// //   // =====================================================

// //   Future<void> _handleSignup() async {
// //     if (isLoading) return;

// //     // STEP 1: VALIDATE FORM
// //     if (!_validateForm()) return;

// //     setState(() {
// //       isLoading = true;
// //     });

// //     try {
// //       // =====================================================
// //       // STEP 2: SELECT LOCATION (Visiting tutors only)
// //       // =====================================================

// //       LatLng? selectedLocation;

// //       if (_teachingMode == 'Visiting') {
// //         selectedLocation = await Navigator.push<LatLng>(
// //           context,
// //           MaterialPageRoute(
// //             builder: (_) => const MapLocationScreen(),
// //           ),
// //         );

// //         if (!mounted) return;

// //         if (selectedLocation == null) {
// //           _showMessage('Please select your teaching location.');
// //           return;
// //         }
// //       }

// //       // =====================================================
// //       // STEP 3: GET FORM VALUES
// //       // =====================================================

// //       final String name = _nameController.text.trim();
// //       final String email = _emailController.text.trim().toLowerCase();
// //       final String phone = _phoneController.text.trim();
// //       final String cnic = _cnicController.text.trim();
// //       final String qualification = _qualificationController.text.trim();
// //       final int experience = int.parse(_experienceController.text.trim());
// //       final String password = _passwordController.text;

// //       // =====================================================
// //       // STEP 4: PREPARE REGISTRATION BODY
// //       // =====================================================

// //       final Map<String, dynamic> registrationBody = {
// //         'fullName': name,
// //         'email': email,
// //         'phone': phone,
// //         'cnic': cnic,
// //         'password': password,
// //         'role': 'Tutor',
// //         'qualification': qualification,
// //         'experience': experience,
// //         'teachingMode': _teachingMode,
// //       };

// //       // =====================================================
// //       // STEP 5: RADIUS + LOCATION (Visiting only)
// //       // radius MUST be int (backend DTO is int?)
// //       // location is sent with register because update-location
// //       // needs a token, and no token exists before login.
// //       // =====================================================

// //       if (_teachingMode == 'Visiting' && selectedLocation != null) {
// //         registrationBody['radius'] =
// //             int.parse(_radiusController.text.trim());
// //         registrationBody['latitude'] = selectedLocation.latitude;
// //         registrationBody['longitude'] = selectedLocation.longitude;
// //       }

// //       // =====================================================
// //       // STEP 6: CALL REGISTER API
// //       // =====================================================

// //       final reg = await ApiClient.post(
// //         '/api/Auth/register',
// //         registrationBody,
// //         auth: false,
// //       );

// //       if (!mounted) return;

// //       debugPrint('Register Status: ${reg.statusCode}');
// //       debugPrint('Register Body: ${reg.body}');

// //       // =====================================================
// //       // STEP 7: CHECK REGISTRATION RESPONSE
// //       // =====================================================

// //       if (reg.statusCode != 200) {
// //         final message = _extractServerError(reg.body) ??
// //             ApiClient.messageFromBody(reg.body) ??
// //             'Registration failed. Please try again.';

// //         _showMessage(message);
// //         return;
// //       }

// //       // =====================================================
// //       // STEP 8: PARSE RESPONSE
// //       // =====================================================

// //       final dynamic decoded = jsonDecode(
// //         utf8.decode(reg.bodyBytes),
// //       );

// //       if (decoded is! Map<String, dynamic>) {
// //         _showMessage('Invalid registration response from server.');
// //         return;
// //       }

// //       // =====================================================
// //       // STEP 9: SUCCESS
// //       // =====================================================

// //       _showMessage(
// //         'Tutor account created successfully. Your account is pending Admin approval.',
// //       );

// //       await Future.delayed(const Duration(milliseconds: 900));

// //       if (!mounted) return;

// //       // =====================================================
// //       // STEP 10: GO TO LOGIN
// //       // =====================================================

// //       Navigator.pushAndRemoveUntil(
// //         context,
// //         MaterialPageRoute(
// //           builder: (_) => const LoginScreen(),
// //         ),
// //         (route) => false,
// //       );
// //     } catch (e) {
// //       debugPrint('Register Exception: $e');

// //       if (mounted) {
// //         _showMessage('Network error: $e');
// //       }
// //     } finally {
// //       if (mounted) {
// //         setState(() {
// //           isLoading = false;
// //         });
// //       }
// //     }
// //   }

// //   // =====================================================
// //   // TEACHING MODE OPTION
// //   // =====================================================

// //   Widget _buildTeachingModeOption({
// //     required String title,
// //     required String subtitle,
// //     required String value,
// //   }) {
// //     final bool selected = _teachingMode == value;

// //     return RadioListTile<String>(
// //       value: value,
// //       groupValue: _teachingMode,
// //       activeColor: primaryColor,
// //       contentPadding: const EdgeInsets.symmetric(
// //         horizontal: 8,
// //       ),
// //       title: Text(
// //         title,
// //         style: const TextStyle(
// //           fontSize: 14,
// //           fontWeight: FontWeight.w600,
// //         ),
// //       ),
// //       subtitle: Text(
// //         subtitle,
// //         style: const TextStyle(
// //           fontSize: 12,
// //           color: Colors.grey,
// //         ),
// //       ),
// //       onChanged: isLoading
// //           ? null
// //           : (newValue) {
// //               setState(() {
// //                 _teachingMode = newValue;

// //                 if (newValue == 'Non-Visiting') {
// //                   _radiusController.clear();
// //                 }
// //               });
// //             },
// //       selected: selected,
// //     );
// //   }

// //   // =====================================================
// //   // TEXT FIELD
// //   // =====================================================

// //   Widget _buildField({
// //     required TextEditingController controller,
// //     required String label,
// //     required String hint,
// //     required IconData icon,
// //     TextInputType? keyboardType,
// //     List<TextInputFormatter>? inputFormatters,
// //     int? maxLength,
// //     bool isPassword = false,
// //     bool obscureText = false,
// //     VoidCallback? onToggleVisibility,
// //     TextCapitalization textCapitalization = TextCapitalization.none,
// //   }) {
// //     return Padding(
// //       padding: const EdgeInsets.only(bottom: 16),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Text(
// //             label,
// //             style: const TextStyle(
// //               fontSize: 13,
// //               color: Colors.black87,
// //               fontWeight: FontWeight.w500,
// //             ),
// //           ),
// //           const SizedBox(height: 6),
// //           TextField(
// //             controller: controller,
// //             enabled: !isLoading,
// //             obscureText: isPassword ? obscureText : false,
// //             keyboardType: keyboardType,
// //             inputFormatters: inputFormatters,
// //             maxLength: maxLength,
// //             textCapitalization: textCapitalization,
// //             enableSuggestions: !isPassword,
// //             autocorrect: !isPassword,
// //             decoration: InputDecoration(
// //               hintText: hint,
// //               counterText: '',
// //               hintStyle: const TextStyle(
// //                 color: Colors.black38,
// //                 fontSize: 14,
// //               ),
// //               prefixIcon: Icon(
// //                 icon,
// //                 color: Colors.grey,
// //               ),
// //               suffixIcon: isPassword
// //                   ? IconButton(
// //                       icon: Icon(
// //                         obscureText
// //                             ? Icons.visibility_outlined
// //                             : Icons.visibility_off_outlined,
// //                         color: Colors.grey,
// //                       ),
// //                       onPressed: onToggleVisibility,
// //                     )
// //                   : null,
// //               filled: true,
// //               fillColor: const Color(0xFFFAFAFA),
// //               contentPadding: const EdgeInsets.symmetric(
// //                 vertical: 14,
// //                 horizontal: 12,
// //               ),
// //               enabledBorder: OutlineInputBorder(
// //                 borderRadius: BorderRadius.circular(10),
// //                 borderSide: const BorderSide(
// //                   color: Color(0xFFE0E0E0),
// //                   width: 1,
// //                 ),
// //               ),
// //               disabledBorder: OutlineInputBorder(
// //                 borderRadius: BorderRadius.circular(10),
// //                 borderSide: const BorderSide(
// //                   color: Color(0xFFE0E0E0),
// //                 ),
// //               ),
// //               focusedBorder: OutlineInputBorder(
// //                 borderRadius: BorderRadius.circular(10),
// //                 borderSide: BorderSide(
// //                   color: primaryColor,
// //                   width: 1.5,
// //                 ),
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // =====================================================
// //   // BUILD UI
// //   // =====================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     return Scaffold(
// //       backgroundColor: const Color(0xFFF7F7F7),
// //       body: SafeArea(
// //         child: SingleChildScrollView(
// //           padding: const EdgeInsets.symmetric(
// //             horizontal: 20,
// //             vertical: 12,
// //           ),
// //           child: Column(
// //             children: [
// //               const SizedBox(height: 10),

// //               // HEADER
// //               Column(
// //                 children: [
// //                   Image.asset(
// //                     'assets/images/logo.png',
// //                     height: 70,
// //                   ),
// //                   const SizedBox(height: 12),
// //                   const Text(
// //                     'Create Tutor Account',
// //                     style: TextStyle(
// //                       fontSize: 22,
// //                       fontWeight: FontWeight.bold,
// //                       color: Colors.black87,
// //                     ),
// //                   ),
// //                   const SizedBox(height: 6),
// //                   const Text(
// //                     'Set up your profile to start teaching on the platform',
// //                     textAlign: TextAlign.center,
// //                     style: TextStyle(
// //                       fontSize: 14,
// //                       color: Colors.grey,
// //                     ),
// //                   ),
// //                 ],
// //               ),

// //               const SizedBox(height: 20),

// //               // MAIN CARD
// //               Container(
// //                 padding: const EdgeInsets.all(20),
// //                 decoration: BoxDecoration(
// //                   color: Colors.white,
// //                   borderRadius: BorderRadius.circular(16),
// //                   boxShadow: [
// //                     BoxShadow(
// //                       color: Colors.black.withOpacity(0.05),
// //                       blurRadius: 10,
// //                       offset: const Offset(0, 4),
// //                     ),
// //                   ],
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     // PERSONAL DETAILS
// //                     const Text(
// //                       'PERSONAL DETAILS',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.bold,
// //                         color: Color(0xFF139675),
// //                         letterSpacing: 0.5,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 14),

// //                     _buildField(
// //                       controller: _nameController,
// //                       label: 'Full Name',
// //                       hint: 'Enter your full name',
// //                       icon: Icons.person_outline,
// //                       textCapitalization: TextCapitalization.words,
// //                     ),

// //                     _buildField(
// //                       controller: _cnicController,
// //                       label: 'CNIC',
// //                       hint: '13 digit CNIC without dashes',
// //                       icon: Icons.badge_outlined,
// //                       keyboardType: TextInputType.number,
// //                       inputFormatters: [
// //                         FilteringTextInputFormatter.digitsOnly,
// //                       ],
// //                       maxLength: 13,
// //                     ),

// //                     _buildField(
// //                       controller: _phoneController,
// //                       label: 'Phone Number',
// //                       hint: '03XXXXXXXXX',
// //                       icon: Icons.phone_outlined,
// //                       keyboardType: TextInputType.phone,
// //                       inputFormatters: [
// //                         FilteringTextInputFormatter.digitsOnly,
// //                       ],
// //                       maxLength: 11,
// //                     ),

// //                     _buildField(
// //                       controller: _emailController,
// //                       label: 'Email',
// //                       hint: 'example@gmail.com',
// //                       icon: Icons.email_outlined,
// //                       keyboardType: TextInputType.emailAddress,
// //                     ),

// //                     const Padding(
// //                       padding: EdgeInsets.symmetric(vertical: 8),
// //                       child: Divider(
// //                         color: Color(0xFFEEEEEE),
// //                       ),
// //                     ),

// //                     // TEACHING DETAILS
// //                     const Text(
// //                       'TEACHING DETAILS',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.bold,
// //                         color: Color(0xFF139675),
// //                         letterSpacing: 0.5,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 14),

// //                     _buildField(
// //                       controller: _qualificationController,
// //                       label: 'Qualification',
// //                       hint: 'Enter your qualification',
// //                       icon: Icons.school_outlined,
// //                       textCapitalization: TextCapitalization.words,
// //                     ),

// //                     _buildField(
// //                       controller: _experienceController,
// //                       label: 'Experience (years)',
// //                       hint: 'Enter years of experience',
// //                       icon: Icons.work_outline,
// //                       keyboardType: TextInputType.number,
// //                       inputFormatters: [
// //                         FilteringTextInputFormatter.digitsOnly,
// //                       ],
// //                     ),

// //                     // TEACHING MODE
// //                     const Text(
// //                       'Teaching Mode',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         color: Colors.black87,
// //                         fontWeight: FontWeight.w500,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 8),

// //                     // Material (not Container) so RadioListTile ink
// //                     // splashes are visible and the warning goes away.
// //                     Material(
// //                       color: const Color(0xFFFAFAFA),
// //                       clipBehavior: Clip.antiAlias,
// //                       shape: RoundedRectangleBorder(
// //                         borderRadius: BorderRadius.circular(10),
// //                         side: const BorderSide(
// //                           color: Color(0xFFE0E0E0),
// //                         ),
// //                       ),
// //                       child: Column(
// //                         children: [
// //                           _buildTeachingModeOption(
// //                             title: 'Visiting',
// //                             subtitle: 'Tutor can visit the student',
// //                             value: 'Visiting',
// //                           ),
// //                           const Divider(
// //                             height: 1,
// //                             color: Color(0xFFEAEAEA),
// //                           ),
// //                           _buildTeachingModeOption(
// //                             title: 'Non-Visiting',
// //                             subtitle: 'Student goes to tutor / online',
// //                             value: 'Non-Visiting',
// //                           ),
// //                         ],
// //                       ),
// //                     ),

// //                     // VISITING RADIUS
// //                     if (_teachingMode == 'Visiting') ...[
// //                       const SizedBox(height: 16),

// //                       _buildField(
// //                         controller: _radiusController,
// //                         label: 'Radius (km)',
// //                         hint: 'Enter visiting radius (whole number)',
// //                         icon: Icons.location_on_outlined,
// //                         keyboardType: TextInputType.number,
// //                         inputFormatters: [
// //                           FilteringTextInputFormatter.digitsOnly,
// //                         ],
// //                       ),

// //                       Container(
// //                         width: double.infinity,
// //                         padding: const EdgeInsets.all(12),
// //                         margin: const EdgeInsets.only(bottom: 4),
// //                         decoration: BoxDecoration(
// //                           color: const Color(0xFFEFFAF6),
// //                           borderRadius: BorderRadius.circular(10),
// //                           border: Border.all(
// //                             color: const Color(0xFFD5F0E7),
// //                           ),
// //                         ),
// //                         child: Row(
// //                           crossAxisAlignment: CrossAxisAlignment.start,
// //                           children: [
// //                             const Icon(
// //                               Icons.location_on_outlined,
// //                               size: 20,
// //                               color: Color(0xFF139675),
// //                             ),
// //                             const SizedBox(width: 8),
// //                             Expanded(
// //                               child: Text(
// //                                 'You will select your teaching location on the map before registration.',
// //                                 style: TextStyle(
// //                                   fontSize: 12,
// //                                   color: Colors.grey[700],
// //                                 ),
// //                               ),
// //                             ),
// //                           ],
// //                         ),
// //                       ),
// //                     ],

// //                     // NON-VISITING INFORMATION
// //                     if (_teachingMode == 'Non-Visiting')
// //                       Container(
// //                         width: double.infinity,
// //                         padding: const EdgeInsets.all(12),
// //                         margin: const EdgeInsets.only(top: 12),
// //                         decoration: BoxDecoration(
// //                           color: const Color(0xFFF3F4F6),
// //                           borderRadius: BorderRadius.circular(10),
// //                         ),
// //                         child: const Row(
// //                           crossAxisAlignment: CrossAxisAlignment.start,
// //                           children: [
// //                             Icon(
// //                               Icons.info_outline,
// //                               size: 20,
// //                               color: Colors.grey,
// //                             ),
// //                             SizedBox(width: 8),
// //                             Expanded(
// //                               child: Text(
// //                                 'No radius or map location is required for Non-Visiting tutors.',
// //                                 style: TextStyle(
// //                                   fontSize: 12,
// //                                   color: Colors.black54,
// //                                 ),
// //                               ),
// //                             ),
// //                           ],
// //                         ),
// //                       ),

// //                     const Padding(
// //                       padding: EdgeInsets.symmetric(vertical: 8),
// //                       child: Divider(
// //                         color: Color(0xFFEEEEEE),
// //                       ),
// //                     ),

// //                     // SECURITY
// //                     const Text(
// //                       'SECURITY',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.bold,
// //                         color: Color(0xFF139675),
// //                         letterSpacing: 0.5,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 14),

// //                     _buildField(
// //                       controller: _passwordController,
// //                       label: 'Password',
// //                       hint: 'Enter password',
// //                       icon: Icons.lock_outline,
// //                       isPassword: true,
// //                       obscureText: _obscurePassword,
// //                       onToggleVisibility: () {
// //                         setState(() {
// //                           _obscurePassword = !_obscurePassword;
// //                         });
// //                       },
// //                     ),

// //                     _buildField(
// //                       controller: _confirmPasswordController,
// //                       label: 'Confirm Password',
// //                       hint: 'Confirm password',
// //                       icon: Icons.lock_outline,
// //                       isPassword: true,
// //                       obscureText: _obscureConfirmPassword,
// //                       onToggleVisibility: () {
// //                         setState(() {
// //                           _obscureConfirmPassword = !_obscureConfirmPassword;
// //                         });
// //                       },
// //                     ),

// //                     // PASSWORD REQUIREMENTS
// //                     Container(
// //                       width: double.infinity,
// //                       padding: const EdgeInsets.all(12),
// //                       decoration: BoxDecoration(
// //                         color: const Color(0xFFF7F7F7),
// //                         borderRadius: BorderRadius.circular(10),
// //                       ),
// //                       child: const Column(
// //                         crossAxisAlignment: CrossAxisAlignment.start,
// //                         children: [
// //                           Text(
// //                             'Password requirements:',
// //                             style: TextStyle(
// //                               fontWeight: FontWeight.bold,
// //                               fontSize: 12,
// //                             ),
// //                           ),
// //                           SizedBox(height: 6),
// //                           Text('• At least 8 characters'),
// //                           Text('• One uppercase letter (A-Z)'),
// //                           Text('• One lowercase letter (a-z)'),
// //                           Text('• One number (0-9)'),
// //                           Text('• One special character (@, #, !, etc.)'),
// //                         ],
// //                       ),
// //                     ),

// //                     const SizedBox(height: 18),

// //                     // REGISTER BUTTON
// //                     SizedBox(
// //                       width: double.infinity,
// //                       height: 50,
// //                       child: ElevatedButton(
// //                         onPressed: isLoading ? null : _handleSignup,
// //                         style: ElevatedButton.styleFrom(
// //                           backgroundColor: primaryColor,
// //                           disabledBackgroundColor:
// //                               primaryColor.withOpacity(0.6),
// //                           foregroundColor: Colors.white,
// //                           elevation: 0,
// //                           shape: RoundedRectangleBorder(
// //                             borderRadius: BorderRadius.circular(10),
// //                           ),
// //                         ),
// //                         child: isLoading
// //                             ? const SizedBox(
// //                                 height: 23,
// //                                 width: 23,
// //                                 child: CircularProgressIndicator(
// //                                   strokeWidth: 2.5,
// //                                   color: Colors.white,
// //                                 ),
// //                               )
// //                             : const Text(
// //                                 'Register',
// //                                 style: TextStyle(
// //                                   fontSize: 16,
// //                                   fontWeight: FontWeight.bold,
// //                                 ),
// //                               ),
// //                       ),
// //                     ),

// //                     const SizedBox(height: 16),

// //                     // LOGIN
// //                     Center(
// //                       child: Row(
// //                         mainAxisAlignment: MainAxisAlignment.center,
// //                         children: [
// //                           const Text(
// //                             'Already have an account? ',
// //                             style: TextStyle(
// //                               color: Colors.black54,
// //                               fontSize: 14,
// //                             ),
// //                           ),
// //                           GestureDetector(
// //                             onTap: isLoading
// //                                 ? null
// //                                 : () {
// //                                     Navigator.pushReplacement(
// //                                       context,
// //                                       MaterialPageRoute(
// //                                         builder: (_) => const LoginScreen(),
// //                                       ),
// //                                     );
// //                                   },
// //                             child: Text(
// //                               'Log in',
// //                               style: TextStyle(
// //                                 color: primaryColor,
// //                                 fontWeight: FontWeight.bold,
// //                                 fontSize: 14,
// //                               ),
// //                             ),
// //                           ),
// //                         ],
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),

// //               const SizedBox(height: 20),
// //             ],
// //           ),
// //         ),
// //       ),
// //     );
// //   }
// // }






























// // // import 'dart:convert';

// // // import 'package:flutter/material.dart';
// // // import 'package:house_of_tutor/LoginScreen.dart';
// // // import 'package:house_of_tutor/MapLocationScreen.dart';
// // // import 'package:house_of_tutor/services/api_client.dart';
// // // import 'package:latlong2/latlong.dart';

// // // class TutorSignupScreen extends StatefulWidget {
// // //   const TutorSignupScreen({super.key});

// // //   @override
// // //   State<TutorSignupScreen> createState() => _TutorSignupScreenState();
// // // }

// // // class _TutorSignupScreenState extends State<TutorSignupScreen> {

// // //   final _nameController = TextEditingController();
// // //   final _cnicController = TextEditingController();
// // //   final _phoneController = TextEditingController();
// // //   final _emailController = TextEditingController();
// // //   final _qualificationController = TextEditingController();
// // //   final _radiusController = TextEditingController();
// // //   final _experienceController = TextEditingController();
// // //   final _passwordController = TextEditingController();
// // //   final _confirmPasswordController = TextEditingController();

// // //   // VARIABLES
// // //   bool isLoading = false;
// // //   bool _obscurePassword = true;
// // //   bool _obscureConfirmPassword = true;

// // //   String? _teachingMode;

// // //   // DISPOSE
// // //   @override
// // //   void dispose() {
// // //     _nameController.dispose();
// // //     _cnicController.dispose();
// // //     _phoneController.dispose();
// // //     _emailController.dispose();
// // //     _qualificationController.dispose();
// // //     _radiusController.dispose();
// // //     _experienceController.dispose();
// // //     _passwordController.dispose();
// // //     _confirmPasswordController.dispose();
// // //     super.dispose();
// // //   }

// // //   // =============================================================
// // //   // HANDLE SIGNUP
// // //   // =============================================================

// // //   Future<void> _handleSignup() async {
// // //     if (isLoading) return;

// // //     // ===========================================================
// // //     // GET VALUES
// // //     // ===========================================================

// // //     final name = _nameController.text.trim();
// // //     final email = _emailController.text.trim();
// // //     final password = _passwordController.text.trim();
// // //     final confirmPassword =
// // //         _confirmPasswordController.text.trim();

// // //     final phone = _phoneController.text.trim();
// // //     final cnic = _cnicController.text.trim();

// // //     final qualification =
// // //         _qualificationController.text.trim();

// // //     final radiusRaw =
// // //         _radiusController.text.trim();

// // //     final experienceRaw =
// // //         _experienceController.text.trim();

// // //     // ===========================================================
// // //     // BASIC VALIDATION
// // //     // ===========================================================

// // //     if (name.isEmpty) {
// // //       _showMessage('Please enter your full name');
// // //       return;
// // //     }

// // //     if (cnic.isEmpty) {
// // //       _showMessage('Please enter your CNIC');
// // //       return;
// // //     }

// // //     if (email.isEmpty) {
// // //       _showMessage('Please enter your email');
// // //       return;
// // //     }

// // //     if (password.isEmpty) {
// // //       _showMessage('Please enter your password');
// // //       return;
// // //     }

// // //     if (qualification.isEmpty) {
// // //       _showMessage('Please enter qualification');
// // //       return;
// // //     }

// // //     // ===========================================================
// // //     // TEACHING MODE VALIDATION
// // //     // ===========================================================

// // //     if (_teachingMode == null) {
// // //       _showMessage('Please select Teaching Mode');
// // //       return;
// // //     }

// // //     // ===========================================================
// // //     // PASSWORD VALIDATION
// // //     // ===========================================================

// // //     if (password != confirmPassword) {
// // //       _showMessage('Passwords do not match');
// // //       return;
// // //     }

// // //     // ===========================================================
// // //     // EXPERIENCE VALIDATION
// // //     // ===========================================================

// // //     final experience =
// // //         int.tryParse(experienceRaw);

// // //     if (experience == null || experience < 0) {
// // //       _showMessage(
// // //         'Please enter valid years of experience',
// // //       );
// // //       return;
// // //     }

// // //     // ===========================================================
// // //     // RADIUS VALIDATION
// // //     //
// // //     // ONLY Visiting tutor needs radius.
// // //     //
// // //     // Non-Visiting:
// // //     // Radius is not required.
// // //     // Radius is not sent.
// // //     // ===========================================================

// // //     int? radius;

// // //     if (_teachingMode == 'Visiting') {
// // //       radius = int.tryParse(radiusRaw);

// // //       if (radius == null || radius <= 0) {
// // //         _showMessage(
// // //           'Please enter a valid radius (km, whole number)',
// // //         );
// // //         return;
// // //       }
// // //     }

// // //     // ===========================================================
// // //     // START LOADING
// // //     // ===========================================================

// // //     setState(() {
// // //       isLoading = true;
// // //     });

// // //     // ===========================================================
// // //     // LOCATION VARIABLE
// // //     //
// // //     // Only Visiting tutor will use this.
// // //     // ===========================================================

// // //     LatLng? selectedLocation;

// // //     // ===========================================================
// // //     // VISITING TUTOR
// // //     //
// // //     // Open Map Screen.
// // //     //
// // //     // User selects latitude and longitude.
// // //     // ===========================================================

// // //     if (_teachingMode == 'Visiting') {
// // //       try {
// // //         selectedLocation =
// // //             await Navigator.push<LatLng>(
// // //           context,
// // //           MaterialPageRoute(
// // //             builder: (_) =>
// // //                 const MapLocationScreen(),
// // //           ),
// // //         );
// // //       } catch (e) {
// // //         if (mounted) {
// // //           setState(() {
// // //             isLoading = false;
// // //           });

// // //           _showMessage(
// // //             'Could not open location map: $e',
// // //           );
// // //         }

// // //         return;
// // //       }

// // //       // =========================================================
// // //       // CHECK MAP RESULT
// // //       // =========================================================

// // //       if (!mounted) return;

// // //       if (selectedLocation == null) {
// // //         setState(() {
// // //           isLoading = false;
// // //         });

// // //         _showMessage(
// // //           'Please select your location',
// // //         );

// // //         return;
// // //       }
// // //     }

// // //     // ===========================================================
// // //     // REGISTER USER
// // //     // ===========================================================

// // //     try {
// // //       // =========================================================
// // //       // CREATE REGISTRATION BODY
// // //       // =========================================================

// // //       final Map<String, dynamic> registrationBody = {
// // //         'fullName': name,
// // //         'email': email,
// // //         'phone': phone.isEmpty ? '—' : phone,
// // //         'cnic': cnic,
// // //         'password': password,
// // //         'role': 'Tutor',

// // //         'qualification': qualification,
// // //         'experience': experience,

// // //         // Backend requires:
// // //         // Visiting / Non-Visiting
// // //         'teachingMode': _teachingMode,
// // //       };

// // //       // =========================================================
// // //       // IMPORTANT:
// // //       //
// // //       // Only send radius for Visiting tutor.
// // //       //
// // //       // Non-Visiting does NOT send radius.
// // //       // =========================================================

// // //       if (_teachingMode == 'Visiting') {
// // //         registrationBody['radius'] = radius;
// // //       }

// // //       // =========================================================
// // //       // CALL REGISTER API
// // //       // =========================================================

// // //       final reg = await ApiClient.post(
// // //         '/api/Auth/register',
// // //         registrationBody,
// // //         auth: false,
// // //       );

// // //       if (!mounted) return;

// // //       // =========================================================
// // //       // CHECK REGISTER RESPONSE
// // //       // =========================================================

// // //       if (reg.statusCode < 200 ||
// // //           reg.statusCode >= 300) {
// // //         final msg =
// // //             ApiClient.messageFromBody(reg.body) ??
// // //                 'Registration failed';

// // //         _showMessage(msg);

// // //         setState(() {
// // //           isLoading = false;
// // //         });

// // //         return;
// // //       }

// // //       // =========================================================
// // //       // PARSE RESPONSE
// // //       // =========================================================

// // //       Map<String, dynamic> regData;

// // //       try {
// // //         regData = jsonDecode(
// // //           utf8.decode(reg.bodyBytes),
// // //         ) as Map<String, dynamic>;
// // //       } catch (e) {
// // //         _showMessage(
// // //           'Invalid registration response from server',
// // //         );

// // //         setState(() {
// // //           isLoading = false;
// // //         });

// // //         return;
// // //       }

// // //       // =========================================================
// // //       // GET USER ID
// // //       // =========================================================

// // //       final userIdValue = regData['userId'];

// // //       if (userIdValue == null) {
// // //         _showMessage(
// // //           'Registration successful, but user ID was not returned.',
// // //         );

// // //         setState(() {
// // //           isLoading = false;
// // //         });

// // //         return;
// // //       }

// // //       final int? userId =
// // //           int.tryParse(
// // //         userIdValue.toString(),
// // //       );

// // //       if (userId == null || userId <= 0) {
// // //         _showMessage(
// // //           'Invalid user ID returned by server.',
// // //         );

// // //         setState(() {
// // //           isLoading = false;
// // //         });

// // //         return;
// // //       }

// // //       // ===========================================================
// // //       // SAVE LOCATION
// // //       //
// // //       // ONLY FOR VISITING TUTOR
// // //       //
// // //       // Non-Visiting tutor:
// // //       // No location API call.
// // //       // Latitude remains NULL.
// // //       // Longitude remains NULL.
// // //       // Location remains NULL.
// // //       // ===========================================================

// // //       if (_teachingMode == 'Visiting' &&
// // //           selectedLocation != null) {
// // //         final locationResponse =
// // //             await ApiClient.post(
// // //           '/api/Auth/update-location',
// // //           {
// // //             'userId': userId,
// // //             'latitude':
// // //                 selectedLocation.latitude,
// // //             'longitude':
// // //                 selectedLocation.longitude,
// // //           },
// // //           auth: false,
// // //         );

// // //         if (!mounted) return;

// // //         // =========================================================
// // //         // CHECK LOCATION RESPONSE
// // //         // =========================================================

// // //         if (locationResponse.statusCode < 200 ||
// // //             locationResponse.statusCode >= 300) {
// // //           final msg =
// // //               ApiClient.messageFromBody(
// // //                     locationResponse.body,
// // //                   ) ??
// // //                   'Could not save tutor location';

// // //           _showMessage(msg);

// // //           setState(() {
// // //             isLoading = false;
// // //           });

// // //           return;
// // //         }
// // //       }

// // //       // ===========================================================
// // //       // SUCCESS
// // //       // ===========================================================

// // //       _showMessage(
// // //         'Account created successfully. Please log in.',
// // //       );

// // //       await Future.delayed(
// // //         const Duration(milliseconds: 700),
// // //       );

// // //       if (!mounted) return;

// // //       // ===========================================================
// // //       // GO TO LOGIN
// // //       // ===========================================================

// // //       Navigator.pushAndRemoveUntil(
// // //         context,
// // //         MaterialPageRoute(
// // //           builder: (_) => const LoginScreen(),
// // //         ),
// // //         (route) => false,
// // //       );
// // //     } catch (e) {
// // //       if (!mounted) return;

// // //       _showMessage(
// // //         'Network error: $e',
// // //       );
// // //     } finally {
// // //       if (mounted) {
// // //         setState(() {
// // //           isLoading = false;
// // //         });
// // //       }
// // //     }
// // //   }

// // //   // =============================================================
// // //   // SHOW MESSAGE
// // //   // =============================================================

// // //   void _showMessage(String message) {
// // //     if (!mounted) return;

// // //     ScaffoldMessenger.of(context)
// // //       ..hideCurrentSnackBar()
// // //       ..showSnackBar(
// // //         SnackBar(
// // //           content: Text(message),
// // //           behavior: SnackBarBehavior.floating,
// // //         ),
// // //       );
// // //   }

// // //   // =============================================================
// // //   // BUILD
// // //   // =============================================================

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     const primaryColor =
// // //         Color(0xFF139675);

// // //     return Scaffold(
// // //       backgroundColor:
// // //           const Color(0xFFF7F7F7),

// // //       body: SafeArea(
// // //         child: SingleChildScrollView(
// // //           padding:
// // //               const EdgeInsets.symmetric(
// // //             horizontal: 20,
// // //             vertical: 12,
// // //           ),

// // //           child: Column(
// // //             children: [
// // //               const SizedBox(height: 10),

// // //               // =================================================
// // //               // HEADER
// // //               // =================================================

// // //               Column(
// // //                 children: [
// // //                   Image.asset(
// // //                     'assets/images/logo.png',
// // //                     height: 70,
// // //                   ),

// // //                   const SizedBox(height: 12),

// // //                   const Text(
// // //                     'Create Tutor Account',
// // //                     style: TextStyle(
// // //                       fontSize: 22,
// // //                       fontWeight:
// // //                           FontWeight.bold,
// // //                       color: Colors.black87,
// // //                     ),
// // //                   ),

// // //                   const SizedBox(height: 6),

// // //                   const Text(
// // //                     'Set up your profile to start teaching on the platform',
// // //                     textAlign:
// // //                         TextAlign.center,
// // //                     style: TextStyle(
// // //                       fontSize: 14,
// // //                       color: Colors.grey,
// // //                     ),
// // //                   ),
// // //                 ],
// // //               ),

// // //               const SizedBox(height: 20),

// // //               // =================================================
// // //               // MAIN CARD
// // //               // =================================================

// // //               Container(
// // //                 padding:
// // //                     const EdgeInsets.all(20),

// // //                 decoration:
// // //                     BoxDecoration(
// // //                   color: Colors.white,
// // //                   borderRadius:
// // //                       BorderRadius.circular(16),

// // //                   boxShadow: [
// // //                     BoxShadow(
// // //                       color: Colors.black
// // //                           .withOpacity(0.05),
// // //                       blurRadius: 10,
// // //                       offset:
// // //                           const Offset(0, 4),
// // //                     ),
// // //                   ],
// // //                 ),

// // //                 child: Column(
// // //                   crossAxisAlignment:
// // //                       CrossAxisAlignment.start,

// // //                   children: [
// // //                     // =================================================
// // //                     // PERSONAL DETAILS
// // //                     // =================================================

// // //                     const Text(
// // //                       'PERSONAL DETAILS',
// // //                       style: TextStyle(
// // //                         fontSize: 13,
// // //                         fontWeight:
// // //                             FontWeight.bold,
// // //                         color: primaryColor,
// // //                         letterSpacing: 0.5,
// // //                       ),
// // //                     ),

// // //                     const SizedBox(height: 14),

// // //                     _buildField(
// // //                       controller:
// // //                           _nameController,
// // //                       label: 'Full Name',
// // //                       hint: 'Full Name',
// // //                       icon:
// // //                           Icons.person_outline,
// // //                       primaryColor:
// // //                           primaryColor,
// // //                     ),

// // //                     _buildField(
// // //                       controller:
// // //                           _cnicController,
// // //                       label: 'CNIC',
// // //                       hint: 'CNIC',
// // //                       icon:
// // //                           Icons.badge_outlined,
// // //                       primaryColor:
// // //                           primaryColor,
// // //                     ),

// // //                     _buildField(
// // //                       controller:
// // //                           _phoneController,
// // //                       label: 'Phone',
// // //                       hint: 'Phone',
// // //                       icon:
// // //                           Icons.phone_outlined,
// // //                       primaryColor:
// // //                           primaryColor,
// // //                       keyboardType:
// // //                           TextInputType.phone,
// // //                     ),

// // //                     _buildField(
// // //                       controller:
// // //                           _emailController,
// // //                       label: 'Email',
// // //                       hint: 'Email',
// // //                       icon:
// // //                           Icons.email_outlined,
// // //                       primaryColor:
// // //                           primaryColor,
// // //                       keyboardType:
// // //                           TextInputType
// // //                               .emailAddress,
// // //                     ),

// // //                     const Padding(
// // //                       padding:
// // //                           EdgeInsets.symmetric(
// // //                         vertical: 8,
// // //                       ),
// // //                       child: Divider(
// // //                         color:
// // //                             Color(0xFFEEEEEE),
// // //                       ),
// // //                     ),

// // //                     const SizedBox(height: 4),

// // //                     // =================================================
// // //                     // TEACHING DETAILS
// // //                     // =================================================

// // //                     const Text(
// // //                       'TEACHING DETAILS',
// // //                       style: TextStyle(
// // //                         fontSize: 13,
// // //                         fontWeight:
// // //                             FontWeight.bold,
// // //                         color: primaryColor,
// // //                         letterSpacing: 0.5,
// // //                       ),
// // //                     ),

// // //                     const SizedBox(height: 14),

// // //                     _buildField(
// // //                       controller:
// // //                           _qualificationController,
// // //                       label: 'Qualification',
// // //                       hint: 'Qualification',
// // //                       icon:
// // //                           Icons.school_outlined,
// // //                       primaryColor:
// // //                           primaryColor,
// // //                     ),

// // //                     // =================================================
// // //                     // EXPERIENCE
// // //                     //
// // //                     // Experience is ALWAYS shown.
// // //                     // =================================================

// // //                     _buildField(
// // //                       controller:
// // //                           _experienceController,
// // //                       label:
// // //                           'Experience (years)',
// // //                       hint: 'Experience',
// // //                       icon:
// // //                           Icons.work_outline,
// // //                       primaryColor:
// // //                           primaryColor,
// // //                       keyboardType:
// // //                           TextInputType.number,
// // //                     ),

// // //                     // =================================================
// // //                     // TEACHING MODE
// // //                     // =================================================

// // //                     const Text(
// // //                       'Teaching Mode',
// // //                       style: TextStyle(
// // //                         fontSize: 13,
// // //                         color: Colors.black87,
// // //                         fontWeight:
// // //                             FontWeight.w500,
// // //                       ),
// // //                     ),

// // //                     const SizedBox(height: 8),

// // //                     Container(
// // //                       decoration:
// // //                           BoxDecoration(
// // //                         color:
// // //                             const Color(
// // //                           0xFFFAFAFA,
// // //                         ),
// // //                         borderRadius:
// // //                             BorderRadius
// // //                                 .circular(10),
// // //                         border: Border.all(
// // //                           color:
// // //                               const Color(
// // //                             0xFFE0E0E0,
// // //                           ),
// // //                         ),
// // //                       ),

// // //                       child: Column(
// // //                         children: [
// // //                           // =============================================
// // //                           // VISITING
// // //                           // =============================================

// // //                           RadioListTile<String>(
// // //                             value: 'Visiting',
// // //                             groupValue:
// // //                                 _teachingMode,
// // //                             activeColor:
// // //                                 primaryColor,

// // //                             title:
// // //                                 const Text(
// // //                               'Visiting',
// // //                               style:
// // //                                   TextStyle(
// // //                                 fontSize: 14,
// // //                               ),
// // //                             ),

// // //                             subtitle:
// // //                                 const Text(
// // //                               'Tutor can visit the student',
// // //                               style:
// // //                                   TextStyle(
// // //                                 fontSize: 12,
// // //                                 color:
// // //                                     Colors.grey,
// // //                               ),
// // //                             ),

// // //                             onChanged:
// // //                                 isLoading
// // //                                     ? null
// // //                                     : (value) {
// // //                                         setState(
// // //                                           () {
// // //                                             _teachingMode =
// // //                                                 value;
// // //                                           },
// // //                                         );
// // //                                       },
// // //                           ),

// // //                           const Divider(
// // //                             height: 1,
// // //                             color:
// // //                                 Color(0xFFEAEAEA),
// // //                           ),

// // //                           // =============================================
// // //                           // NON-VISITING
// // //                           // =============================================

// // //                           RadioListTile<String>(
// // //                             value:
// // //                                 'Non-Visiting',
// // //                             groupValue:
// // //                                 _teachingMode,
// // //                             activeColor:
// // //                                 primaryColor,

// // //                             title:
// // //                                 const Text(
// // //                               'Non-Visiting',
// // //                               style:
// // //                                   TextStyle(
// // //                                 fontSize: 14,
// // //                               ),
// // //                             ),

// // //                             subtitle:
// // //                                 const Text(
// // //                               'Student goes to tutor / online',
// // //                               style:
// // //                                   TextStyle(
// // //                                 fontSize: 12,
// // //                                 color:
// // //                                     Colors.grey,
// // //                               ),
// // //                             ),

// // //                             onChanged:
// // //                                 isLoading
// // //                                     ? null
// // //                                     : (value) {
// // //                                         setState(
// // //                                           () {
// // //                                             _teachingMode =
// // //                                                 value;

// // //                                             // =================================================
// // //                                             // IMPORTANT:
// // //                                             // Clear radius when changing to Non-Visiting.
// // //                                             //
// // //                                             // This prevents old radius value from
// // //                                             // accidentally being used later.
// // //                                             // =================================================

// // //                                             if (value ==
// // //                                                 'Non-Visiting') {
// // //                                               _radiusController
// // //                                                   .clear();
// // //                                             }
// // //                                           },
// // //                                         );
// // //                                       },
// // //                           ),
// // //                         ],
// // //                       ),
// // //                     ),

// // //                     // =================================================
// // //                     // RADIUS
// // //                     //
// // //                     // ONLY SHOW FOR VISITING
// // //                     // =================================================

// // //                     if (_teachingMode ==
// // //                         'Visiting') ...[
// // //                       const SizedBox(height: 16),

// // //                       _buildField(
// // //                         controller:
// // //                             _radiusController,
// // //                         label:
// // //                             'Radius (km)',
// // //                         hint: 'Radius',
// // //                         icon: Icons
// // //                             .location_on_outlined,
// // //                         primaryColor:
// // //                             primaryColor,
// // //                         keyboardType:
// // //                             TextInputType.number,
// // //                       ),

// // //                       // ===============================================
// // //                       // LOCATION INFORMATION
// // //                       // ===============================================

// // //                       Container(
// // //                         width:
// // //                             double.infinity,
// // //                         padding:
// // //                             const EdgeInsets
// // //                                 .all(12),
// // //                         margin:
// // //                             const EdgeInsets
// // //                                 .only(
// // //                           bottom: 4,
// // //                         ),
// // //                         decoration:
// // //                             BoxDecoration(
// // //                           color:
// // //                               const Color(
// // //                             0xFFEFFAF6,
// // //                           ),
// // //                           borderRadius:
// // //                               BorderRadius
// // //                                   .circular(
// // //                             10,
// // //                           ),
// // //                           border:
// // //                               Border.all(
// // //                             color:
// // //                                 const Color(
// // //                               0xFFD5F0E7,
// // //                             ),
// // //                           ),
// // //                         ),
// // //                         child: Row(
// // //                           crossAxisAlignment:
// // //                               CrossAxisAlignment
// // //                                   .start,
// // //                           children: [
// // //                             const Icon(
// // //                               Icons
// // //                                   .location_on_outlined,
// // //                               size: 20,
// // //                               color:
// // //                                   primaryColor,
// // //                             ),
// // //                             const SizedBox(
// // //                               width: 8,
// // //                             ),
// // //                             Expanded(
// // //                               child: Text(
// // //                                 'After registration, you will select your teaching location on the map.',
// // //                                 style:
// // //                                     TextStyle(
// // //                                   fontSize: 12,
// // //                                   color:
// // //                                       Colors.grey[
// // //                                           700],
// // //                                 ),
// // //                               ),
// // //                             ),
// // //                           ],
// // //                         ),
// // //                       ),
// // //                     ],

// // //                     // =================================================
// // //                     // SECURITY DIVIDER
// // //                     // =================================================

// // //                     const Padding(
// // //                       padding:
// // //                           EdgeInsets.symmetric(
// // //                         vertical: 8,
// // //                       ),
// // //                       child: Divider(
// // //                         color:
// // //                             Color(0xFFEEEEEE),
// // //                       ),
// // //                     ),

// // //                     const SizedBox(height: 4),

// // //                     // =================================================
// // //                     // SECURITY
// // //                     // =================================================

// // //                     const Text(
// // //                       'SECURITY',
// // //                       style: TextStyle(
// // //                         fontSize: 13,
// // //                         fontWeight:
// // //                             FontWeight.bold,
// // //                         color: primaryColor,
// // //                         letterSpacing: 0.5,
// // //                       ),
// // //                     ),

// // //                     const SizedBox(height: 14),

// // //                     // =================================================
// // //                     // PASSWORD
// // //                     // =================================================

// // //                     _buildField(
// // //                       controller:
// // //                           _passwordController,
// // //                       label: 'Password',
// // //                       hint: 'Password',
// // //                       icon:
// // //                           Icons.lock_outline,
// // //                       isPassword: true,
// // //                       obscureText:
// // //                           _obscurePassword,

// // //                       onToggleVisibility:
// // //                           () {
// // //                         setState(() {
// // //                           _obscurePassword =
// // //                               !_obscurePassword;
// // //                         });
// // //                       },

// // //                       primaryColor:
// // //                           primaryColor,
// // //                     ),

// // //                     // =================================================
// // //                     // CONFIRM PASSWORD
// // //                     // =================================================

// // //                     _buildField(
// // //                       controller:
// // //                           _confirmPasswordController,
// // //                       label:
// // //                           'Confirm Password',
// // //                       hint:
// // //                           'Confirm Password',
// // //                       icon:
// // //                           Icons.lock_outline,
// // //                       isPassword: true,
// // //                       obscureText:
// // //                           _obscureConfirmPassword,

// // //                       onToggleVisibility:
// // //                           () {
// // //                         setState(() {
// // //                           _obscureConfirmPassword =
// // //                               !_obscureConfirmPassword;
// // //                         });
// // //                       },

// // //                       primaryColor:
// // //                           primaryColor,
// // //                     ),

// // //                     const SizedBox(height: 10),

// // //                     // =================================================
// // //                     // REGISTER BUTTON
// // //                     // =================================================

// // //                     SizedBox(
// // //                       width:
// // //                           double.infinity,
// // //                       height: 50,

// // //                       child: isLoading
// // //                           ? const Center(
// // //                               child:
// // //                                   CircularProgressIndicator(
// // //                                 valueColor:
// // //                                     AlwaysStoppedAnimation<
// // //                                         Color>(
// // //                                   primaryColor,
// // //                                 ),
// // //                               ),
// // //                             )
// // //                           : ElevatedButton(
// // //                               onPressed:
// // //                                   _handleSignup,

// // //                               style:
// // //                                   ElevatedButton
// // //                                       .styleFrom(
// // //                                 backgroundColor:
// // //                                     primaryColor,
// // //                                 foregroundColor:
// // //                                     Colors.white,
// // //                                 elevation: 0,

// // //                                 shape:
// // //                                     RoundedRectangleBorder(
// // //                                   borderRadius:
// // //                                       BorderRadius
// // //                                           .circular(
// // //                                     10,
// // //                                   ),
// // //                                 ),
// // //                               ),

// // //                               child:
// // //                                   const Text(
// // //                                 'Register',
// // //                                 style:
// // //                                     TextStyle(
// // //                                   fontSize: 16,
// // //                                   fontWeight:
// // //                                       FontWeight
// // //                                           .bold,
// // //                                 ),
// // //                               ),
// // //                             ),
// // //                     ),

// // //                     const SizedBox(height: 12),

// // //                     // =================================================
// // //                     // LOGIN
// // //                     // =================================================

// // //                     Center(
// // //                       child: Row(
// // //                         mainAxisAlignment:
// // //                             MainAxisAlignment
// // //                                 .center,
// // //                         children: [
// // //                           const Text(
// // //                             'Already have an account? ',
// // //                             style: TextStyle(
// // //                               color:
// // //                                   Colors.black54,
// // //                               fontSize: 14,
// // //                             ),
// // //                           ),

// // //                           GestureDetector(
// // //                             onTap: isLoading
// // //                                 ? null
// // //                                 : () {
// // //                                     Navigator
// // //                                         .pushReplacement(
// // //                                       context,
// // //                                       MaterialPageRoute(
// // //                                         builder:
// // //                                             (_) =>
// // //                                                 const LoginScreen(),
// // //                                       ),
// // //                                     );
// // //                                   },

// // //                             child:
// // //                                 const Text(
// // //                               'Log in',
// // //                               style:
// // //                                   TextStyle(
// // //                                 color:
// // //                                     primaryColor,
// // //                                 fontWeight:
// // //                                     FontWeight
// // //                                         .bold,
// // //                                 fontSize: 14,
// // //                               ),
// // //                             ),
// // //                           ),
// // //                         ],
// // //                       ),
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ),

// // //               const SizedBox(height: 20),
// // //             ],
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   // =============================================================
// // //   // TEXT FIELD
// // //   // =============================================================

// // //   Widget _buildField({
// // //     required TextEditingController controller,
// // //     required String label,
// // //     required String hint,
// // //     required IconData icon,

// // //     bool isPassword = false,
// // //     bool obscureText = false,

// // //     VoidCallback? onToggleVisibility,

// // //     TextInputType? keyboardType,

// // //     required Color primaryColor,
// // //   }) {
// // //     return Padding(
// // //       padding:
// // //           const EdgeInsets.only(bottom: 16),

// // //       child: Column(
// // //         crossAxisAlignment:
// // //             CrossAxisAlignment.start,

// // //         children: [
// // //           Text(
// // //             label,
// // //             style: const TextStyle(
// // //               fontSize: 13,
// // //               color: Colors.black87,
// // //               fontWeight:
// // //                   FontWeight.w500,
// // //             ),
// // //           ),

// // //           const SizedBox(height: 6),

// // //           TextField(
// // //             controller: controller,

// // //             obscureText: isPassword
// // //                 ? obscureText
// // //                 : false,

// // //             keyboardType: keyboardType,

// // //             decoration:
// // //                 InputDecoration(
// // //               hintText: hint,

// // //               hintStyle:
// // //                   const TextStyle(
// // //                 color: Colors.black38,
// // //                 fontSize: 14,
// // //               ),

// // //               prefixIcon: Icon(
// // //                 icon,
// // //                 color: Colors.grey,
// // //               ),

// // //               suffixIcon: isPassword
// // //                   ? IconButton(
// // //                       icon: Icon(
// // //                         obscureText
// // //                             ? Icons
// // //                                 .visibility_outlined
// // //                             : Icons
// // //                                 .visibility_off_outlined,
// // //                         color:
// // //                             Colors.grey,
// // //                       ),
// // //                       onPressed:
// // //                           onToggleVisibility,
// // //                     )
// // //                   : null,

// // //               filled: true,

// // //               fillColor:
// // //                   const Color(0xFFFAFAFA),

// // //               contentPadding:
// // //                   const EdgeInsets
// // //                       .symmetric(
// // //                 vertical: 14,
// // //                 horizontal: 12,
// // //               ),

// // //               enabledBorder:
// // //                   OutlineInputBorder(
// // //                 borderRadius:
// // //                     BorderRadius
// // //                         .circular(10),

// // //                 borderSide:
// // //                     const BorderSide(
// // //                   color:
// // //                       Color(0xFFE0E0E0),
// // //                   width: 1,
// // //                 ),
// // //               ),

// // //               focusedBorder:
// // //                   OutlineInputBorder(
// // //                 borderRadius:
// // //                     BorderRadius
// // //                         .circular(10),

// // //                 borderSide:
// // //                     BorderSide(
// // //                   color: primaryColor,
// // //                   width: 1.5,
// // //                 ),
// // //               ),
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }
// // // }

