import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:smartbooking/DriBookingDetail.dart';
import 'dashboard2.dart'; 
import 'main.dart'; 
import 'DriBookingList.dart'; 
import 'profile.dart'; 

const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);

class DriDash extends StatefulWidget {
  const DriDash({super.key});

  @override
  State<DriDash> createState() => _DriDashState();
}

class _DriDashState extends State<DriDash> {
  bool _isBookingStackExpanded = false;
  bool _isTripStackExpanded = false;
  final String? userId = FirebaseAuth.instance.currentUser?.uid;

  // =====================================================================
  // FIX: New Helper function to safely convert value to DateTime
  // Handles String, Timestamp, and null/other types
  // =====================================================================
  DateTime? _getDateTimeFromData(dynamic value) {
    if (value == null) return null;

    if (value is Timestamp) {
      return value.toDate();
    } else if (value is String) {
      return DateTime.tryParse(value);
    }
    // If it's already a DateTime (less common from Firestore)
    if (value is DateTime) return value;
    
    // ignore: avoid_print
    print('Warning: pickupDateTime is neither String nor Timestamp: ${value.runtimeType}');
    return null;
  }

  // =====================================================================
  // Updated logic for 'Upcoming Trip' (from trip_status or assigned_trip)
  // =====================================================================
  bool _shouldShowTrip(Map<String, dynamic> data) {
    String status = (data['status'] ?? "").toString().toLowerCase();
    
    // 1. Check Status: Must be ongoing OR approved
    // 'assigned' status is often used before the driver starts the trip.
    if (status != "ongoing" && status != "approved" && status != "assigned") return false;

    // FIX: Use the new helper function
    DateTime? pickup = _getDateTimeFromData(data['pickupDateTime']);
    if (pickup == null) return false;
    
    DateTime now = DateTime.now();

    // 2. Check Date: Must be today
    bool isToday = pickup.year == now.year && pickup.month == now.month && pickup.day == now.day;
    if (!isToday) return false;

    // 3. Check Time: Pickup time should not have passed by more than 30 minutes
    final timeWindowEnd = pickup.add(const Duration(minutes: 30));
    
    return now.isBefore(timeWindowEnd);
  }

  // =====================================================================
  // Updated logic for 'Upcoming Booking' (Driver's Own Booking)
  // =====================================================================
  bool _shouldShowBooking(Map<String, dynamic> data) {
    String status = (data['status'] ?? "").toString().toUpperCase();
    
    // 1. Check Status: Must be APPROVED
    if (status != "APPROVED") return false;

    // FIX: Use the new helper function
    DateTime? pickup = _getDateTimeFromData(data['pickupDateTime']);
    if (pickup == null) return false;

    DateTime now = DateTime.now();

    // 2. Check Date: Must be today
    bool isToday = pickup.year == now.year && pickup.month == now.month && pickup.day == now.day;
    if (!isToday) return false;
    
    // 3. Check Time: Pickup time should not have passed by more than 30 minutes
    final timeWindowEnd = pickup.add(const Duration(minutes: 30));
    
    return now.isBefore(timeWindowEnd);
  }

