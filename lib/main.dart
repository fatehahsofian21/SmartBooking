import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Ensure no line like: 'import 'firebase_options.dart';' is present

import 'dashboard.dart';
import 'myBooking.dart';
import 'AppDash.dart';
import 'DriDash.dart';

// ⭐️ MANUAL CONFIGURATION: DEFINE YOUR FIREBASE OPTIONS HERE ⭐️
// 🛑 CRITICAL: YOU MUST REPLACE THE PLACEHOLDERS BELOW WITH YOUR ACTUAL KEYS 🛑
const FirebaseOptions kDefaultFirebaseOptions = FirebaseOptions(
  // The API key you provided earlier
  apiKey: "AIzaSyDv_Id7QCJKYDxZXSl0_wOU_GqGIZpFBM4",           // Get from Project Settings -> Your apps -> Web API Key
  appId: "1:1026663384766:android:c9abcbaa2cdc386b4a00ef",             // Get from Project Settings -> Your apps -> App ID
  messagingSenderId: "1026663384766", // Get from Project Settings -> Cloud Messaging -> Sender ID
  projectId: "ebooking-perkeso-ff4c3",     // Get from Project Settings -> General -> Project ID
  storageBucket: "ebooking-perkeso-ff4c3.appspot.com", // Get from Project Settings -> General -> Storage bucket
);


// --- Colors ---
const Color kPrimaryColor = Color(0xFF007DC5); // Primary Blue
const Color kAccentColor = Color(0xFF8DC63E); // Secondary Green
const Color kWarningColor = Colors.red;
const Color kBackgroundColor = Color(0xFFF5F5F5); // Background 800
const Color kLightBlueWave = Color(0xFFE0F7FA); // Light cyan for the waves

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // ⭐️ INITIALIZE FIREBASE USING MANUAL OPTIONS ⭐️
  try {
    await Firebase.initializeApp(
      // Ensure you are using kDefaultFirebaseOptions here, NOT DefaultFirebaseOptions.currentPlatform
      options: kDefaultFirebaseOptions,
    );
  } catch (e) {
    // This will print if the keys in kDefaultFirebaseOptions are wrong or missing
    print("FATAL ERROR: Firebase Initialization Failed. Check your kDefaultFirebaseOptions keys! Error: $e");
  }
  
  runApp(const IBookingApp());
}

class IBookingApp extends StatelessWidget {
  const IBookingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PERKESO SmartBooking',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        fontFamily: 'Roboto',
        textTheme: const TextTheme(
          displayLarge: TextStyle(
              fontSize: 40, fontWeight: FontWeight.w700, color: Colors.white),
          displayMedium: TextStyle(
              fontSize: 28, fontWeight: FontWeight.w600, color: Colors.white),
          displaySmall: TextStyle(
              fontSize: 22, fontWeight: FontWeight.w500, color: Colors.white),
          bodyLarge: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w400, color: Colors.black),
        ),
        primaryColor: kPrimaryColor,
        colorScheme: const ColorScheme.light(
          primary: kPrimaryColor,
          secondary: kAccentColor,
        ),
      ),
      home: const LoginPage(),
      routes: {
        '/login': (context) => const LoginPage(),
        '/dashboard': (context) => const DashboardScreen(),
        '/myBookingPage': (context) => MyBookingPage(),
        '/appdash': (context) => const AppDash(),
        '/dridash': (context) => const DriDash(),
      },
    );
  }
}

// --- START: Wavy Background Clippers ---
// (Wavy Clipper classes are unchanged)
class TopWaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    var path = Path();
    path.lineTo(0, size.height * 0.8);
    var firstControlPoint = Offset(size.width / 4, size.height);
    var firstEndPoint = Offset(size.width / 2.25, size.height - 30.0);
    path.quadraticBezierTo(firstControlPoint.dx, firstControlPoint.dy,
        firstEndPoint.dx, firstEndPoint.dy);

    var secondControlPoint =
        Offset(size.width - (size.width / 3.25), size.height - 65);
    var secondEndPoint = Offset(size.width, size.height - 40);
    path.quadraticBezierTo(secondControlPoint.dx, secondControlPoint.dy,
        secondEndPoint.dx, secondEndPoint.dy);

    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}

class BottomWaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    var path = Path();
    path.moveTo(0, size.height);
    path.lineTo(size.width, size.height);
    path.lineTo(size.width, 20);
    var firstControlPoint = Offset(size.width * 0.75, 0);
    var firstEndPoint = Offset(size.width * 0.5, 30);
    path.quadraticBezierTo(firstControlPoint.dx, firstControlPoint.dy,
        firstEndPoint.dx, firstEndPoint.dy);

    var secondControlPoint = Offset(size.width * 0.25, 60);
    var secondEndPoint = Offset(0, 40);
    path.quadraticBezierTo(secondControlPoint.dx, secondControlPoint.dy,
        secondEndPoint.dx, secondEndPoint.dy);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}
