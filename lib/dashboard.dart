import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart'; 

import 'dashboard2.dart';
import 'main.dart'; // This usually contains your LoginPage
import 'profile.dart'; 
import 'myBooking2.dart'; 

const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);

class Booking {
  final String resourceName;
  final DateTime startTime;
  final DateTime endTime;
  final String resourceType;
  final String bookingId;
  final Map<String, dynamic> fullData; 

  Booking({
    required this.resourceName,
    required this.startTime,
    required this.endTime,
    required this.resourceType,
    required this.bookingId,
    required this.fullData,
  });
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Future<List<Booking>>? _todayBookingsFuture;
  
  // Dynamic User Data
  String _displayName = "Loading...";
  String _displayDept = "";

  @override
  void initState() {
    super.initState();
    _loadUserProfile(); 
    _todayBookingsFuture = _fetchTodayBookings();
  }

  // ⭐️ FIXED: Fetch user data by querying the 'uid' field instead of doc(user.uid)
  Future<void> _loadUserProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final querySnapshot = await FirebaseFirestore.instance
          .collection('user')
          .where('uid', isEqualTo: user.uid)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        final data = querySnapshot.docs.first.data();
        
        setState(() {
          _displayName = data['name'] ?? "User";
          
          String actualDeptName = data['departmentName'] ?? "PERKESO Staff";
          String jawatan = data['jawatan'] ?? "";
          
          _displayDept = "$actualDeptName\n($jawatan)";
        });
      } else {
        setState(() {
          _displayName = "User profile not found";
        });
      }
    } catch (e) {
      debugPrint("Error loading profile: $e");
    }
  }

  DateTime? _parseFirestoreDate(dynamic date) {
    if (date == null) return null;
    if (date is Timestamp) return date.toDate();
    if (date is String) return DateTime.tryParse(date);
    return null;
  }

  // ⭐️ FIXED: First find the StaffNo Document ID, then fetch its subcollection 'bookings'
  Future<List<Booking>> _fetchTodayBookings() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return [];

    final now = DateTime.now();
    final String todayPrefix = DateFormat('yyyy-MM-dd').format(now);

    try {
      // 1. Get the user's document using query
      final userQuery = await FirebaseFirestore.instance
          .collection('user')
          .where('uid', isEqualTo: user.uid)
          .limit(1)
          .get();

      if (userQuery.docs.isEmpty) return [];
      
      // 2. The document ID is the staff number (e.g., "INTERN")
      final staffDocId = userQuery.docs.first.id;

      // 3. Fetch bookings from that specific document's subcollection
      final snapshot = await FirebaseFirestore.instance
          .collection('user')
          .doc(staffDocId)
          .collection('bookings')
          .where('status', isEqualTo: 'APPROVED')
          .get();

      List<Booking> results = [];
      for (var doc in snapshot.docs) {
        final data = doc.data();
        DateTime? pickupDt = _parseFirestoreDate(data['pickupDateTime']);
        DateTime? returnDt = _parseFirestoreDate(data['returnDateTime']);

        if (pickupDt != null && returnDt != null) {
          String pickupStr = DateFormat('yyyy-MM-dd').format(pickupDt);
          if (pickupStr == todayPrefix) {
            results.add(Booking(
              bookingId: doc.id,
              resourceName: data['vehicleModel'] ?? data['purpose'] ?? 'Booking',
              startTime: pickupDt,
              endTime: returnDt,
              resourceType: data['vehicleType'] ?? 'Car',
              fullData: data, 
            ));
          }
        }
      }
      results.sort((a, b) => a.startTime.compareTo(b.startTime));
      return results;
    } catch (e) {
      debugPrint('Error fetching bookings: $e');
      return [];
    }
  }

  void _navigateToDetails(Booking booking) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => BookingDetailsPage(booking: booking.fullData)),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes')),
        ],
      ),
    );
    if (confirmed == true) {
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const LoginPage()),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: kBackgroundColor,
          child: Stack(
            children: [
              // Header Image
              SizedBox(
                width: double.infinity,
                height: 260,
                child: ClipPath(
                  clipper: _StraightHeaderClipper(),
                  child: Image.asset('assets/bangunan.jpg', fit: BoxFit.cover, alignment: Alignment.topCenter),
                ),
              ),
              
              // Profile Picture
              const Positioned(
                top: 220,
                left: 0,
                right: 0,
                child: Center(
                  child: CircleAvatar(
                    radius: 48,
                    backgroundColor: Colors.white,
                    backgroundImage: AssetImage('assets/profile.png'),
                  ),
                ),
              ),

              SingleChildScrollView(
                child: Column(
                  children: [
                    const SizedBox(height: 330),
                    
                    // Display Name
                    Text(_displayName, 
                      style: const TextStyle(color: Colors.black87, fontSize: 18, fontWeight: FontWeight.bold), 
                      textAlign: TextAlign.center
                    ),
                    const SizedBox(height: 8),
                    
                    // Display Mapped Department and Jawatan
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(_displayDept, 
                        style: TextStyle(color: Colors.grey[700], fontSize: 13, fontWeight: FontWeight.w600), 
                        textAlign: TextAlign.center
                      ),
                    ),
                    
                    const SizedBox(height: 45),
                    
                    // Dashboard Buttons
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _DashboardButton(iconData: Icons.meeting_room, label: 'Meeting Room', onTap: () {}),
                          _DashboardButton(iconData: Icons.directions_car, label: 'Vehicle', 
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Dashboard2Screen()))
                          ),
                        ],
                      ),
                    ),
                    
                    const SizedBox(height: 50),
                    _buildUpcomingSection(), 
                    const SizedBox(height: 40),
                  ],
                ),
              ),

              // THREE-DOTS MENU BUTTON
              Positioned(
                top: 40,
                right: 16,
                child: PopupMenuButton<String>(
                  onSelected: (res) {
                    if (res == 'profile') {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()));
                    } else if (res == 'logout') _confirmLogout(context);
                  },
                  icon: const Icon(Icons.more_vert, color: Colors.white, size: 28),
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(value: 'profile', child: Row(children: [Icon(Icons.person, color: kPrimaryColor), SizedBox(width: 8), Text('Profile')])),
                    const PopupMenuItem(value: 'logout', child: Row(children: [Icon(Icons.power_settings_new, color: Colors.red), SizedBox(width: 8), Text('Logout', style: TextStyle(color: Colors.red))])),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUpcomingSection() {
    return FutureBuilder<List<Booking>>(
      future: _todayBookingsFuture,
      builder: (context, snapshot) {
        final bookings = snapshot.data ?? [];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Upcoming Booking (${bookings.length})',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 12),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Center(child: CircularProgressIndicator())
              else if (bookings.isEmpty)
                const Center(child: Padding(
                  padding: EdgeInsets.only(top: 20),
                  child: Text('Nothing for today.', style: TextStyle(color: Colors.grey)),
                ))
              else
                ...bookings.map((b) => Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                  color: Colors.white,
                  child: ListTile(
                    leading: Icon(b.resourceType.toLowerCase().contains('bus') ? Icons.directions_bus : Icons.directions_car, color: kPrimaryColor),
                    title: Text(b.resourceName, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(DateFormat('hh:mm a').format(b.startTime)),
                    trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                    onTap: () => _navigateToDetails(b),
                  ),
                )),
            ],
          ),
        );
      },
    );
  }
}

class _StraightHeaderClipper extends CustomClipper<Path> {
  @override Path getClip(Size size) => Path()..lineTo(0, size.height)..lineTo(size.width, size.height)..lineTo(size.width, 0)..close();
  @override bool shouldReclip(covariant CustomClipper<Path> old) => false;
}

class _DashboardButton extends StatelessWidget {
  final IconData iconData; 
  final String label; 
  final VoidCallback onTap;
  const _DashboardButton({required this.iconData, required this.label, required this.onTap});

  @override Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(children: [
        Container(
          height: 85, width: 85, 
          decoration: BoxDecoration(
            color: Colors.white, 
            borderRadius: BorderRadius.circular(20), 
            boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8, offset: const Offset(0, 4))]
          ), 
          child: Icon(iconData, size: 42, color: kPrimaryColor)
        ),
        const SizedBox(height: 8), 
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87)),
      ]),
    );
  }
}