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
  
  // Flag to ensure the popup only triggers once per login session
  bool _hasShownIncompleteDialog = false;

  final String? userId = FirebaseAuth.instance.currentUser?.uid;
  // State to store the staff number fetched from Firestore
  String? _staffNo; 

  Stream<QuerySnapshot> _userStream() {
    // This stream finds the user document using the Firebase Auth UID
    return FirebaseFirestore.instance
        .collection('user')
        .where('uid', isEqualTo: userId)
        .limit(1)
        .snapshots();
  }

  // ================= MODIFIED: LIVE STATUS SYNC HELPER =================
  Future<List<Map<String, dynamic>>> _enrichItemsWithLiveStatus(List<QueryDocumentSnapshot> docs) async {
    List<Map<String, dynamic>> enrichedList = [];
    
    for (var doc in docs) {
      Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
      // Doc ID in subcollection or the stored bookingId field
      String bookingId = data['bookingId'] ?? doc.id;

      try {
        // Fetch the source of truth from approval_status collection
        DocumentSnapshot liveStatusDoc = await FirebaseFirestore.instance
            .collection('approval_status')
            .doc(bookingId)
            .get();

        if (liveStatusDoc.exists) {
          final liveData = liveStatusDoc.data() as Map<String, dynamic>;
          // Override the local status with the live status from the main collection
          data['status'] = (liveData['status'] ?? data['status'] ?? 'APPROVED').toString().toUpperCase();
        }
      } catch (e) {
        debugPrint("Error syncing status for $bookingId: $e");
      }
      
      data['docId'] = doc.id;
      enrichedList.add(data);
    }
    return enrichedList;
  }

  // ================= DYNAMIC POPUP LOGIC =================
  void _checkAndShowProfilePopup(Map<String, dynamic> userData) {
    if (_hasShownIncompleteDialog) return;

    final String? phone = userData['phoneNumber'];
    final dynamic expiry = userData['licenseExpiryDate'];
    final String? photo = userData['licenseFileName'];

    List<String> missingFields = [];

    // 1. Check Phone Number
    if (phone == null || phone.trim().isEmpty) {
      missingFields.add("phone number");
    }

    // 2. Check License Info (Date & Photo)
    if (expiry == null || photo == null || photo.toString().trim().isEmpty) {
      missingFields.add("license details (expiry date & photo)");
    }

    if (missingFields.isNotEmpty) {
      _hasShownIncompleteDialog = true;

      // Construct dynamic message
      String missingText = "";
      if (missingFields.length == 1) {
        missingText = "Your ${missingFields[0]} is missing.";
      } else {
        missingText = "Your ${missingFields[0]} and ${missingFields[1]} are missing.";
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.assignment_late, color: Colors.orange, size: 28),
                SizedBox(width: 10),
                Text("Complete Profile", style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            content: Text(
              "$missingText\nPlease update this information in the profile section to comply with driver requirements.",
              style: const TextStyle(fontSize: 15, color: Colors.black87),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Later", style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()));
                },
                child: const Text("Go to Profile", style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
      });
    }
  }

  DateTime? _getDateTimeFromData(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value);
    if (value is DateTime) return value;
    return null;
  }

  // MODIFIED STATUS LOGIC: Exclude COMPLETED/REJECTED from summary list
  bool _shouldShowTrip(Map<String, dynamic> data) {
    String status = (data['status'] ?? "").toString().toUpperCase();
    if (status == "COMPLETED" || status == "COMPLETE" || status == "REJECTED") return false;
    
    DateTime? pickup = _getDateTimeFromData(data['pickupDateTime']);
    if (pickup == null) return false;
    DateTime now = DateTime.now();
    bool isToday = pickup.year == now.year && pickup.month == now.month && pickup.day == now.day;
    if (!isToday) return false;
    final timeWindowEnd = pickup.add(const Duration(minutes: 30));
    return now.isBefore(timeWindowEnd);
  }

  // MODIFIED STATUS LOGIC: Exclude if status changed from APPROVED
  bool _shouldShowBooking(Map<String, dynamic> data) {
    String status = (data['status'] ?? "").toString().toUpperCase();
    if (status != "APPROVED") return false;
    DateTime? pickup = _getDateTimeFromData(data['pickupDateTime']);
    if (pickup == null) return false;
    DateTime now = DateTime.now();
    bool isToday = pickup.year == now.year && pickup.month == now.month && pickup.day == now.day;
    if (!isToday) return false;
    final timeWindowEnd = pickup.add(const Duration(minutes: 30));
    return now.isBefore(timeWindowEnd);
  }

  String _formatBookingSubtitle(Map<String, dynamic> data) {
    try {
      final pDate = _getDateTimeFromData(data['pickupDateTime']);
      final rDate = _getDateTimeFromData(data['returnDateTime']);
      if (pDate == null) return "N/A";
      final String datePart = DateFormat('dd MMM yyyy (E)').format(pDate);
      final String pTime = DateFormat('h:mm a').format(pDate);
      final String rTime = rDate != null ? DateFormat('h:mm a').format(rDate) : "End";
      return '$datePart • $pTime – $rTime';
    } catch (e) {
      return "N/A";
    }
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

              StreamBuilder<QuerySnapshot>(
                stream: _userStream(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)));
                  }
                  
                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return const Center(child: Text("Profile not found."));
                  }

                  final userData = snapshot.data!.docs.first.data() as Map<String, dynamic>;
                  final String docId = snapshot.data!.docs.first.id;
                  final String staffNoFromData = userData['noStaff'] as String? ?? docId;
                  
                  // Update _staffNo in state safely outside the build method
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (_staffNo != staffNoFromData) {
                      setState(() {
                        _staffNo = staffNoFromData;
                      });
                    }
                  });

                  // --- TRIGGER DYNAMIC POPUP CHECK ---
                  _checkAndShowProfilePopup(userData);

                  final String name = userData['name'] ?? 'User';
                  final String dept = userData['departmentName'] ?? 'No Department';
                  final String role = userData['role'] ?? 'Driver';

                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(child: Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(8)),
                              child: Text(role.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey[700])),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 30),
                        child: Text(dept, style: TextStyle(color: Colors.grey[700], fontSize: 13, fontWeight: FontWeight.w500), textAlign: TextAlign.center),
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

                      // MODIFIED: Stream with Future live-sync
                      StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance.collection('user').doc(docId).collection('assigned_trip').snapshots(),
                        builder: (context, tripSnapshot) {
                          if (!tripSnapshot.hasData) return const SizedBox.shrink();

                          return FutureBuilder<List<Map<String, dynamic>>>(
                            future: _enrichItemsWithLiveStatus(tripSnapshot.data!.docs),
                            builder: (context, liveSnapshot) {
                              List<Map<String, dynamic>> trips = [];
                              if (liveSnapshot.hasData) {
                                for (var item in liveSnapshot.data!) {
                                  if (_shouldShowTrip(item)) trips.add(item);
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
                            }
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
              // MODIFIED: Stream with Future live-sync
              StreamBuilder<QuerySnapshot>(
                stream: (_staffNo == null || _staffNo!.isEmpty)
                    ? Stream.empty() 
                    : FirebaseFirestore.instance.collection('trip_status')
                        .where('userId', isEqualTo: _staffNo) 
                        .where('status', isEqualTo: 'APPROVED').snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox.shrink();

                  return FutureBuilder<List<Map<String, dynamic>>>(
                    future: _enrichItemsWithLiveStatus(snapshot.data!.docs),
                    builder: (context, liveSnapshot) {
                      List<Map<String, dynamic>> bookings = [];
                      if (liveSnapshot.hasData) {
                        for (var item in liveSnapshot.data!) {
                          if (_shouldShowBooking(item)) bookings.add(item);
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
                    }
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

// ... (Rest of your helper UI classes remain identical to original code)
class _CollapsibleCardStack extends StatelessWidget {
  final String title; final List<Map<String, dynamic>> items; final bool isExpanded;
  final VoidCallback onToggle; final Widget Function(Map<String, dynamic> item) cardBuilder; final bool showPulsingDot;
  const _CollapsibleCardStack({required this.title, required this.items, required this.isExpanded, required this.onToggle, required this.cardBuilder, required this.showPulsingDot});
  @override
  Widget build(BuildContext context) {
    final double cardHeight = title.contains('Trip') ? 140.0 : 95.0;
    final double stackedHeight = items.isNotEmpty ? cardHeight + (items.length - 1) * 18.0 : 30.0;
    final double expandedHeight = items.isNotEmpty ? (cardHeight * items.length) + (12.0 * (items.length - 1)) : 30.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            onTap: items.isNotEmpty ? onToggle : null,
            child: Row(children: [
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
            child: items.isNotEmpty ? Stack(children: List.generate(items.length, (index) {
                      return AnimatedPositioned(
                        duration: const Duration(milliseconds: 350),
                        top: isExpanded ? index * (cardHeight + 12.0) : index * 18.0,
                        left: 0, right: 0,
                        child: AbsorbPointer(absorbing: !isExpanded && index != (items.length - 1), child: cardBuilder(items[index])),
                      );
                    }).reversed.toList(),
                  ) : const Center(child: Text('Nothing for today.', style: TextStyle(color: Colors.grey, fontSize: 14))),
          ),
        ],
      ),
    );
  }
}

class _TripInfoCard extends StatelessWidget {
  final Map<String, dynamic> item; final VoidCallback onTap; final String formattedTime;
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Expanded(child: Text(formattedTime.split('•')[0], style: const TextStyle(color: kPrimaryColor, fontSize: 14, fontWeight: FontWeight.bold))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              // MODIFIED: Added color logic for COMPLETED
              decoration: BoxDecoration(
                color: (status == "ONGOING" || status == "COMPLETED" || status == "COMPLETE") 
                    ? Colors.green.shade100 
                    : kPrimaryColor.withOpacity(0.1), 
                borderRadius: BorderRadius.circular(4)
              ),
              child: Text(
                status, 
                style: TextStyle(
                  color: (status == "ONGOING" || status == "COMPLETED" || status == "COMPLETE") 
                      ? Colors.green 
                      : kPrimaryColor, 
                  fontSize: 10, 
                  fontWeight: FontWeight.bold
                )
              ),
            ),
          ]),
          Text(formattedTime.contains('•') ? formattedTime.split('•')[1] : formattedTime, style: TextStyle(color: Colors.grey[800], fontSize: 13, fontWeight: FontWeight.w500)),
          const Divider(height: 8),
          _InfoRow(icon: Icons.business, label: 'Dept:', value: item['department'] ?? 'General'),
          _InfoRow(icon: Icons.location_on_outlined, label: 'To:', value: item['destination'] ?? 'N/A'),
          _InfoRow(icon: Icons.people_outline, label: 'Pax:', value: '${item['pax'] ?? 0} Adults'),
        ]),
      ),
    );
  }
}

