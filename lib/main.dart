import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:bcrypt/bcrypt.dart';
import 'package:firebase_database/firebase_database.dart';

import 'dashboard.dart';
import 'AppDash.dart';
import 'DriDash.dart';

// --- Firebase Configuration ---
const FirebaseOptions kDefaultFirebaseOptions = FirebaseOptions(
  apiKey: "AIzaSyDv_Id7QCJKYDxZXSl0_wOU_GqGIZpFBM4",
  appId: "1:1026663384766:android:c9abcbaa2cdc386b4a00ef",
  messagingSenderId: "1026663384766",
  projectId: "ebooking-perkeso-ff4c3",
  storageBucket: "ebooking-perkeso-ff4c3.appspot.com",
  databaseURL: "https://ebooking-perkeso-ff4c3-default-rtdb.firebaseio.com", 
);

const Color kPrimaryBlue = Color(0xFF007DC5);
const Color kWaveColor = Color(0xFFC1E4EB);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: kDefaultFirebaseOptions);
    }
  } catch (e) {
    debugPrint("Init Warning: $e");
  }
  runApp(const IBookingApp());
}

class IBookingApp extends StatelessWidget {
  const IBookingApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primaryColor: kPrimaryBlue),
      home: const AuthWrapper(),
    );
  }
}