// --- END: Wavy Background Clippers ---

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  bool _isPasswordVisible = false;
  String? errorMessage;
  bool _isLoading = false; 

  // Login logic using Firebase Auth
  void _handleLogin(BuildContext context) async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() => errorMessage = "Please enter both email and password.");
      return;
    }

    setState(() {
      _isLoading = true;
      errorMessage = null;
    });

    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final userEmail = credential.user!.email;

      if (!mounted) return;

      // Role-based navigation using email prefix
      if (userEmail != null) {
        if (userEmail.startsWith("driver@")) {
          // Changed to pushNamedAndRemoveUntil for proper navigation flow after login
          Navigator.of(context).pushNamedAndRemoveUntil('/dridash', (route) => false);
        } else if (userEmail.startsWith("approver@")) {
          // Changed to pushNamedAndRemoveUntil for proper navigation flow after login
          Navigator.of(context).pushNamedAndRemoveUntil('/appdash', (route) => false);
        } else {
          // Changed to pushNamedAndRemoveUntil for proper navigation flow after login
          Navigator.of(context).pushNamedAndRemoveUntil('/dashboard', (route) => false);
        }
      }

    } on FirebaseAuthException catch (e) {
      String msg = "Login failed. Please check your credentials.";
      
      if (e.code == 'user-not-found' || e.code == 'wrong-password') {
        msg = "Email or password entered is incorrect. Please register first if you do not have an account.";
      } else if (e.code == 'invalid-email') {
        msg = "The email address is not valid or Firebase configuration is incorrect.";
      }

      setState(() => errorMessage = msg);
    } catch (e) {
      setState(() => errorMessage = "An unknown error occurred. Try again.");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // Password reset logic (sends a password reset email)
  void _resetPassword() async {
    final email = emailController.text.trim();

    if (email.isEmpty) {
      setState(() => errorMessage = "Please enter your email to reset the password.");
      return;
    }

    setState(() {
      _isLoading = true;
      errorMessage = null;
    });

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("Password Reset Sent"),
          content: Text(
              "A password reset link has been sent to $email. Please check your inbox."),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("OK"),
            ),
          ],
        ),
      );

    } on FirebaseAuthException catch (e) {
      String msg = "Failed to send password reset email.";
      if (e.code == 'user-not-found' || e.code == 'invalid-email') {
        msg = "No user found with that email or the email format is invalid.";
      }
      setState(() => errorMessage = msg);
    } catch (e) {
      setState(() => errorMessage = "An unexpected error occurred during password reset.");
    } finally {
      setState(() => _isLoading = false);
    }
  }


  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.grey),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.0),
        borderSide: BorderSide(color: Colors.grey.shade400, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.0),
        borderSide: const BorderSide(color: kPrimaryColor, width: 1.8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: kBackgroundColor,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ClipPath(
              clipper: TopWaveClipper(),
              child: Container(
                height: screenHeight * 0.15,
                color: const Color.fromARGB(255, 182, 224, 230),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: ClipPath(
              clipper: BottomWaveClipper(),
              child: Container(
                height: screenHeight * 0.13,
                 color: const Color.fromARGB(255, 182, 224, 230),
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Center(
                      child: Column(
                        children: [
                          // NOTE: Ensure you have an asset named 'assets/perkeso.png'
                          Image.asset('assets/perkeso.png',
                              height: 90, fit: BoxFit.contain), 
                          const SizedBox(height: 8.0),
                          const Text(
                            'SmartBooking',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                color: kPrimaryColor),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 36.0),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      style: const TextStyle(color: Colors.black),
                      cursorColor: kPrimaryColor,
                      decoration: _fieldDecoration('Email'),
                    ),
                    const SizedBox(height: 16.0),
                    TextField(
                      controller: passwordController,
                      obscureText: !_isPasswordVisible,
                      style: const TextStyle(color: Colors.black),
                      cursorColor: kPrimaryColor,
                      decoration: _fieldDecoration('Password').copyWith(
                        suffixIcon: IconButton(
                          icon: Icon(
                              _isPasswordVisible
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                              color: Colors.grey),
                          onPressed: () =>
                              setState(() => _isPasswordVisible = !_isPasswordVisible),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _isLoading ? null : _resetPassword, 
                        child: const Text(
                          'Forgot password?',
                          style: TextStyle(
                            color: kPrimaryColor,
                            decoration: TextDecoration.underline,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.0,
                          ),
                        ),
                      ),
                    ),
                    if (errorMessage != null)
                      Padding(
                        padding:
                            const EdgeInsets.only(top: 6.0, bottom: 6.0),
                        child: Text(errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: kWarningColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.0)),
                      ),
                    const SizedBox(height: 18.0),
                    GradientButton(
                      text: 'Login',
                      onPressed: _isLoading ? () {} : () => _handleLogin(context), 
                      gradient: LinearGradient(
                        colors: [
                          kPrimaryColor,
                          Color.lerp(kPrimaryColor, Colors.blue, 0.4)!
                        ],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      isLoading: _isLoading, 
                    ),
                    const SizedBox(height: 22.0),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      child: Text(
                        '**Please login using your PERKESO email address and password.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 12.0,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class GradientButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  final Gradient gradient;
  final bool isLoading; 

  const GradientButton({
    super.key,
    required this.text,
    required this.onPressed,
    required this.gradient,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50.0,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(10.0),
        // FIXED: Corrected the typo 'boxBoxShadow' to 'boxShadow'
        boxShadow: [
          BoxShadow(
              color: Colors.blue.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 6)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isLoading ? null : onPressed,
          borderRadius: BorderRadius.circular(10.0),
          child: Center(
            child: isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 3,
                    ),
                  )
                : Text(text, 
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18.0,
                        fontWeight: FontWeight.bold)),
          ),
        ),
      ),
    );
  }
}