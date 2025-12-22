import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // NEW: Firebase Firestore
import 'package:intl/intl.dart'; // NEW: For date and time formatting

import 'dashboard2.dart';
import 'main.dart';
import 'profile.dart'; 

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5); // The standard light gray background

// --- New: Booking Data Model ---
class Booking {
  final String resourceName;
  final DateTime startTime;
  final DateTime endTime;
  final String resourceType;
  final String bookingId;

  Booking({
    required this.resourceName,
    required this.startTime,
    required this.endTime,
    required this.resourceType,
    required this.bookingId,
  });
}

// --- New: Convert to StatefulWidget for Firebase Async Data Loading ---
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Future<List<Booking>>? _todayBookingsFuture;

  @override
  void initState() {
    super.initState();
    // Start fetching data immediately
    _todayBookingsFuture = _fetchTodayBookings();
  }

  // --- Firebase Fetching Logic ---
  Future<List<Booking>> _fetchTodayBookings() async {
    // 1. Define today's boundaries
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfTomorrow = DateTime(now.year, now.month, now.day + 1);

    try {
      // Assuming a 'bookings' collection and a 'startTime' Timestamp field
      Query query = FirebaseFirestore.instance
          .collection('bookings')
          // Filter by date: startTime must be today
          .where('startTime', isGreaterThanOrEqualTo: startOfToday)
          .where('startTime', isLessThan: startOfTomorrow)
          // Order by time to get the most upcoming one first
          .orderBy('startTime', descending: false);

      // NOTE: You must add a filter here for the current logged-in user's ID
      // e.g., .where('userId', isEqualTo: currentUser.uid)
      
      final snapshot = await query.get();

      // 2. Map documents to Booking model
      return snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;

        // Basic error handling for missing fields, defaulting to safe values
        final Timestamp? startTimeStamp = data['startTime'] as Timestamp?;
        final Timestamp? endTimeStamp = data['endTime'] as Timestamp?;
        
        // Ensure required timestamp fields exist
        if (startTimeStamp == null || endTimeStamp == null) {
          throw Exception('Booking document missing startTime or endTime.');
        }

        return Booking(
          bookingId: doc.id,
          resourceName: data['resourceName'] as String? ?? 'Unknown Asset',
          startTime: startTimeStamp.toDate(),
          endTime: endTimeStamp.toDate(),
          resourceType: data['resourceType'] as String? ?? 'Asset',
        );
      }).toList();
    } catch (e) {
      // In a real app, use a proper logging system or show a SnackBar/Toast
      print('Error fetching today\'s bookings: $e');
      return []; // Return an empty list on error
    }
  }


  // --- Logout Logic (Remains the same) ---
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
      // ignore: use_build_context_synchronously
      await _logout(context);
    }
  }

  Future<void> _logout(BuildContext context) async {
    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginPage()),
        (route) => false,
      );
    }
  }

  // --- UI Builder for Upcoming Booking Section ---
  Widget _buildUpcomingBookingSection() {
    return FutureBuilder<List<Booking>>(
      future: _todayBookingsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          // Show a simple loading indicator
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 36.0),
            child: LinearProgressIndicator(color: kPrimaryColor),
          );
        }

        if (snapshot.hasError || snapshot.data == null || snapshot.data!.isEmpty) {
          // Display the required message if no data or error
          String message = snapshot.hasError 
              ? 'Error fetching booking data.' 
              : 'You don\'t have a booking today.';
          
          return _NoBookingCard(message: message);
        }

        // Get the first (most upcoming) booking
        final booking = snapshot.data!.first;
        final timeFormatter = DateFormat('h:mm a');
        final date = DateFormat('dd MMM yyyy (E)').format(booking.startTime);
        final timeRange = '${timeFormatter.format(booking.startTime)} – ${timeFormatter.format(booking.endTime)}';
        
        // Determine icon based on resource type (simplified logic)
        final icon = booking.resourceType.toLowerCase().contains('room') 
            ? Icons.meeting_room 
            : Icons.directions_car;

        // Display the booking details
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36.0),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(icon, size: 32, color: kPrimaryColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(booking.resourceName, style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text('$date • $timeRange', style: TextStyle(color: Colors.grey[700], fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // --- Main Build Method (using State for context) ---
  @override
  Widget build(BuildContext context) {
    // The rest of the build method is largely unchanged, 
    // but now calls _buildUpcomingBookingSection()
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
        ),
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: kBackgroundColor,
          child: Stack(
            children: [
              // Layer 1: Header Image (Unchanged)
              SizedBox(
                width: double.infinity,
                height: 260,
                child: ClipPath(
                  clipper: _StraightHeaderClipper(),
                  child: Image.asset('assets/bangunan.jpg', fit: BoxFit.cover, alignment: Alignment.topCenter),
                ),
              ),
              
              // Layer 2: Profile Picture (Unchanged)
              Positioned(
                top: 220,
                left: 0,
                right: 0,
                child: Center(
                  child: CircleAvatar(
                    radius: 48,
                    backgroundColor: Colors.white,
                    backgroundImage: const AssetImage('assets/profile.png'),
                  ),
                ),
              ),

              // Layer 3: Scrollable Content
              SingleChildScrollView(
                child: Column(
                  children: [
                    const SizedBox(height: 330),
                    const Text('Nor Fatehah Binti Sofian', style: TextStyle(color: Colors.black87, fontSize: 20, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    Text('Bahagian Strategi dan Transformasi & ICT', style: TextStyle(color: Colors.grey[700], fontSize: 14, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                    const SizedBox(height: 45),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _DashboardButton(
                            iconData: Icons.meeting_room,
                            label: 'Meeting Room',
                            onTap: () {},
                          ),
                          _DashboardButton(
                            iconData: Icons.directions_car,
                            label: 'Vehicle',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const Dashboard2Screen()),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 85),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36.0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Upcoming Booking', style: TextStyle(color: Colors.black.withOpacity(0.8), fontSize: 17, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    
                    // --- REPLACED DUMMY CONTENT WITH FUTUREBUILDER ---
                    _buildUpcomingBookingSection(), 
                    // --- END OF REPLACEMENT ---

                    const SizedBox(height: 24),
                  ],
                ),
              ),

              // Layer 4: Menu Button (Unchanged)
              Positioned(
                top: 40,
                right: 16,
                child: PopupMenuButton<String>(
                  onSelected: (String result) {
                    if (result == 'profile') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const ProfileScreen()),
                      );
                    } else if (result == 'logout') {
                      _confirmLogout(context);
                    }
                  },
                  icon: const Icon(Icons.more_vert, color: Colors.white, size: 28),
                  tooltip: 'Menu',
                  itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                    const PopupMenuItem<String>(
                      value: 'profile',
                      child: Row(
                        children: [
                          Icon(Icons.person, color: kPrimaryColor),
                          SizedBox(width: 8),
                          Text('Profile'),
                        ],
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'logout',
                      child: Row(
                        children: [
                          const Icon(Icons.power_settings_new, color: Colors.red),
                          const SizedBox(width: 8),
                          const Text('Logout', style: TextStyle(color: Colors.red)), 
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- Helper Widgets (Unchanged) ---
class _StraightHeaderClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()..lineTo(0, size.height)..lineTo(size.width, size.height)..lineTo(size.width, 0)..close();
    return path;
  }
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _DashboardButton extends StatelessWidget {
  final IconData? iconData;
  final String label;
  final VoidCallback onTap;
  const _DashboardButton({this.iconData, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            height: 85,
            width: 85,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: Icon(iconData, size: 42, color: kPrimaryColor),
          ),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// --- New: Widget for the "No Booking" state ---
class _NoBookingCard extends StatelessWidget {
  final String message;
  const _NoBookingCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 36.0),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Center(
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[600], fontSize: 15, fontStyle: FontStyle.italic),
          ),
        ),
      ),
    );
  }
}