  // =====================================================================
  // FIX: Updated logic for subtitle formatting
  // =====================================================================
  String _formatBookingSubtitle(Map<String, dynamic> data) {
    try {
      // FIX: Use the new helper function
      final pDate = _getDateTimeFromData(data['pickupDateTime']);
      final rDate = _getDateTimeFromData(data['returnDateTime']);
      
      if (pDate == null) return "N/A";
      final String datePart = DateFormat('dd MMM yyyy (E)').format(pDate);
      final String pTime = DateFormat('h:mm a').format(pDate);
      final String rTime = rDate != null ? DateFormat('h:mm a').format(rDate) : "End";
      return '$datePart • $pTime – $rTime';
    } catch (e) {
      // ignore: avoid_print
      print('Error formatting date: $e');
      return "N/A";
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    // ... (Logout logic remains the same)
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
    if (confirmed == true && context.mounted) {
      await FirebaseAuth.instance.signOut();
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginPage()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (userId == null) return const Scaffold(body: Center(child: Text("Session Expired.")));

    return Scaffold(
      backgroundColor: kBackgroundColor,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            expandedHeight: 280.0,
            backgroundColor: kPrimaryColor,
            pinned: true,
            stretch: true,
            automaticallyImplyLeading: false,
            actions: [
              PopupMenuButton<String>(
                onSelected: (val) {
                  if (val == 'profile') {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()));
                  } else if (val == 'logout') _confirmLogout(context);
                },
                icon: const Icon(Icons.more_vert, color: Colors.white, size: 28),
                itemBuilder: (ctx) => [
                  const PopupMenuItem(value: 'profile', child: Row(children: [Icon(Icons.person, color: kPrimaryColor), SizedBox(width: 8), Text('Profile')])),
                  const PopupMenuItem(value: 'logout', child: Row(children: [Icon(Icons.power_settings_new, color: Colors.red), SizedBox(width: 8), Text('Logout', style: TextStyle(color: Colors.red))])),
                ],
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Image.asset('assets/bangunan.jpg', fit: BoxFit.cover),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(60),
              child: Container(
                transform: Matrix4.translationValues(0.0, 30.0, 0.0),
                child: const CircleAvatar(radius: 50, backgroundColor: Colors.white, backgroundImage: AssetImage('assets/profile.png')),
              ),
            ),
          ),
          SliverList(
            delegate: SliverChildListDelegate([
              const SizedBox(height: 45),
              Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Ismail Bin Sabri', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87)),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(8)),
                        child: Text('Driver', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey[700])),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Bahagian Strategi dan Transformasi & ICT', 
                    style: TextStyle(color: Colors.grey[700], fontSize: 13, fontWeight: FontWeight.w500)),
                ],
              ),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _DashboardButton(iconData: Icons.meeting_room, label: 'Meeting', onTap: () {}),
                    _DashboardButton(iconData: Icons.directions_car, label: 'Vehicle', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Dashboard2Screen()))),
                    _DashboardButton(iconData: Icons.navigation_rounded, label: 'Trip', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DriBookingListPage()))),
                  ],
                ),
              ),
              const SizedBox(height: 30),

              // ======================= UPCOMING TRIP SECTION (Assigned Work) =======================
              // FIX: Use the driver's 'assigned_trip' subcollection as per the image structure
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('user')
                    .doc(userId)
                    .collection('assigned_trip')
                    .snapshots(),
                builder: (context, snapshot) {
                  List<Map<String, dynamic>> trips = [];
                  if (snapshot.hasData) {
                    for (var doc in snapshot.data!.docs) {
                      var data = doc.data() as Map<String, dynamic>;
                      data['docId'] = doc.id;
                      if (_shouldShowTrip(data)) trips.add(data);
                    }
                  }
                  return _CollapsibleCardStack(
                    title: 'Upcoming Trip',
                    items: trips,
                    isExpanded: _isTripStackExpanded,
                    onToggle: () => setState(() => _isTripStackExpanded = !_isTripStackExpanded),
                    cardBuilder: (item) => _TripInfoCard(
                      item: item, 
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriBookingDetailPage(bookingDetails: item))),
                      formattedTime: _formatBookingSubtitle(item),
                    ),
                    showPulsingDot: trips.isNotEmpty,
                  );
                },
              ),

              const SizedBox(height: 24),

              // ======================= UPCOMING BOOKING SECTION (Driver's Own Booking) =======================
              // FIX: Use the global 'trip_status' collection filtered by the driver's userId (as requester)
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('trip_status')
                    .where('userId', isEqualTo: userId) // Filter for driver's own bookings
                    .where('status', isEqualTo: 'APPROVED')
                    .snapshots(),
                builder: (context, snapshot) {
                  List<Map<String, dynamic>> bookings = [];
                  if (snapshot.hasData) {
                    for (var doc in snapshot.data!.docs) {
                      var data = doc.data() as Map<String, dynamic>;
                      data['docId'] = doc.id;
                      if (_shouldShowBooking(data)) bookings.add(data);
                    }
                  }
                  return _CollapsibleCardStack(
                    title: 'Upcoming Booking',
                    items: bookings,
                    isExpanded: _isBookingStackExpanded,
                    onToggle: () => setState(() => _isBookingStackExpanded = !_isBookingStackExpanded),
                    cardBuilder: (item) => _BookingInfoCard(
                      item: item, 
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriBookingDetailPage(bookingDetails: item))),
                      subtitle: _formatBookingSubtitle(item),
                    ),
                    showPulsingDot: bookings.isNotEmpty,
                  );
                },
              ),
              const SizedBox(height: 30),
            ]),
          ),
        ],
      ),
    );
  }
}

// --- WIDGET CLASSES BELOW ARE NOT MODIFIED ---

class _CollapsibleCardStack extends StatelessWidget {
  final String title; final List<Map<String, dynamic>> items; final bool isExpanded;
  final VoidCallback onToggle; final Widget Function(Map<String, dynamic> item) cardBuilder; final bool showPulsingDot;

  const _CollapsibleCardStack({required this.title, required this.items, required this.isExpanded, required this.onToggle, required this.cardBuilder, required this.showPulsingDot});

