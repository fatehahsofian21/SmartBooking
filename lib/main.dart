import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
// Import for persistent login state
import 'package:shared_preferences/shared_preferences.dart'; 

import 'dashboard.dart';
import 'myBooking.dart';
import 'AppDash.dart';
import 'DriDash.dart';
import 'dashboard2.dart'; 

// ⭐️ MANUAL CONFIGURATION: DEFINE YOUR FIREBASE OPTIONS HERE ⭐️
const FirebaseOptions kDefaultFirebaseOptions = FirebaseOptions(
  apiKey: "AIzaSyDv_Id7QCJKYDxZXSl0_wOU_GqGIZpFBM4",
  appId: "1:1026663384766:android:c9abcbaa2cdc386b4a00ef",
  messagingSenderId: "1026663384766",
  projectId: "ebooking-perkeso-ff4c3",
  storageBucket: "ebooking-perkeso-ff4c3.appspot.com",
);


// --- Colors ---
const Color kPrimaryColor = Color(0xFF007DC5); // Primary Blue
const Color kAccentColor = Color(0xFF8DC63E); // Secondary Green
const Color kWarningColor = Colors.red;
const Color kBackgroundColor = Color(0xFFF5F5F5); // Background 800
const Color kLightBlueWave = Color(0xFFE0F7FA); // Light cyan for the waves


// ⭐️ MODIFIED main(): Removed initial route logic. ⭐️
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 1. INITIALIZE FIREBASE ONLY
  try {
    await Firebase.initializeApp(
      options: kDefaultFirebaseOptions,
    );
  } catch (e) {
    // This FATAL error is the one you must ensure is gone first!
    print("FATAL ERROR: Firebase Initialization Failed. Error: $e"); 
  }

  // 2. Run the App, letting the AuthWrapper handle the initial screen.
  runApp(const IBookingApp());
}

class IBookingApp extends StatelessWidget {
  // Removed final String initialRoute; 
  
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
      // ⭐️ MODIFIED: Using 'home' with AuthWrapper to manage the root screen ⭐️
      home: const AuthWrapper(), 
      routes: {
        '/login': (context) => const LoginPage(),
        '/dashboard': (context) => const DashboardScreen(),
        '/myBookingPage': (context) => MyBookingPage(),
        '/appdash': (context) => const AppDash(),
        '/dridash': (context) => const DriDash(),
        '/dashboard2': (context) => const Dashboard2Screen(), 
      },
    );
  }
}

// ⭐️ ADDED: AuthWrapper Widget to Handle Login State Persistence ⭐️
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  // Helper function to get the initial role from a logged-in User
  Widget _getRoleBasedScreen(User user) {
    final userEmail = user.email ?? '';
    if (userEmail.startsWith("driver@")) {
      return const DriDash();
    } else if (userEmail.startsWith("approver@")) {
      return const AppDash();
    } else {
      return const DashboardScreen(); // Default user
    }
  }

  @override
  Widget build(BuildContext context) {
    // StreamBuilder listens to the actual Firebase Authentication state
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // 1. Connection check (while Firebase is checking auth status)
        if (snapshot.connectionState == ConnectionState.waiting) {
          // You can show a splash screen or a loading indicator here
          return const Scaffold(
              body: Center(child: CircularProgressIndicator(color: kPrimaryColor)));
        }

        final User? user = snapshot.data;

        // 2. User is NOT logged in (user is null)
        if (user == null) {
          // If the user is not logged in, show the login page
          return const LoginPage();
        } 
        
        // 3. User IS logged in (user is NOT null)
        else {
          // If the user is logged in, navigate to the correct dashboard based on role
          return _getRoleBasedScreen(user);
        }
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

  // Function to save login state and user role
  // This is still needed to set up role for subsequent logic/Firestore Rules
  Future<void> _saveLoginState(String userEmail) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    
    // 1. Save general login state
    await prefs.setBool('isLoggedIn', true);
    
    // 2. Save user role for quick checks 
    final isDriver = userEmail.startsWith("driver@");
    final isApprover = userEmail.startsWith("approver@");
    
    await prefs.setBool('isDriver', isDriver);
    await prefs.setBool('isApprover', isApprover);
  }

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

      if (userEmail != null) {
        // Save login state after successful login
        await _saveLoginState(userEmail);
        
        // Role-based navigation using email prefix
        String route;
        if (userEmail.startsWith("driver@")) {
          route = '/dridash';
        } else if (userEmail.startsWith("approver@")) {
          route = '/appdash';
        } else {
          route = '/dashboard';
        }
        
        // Navigate to the correct dashboard and remove all other routes (prevent back button to login)
        Navigator.of(context).pushNamedAndRemoveUntil(route, (route) => false);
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

  // ... (InputDecoration and build methods remain the same)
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
                    
                    if (errorMessage != null)
                      Padding(
                        padding:
                            const EdgeInsets.only(top: 14.0, bottom: 6.0),
                        child: Text(errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: kWarningColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.0)),
                      ),
                    const SizedBox(height: 24.0),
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