// DashboardScreen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart'; 

import 'dashboard2.dart';
import 'main.dart';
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

  @override
  void initState() {
    super.initState();
    _todayBookingsFuture = _fetchTodayBookings();
  }

  // Robust helper to parse Firestore date fields
  DateTime? _parseFirestoreDate(dynamic date) {
    if (date == null) return null;
    if (date is Timestamp) return date.toDate();
    if (date is String) return DateTime.tryParse(date);
    return null;
  }

  Future<List<Booking>> _fetchTodayBookings() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return [];

    final now = DateTime.now();
    final gracePeriodLimit = now.subtract(const Duration(minutes: 30));
    final String todayPrefix = DateFormat('yyyy-MM-dd').format(now);

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('user')
          .doc(user.uid)
          .collection('bookings')
          .where('status', isEqualTo: 'APPROVED')
          .get();

      List<Booking> results = [];
      for (var doc in snapshot.docs) {
        final data = doc.data();
        
        // FIX: Safe parsing of dates
        DateTime? pickupDt = _parseFirestoreDate(data['pickupDateTime']);
        DateTime? returnDt = _parseFirestoreDate(data['returnDateTime']);

        if (pickupDt != null && returnDt != null) {
          // Check if it's for today
          String pickupStr = DateFormat('yyyy-MM-dd').format(pickupDt);
          if (pickupStr == todayPrefix && pickupDt.isAfter(gracePeriodLimit)) {
            results.add(Booking(
              bookingId: doc.id,
              resourceName: data['vehicleModel'] ?? data['purpose'] ?? 'Vehicle Booking',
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
      debugPrint('Error: $e');
      return [];
    }
  }

  void _navigateToDetails(Booking booking) {
    // Pass raw data; we will handle types inside BookingDetailsPage
    final Map<String, dynamic> bookingMap = {
      'id': booking.bookingId,
      'vehicle': booking.fullData['vehicleType'] ?? 'N/A',
      'plate': booking.fullData['vehiclePlate'] ?? 'N/A',
      'status': booking.fullData['status'] ?? 'APPROVED',
      'pickupDate': booking.fullData['pickupDateTime'], // Might be Timestamp or String
      'returnDate': booking.fullData['returnDateTime'],
      'model': booking.fullData['vehicleModel'] ?? 'N/A',
      'pax': booking.fullData['pax'] ?? 0,
      'requireDriver': booking.fullData['requireDriver'] ?? false,
      'destination': booking.fullData['destination'] ?? 'N/A',
      'pickupLocation': booking.fullData['pickupLocation'] ?? 'N/A',
      'returnLocation': booking.fullData['returnLocation'] ?? 'N/A',
      'estimatedKm': booking.fullData['estimatedKm'],
      'purpose': booking.fullData['purpose'] ?? 'N/A',
      'uploadedDocName': booking.fullData['uploadedDocumentName'],
      'uploadedDocumentBase64': booking.fullData['uploadedDocumentBase64'],
      'assignedDriver': booking.fullData['assignedDriver'],
      'approvalDateTime': booking.fullData['approvalDateTime'],
      'rejectionReason': booking.fullData['rejectionReason'],
      'rejectedBy': booking.fullData['rejectedBy'],
      'rejectionDateTime': booking.fullData['rejectionDateTime'],
    };

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BookingDetailsPage(booking: bookingMap),
      ),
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
    if (confirmed == true) await _logout(context);
  }

  Future<void> _logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginPage()),
        (route) => false,
      );
    }
  }

  Widget _buildUpcomingBookingSection() {
    return FutureBuilder<List<Booking>>(
      future: _todayBookingsFuture,
      builder: (context, snapshot) {
        final bookings = snapshot.data ?? [];
        final bool isLoading = snapshot.connectionState == ConnectionState.waiting;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36.0),
              child: Row(
                children: [
                  Text(
                    'Upcoming Booking (${bookings.length})',
                    style: TextStyle(
                      color: Colors.black.withOpacity(0.8),
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (bookings.isNotEmpty) const _PulsingDot(),
                ],
              ),
            ),
            const SizedBox(height: 12),
            
            if (isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 36.0),
                child: LinearProgressIndicator(color: kPrimaryColor),
              )
            else if (bookings.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.only(top: 20.0),
                  child: Text(
                    'Nothing for today.',
                    style: TextStyle(color: Colors.grey, fontSize: 15),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 36.0),
                child: Column(
                  children: bookings.map((booking) {
                    final timeFormatter = DateFormat('h:mm a');
                    final date = DateFormat('dd MMM yyyy (E)').format(booking.startTime);
                    final timeRange = '${timeFormatter.format(booking.startTime)} – ${timeFormatter.format(booking.endTime)}';
                    
                    final icon = booking.resourceType.toLowerCase().contains('bus') 
                        ? Icons.directions_bus 
                        : Icons.directions_car;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: InkWell(
                        onTap: () => _navigateToDetails(booking),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4))],
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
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
                              const Icon(Icons.chevron_right, color: Colors.grey),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        );
      },
    );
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
              SizedBox(
                width: double.infinity,
                height: 260,
                child: ClipPath(
                  clipper: _StraightHeaderClipper(),
                  child: Image.asset('assets/bangunan.jpg', fit: BoxFit.cover, alignment: Alignment.topCenter),
                ),
              ),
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
                    const Text('Nor Fatehah Binti Sofian', style: TextStyle(color: Colors.black87, fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('Bahagian Strategi dan Transformasi & ICT', style: TextStyle(color: Colors.grey[700], fontSize: 14, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                    const SizedBox(height: 45),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _DashboardButton(iconData: Icons.meeting_room, label: 'Meeting Room', onTap: () {}),
                          _DashboardButton(iconData: Icons.directions_car, label: 'Vehicle', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Dashboard2Screen()))),
                        ],
                      ),
                    ),
                    const SizedBox(height: 50),
                    _buildUpcomingBookingSection(), 
                    const SizedBox(height: 40),
                  ],
                ),
              ),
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
}

// Helper classes remain same...
class _PulsingDot extends StatefulWidget {
  const _PulsingDot();
  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot> with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _animation;
  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _animationController, curve: Curves.easeInOut));
  }
  @override
  void dispose() { _animationController.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return FadeTransition(opacity: _animation, child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle)));
  }
}

class _StraightHeaderClipper extends CustomClipper<Path> {
  @override Path getClip(Size size) => Path()..lineTo(0, size.height)..lineTo(size.width, size.height)..lineTo(size.width, 0)..close();
  @override bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _DashboardButton extends StatelessWidget {
  final IconData? iconData; final String label; final VoidCallback onTap;
  const _DashboardButton({this.iconData, required this.label, required this.onTap});
  @override Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(children: [
          Container(height: 85, width: 85, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4))]), child: Icon(iconData, size: 42, color: kPrimaryColor)),
          const SizedBox(height: 8), Text(label, style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}