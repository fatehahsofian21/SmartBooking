import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:firebase_auth/firebase_auth.dart'; 
import 'package:intl/intl.dart'; 

import '/AppBookingDetail.dart';
import 'approval.dart';
import 'dashboard2.dart';
import 'main.dart'; 
import 'profile.dart';

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);

class AppDash extends StatefulWidget {
  const AppDash({super.key});

  @override
  State<AppDash> createState() => _AppDashState();
}

class _AppDashState extends State<AppDash> with SingleTickerProviderStateMixin {
  
  bool _isStackExpanded = false;

  @override
  void initState() {
    super.initState();
    if (FirebaseAuth.instance.currentUser == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _logout(context);
      });
    }
  }

  // =========================================================================
  // HELPER: Convert Firestore Doc to Display Map
  // =========================================================================
  Map<String, dynamic> _convertBookingDocToMap(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    if (data == null) return {};

    // 1. Parsing and Formatting Dates
    DateTime? pickupDt;
    DateTime? returnDt;
    String subtitle1 = 'N/A';

    try {
      pickupDt = DateTime.tryParse(data['pickupDateTime'] as String? ?? '');
      returnDt = DateTime.tryParse(data['returnDateTime'] as String? ?? '');

      if (pickupDt != null && returnDt != null) {
        final String formattedPickupTime = DateFormat('h:mm a').format(pickupDt);
        final String formattedReturnTime = DateFormat('h:mm a').format(returnDt);
        final String formattedPickupDate = DateFormat('dd MMM yyyy (E)').format(pickupDt);
        subtitle1 = '$formattedPickupDate • $formattedPickupTime – $formattedReturnTime';
      }
    } catch (_) { /* Date parsing failed */ }

    // 2. Determine Icon
    IconData icon = Icons.directions_car;
    switch (data['vehicleType'] as String?) {
      case 'Van':
        icon = Icons.airport_shuttle;
        break;
      case 'Bus':
        icon = Icons.directions_bus;
        break;
      case 'Car':
      default:
        icon = Icons.directions_car;
        break;
    }
    
    // NOTE: This placeholder assumes the requester name is not stored directly on the booking.
    String requesterName = data['userId']?.substring(0, 8) ?? 'Unknown User'; 

    // 4. Map to match the existing UI structure
    return {
      'docId': doc.id, // <--- Passes the Document ID (Booking ID)
      ...data, 
      'icon': icon,
      'title': '${data['vehicleModel'] ?? 'N/A'} (${data['vehiclePlate'] ?? 'N/A'})',
      'subtitle1': subtitle1,
      'subtitle2': 'Requested by: $requesterName',
      
      'requester': requesterName, 
      'department': data.containsKey('department') ? data['department'] : 'N/A', 
      'model': data['vehicleModel'] ?? 'N/A',
      'plate': data['vehiclePlate'] ?? 'N/A',
      'pickupDate': pickupDt != null ? DateFormat('dd MMM yyyy • h:mm a').format(pickupDt) : 'N/A',
      'returnDate': returnDt != null ? DateFormat('dd MMM yyyy • h:mm a').format(returnDt) : 'N/A',
      'destination': data['destination'] ?? 'N/A',
      'purpose': data['purpose'] ?? 'N/A',
      'pax': data['pax'] ?? 0,
      'requireDriver': data['requireDriver'] ?? false,
      'status': data['status'] ?? 'N/A',
      'uploadedDocName': data['uploadedDocumentName'], 
      'pickupDateTimeObject': pickupDt,
      // Also add the return date object for a complete status check if needed
      'returnDateTimeObject': returnDt, 
    };
  }

  // =========================================================================
  // DATA FETCHING: Pending Approvals (from approval_status collection)
  // =========================================================================
  Stream<List<Map<String, dynamic>>> _pendingApprovalsStream() {
    return FirebaseFirestore.instance
        .collection('approval_status')
        .where('status', isEqualTo: 'Pending')
        .orderBy('timestamp', descending: true)
        .limit(10)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) => _convertBookingDocToMap(doc)).toList();
        });
  }

  // =========================================================================
  // DATA FETCHING: Upcoming Bookings for User - REFINED LOGIC
  // =========================================================================
  Stream<List<Map<String, dynamic>>> _upcomingBookingsStream() {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId == null) {
      return Stream.value([]);
    }

    // 1. Calculate the start of today as an ISO 8601 String for Firestore query
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    // Format: 2025-12-22 00:00:00.000 (Example format)
    final todayStartString = todayStart.toIso8601String(); 

    return FirebaseFirestore.instance
        .collection('user')
        .doc(currentUserId)
        .collection('bookings')
        .where('status', isEqualTo: 'Approved')
        // 2. Query only for pickup dates on or after the start of today
        .where('pickupDateTime', isGreaterThanOrEqualTo: todayStartString) 
        .orderBy('pickupDateTime', descending: false)
        .snapshots() 
        .map((snapshot) {
          // 3. Local filtering: Check if pickup time is in the future.
          final preciseNow = DateTime.now();
          return snapshot.docs
              .map((doc) => _convertBookingDocToMap(doc))
              .where((booking) {
                final pickupDt = booking['pickupDateTimeObject'] as DateTime?;
                final returnDt = booking['returnDateTimeObject'] as DateTime?;
                
                if (pickupDt == null) return false;

                // Condition 1: Pick up date is in the future (after now)
                if (pickupDt.isAfter(preciseNow)) {
                  return true;
                }
                
                // Condition 2: If pickup time is in the past, check if the return time is still in the future (i.e., the booking is ongoing/active)
                if (returnDt != null && returnDt.isAfter(preciseNow)) {
                  return true;
                }

                // If pickup is in the past, and return is in the past, it's not "Upcoming"
                return false;
              })
              .toList();
        });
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
    if (confirmed == true && context.mounted) {
      await _logout(context);
    }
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

  @override
  Widget build(BuildContext context) {
    const double cardHeight = 88.0;
    const double verticalSpacingExpanded = 12.0;
    const double verticalOffsetCollapsed = 18.0;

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
            systemOverlayStyle: SystemUiOverlayStyle.light,
            automaticallyImplyLeading: false,
            actions: [
              PopupMenuButton<String>(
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
            ],
            flexibleSpace: FlexibleSpaceBar(
              stretchModes: const [StretchMode.zoomBackground, StretchMode.fadeTitle],
              background: Image.asset('assets/bangunan.jpg', fit: BoxFit.cover),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(60),
              child: Container(
                transform: Matrix4.translationValues(0.0, 30.0, 0.0),
                child: const CircleAvatar(
                  radius: 50,
                  backgroundColor: Colors.white,
                  backgroundImage: AssetImage('assets/profile.png'),
                ),
              ),
            ),
          ),
          SliverList(
            delegate: SliverChildListDelegate([
              const SizedBox(height: 45),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Ahmad Bin Hassan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(8)),
                    child: Text('Approver', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey[700])),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Bahagian Strategi dan Transformasi & ICT', style: TextStyle(color: Colors.grey[700], fontSize: 14, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _DashboardButton(iconData: Icons.meeting_room, label: 'Meeting Room', onTap: () {}),
                    _DashboardButton(iconData: Icons.directions_car, label: 'Vehicle', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Dashboard2Screen()))),
                    _DashboardButton(iconData: Icons.playlist_add_check_rounded, label: 'Approval', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ApprovalPage()))),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              
              // ======================= PENDING APPROVALS SECTION (STREAM BUILDER) =======================
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: _pendingApprovalsStream(),
                builder: (context, snapshot) {
                  final pendingApprovals = snapshot.data ?? [];
                  final bool isLoading = snapshot.connectionState == ConnectionState.waiting;
                  final double stackedHeight = cardHeight + (pendingApprovals.length > 0 ? (pendingApprovals.length - 1) * verticalOffsetCollapsed : 0);
                  final double expandedHeight = (cardHeight * pendingApprovals.length) + (verticalSpacingExpanded * (pendingApprovals.length > 0 ? pendingApprovals.length - 1 : 0));

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // FIX: Wrap the header in a GestureDetector to allow tapping the entire row to toggle expansion
                      GestureDetector(
                        onTap: pendingApprovals.isNotEmpty
                            ? () => setState(() => _isStackExpanded = !_isStackExpanded)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0), // Added vertical padding for a better tap area
                          child: Row(
                            children: [
                              Text(
                                'Pending Approval (${pendingApprovals.length})',
                                style: TextStyle(color: Colors.black.withOpacity(0.8), fontSize: 17, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                              ),
                              const SizedBox(width: 8),
                              if (pendingApprovals.isNotEmpty) const _PulsingDot(),
                              const Spacer(),
                              if (pendingApprovals.isNotEmpty)
                                // FIX: Use an Icon instead of IconButton, as the tap is handled by the parent GestureDetector
                                Icon(_isStackExpanded ? Icons.expand_less : Icons.expand_more, color: kPrimaryColor),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 4), // Adjusted spacing due to vertical padding above
                      if (isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 24.0),
                          child: Center(child: CircularProgressIndicator(color: kPrimaryColor, strokeWidth: 2)),
                        )
                      else if (pendingApprovals.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 24.0),
                          child: Center(child: Text('No pending approvals at the moment.')),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          // NO GestureDetector around the AnimatedContainer here
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeOutCubic,
                            height: _isStackExpanded ? expandedHeight : stackedHeight,
                            child: Stack(
                              children: List.generate(pendingApprovals.length, (index) {
                                final item = pendingApprovals[index];
                                final topPosition = _isStackExpanded ? index * (cardHeight + verticalSpacingExpanded) : index * verticalOffsetCollapsed;
                                return AnimatedPositioned(
                                  duration: const Duration(milliseconds: 350),
                                  curve: Curves.easeOutCubic,
                                  top: topPosition,
                                  left: 0,
                                  right: 0,
                                  child: AbsorbPointer(
                                    // This ensures only the top card is clickable when collapsed
                                    absorbing: !_isStackExpanded && index < pendingApprovals.length - 1,
                                    child: _buildApprovalCard(
                                      icon: item['icon'] as IconData,
                                      title: item['title'] as String,
                                      subtitle1: item['subtitle1'] as String,
                                      subtitle2: item['subtitle2'] as String,
                                      // item now correctly contains 'docId' (the booking ID)
                                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AppBookingDetailPage(bookingDetails: item))),
                                    ),
                                  ),
                                );
                              }).reversed.toList(),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              // ================================================================================================
              
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Text('Upcoming Booking', style: TextStyle(color: Colors.black.withOpacity(0.8), fontSize: 17, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
              ),
              const SizedBox(height: 12),

              // ======================= UPCOMING BOOKING SECTION (STREAM BUILDER) - FIXED TO SHOW ALL =======================
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: _upcomingBookingsStream(),
                builder: (context, snapshot) {
                  final upcomingBookings = snapshot.data ?? [];
                  final bool isLoading = snapshot.connectionState == ConnectionState.waiting;

                  if (isLoading) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24.0),
                      child: Center(child: CircularProgressIndicator(color: kPrimaryColor, strokeWidth: 2)),
                    );
                  }
                  
                  if (upcomingBookings.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24.0),
                      child: Center(child: Text('You have no upcoming approved bookings.')),
                    );
                  }

                  // Display ALL upcoming bookings in a Column of cards
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      // Map each booking to a card widget
                      children: upcomingBookings.map((upcoming) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12.0), // Add spacing between cards
                          child: GestureDetector(
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AppBookingDetailPage(bookingDetails: upcoming))),
                            child: Container(
                              width: double.infinity,
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4))]),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              child: Row(
                                children: [
                                  Icon(upcoming['icon'] as IconData, size: 32, color: kPrimaryColor),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(upcoming['title'] as String, style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.bold)),
                                        const SizedBox(height: 2),
                                        Text(upcoming['subtitle1'] as String, style: TextStyle(color: Colors.grey[700], fontSize: 13)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  );
                },
              ),
              // ================================================================================================
              
              const SizedBox(height: 24),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _buildApprovalCard({required IconData icon, required String title, required String subtitle1, required String subtitle2, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 88.0,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 10, offset: const Offset(0, 4))]),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 32, color: kPrimaryColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(title, style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(subtitle1, style: TextStyle(color: Colors.grey[700], fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(subtitle2, style: TextStyle(color: Colors.grey[700], fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Helper Widgets (No changes needed here, only for context) ---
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
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _animation,
      child: Container(width: 10, height: 10, decoration: BoxDecoration(color: Colors.red.shade700, shape: BoxShape.circle)),
    );
  }
}

class _DashboardButton extends StatelessWidget {
  final IconData iconData;
  final String label;
  final VoidCallback onTap; 
  const _DashboardButton({required this.iconData, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            height: 75,
            width: 75,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4))]),
            child: Icon(iconData, size: 38, color: kPrimaryColor),
          ),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(color: Colors.black87, fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}