// =============================================================================
// AUTH WRAPPER: Fixed to be Smooth and find StaffNo Documents
// =============================================================================
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator(color: kPrimaryBlue)));
        }

        if (!authSnapshot.hasData) {
          return const LoginPage();
        }

        final uid = authSnapshot.data!.uid;

        // SMOOTH SYNC: Look for the user by UID field (since DocID is now StaffNo)
        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('user')
              .where('uid', isEqualTo: uid)
              .snapshots(),
          builder: (context, userSnapshot) {
            // 1. If found via Query (New StaffNo ID method)
            if (userSnapshot.hasData && userSnapshot.data!.docs.isNotEmpty) {
              final data = userSnapshot.data!.docs.first.data() as Map<String, dynamic>;
              return _navigateByRole(data);
            }

            // 2. Fallback check for old UID-based Document IDs
            return FutureBuilder<DocumentSnapshot>(
              future: FirebaseFirestore.instance.collection('user').doc(uid).get(),
              builder: (context, oldDocSnapshot) {
                if (oldDocSnapshot.hasData && oldDocSnapshot.data!.exists) {
                  final data = oldDocSnapshot.data!.data() as Map<String, dynamic>;
                  return _navigateByRole(data);
                }

                // 3. Smooth Loading state while Firestore syncs after login
                return const Scaffold(
                  body: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(color: kPrimaryBlue),
                        SizedBox(height: 20),
                        Text("Setting up your dashboard...", 
                          style: TextStyle(color: kPrimaryBlue, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _navigateByRole(Map<String, dynamic> data) {
    final role = data['role']?.toString().toLowerCase().trim() ?? "user";
    if (role == "driver") return const DriDash();
    if (role == "approval" || role == "approver" || role == "admin") {
      return const AppDash();
    }
    return const DashboardScreen();
  }
}

// =============================================================================
// LOGIN PAGE: Uses Staff No as Document ID
// =============================================================================
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscure = true;
  String? errorMessage;

  final DatabaseReference rtdbRef = FirebaseDatabase.instance.ref(); 

  Map<dynamic, dynamic> _convertToMap(dynamic value) {
    if (value is Map) return value;
    if (value is List) {
      Map<dynamic, dynamic> map = {};
      for (int i = 0; i < value.length; i++) {
        if (value[i] != null) map[i.toString()] = value[i];
      }
      return map;
    }
    return {};
  }

  Future<void> _handleLogin() async {
    final emailInput = emailController.text.trim().toLowerCase();
    final passwordInput = passwordController.text;

    if (emailInput.isEmpty || passwordInput.isEmpty) {
      setState(() => errorMessage = "Please enter email and password.");
      return;
    }

    setState(() { _isLoading = true; errorMessage = null; });

    try {
      final userSnapshot = await rtdbRef.child('users').orderByChild('email').equalTo(emailInput).get();
      if (!userSnapshot.exists) throw "Email not found.";

      final usersMap = _convertToMap(userSnapshot.value);
      final firstKey = usersMap.keys.first;
      final foundUser = usersMap[firstKey] as Map<dynamic, dynamic>;
      
      String storedHash = foundUser['password']?.toString() ?? "";
      bool isMatch = false;

      if (storedHash.startsWith('\$')) {
        String fixedHash = storedHash.replaceFirst('\$2y\$', '\$2a\$');
        try { isMatch = BCrypt.checkpw(passwordInput, fixedHash); } catch (e) { isMatch = false; }
      } else {
        isMatch = (passwordInput == storedHash);
      }

      if (!isMatch) throw "Incorrect password.";

      final dataResults = await Future.wait([
        rtdbRef.child('roles').get(),
        rtdbRef.child('departments').get(),
      ]);

      final rolesMap = _convertToMap(dataResults[0].value);
      final deptsMap = _convertToMap(dataResults[1].value);

      String mappedRole = "user";
      final roleId = foundUser['role_id']?.toString();
      rolesMap.forEach((k, v) {
        if (v is Map && v['id']?.toString() == roleId) {
          mappedRole = v['title'].toString().toLowerCase().trim();
        }
      });

      String mappedDept = "General";
      final deptId = foundUser['dept_id']?.toString();
      deptsMap.forEach((k, v) {
        if (v is Map && v['id']?.toString() == deptId) {
          mappedDept = v['dept'] ?? "General";
        }
      });

      UserCredential cred;
      try {
        cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: emailInput, password: passwordInput
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' || e.code == 'wrong-password' || e.code == 'invalid-credential') {
          cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
            email: emailInput, password: passwordInput
          );
        } else { rethrow; }
      }

      // SYNC TO FIRESTORE using Staff No as the Document ID
      final String staffNo = (foundUser['nostaff'] ?? foundUser['noStaff'] ?? "").toString().trim();
      if (staffNo.isEmpty) throw "Staff number missing for this account.";

      await FirebaseFirestore.instance.collection('user').doc(staffNo).set({
        'uid': cred.user!.uid, 
        'email': emailInput,
        'name': foundUser['name'] ?? foundUser['first_name'] ?? "User",
        'phoneNumber': foundUser['mobile_no'] ?? "",
        'noStaff': staffNo,      
        'officeNo': foundUser['office_no'] ?? "",   
        'jawatan': foundUser['jawatan'] ?? "",      
        'role': mappedRole, 
        'departmentName': mappedDept,
        'lastSync': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      debugPrint("Logged in. Firestore Doc ID: $staffNo");

    } catch (e) {
      setState(() {
        errorMessage = e.toString().replaceAll("Exception: ", "");
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          ClipPath(clipper: TopWaveClipper(), child: Container(color: kWaveColor, height: 210)),
          Positioned(bottom: 0, left: 0, right: 0, child: ClipPath(clipper: BottomWaveClipper(), child: Container(color: kWaveColor, height: 160))),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Column(
                children: [
                  const SizedBox(height: 40),
                  Image.asset('assets/perkeso.png', height: 100, errorBuilder: (c,e,s) => const Icon(Icons.business, size: 80, color: kPrimaryBlue)),
                  const Text("SmartBooking", style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: kPrimaryBlue)),
                  const SizedBox(height: 50),
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(hintText: "Email", prefixIcon: const Icon(Icons.email_outlined), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: passwordController,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      hintText: "Password",
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _obscure = !_obscure)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 25),
                  if (errorMessage != null) 
                    Text(errorMessage!, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  _isLoading ? const CircularProgressIndicator(color: kPrimaryBlue) : SizedBox(
                    width: double.infinity, height: 55,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                      onPressed: _handleLogin,
                      child: const Text("Login", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// --- Wave UI Clippers ---
class TopWaveClipper extends CustomClipper<Path> {
  @override Path getClip(Size size) {
    Path path = Path();
    path.lineTo(0, size.height * 0.7);
    path.cubicTo(size.width * 0.35, size.height * 0.45, size.width * 0.75, size.height * 1.15, size.width, size.height * 0.75);
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }
  @override bool shouldReclip(CustomClipper<Path> old) => false;
}

class BottomWaveClipper extends CustomClipper<Path> {
  @override Path getClip(Size size) {
    Path path = Path();
    path.moveTo(0, size.height);
    path.lineTo(0, size.height * 0.35);
    path.cubicTo(size.width * 0.35, -size.height * 0.05, size.width * 0.75, size.height * 0.55, size.width, size.height * 0.25);
    path.lineTo(size.width, size.height);
    path.close();
    return path;
  }
  @override bool shouldReclip(CustomClipper<Path> old) => false;
}