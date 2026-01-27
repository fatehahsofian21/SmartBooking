import 'package:flutter/material.dart';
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
  // Fetch User Profile using a Query (since Doc ID is Staff Number)
  // =========================================================================
  Stream<QuerySnapshot> _userProfileStream() {
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    return FirebaseFirestore.instance
        .collection('user')
        .where('uid', isEqualTo: uid)
        .limit(1)
        .snapshots();
  }

  // =========================================================================
  // HELPER: Convert Firestore Doc to Display Map
  // =========================================================================
  Map<String, dynamic> _convertBookingDocToMap(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    if (data == null) return {};

    DateTime? pickupDt;
    DateTime? returnDt;
    String subtitle1 = 'N/A';

    try {
      // Handles both pickupDateTime string and timestamp field from screenshot
      var rawPickup = data['pickupDateTime'] ?? data['timestamp'];
      
      if (rawPickup is Timestamp) {
        pickupDt = rawPickup.toDate();
      } else if (rawPickup is String) {
        pickupDt = DateTime.tryParse(rawPickup);
      }

      var rawReturn = data['returnDateTime'];
      if (rawReturn is Timestamp) {
        returnDt = rawReturn.toDate();
      } else if (rawReturn is String) {
        returnDt = DateTime.tryParse(rawReturn);
      }

      if (pickupDt != null) {
        final String formattedPickupTime = DateFormat('h:mm a').format(pickupDt);
        final String formattedPickupDate = DateFormat('dd MMM yyyy (E)').format(pickupDt);
        
        if (returnDt != null) {
          final String formattedReturnTime = DateFormat('h:mm a').format(returnDt);
          subtitle1 = '$formattedPickupDate • $formattedPickupTime – $formattedReturnTime';
        } else {
          subtitle1 = '$formattedPickupDate • $formattedPickupTime';
        }
      }
    } catch (_) {}

    IconData icon = Icons.directions_car;
    switch (data['vehicleType'] as String?) {
      case 'Van': icon = Icons.airport_shuttle; break;
      case 'Bus': icon = Icons.directions_bus; break;
      default: icon = Icons.directions_car; break;
    }

    // Fetches 'userName' directly from document as per screenshot
    String requesterName = data['userName'] ?? 'Unknown User';

    return {
      'docId': doc.id,
      ...data,
      'icon': icon,
      'title': '${data['vehicleModel'] ?? 'Vehicle'} (${data['vehiclePlate'] ?? 'N/A'})',
      'subtitle1': subtitle1,
      'subtitle2': 'Requested by: $requesterName',
      'pickupDateTimeObject': pickupDt,
      'returnDateTimeObject': returnDt,
    };
  }

  // =========================================================================
  // DATA FETCHING: Pending Approvals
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
  // DATA FETCHING: Upcoming Bookings
  // =========================================================================
  Stream<List<Map<String, dynamic>>> _upcomingBookingsStream() {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId == null) return Stream.value([]);

    return FirebaseFirestore.instance
        .collection('user')
        .where('uid', isEqualTo: currentUserId)
        .limit(1)
        .snapshots()
        .asyncMap((userQuery) async {
      if (userQuery.docs.isEmpty) return [];

      final userDocId = userQuery.docs.first.id; 
      final now = DateTime.now();
      final gracePeriodLimit = now.subtract(const Duration(minutes: 30));

      final bookingsSnapshot = await FirebaseFirestore.instance
          .collection('user')
          .doc(userDocId)
          .collection('bookings')
          .where('status', whereIn: ['APPROVED', 'ONGOING'])
          .get();

      return bookingsSnapshot.docs
          .map((doc) => _convertBookingDocToMap(doc))
          .where((booking) {
        final pickupDt = booking['pickupDateTimeObject'] as DateTime?;
        if (pickupDt == null) return false;
        
        bool isToday = pickupDt.year == now.year && pickupDt.month == now.month && pickupDt.day == now.day;
        return isToday && pickupDt.isAfter(gracePeriodLimit);
      }).toList();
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
    if (confirmed == true && context.mounted) await _logout(context);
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
                  const PopupMenuItem(
                      value: 'profile',
                      child: Row(children: [Icon(Icons.person, color: kPrimaryColor), SizedBox(width: 8), Text('Profile')])),
                  const PopupMenuItem(
                      value: 'logout',
                      child: Row(children: [
                        Icon(Icons.power_settings_new, color: Colors.red),
                        SizedBox(width: 8),
                        Text('Logout', style: TextStyle(color: Colors.red))
                      ])),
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

              StreamBuilder<QuerySnapshot>(
                stream: _userProfileStream(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)));
                  }

                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return const Center(child: Text('User profile not found'));
                  }

                  final userData = snapshot.data!.docs.first.data() as Map<String, dynamic>;
                  final String name = userData['name'] ?? 'Unknown User';
                  final String department = userData['departmentName'] ?? 'No Department';
                  final String role = userData['role'] ?? 'User';

                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(8)),
                              child: Text(
                                role.toUpperCase(),
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey[700]),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 30),
                        child: Text(
                          department,
                          style: TextStyle(color: Colors.grey[700], fontSize: 13, fontWeight: FontWeight.w600),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _DashboardButton(iconData: Icons.meeting_room, label: 'Meeting Room', onTap: () {}),
                    _DashboardButton(
                        iconData: Icons.directions_car,
                        label: 'Vehicle',
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Dashboard2Screen()))),
                    _DashboardButton(
                        iconData: Icons.playlist_add_check_rounded,
                        label: 'Approval',
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ApprovalPage()))),
                  ],
                ),
              ),
              const SizedBox(height: 30),

              // ======================= PENDING APPROVALS SECTION =======================
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: _pendingApprovalsStream(),
                builder: (context, snapshot) {
                  final pendingApprovals = snapshot.data ?? [];
                  final bool isLoading = snapshot.connectionState == ConnectionState.waiting;
                  final double stackedHeight =
                      cardHeight + (pendingApprovals.isNotEmpty ? (pendingApprovals.length - 1) * verticalOffsetCollapsed : 0);
                  final double expandedHeight = (cardHeight * pendingApprovals.length) +
                      (verticalSpacingExpanded * (pendingApprovals.isNotEmpty ? pendingApprovals.length - 1 : 0));

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: pendingApprovals.isNotEmpty ? () => setState(() => _isStackExpanded = !_isStackExpanded) : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
                          child: Row(
                            children: [
                              Text('Pending Approval (${pendingApprovals.length})',
                                  style: TextStyle(color: Colors.black.withOpacity(0.8), fontSize: 17, fontWeight: FontWeight.bold)),
                              const SizedBox(width: 8),
                              if (pendingApprovals.isNotEmpty) const _PulsingDot(),
                              const Spacer(),
                              if (pendingApprovals.isNotEmpty) Icon(_isStackExpanded ? Icons.expand_less : Icons.expand_more, color: kPrimaryColor),
                            ],
                          ),
                        ),
                      ),
                      if (isLoading)
                        const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 24.0),
                            child: Center(child: CircularProgressIndicator(color: kPrimaryColor, strokeWidth: 2)))
                      else if (pendingApprovals.isEmpty)
                        const Padding(padding: EdgeInsets.symmetric(horizontal: 24.0), child: Center(child: Text('No pending approvals.')))
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeOutCubic,
                            height: _isStackExpanded ? expandedHeight : stackedHeight,
                            child: Stack(
                              children: List.generate(pendingApprovals.length, (index) {
                                final item = pendingApprovals[index];
                                final top =
                                    _isStackExpanded ? index * (cardHeight + verticalSpacingExpanded) : index * verticalOffsetCollapsed;
                                return AnimatedPositioned(
                                  duration: const Duration(milliseconds: 350),
                                  top: top,
                                  left: 0,
                                  right: 0,
                                  child: AbsorbPointer(
                                    absorbing: !_isStackExpanded && index < pendingApprovals.length - 1,
                                    child: _buildApprovalCard(
                                      icon: item['icon'],
                                      title: item['title'],
                                      subtitle1: item['subtitle1'],
                                      subtitle2: item['subtitle2'],
                                      onTap: () => Navigator.push(
                                          context, MaterialPageRoute(builder: (_) => AppBookingDetailPage(bookingDetails: item))),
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

              const SizedBox(height: 24),

              // ======================= UPCOMING BOOKING SECTION =======================
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: _upcomingBookingsStream(),
                builder: (context, snapshot) {
                  final bookings = snapshot.data ?? [];
                  final bool isLoading = snapshot.connectionState == ConnectionState.waiting;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0),
                        child: Row(
                          children: [
                            Text('Upcoming Booking Today',
                                style: TextStyle(
                                    color: Colors.black.withOpacity(0.8), fontSize: 17, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                            const SizedBox(width: 8),
                            if (bookings.isNotEmpty) const _PulsingDot(),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (isLoading)
                        const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 24.0),
                            child: Center(child: CircularProgressIndicator(color: kPrimaryColor, strokeWidth: 2)))
                      else if (bookings.isEmpty)
                        const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 24.0),
                            child: Center(child: Text('No approved/ongoing bookings for today.')))
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          child: Column(
                            children: bookings.map((upcoming) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12.0),
                                child: _buildApprovalCard(
                                  icon: upcoming['icon'],
                                  title: upcoming['title'],
                                  subtitle1: upcoming['subtitle1'],
                                  subtitle2: upcoming['subtitle2'],
                                  onTap: () => Navigator.push(
                                      context, MaterialPageRoute(builder: (_) => AppBookingDetailPage(bookingDetails: upcoming))),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _buildApprovalCard(
      {required IconData icon, required String title, required String subtitle1, required String subtitle2, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 88.0,
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 10, offset: const Offset(0, 4))]),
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
                  Text(title,
                      style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  Text(subtitle1, style: TextStyle(color: Colors.grey[700], fontSize: 13), maxLines: 1),
                  // NAME IS NOW REGULAR WEIGHT (No Bold)
                  Text(subtitle2, style: TextStyle(color: Colors.grey[700], fontSize: 13), maxLines: 1),
                ],
              ),
            ),
          ],
        ),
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
        child: Container(width: 10, height: 10, decoration: BoxDecoration(color: Colors.red.shade700, shape: BoxShape.circle)));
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
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [
              BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4))
            ]),
            child: Icon(iconData, size: 38, color: kPrimaryColor),
          ),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(color: Colors.black87, fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}