  @override
  Widget build(BuildContext context) {
    final double cardHeight = title.contains('Trip') ? 140.0 : 95.0;
    const double verticalSpacing = 12.0;
    const double verticalOffset = 18.0;

    // Height logic: If empty, we use a much smaller height (no box)
    final double stackedHeight = items.isNotEmpty ? cardHeight + (items.length - 1) * verticalOffset : 30.0;
    final double expandedHeight = items.isNotEmpty ? (cardHeight * items.length) + (verticalSpacing * (items.length - 1)) : 30.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: items.isNotEmpty ? onToggle : null, // Only allow toggle if items exist
            child: Row(
              children: [
                Text('$title (${items.length})', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                if (showPulsingDot) ...[const SizedBox(width: 8), const _PulsingDot()],
                const Spacer(),
                if (items.isNotEmpty) Icon(isExpanded ? Icons.expand_less : Icons.expand_more, color: kPrimaryColor),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            height: isExpanded ? expandedHeight : stackedHeight,
            child: items.isNotEmpty
                ? Stack(
                    children: List.generate(items.length, (index) {
                      return AnimatedPositioned(
                        duration: const Duration(milliseconds: 350),
                        top: isExpanded ? index * (cardHeight + verticalSpacing) : index * verticalOffset,
                        left: 0, right: 0,
                        child: AbsorbPointer(absorbing: !isExpanded && index != (items.length - 1), child: cardBuilder(items[index])),
                      );
                    }).reversed.toList(),
                  )
                : const Center(child: Text('Nothing for today.', style: TextStyle(color: Colors.grey, fontSize: 14))),
          ),
        ],
      ),
    );
  }
}

class _TripInfoCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  final String formattedTime;

  const _TripInfoCard({required this.item, required this.onTap, required this.formattedTime});

  @override
  Widget build(BuildContext context) {
    String status = (item['status'] ?? "").toString().toUpperCase();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 140.0,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 10, offset: const Offset(0, 4))]),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: Text(formattedTime.split('•')[0], style: const TextStyle(color: kPrimaryColor, fontSize: 14, fontWeight: FontWeight.bold))),
                if (status == "ONGOING")
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Colors.green.shade100, borderRadius: BorderRadius.circular(4)),
                    child: const Text("ONGOING", style: TextStyle(color: Colors.green, fontSize: 10, fontWeight: FontWeight.bold)),
                  )
                else if (status == "APPROVED")
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: kPrimaryColor.withOpacity(0.1), borderRadius: BorderRadius.circular(4)),
                    child: Text("APPROVED", style: TextStyle(color: kPrimaryColor, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
            Text(formattedTime.contains('•') ? formattedTime.split('•')[1] : formattedTime, style: TextStyle(color: Colors.grey[800], fontSize: 13, fontWeight: FontWeight.w500)),
            const Divider(height: 8),
            _InfoRow(icon: Icons.business, label: 'Dept:', value: item['department'] ?? 'BST Department'),
            _InfoRow(icon: Icons.location_on_outlined, label: 'To:', value: item['destination'] ?? 'N/A'),
            _InfoRow(icon: Icons.people_outline, label: 'Pax:', value: '${item['pax'] ?? 0} Adults'),
          ],
        ),
      ),
    );
  }
}

class _BookingInfoCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  final String subtitle;

  const _BookingInfoCard({required this.item, required this.onTap, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final String carTitle = '${item['vehicleModel'] ?? 'Vehicle'} (${item['vehiclePlate'] ?? 'N/A'})';
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 95.0,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 10, offset: const Offset(0, 4))]),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.directions_car_rounded, size: 32, color: kPrimaryColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(carTitle, style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(subtitle, style: TextStyle(color: Colors.grey[700], fontSize: 12), maxLines: 1),
                  Text('Dept: ${item['department'] ?? 'BST Department'}', style: TextStyle(color: kPrimaryColor, fontSize: 12, fontWeight: FontWeight.bold), maxLines: 1),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon; final String label; final String value;
  const _InfoRow({required this.icon, required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(color: Colors.grey[700], fontSize: 12, fontWeight: FontWeight.bold)),
        const SizedBox(width: 4),
        Expanded(child: Text(value, style: TextStyle(color: Colors.grey[700], fontSize: 12), overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class _DashboardButton extends StatelessWidget {
  final IconData iconData; final String label; final VoidCallback onTap;
  const _DashboardButton({required this.iconData, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(height: 75, width: 75, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10)]), child: Icon(iconData, size: 38, color: kPrimaryColor)),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot();
  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  @override
  void initState() { super.initState(); _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true); }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) { return FadeTransition(opacity: _controller, child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle))); }
}