class _BookingInfoCard extends StatelessWidget {
  final Map<String, dynamic> item; final VoidCallback onTap; final String subtitle;
  const _BookingInfoCard({required this.item, required this.onTap, required this.subtitle});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 95.0,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 10, offset: const Offset(0, 4))]),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          const Icon(Icons.directions_car_rounded, size: 32, color: kPrimaryColor),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${item['vehicleModel'] ?? 'Vehicle'} (${item['vehiclePlate'] ?? 'N/A'})', style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(subtitle, style: TextStyle(color: Colors.grey[700], fontSize: 12), maxLines: 1),
            Text('Dept: ${item['department'] ?? 'General'}', style: const TextStyle(color: kPrimaryColor, fontSize: 12, fontWeight: FontWeight.bold), maxLines: 1),
          ])),
        ]),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon; final String label; final String value;
  const _InfoRow({required this.icon, required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Icon(icon, size: 14, color: Colors.grey[600]),
      const SizedBox(width: 8),
      Text(label, style: TextStyle(color: Colors.grey[700], fontSize: 12, fontWeight: FontWeight.bold)),
      const SizedBox(width: 4),
      Expanded(child: Text(value, style: TextStyle(color: Colors.grey[700], fontSize: 12), overflow: TextOverflow.ellipsis)),
    ]);
  }
}

class _DashboardButton extends StatelessWidget {
  final IconData iconData; final String label; final VoidCallback onTap;
  const _DashboardButton({required this.iconData, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(children: [
        Container(height: 75, width: 75, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10)]), child: Icon(iconData, size: 38, color: kPrimaryColor)),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      ]),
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