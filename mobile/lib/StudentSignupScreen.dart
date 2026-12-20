
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:house_of_tutor/LoginScreen.dart';
import 'package:house_of_tutor/MapLocationScreen.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:latlong2/latlong.dart';

class StudentSignupScreen extends StatefulWidget {
  const StudentSignupScreen({super.key});

  @override
  State<StudentSignupScreen> createState() =>
      _StudentSignupScreenState();
}

class _StudentSignupScreenState extends State<StudentSignupScreen> {

  // =====================================================
  // TEXT FIELD CONTROLLERS
  // =====================================================

  final TextEditingController _nameController =
      TextEditingController();

  final TextEditingController _cnicController =
      TextEditingController();

  final TextEditingController _fatherCnicController =
      TextEditingController();

  final TextEditingController _phoneController =
      TextEditingController();

  final TextEditingController _emailController =
      TextEditingController();

  final TextEditingController _passwordController =
      TextEditingController();

  final TextEditingController _confirmPasswordController =
      TextEditingController();

  // =====================================================
  // VARIABLES
  // =====================================================

  bool isLoading = false;

  bool _obscurePassword = true;

  bool _obscureConfirmPassword = true;

  // Fee responsibility: ByMe / ByParent
  String? _feeResponsibility;

  // Selected map location
  LatLng? selectedLocation;

  final Color primaryColor = const Color(0xFF139675);

  // =====================================================
  // DISPOSE CONTROLLERS
  // =====================================================

  @override
  void dispose() {
    _nameController.dispose();
    _cnicController.dispose();
    _fatherCnicController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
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
  // EXTRACT SERVER ERROR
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

    final phone = _phoneController.text.trim();

    final cnic =
        _cnicController.text.replaceAll('-', '').trim();

    final fatherCnic =
        _fatherCnicController.text.replaceAll('-', '').trim();

    final password = _passwordController.text;

    final confirmPassword = _confirmPasswordController.text;

    // NAME
    if (name.isEmpty) {
      _showMessage('Please enter your full name.');
      return false;
    }

    // EMAIL
    if (email.isEmpty) {
      _showMessage('Please enter your email address.');
      return false;
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
        .hasMatch(email)) {
      _showMessage('Please enter a valid email address.');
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

    // FATHER CNIC
    if (fatherCnic.isEmpty) {
      _showMessage("Please enter your Father's CNIC.");
      return false;
    }

    if (!RegExp(r'^[0-9]{13}$').hasMatch(fatherCnic)) {
      _showMessage(
        "Father's CNIC must contain exactly 13 digits.",
      );
      return false;
    }

    // PHONE
    if (phone.isEmpty) {
      _showMessage('Please enter your phone number.');
      return false;
    }

    if (!RegExp(r'^[0-9]{11}$').hasMatch(phone)) {
      _showMessage(
        'Phone number must contain exactly 11 digits.',
      );
      return false;
    }

    // FEE RESPONSIBILITY
    if (_feeResponsibility == null) {
      _showMessage(
        'Please select who will be responsible for the fee.',
      );
      return false;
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
  // SELECT LOCATION FROM MAP
  // =====================================================

  Future<LatLng?> _selectLocation() async {

    final LatLng? location = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => const MapLocationScreen(),
      ),
    );

    if (!mounted) return null;

    if (location == null) {
      _showMessage(
        'Please select your location on the map and press Save Location.',
      );

      return null;
    }

    // Save selected coordinates locally
    selectedLocation = location;

    debugPrint(
      'Selected Latitude: ${location.latitude}',
    );

    debugPrint(
      'Selected Longitude: ${location.longitude}',
    );

    return location;
  }

  // =====================================================
  // REGISTER STUDENT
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
      // STEP 2: OPEN MAP
      // =====================================================

      final LatLng? location = await _selectLocation();

      if (!mounted) return;

      if (location == null) {
        return;
      }

      // =====================================================
      // STEP 3: GET FORM VALUES
      // =====================================================

      final String name =
          _nameController.text.trim();

      final String email =
          _emailController.text.trim().toLowerCase();

      final String phone =
          _phoneController.text.trim();

      final String cnic =
          _cnicController.text.replaceAll('-', '').trim();

      final String fatherCnic =
          _fatherCnicController.text.replaceAll('-', '').trim();

      final String password =
          _passwordController.text;

      // =====================================================
      // STEP 4: PREPARE REGISTER BODY
      // =====================================================

      final Map<String, dynamic> registrationBody = {

        'fullName': name,

        'email': email,

        'phone': phone,

        'cnic': cnic,

        'fatherCNIC': fatherCnic,

        'password': password,

        'role': 'Student',

        'feeResponsibility': _feeResponsibility,

        // IMPORTANT:
        // Send location directly to Register API.

        'latitude': location.latitude,

        'longitude': location.longitude,
      };

      debugPrint('Student Registration Body: $registrationBody');

      // =====================================================
      // STEP 5: CALL REGISTER API
      // =====================================================

      final reg = await ApiClient.post(
        '/api/Auth/register',
        registrationBody,
        auth: false,
      );

      if (!mounted) return;

      debugPrint('Register Status: ${reg.statusCode}');

      debugPrint('Register Response: ${reg.body}');

      // =====================================================
      // STEP 6: CHECK API RESPONSE
      // =====================================================

      if (reg.statusCode != 200) {

        final message =
            _extractServerError(reg.body) ??
            ApiClient.messageFromBody(reg.body) ??
            'Registration failed. Please try again.';

        _showMessage(message);

        return;
      }

      // =====================================================
      // STEP 7: DECODE RESPONSE
      // =====================================================

      final dynamic decoded = jsonDecode(
        utf8.decode(reg.bodyBytes),
      );

      if (decoded is! Map<String, dynamic>) {

        _showMessage(
          'Invalid registration response from server.',
        );

        return;
      }

      // Check user ID
      final dynamic userId = decoded['userId'];

      if (userId == null) {

        _showMessage(
          'User ID missing from registration response.',
        );

        return;
      }

      // =====================================================
      // STEP 8: SUCCESS
      // =====================================================

      debugPrint('Student User ID: $userId');

      debugPrint(
        'Student Location Saved: ${location.latitude}, ${location.longitude}',
      );

      _showMessage(
        'Student account created successfully. Please login.',
      );

      await Future.delayed(
        const Duration(milliseconds: 900),
      );

      if (!mounted) return;

      // =====================================================
      // STEP 9: NAVIGATE TO LOGIN
      // =====================================================

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginScreen(),
        ),
        (route) => false,
      );

    } catch (e) {

      debugPrint('Student Signup Error: $e');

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
  // FEE RESPONSIBILITY OPTION
  // =====================================================

  Widget _buildFeeOption({
    required String title,
    required String value,
  }) {

    final bool selected = _feeResponsibility == value;

    return InkWell(
      onTap: isLoading
          ? null
          : () {
              setState(() {
                _feeResponsibility = value;
              });
            },
      borderRadius: BorderRadius.circular(10),

      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: 12,
          horizontal: 8,
        ),

        decoration: BoxDecoration(
          color: selected
              ? primaryColor.withOpacity(0.08)
              : const Color(0xFFFAFAFA),

          borderRadius: BorderRadius.circular(10),

          border: Border.all(
            color: selected
                ? primaryColor
                : const Color(0xFFE0E0E0),

            width: selected ? 1.5 : 1,
          ),
        ),

        child: Row(
          children: [

            Radio<String>(
              value: value,
              groupValue: _feeResponsibility,
              activeColor: primaryColor,

              onChanged: isLoading
                  ? null
                  : (newValue) {
                      setState(() {
                        _feeResponsibility = newValue;
                      });
                    },
            ),

            Expanded(
              child: Text(
                title,

                style: TextStyle(
                  fontSize: 14,

                  fontWeight: selected
                      ? FontWeight.bold
                      : FontWeight.w500,

                  color: Colors.black87,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =====================================================
  // COMMON TEXT FIELD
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
    TextCapitalization textCapitalization =
        TextCapitalization.none,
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

              // =====================================================
              // HEADER
              // =====================================================

              Column(
                children: [

                  Image.asset(
                    'assets/images/logo.png',
                    height: 70,
                  ),

                  const SizedBox(height: 12),

                  const Text(
                    'Create Your Account',

                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),

                  const SizedBox(height: 6),

                  const Text(
                    'Fill in your details to get started as a student',

                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey,
                    ),

                    textAlign: TextAlign.center,
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // =====================================================
              // MAIN FORM CARD
              // =====================================================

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

                    // =====================================================
                    // PERSONAL DETAILS
                    // =====================================================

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
                      label: 'Enter Your Full Name',
                      hint: 'Enter Your Full Name',
                      icon: Icons.person_outline,
                      textCapitalization: TextCapitalization.words,
                    ),

                    _buildField(
                      controller: _cnicController,
                      label: 'Enter Your CNIC',
                      hint: '13 digit CNIC without dashes',
                      icon: Icons.badge_outlined,
                      keyboardType: TextInputType.number,

                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],

                      maxLength: 13,
                    ),

                    _buildField(
                      controller: _fatherCnicController,
                      label: "Enter Father's CNIC",
                      hint: "13 digit Father's CNIC",
                      icon: Icons.people_outline,
                      keyboardType: TextInputType.number,

                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],

                      maxLength: 13,
                    ),

                    _buildField(
                      controller: _phoneController,
                      label: 'Enter Phone Number',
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
                      label: 'Enter Email',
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

                    // =====================================================
                    // FEE RESPONSIBILITY
                    // =====================================================

                    const Text(
                      'FEE RESPONSIBILITY',

                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF139675),
                        letterSpacing: 0.5,
                      ),
                    ),

                    const SizedBox(height: 8),

                    const Text(
                      'Who will be responsible for discussing the fee?',

                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.black87,
                        fontWeight: FontWeight.w500,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Row(
                      children: [

                        Expanded(
                          child: _buildFeeOption(
                            title: 'By Me',
                            value: 'ByMe',
                          ),
                        ),

                        const SizedBox(width: 10),

                        Expanded(
                          child: _buildFeeOption(
                            title: 'By Parent',
                            value: 'ByParent',
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),

                      child: Divider(
                        color: Color(0xFFEEEEEE),
                      ),
                    ),

                    // =====================================================
                    // LOCATION INFORMATION
                    // =====================================================

                    const Text(
                      'LOCATION',

                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF139675),
                        letterSpacing: 0.5,
                      ),
                    ),

                    const SizedBox(height: 10),

                    Container(
                      width: double.infinity,

                      padding: const EdgeInsets.all(12),

                      decoration: BoxDecoration(
                        color: const Color(0xFFEFFAF6),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFFD5F0E7),
                        ),
                      ),

                      child: Row(
                        children: [

                          const Icon(
                            Icons.location_on_outlined,
                            color: Color(0xFF139675),
                            size: 22,
                          ),

                          const SizedBox(width: 10),

                          Expanded(
                            child: Text(
                              selectedLocation == null
                                  ? 'Select your location on the map during registration.'
                                  : 'Location selected successfully.',

                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // =====================================================
                    // SECURITY
                    // =====================================================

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
                      hint: 'Enter Password',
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
                      hint: 'Confirm Password',
                      icon: Icons.lock_outline,
                      isPassword: true,
                      obscureText: _obscureConfirmPassword,

                      onToggleVisibility: () {
                        setState(() {
                          _obscureConfirmPassword =
                              !_obscureConfirmPassword;
                        });
                      },
                    ),

                    // =====================================================
                    // PASSWORD REQUIREMENTS
                    // =====================================================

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

                    // =====================================================
                    // REGISTER BUTTON
                    // =====================================================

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

                    // =====================================================
                    // LOGIN
                    // =====================================================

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
                                        builder: (_) =>
                                            const LoginScreen(),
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

// class StudentSignupScreen extends StatefulWidget {
//   const StudentSignupScreen({super.key});

//   @override
//   State<StudentSignupScreen> createState() =>
//       _StudentSignupScreenState();
// }

// class _StudentSignupScreenState extends State<StudentSignupScreen> {
//   // =====================================================
//   // CONTROLLERS
//   // =====================================================

//   final TextEditingController _nameController =
//       TextEditingController();

//   final TextEditingController _cnicController =
//       TextEditingController();

//   final TextEditingController _fatherCnicController =
//       TextEditingController();

//   final TextEditingController _phoneController =
//       TextEditingController();

//   final TextEditingController _emailController =
//       TextEditingController();

//   final TextEditingController _passwordController =
//       TextEditingController();

//   final TextEditingController _confirmPasswordController =
//       TextEditingController();

//   // =====================================================
//   // VARIABLES
//   // =====================================================

//   bool isLoading = false;

//   bool _obscurePassword = true;

//   bool _obscureConfirmPassword = true;

//   // Backend accepts only ByMe or ByParent.
//   String? _feeResponsibility;

//   final Color primaryColor = const Color(0xFF139675);

//   // =====================================================
//   // DISPOSE
//   // =====================================================

//   @override
//   void dispose() {
//     _nameController.dispose();
//     _cnicController.dispose();
//     _fatherCnicController.dispose();
//     _phoneController.dispose();
//     _emailController.dispose();
//     _passwordController.dispose();
//     _confirmPasswordController.dispose();

//     super.dispose();
//   }

//   // =====================================================
//   // SHOW MESSAGE
//   // =====================================================

//   void _showMessage(String message) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(message),
//         behavior: SnackBarBehavior.floating,
//         backgroundColor: const Color(0xFF333333),
//       ),
//     );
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
//   // VALIDATE ALL FIELDS
//   // =====================================================

//   bool _validateForm() {
//     final name = _nameController.text.trim();
//     final email = _emailController.text.trim();
//     final phone = _phoneController.text.trim();
//     final cnic = _cnicController.text.replaceAll('-', '').trim();
//     final fatherCnic =
//         _fatherCnicController.text.replaceAll('-', '').trim();

//     // Password is deliberately not trimmed.
//     final password = _passwordController.text;
//     final confirmPassword = _confirmPasswordController.text;

//     if (name.isEmpty) {
//       _showMessage('Please enter your full name.');
//       return false;
//     }

//     if (email.isEmpty) {
//       _showMessage('Please enter your email address.');
//       return false;
//     }

//     if (!RegExp(
//       r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
//     ).hasMatch(email)) {
//       _showMessage('Please enter a valid email address.');
//       return false;
//     }

//     // CNIC validation.
//     if (cnic.isEmpty) {
//       _showMessage('Please enter your CNIC.');
//       return false;
//     }

//     if (!RegExp(r'^[0-9]{13}$').hasMatch(cnic)) {
//       _showMessage('CNIC must contain exactly 13 digits.');
//       return false;
//     }

//     // Father CNIC validation.
//     if (fatherCnic.isEmpty) {
//       _showMessage("Please enter your Father's CNIC.");
//       return false;
//     }

//     if (!RegExp(r'^[0-9]{13}$').hasMatch(fatherCnic)) {
//       _showMessage(
//         "Father's CNIC must contain exactly 13 digits.",
//       );
//       return false;
//     }

//     // Phone validation.
//     if (phone.isEmpty) {
//       _showMessage('Please enter your cell phone number.');
//       return false;
//     }

//     if (!RegExp(r'^[0-9]{11}$').hasMatch(phone)) {
//       _showMessage(
//         'Phone number must contain exactly 11 digits.',
//       );
//       return false;
//     }

//     // Fee responsibility.
//     if (_feeResponsibility == null) {
//       _showMessage('Please select who will be responsible for the fee.');
//       return false;
//     }

//     // Password validation.
//     if (password.isEmpty) {
//       _showMessage('Please enter your password.');
//       return false;
//     }

//     final passwordError = _validatePassword(password);

//     if (passwordError != null) {
//       _showMessage(passwordError);
//       return false;
//     }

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
//   // REGISTER STUDENT
//   // =====================================================

//   Future<void> _handleSignup() async {
//     if (isLoading) return;

//     // STEP 1: VALIDATE FORM.
//     if (!_validateForm()) return;

//     setState(() {
//       isLoading = true;
//     });

//     try {
//       // =====================================================
//       // STEP 2: SELECT LOCATION
//       // =====================================================

//       final LatLng? location = await Navigator.push<LatLng>(
//         context,
//         MaterialPageRoute(
//           builder: (_) => const MapLocationScreen(),
//         ),
//       );

//       if (!mounted) return;

//       if (location == null) {
//         _showMessage('Please select your location.');
//         return;
//       }

//       // =====================================================
//       // STEP 3: PREPARE REGISTRATION DATA
//       // =====================================================

//       final String name = _nameController.text.trim();

//       final String email =
//           _emailController.text.trim().toLowerCase();

//       final String phone = _phoneController.text.trim();

//       final String cnic = _cnicController.text
//           .replaceAll('-', '')
//           .trim();

//       final String fatherCnic = _fatherCnicController.text
//           .replaceAll('-', '')
//           .trim();

//       final String password = _passwordController.text;

//       // =====================================================
//       // STEP 4: REGISTER STUDENT
//       // =====================================================

//       final reg = await ApiClient.post(
//         '/api/Auth/register',
//         {
//           'fullName': name,
//           'email': email,
//           'phone': phone,
//           'cnic': cnic,
//           'fatherCNIC': fatherCnic,
//           'password': password,
//           'role': 'Student',
//           'feeResponsibility': _feeResponsibility,
//         },
//         auth: false,
//       );

//       if (!mounted) return;

//       // =====================================================
//       // STEP 5: CHECK REGISTRATION RESPONSE
//       // =====================================================

//       if (reg.statusCode != 200) {
//         final message =
//             ApiClient.messageFromBody(reg.body) ??
//             'Registration failed. Please try again.';

//         _showMessage(message);
//         return;
//       }

//       // =====================================================
//       // STEP 6: DECODE RESPONSE
//       // =====================================================

//       final dynamic decoded = jsonDecode(
//         utf8.decode(reg.bodyBytes),
//       );

//       if (decoded is! Map<String, dynamic>) {
//         _showMessage('Invalid registration response from server.');
//         return;
//       }

//       final dynamic userId = decoded['userId'];

//       if (userId == null) {
//         _showMessage('User ID missing from registration response.');
//         return;
//       }

//       final int? uid = userId is int
//           ? userId
//           : int.tryParse(userId.toString());

//       if (uid == null) {
//         _showMessage('Invalid user ID returned by server.');
//         return;
//       }

//       // =====================================================
//       // STEP 7: SAVE STUDENT LOCATION
//       // =====================================================

//       final loc = await ApiClient.post(
//         '/api/Auth/update-location',
//         {
//           'userId': uid,
//           'latitude': location.latitude,
//           'longitude': location.longitude,
//         },
//         auth: false,
//       );

//       if (!mounted) return;

//       if (loc.statusCode != 200) {
//         final message =
//             ApiClient.messageFromBody(loc.body) ??
//             'Account created, but location could not be saved.';

//         _showMessage(message);
//         return;
//       }

//       // =====================================================
//       // STEP 8: SUCCESS
//       // =====================================================

//       _showMessage('Account created successfully. Please log in.');

//       // =====================================================
//       // STEP 9: NAVIGATE TO LOGIN
//       // =====================================================

//       Navigator.pushAndRemoveUntil(
//         context,
//         MaterialPageRoute(
//           builder: (_) => const LoginScreen(),
//         ),
//         (route) => false,
//       );
//     } catch (e) {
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
//   // FEE RESPONSIBILITY OPTION
//   // =====================================================

//   Widget _buildFeeOption({
//     required String title,
//     required String value,
//   }) {
//     final bool selected = _feeResponsibility == value;

//     return InkWell(
//       onTap: isLoading
//           ? null
//           : () {
//               setState(() {
//                 _feeResponsibility = value;
//               });
//             },
//       borderRadius: BorderRadius.circular(10),
//       child: Container(
//         padding: const EdgeInsets.symmetric(
//           vertical: 12,
//           horizontal: 8,
//         ),
//         decoration: BoxDecoration(
//           color: selected
//               ? primaryColor.withOpacity(0.08)
//               : const Color(0xFFFAFAFA),
//           borderRadius: BorderRadius.circular(10),
//           border: Border.all(
//             color: selected
//                 ? primaryColor
//                 : const Color(0xFFE0E0E0),
//             width: selected ? 1.5 : 1,
//           ),
//         ),
//         child: Row(
//           children: [
//             Radio<String>(
//               value: value,
//               groupValue: _feeResponsibility,
//               activeColor: primaryColor,
//               onChanged: isLoading
//                   ? null
//                   : (newValue) {
//                       setState(() {
//                         _feeResponsibility = newValue;
//                       });
//                     },
//             ),
//             Expanded(
//               child: Text(
//                 title,
//                 style: TextStyle(
//                   fontSize: 14,
//                   fontWeight: selected
//                       ? FontWeight.bold
//                       : FontWeight.w500,
//                   color: Colors.black87,
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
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
//     TextCapitalization textCapitalization =
//         TextCapitalization.none,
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

//               // =====================================================
//               // HEADER
//               // =====================================================

//               Column(
//                 children: [
//                   Image.asset(
//                     'assets/images/logo.png',
//                     height: 70,
//                   ),
//                   const SizedBox(height: 12),
//                   const Text(
//                     'Create Your Account',
//                     style: TextStyle(
//                       fontSize: 22,
//                       fontWeight: FontWeight.bold,
//                       color: Colors.black87,
//                     ),
//                   ),
//                   const SizedBox(height: 6),
//                   const Text(
//                     'Fill in your details to get started as a student',
//                     style: TextStyle(
//                       fontSize: 14,
//                       color: Colors.grey,
//                     ),
//                     textAlign: TextAlign.center,
//                   ),
//                 ],
//               ),

//               const SizedBox(height: 20),

//               // =====================================================
//               // FORM CONTAINER
//               // =====================================================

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
//                     // =====================================================
//                     // PERSONAL DETAILS
//                     // =====================================================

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
//                       label: 'Enter Your Full Name',
//                       hint: 'Enter Your Full Name',
//                       icon: Icons.person_outline,
//                       textCapitalization: TextCapitalization.words,
//                     ),

//                     _buildField(
//                       controller: _cnicController,
//                       label: 'Enter Your CNIC',
//                       hint: '13 digit CNIC without dashes',
//                       icon: Icons.badge_outlined,
//                       keyboardType: TextInputType.number,
//                       inputFormatters: [
//                         FilteringTextInputFormatter.digitsOnly,
//                       ],
//                       maxLength: 13,
//                     ),

//                     _buildField(
//                       controller: _fatherCnicController,
//                       label: "Enter Father's CNIC",
//                       hint: "13 digit Father's CNIC",
//                       icon: Icons.people_outline,
//                       keyboardType: TextInputType.number,
//                       inputFormatters: [
//                         FilteringTextInputFormatter.digitsOnly,
//                       ],
//                       maxLength: 13,
//                     ),

//                     _buildField(
//                       controller: _phoneController,
//                       label: 'Enter Phone Number',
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
//                       label: 'Enter Email',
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

//                     // =====================================================
//                     // FEE RESPONSIBILITY
//                     // =====================================================

//                     const SizedBox(height: 4),

//                     const Text(
//                       'FEE RESPONSIBILITY',
//                       style: TextStyle(
//                         fontSize: 13,
//                         fontWeight: FontWeight.bold,
//                         color: Color(0xFF139675),
//                         letterSpacing: 0.5,
//                       ),
//                     ),

//                     const SizedBox(height: 8),

//                     const Text(
//                       'Who will be responsible for discussing the fee?',
//                       style: TextStyle(
//                         fontSize: 13,
//                         color: Colors.black87,
//                         fontWeight: FontWeight.w500,
//                       ),
//                     ),

//                     const SizedBox(height: 8),

//                     Row(
//                       children: [
//                         Expanded(
//                           child: _buildFeeOption(
//                             title: 'By Me',
//                             value: 'ByMe',
//                           ),
//                         ),
//                         const SizedBox(width: 10),
//                         Expanded(
//                           child: _buildFeeOption(
//                             title: 'By Parent',
//                             value: 'ByParent',
//                           ),
//                         ),
//                       ],
//                     ),

//                     const SizedBox(height: 12),

//                     const Padding(
//                       padding: EdgeInsets.symmetric(vertical: 8),
//                       child: Divider(
//                         color: Color(0xFFEEEEEE),
//                       ),
//                     ),

//                     // =====================================================
//                     // SECURITY
//                     // =====================================================

//                     const SizedBox(height: 4),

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
//                       hint: 'Enter Password',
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
//                       hint: 'Confirm Password',
//                       icon: Icons.lock_outline,
//                       isPassword: true,
//                       obscureText: _obscureConfirmPassword,
//                       onToggleVisibility: () {
//                         setState(() {
//                           _obscureConfirmPassword =
//                               !_obscureConfirmPassword;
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

//                     // =====================================================
//                     // REGISTER BUTTON
//                     // =====================================================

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

//                     // =====================================================
//                     // LOGIN
//                     // =====================================================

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
//                                         builder: (_) =>
//                                             const LoginScreen(),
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

// // class StudentSignupScreen extends StatefulWidget {
// //   const StudentSignupScreen({super.key});

// //   @override
// //   State<StudentSignupScreen> createState() => _StudentSignupScreenState();
// // }

// // class _StudentSignupScreenState extends State<StudentSignupScreen> {
// //   final _nameController = TextEditingController();
// //   final _cnicController = TextEditingController();
// //   final _fatherCnicController = TextEditingController();
// //   final _phoneController = TextEditingController();
// //   final _emailController = TextEditingController();
// //   final _passwordController = TextEditingController();
// //   final _confirmPasswordController = TextEditingController();

// //   bool isLoading = false;
// //   bool _obscurePassword = true;
// //   bool _obscureConfirmPassword = true;

// //   // ⭐ NEW:
// //   // Student fee responsibility.
// //   // Backend accepts only: ByMe OR ByParent
// //   String? _feeResponsibility;

// //   @override
// //   void dispose() {
// //     _nameController.dispose();
// //     _fatherCnicController.dispose();
// //     _cnicController.dispose();
// //     _phoneController.dispose();
// //     _emailController.dispose();
// //     _passwordController.dispose();
// //     _confirmPasswordController.dispose();
// //     super.dispose();
// //   }

// //   Future<void> _handleSignup() async {
// //     final name = _nameController.text.trim();
// //     final email = _emailController.text.trim();
// //     final pass = _passwordController.text.trim();
// //     final confirm = _confirmPasswordController.text.trim();
// //     final phone = _phoneController.text.trim();
// //     final cnic = _cnicController.text.trim();
// //     final fatherCnic = _fatherCnicController.text.trim();

// //     // =====================================================
// //     // VALIDATION
// //     // =====================================================

// //     if (name.isEmpty ||
// //         email.isEmpty ||
// //         pass.isEmpty ||
// //         cnic.isEmpty ||
// //         fatherCnic.isEmpty) {
// //       _showMessage(
// //         'Please fill name, email, password, CNIC, and Father CNIC',
// //       );
// //       return;
// //     }

// //     if (pass != confirm) {
// //       _showMessage('Passwords do not match');
// //       return;
// //     }

// //     // ⭐ NEW:
// //     // Backend requires feeResponsibility for Student.
// //     if (_feeResponsibility == null) {
// //       _showMessage('Please select who will discuss the fee');
// //       return;
// //     }

// //     setState(() => isLoading = true);

// //     // =====================================================
// //     // SELECT LOCATION
// //     // =====================================================

// //     final result = await Navigator.push<LatLng>(
// //       context,
// //       MaterialPageRoute(
// //         builder: (_) => const MapLocationScreen(),
// //       ),
// //     );

// //     if (!mounted) return;

// //     if (result == null) {
// //       setState(() => isLoading = false);
// //       _showMessage('Please select location');
// //       return;
// //     }

// //     try {
// //       // =====================================================
// //       // 1. REGISTER STUDENT
// //       // =====================================================

// //       final reg = await ApiClient.post(
// //         '/api/Auth/register',
// //         {
// //           'fullName': name,
// //           'email': email,
// //           'phone': phone.isEmpty ? '—' : phone,
// //           'cnic': cnic,
// //           'fatherCNIC': fatherCnic,
// //           'password': pass,
// //           'role': 'Student',

// //           // ⭐ NEW:
// //           // VERY IMPORTANT.
// //           // Backend checks this value:
// //           //
// //           // "ByMe"
// //           // OR
// //           // "ByParent"
// //           //
// //           'feeResponsibility': _feeResponsibility,
// //         },
// //         auth: false,
// //       );

// //       // =====================================================
// //       // CHECK REGISTRATION RESPONSE
// //       // =====================================================

// //       if (reg.statusCode != 200) {
// //         final msg =
// //             ApiClient.messageFromBody(reg.body) ??
// //             'Registration failed';

// //         if (mounted) {
// //           _showMessage(msg);
// //           setState(() => isLoading = false);
// //         }

// //         return;
// //       }

// //       // =====================================================
// //       // 2. READ USER ID
// //       // =====================================================

// //       final regData =
// //           jsonDecode(
// //             utf8.decode(reg.bodyBytes),
// //           ) as Map<String, dynamic>;

// //       final userId = regData['userId'];

// //       if (userId == null) {
// //         if (mounted) {
// //           _showMessage(
// //             'Unexpected server response: userId missing',
// //           );
// //           setState(() => isLoading = false);
// //         }

// //         return;
// //       }

// //       final uid = userId is int
// //           ? userId
// //           : int.tryParse(userId.toString());

// //       if (uid == null) {
// //         if (mounted) {
// //           _showMessage(
// //             'Invalid user ID returned by server',
// //           );
// //           setState(() => isLoading = false);
// //         }

// //         return;
// //       }

// //       // =====================================================
// //       // 3. SAVE LOCATION
// //       // =====================================================

// //       final loc = await ApiClient.post(
// //         '/api/Auth/update-location',
// //         {
// //           'userId': uid,
// //           'latitude': result.latitude,
// //           'longitude': result.longitude,
// //         },
// //         auth: false,
// //       );

// //       if (loc.statusCode != 200) {
// //         final msg =
// //             ApiClient.messageFromBody(loc.body) ??
// //             'Could not save location';

// //         if (mounted) {
// //           _showMessage(msg);
// //           setState(() => isLoading = false);
// //         }

// //         return;
// //       }

// //       // =====================================================
// //       // LOCATION SAVED
// //       // =====================================================
// //       //
// //       // We DO NOT save location in AuthStore here.
// //       //
// //       // Student is not logged in yet.
// //       //
// //       // Login API should return latitude/longitude,
// //       // then LoginScreen can save it into AuthStore.
// //       // =====================================================

// //       if (!mounted) return;

// //       _showMessage(
// //         'Account created. Please log in.',
// //       );

// //       // =====================================================
// //       // 4. GO TO LOGIN
// //       // =====================================================

// //       Navigator.pushReplacement(
// //         context,
// //         MaterialPageRoute(
// //           builder: (_) => const LoginScreen(),
// //         ),
// //       );
// //     } catch (e) {
// //       if (mounted) {
// //         _showMessage(
// //           'Network error: $e',
// //         );
// //       }
// //     } finally {
// //       if (mounted) {
// //         setState(() => isLoading = false);
// //       }
// //     }
// //   }

// //   void _showMessage(String msg) {
// //     ScaffoldMessenger.of(context).showSnackBar(
// //       SnackBar(
// //         content: Text(msg),
// //       ),
// //     );
// //   }

// //   @override
// //   Widget build(BuildContext context) {
// //     final primaryColor = const Color(0xFF139675);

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

// //               // =====================================================
// //               // HEADER
// //               // =====================================================

// //               Column(
// //                 children: [
// //                   Image.asset(
// //                     'assets/images/logo.png',
// //                     height: 70,
// //                   ),
// //                   const SizedBox(height: 12),
// //                   const Text(
// //                     'Create Your Account',
// //                     style: TextStyle(
// //                       fontSize: 22,
// //                       fontWeight: FontWeight.bold,
// //                       color: Colors.black87,
// //                     ),
// //                   ),
// //                   const SizedBox(height: 6),
// //                   const Text(
// //                     'Fill in your details to get started as a student',
// //                     style: TextStyle(
// //                       fontSize: 14,
// //                       color: Colors.grey,
// //                     ),
// //                     textAlign: TextAlign.center,
// //                   ),
// //                 ],
// //               ),

// //               const SizedBox(height: 20),

// //               // =====================================================
// //               // FORM CONTAINER
// //               // =====================================================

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
// //                     // =====================================================
// //                     // PERSONAL DETAILS
// //                     // =====================================================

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
// //                       label: 'Enter Your Full Name',
// //                       hint: 'Enter Your Full Name',
// //                       icon: Icons.person_outline,
// //                       primaryColor: primaryColor,
// //                     ),

// //                     _buildField(
// //                       controller: _cnicController,
// //                       label: 'Enter Your CNIC',
// //                       hint: 'Enter Your CNIC',
// //                       icon: Icons.badge_outlined,
// //                       primaryColor: primaryColor,
// //                     ),

// //                     _buildField(
// //                       controller: _fatherCnicController,
// //                       label: "Enter Father's CNIC",
// //                       hint: "Enter Father's CNIC",
// //                       icon: Icons.people_outline,
// //                       primaryColor: primaryColor,
// //                     ),

// //                     _buildField(
// //                       controller: _phoneController,
// //                       label: 'Enter Phone Number',
// //                       hint: 'Enter Phone Number',
// //                       icon: Icons.phone_outlined,
// //                       primaryColor: primaryColor,
// //                       keyboardType: TextInputType.phone,
// //                     ),

// //                     _buildField(
// //                       controller: _emailController,
// //                       label: 'Enter Email',
// //                       hint: 'Enter Email',
// //                       icon: Icons.email_outlined,
// //                       primaryColor: primaryColor,
// //                       keyboardType: TextInputType.emailAddress,
// //                     ),

// //                     const Padding(
// //                       padding: EdgeInsets.symmetric(
// //                         vertical: 8.0,
// //                       ),
// //                       child: Divider(
// //                         color: Color(0xFFEEEEEE),
// //                       ),
// //                     ),

// //                     // =====================================================
// //                     // ⭐ NEW: FEE RESPONSIBILITY
// //                     // =====================================================

// //                     const SizedBox(height: 4),

// //                     const Text(
// //                       'FEE DISCUSS',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.bold,
// //                         color: Color(0xFF139675),
// //                         letterSpacing: 0.5,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 8),

// //                     const Text(
// //                       'Who will discuss the fee?',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         color: Colors.black87,
// //                         fontWeight: FontWeight.w500,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 8),

// //                     // ⭐ NEW:
// //                     // By Me / By Parent selection
// //                     Row(
// //                       children: [
// //                         Expanded(
// //                           child: _buildFeeOption(
// //                             title: 'By Me',
// //                             value: 'ByMe',
// //                             primaryColor: primaryColor,
// //                           ),
// //                         ),

// //                         const SizedBox(width: 10),

// //                         Expanded(
// //                           child: _buildFeeOption(
// //                             title: 'By Parent',
// //                             value: 'ByParent',
// //                             primaryColor: primaryColor,
// //                           ),
// //                         ),
// //                       ],
// //                     ),

// //                     const SizedBox(height: 12),

// //                     const Padding(
// //                       padding: EdgeInsets.symmetric(
// //                         vertical: 8.0,
// //                       ),
// //                       child: Divider(
// //                         color: Color(0xFFEEEEEE),
// //                       ),
// //                     ),

// //                     // =====================================================
// //                     // SECURITY
// //                     // =====================================================

// //                     const SizedBox(height: 4),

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
// //                       hint: 'Password',
// //                       icon: Icons.lock_outline,
// //                       isPassword: true,
// //                       obscureText: _obscurePassword,
// //                       onToggleVisibility: () {
// //                         setState(() {
// //                           _obscurePassword =
// //                               !_obscurePassword;
// //                         });
// //                       },
// //                       primaryColor: primaryColor,
// //                     ),

// //                     _buildField(
// //                       controller: _confirmPasswordController,
// //                       label: 'Confirm Password',
// //                       hint: 'Confirm Password',
// //                       icon: Icons.lock_outline,
// //                       isPassword: true,
// //                       obscureText: _obscureConfirmPassword,
// //                       onToggleVisibility: () {
// //                         setState(() {
// //                           _obscureConfirmPassword =
// //                               !_obscureConfirmPassword;
// //                         });
// //                       },
// //                       primaryColor: primaryColor,
// //                     ),

// //                     const SizedBox(height: 10),

// //                     // =====================================================
// //                     // REGISTER BUTTON
// //                     // =====================================================

// //                     SizedBox(
// //                       width: double.infinity,
// //                       height: 50,
// //                       child: isLoading
// //                           ? Center(
// //                               child:
// //                                   CircularProgressIndicator(
// //                                 valueColor:
// //                                     AlwaysStoppedAnimation<Color>(
// //                                   primaryColor,
// //                                 ),
// //                               ),
// //                             )
// //                           : ElevatedButton(
// //                               onPressed: _handleSignup,
// //                               style: ElevatedButton.styleFrom(
// //                                 backgroundColor:
// //                                     primaryColor,
// //                                 foregroundColor:
// //                                     Colors.white,
// //                                 elevation: 0,
// //                                 shape:
// //                                     RoundedRectangleBorder(
// //                                   borderRadius:
// //                                       BorderRadius.circular(
// //                                     10,
// //                                   ),
// //                                 ),
// //                               ),
// //                               child: const Text(
// //                                 'Register',
// //                                 style: TextStyle(
// //                                   fontSize: 16,
// //                                   fontWeight:
// //                                       FontWeight.bold,
// //                                 ),
// //                               ),
// //                             ),
// //                     ),

// //                     const SizedBox(height: 12),

// //                     // =====================================================
// //                     // LOGIN
// //                     // =====================================================

// //                     Center(
// //                       child: Row(
// //                         mainAxisAlignment:
// //                             MainAxisAlignment.center,
// //                         children: [
// //                           const Text(
// //                             'Already have an account? ',
// //                             style: TextStyle(
// //                               color: Colors.black54,
// //                               fontSize: 14,
// //                             ),
// //                           ),
// //                           GestureDetector(
// //                             onTap: () {
// //                               Navigator.pushReplacement(
// //                                 context,
// //                                 MaterialPageRoute(
// //                                   builder: (_) =>
// //                                       const LoginScreen(),
// //                                 ),
// //                               );
// //                             },
// //                             child: Text(
// //                               'Log in',
// //                               style: TextStyle(
// //                                 color: primaryColor,
// //                                 fontWeight:
// //                                     FontWeight.bold,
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

// //   // =====================================================
// //   // ⭐ NEW: FEE OPTION WIDGET
// //   // =====================================================

// //   Widget _buildFeeOption({
// //     required String title,
// //     required String value,
// //     required Color primaryColor,
// //   }) {
// //     final bool selected =
// //         _feeResponsibility == value;

// //     return InkWell(
// //       onTap: () {
// //         setState(() {
// //           _feeResponsibility = value;
// //         });
// //       },
// //       borderRadius: BorderRadius.circular(10),
// //       child: Container(
// //         padding: const EdgeInsets.symmetric(
// //           vertical: 12,
// //           horizontal: 8,
// //         ),
// //         decoration: BoxDecoration(
// //           color: selected
// //               ? primaryColor.withOpacity(0.08)
// //               : const Color(0xFFFAFAFA),
// //           borderRadius: BorderRadius.circular(10),
// //           border: Border.all(
// //             color: selected
// //                 ? primaryColor
// //                 : const Color(0xFFE0E0E0),
// //             width: selected ? 1.5 : 1,
// //           ),
// //         ),
// //         child: Row(
// //           children: [
// //             Radio<String>(
// //               value: value,
// //               groupValue: _feeResponsibility,
// //               activeColor: primaryColor,
// //               onChanged: (newValue) {
// //                 setState(() {
// //                   _feeResponsibility = newValue;
// //                 });
// //               },
// //             ),
// //             Expanded(
// //               child: Text(
// //                 title,
// //                 style: TextStyle(
// //                   fontSize: 14,
// //                   fontWeight: selected
// //                       ? FontWeight.bold
// //                       : FontWeight.w500,
// //                   color: Colors.black87,
// //                 ),
// //               ),
// //             ),
// //           ],
// //         ),
// //       ),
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
// //     bool isPassword = false,
// //     bool obscureText = false,
// //     VoidCallback? onToggleVisibility,
// //     TextInputType? keyboardType,
// //     required Color primaryColor,
// //   }) {
// //     return Padding(
// //       padding: const EdgeInsets.only(bottom: 16),
// //       child: Column(
// //         crossAxisAlignment:
// //             CrossAxisAlignment.start,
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
// //             obscureText:
// //                 isPassword ? obscureText : false,
// //             keyboardType: keyboardType,
// //             decoration: InputDecoration(
// //               hintText: hint,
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
// //                       onPressed:
// //                           onToggleVisibility,
// //                     )
// //                   : null,
// //               filled: true,
// //               fillColor:
// //                   const Color(0xFFFAFAFA),
// //               contentPadding:
// //                   const EdgeInsets.symmetric(
// //                 vertical: 14,
// //                 horizontal: 12,
// //               ),
// //               enabledBorder:
// //                   OutlineInputBorder(
// //                 borderRadius:
// //                     BorderRadius.circular(10),
// //                 borderSide:
// //                     const BorderSide(
// //                   color: Color(0xFFE0E0E0),
// //                   width: 1,
// //                 ),
// //               ),
// //               focusedBorder:
// //                   OutlineInputBorder(
// //                 borderRadius:
// //                     BorderRadius.circular(10),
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
// // }