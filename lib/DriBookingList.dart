import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart'; 

// Ensure these match your file structure
import 'DriBookingDetail.dart'; 
import 'DriDash.dart'; 
import 'DriHistory.dart'; 

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94); 
const Color kBackgroundColor = Color(0xFFF5F5F5); 
const Color kAssignedColor = Color(0xFF007DC5); 
const Color kCompletedColor = Color(0xFF28a745);
const Color kPhoneCallColor = Color(0xFF28a745); 
const Color kRejectColor = Color(0xFFdc3545); 
const Color kBorder = Color(0xFFCFD6DE); 
const Color kHoliday = Color(0xFFE74C3C); 

// Centralized helper function to determine status color
Color _statusColor(String status) {
  switch (status.toUpperCase()) {
    case 'APPROVED':
    case 'ONGOING':
      return kAssignedColor;
    case 'COMPLETED':
    case 'COMPLETE': 
      return kCompletedColor;
    case 'HOLIDAY':
      return kHoliday; 
    case 'REJECTED': 
        return kRejectColor; 
    default:
      return Colors.grey;
  }
}

// --- Utility: Driver Actions ---
class DriverActions {
  static Future<void> callNumber(BuildContext context, String phoneNumber, String targetName) async {
    final String cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final Uri launchUri = Uri(scheme: 'tel', path: cleanNumber);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Calling $targetName at $cleanNumber...'),
        duration: const Duration(seconds: 2), 
      ),
    );

    try {
      if (await launchUrl(launchUri)) {
      } else {
        debugPrint('Could not launch dialer for $cleanNumber');
      }
    } catch (e) {
      debugPrint('Error launching phone call: $e');
    }
  }

  static Future<void> callRequester(BuildContext context, String phoneNumber) async {
    String numberToCall = (phoneNumber == 'N/A' || phoneNumber.isEmpty) ? '' : phoneNumber;
    if (numberToCall.isEmpty) {
         ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Requester phone number is not available.'),
            duration: Duration(seconds: 2), 
         ));
         return;
    }
    await callNumber(context, numberToCall, 'Requester');
  }

  static Future<void> callAdmin(BuildContext context, String adminNumber) async {
    if (adminNumber.isEmpty || adminNumber == 'N/A') {
         ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Admin phone number is not available in Firestore.'),
            duration: Duration(seconds: 2),
         ));
         return;
    }
    await callNumber(context, adminNumber, 'Admin');
  }
}

enum TripFilter { today, allAssigned }

class DriBookingListPage extends StatefulWidget {
  const DriBookingListPage({super.key});

  @override
  State<DriBookingListPage> createState() => _DriBookingListPageState();
}

class _DriBookingListPageState extends State<DriBookingListPage> {
  final int _currentIndex = 1; 
  String? currentDriverUid; 
  String? _staffNo; 
  String? _adminContactNumber; 
  bool _isAdminLoading = true; 
  TripFilter _currentListFilter = TripFilter.today; 

  @override
  void initState() {
    super.initState();
    _getCurrentDriverId();
    _fetchAdminDetails();
  }

  void _getCurrentDriverId() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      currentDriverUid = user.uid;
      try {
        final userQuery = await FirebaseFirestore.instance
            .collection('user')
            .where('uid', isEqualTo: user.uid)
            .limit(1)
            .get();
            
        if (userQuery.docs.isNotEmpty) {
          setState(() {
            _staffNo = userQuery.docs.first.id; 
          });
        }
      } catch (e) {
        debugPrint('Error fetching staff number: $e');
      }
    }
  }
  
  void _fetchAdminDetails() async {
    if (!mounted) return;
    setState(() => _isAdminLoading = true); 
    try {
      final QuerySnapshot adminQuery = await FirebaseFirestore.instance
          .collection('user') 
          .where('role', isEqualTo: 'admin')
          .limit(1) 
          .get(); 

      if (adminQuery.docs.isNotEmpty) {
        final data = adminQuery.docs.first.data() as Map<String, dynamic>;
        String? fetchedNumber = data['officeNo'] ?? data['phoneNumber'];
        if (fetchedNumber != null && fetchedNumber.trim().isNotEmpty) {
          if (mounted) {
            setState(() {
              _adminContactNumber = fetchedNumber.trim();
              _isAdminLoading = false;
            });
          }
          return;
        }
      }
      if (mounted) setState(() => _isAdminLoading = false);
    } catch (e) {
      if (mounted) setState(() => _isAdminLoading = false);
    }
  }

  void _onTabTapped(int index) {
    if (index == _currentIndex) return;
    switch (index) {
      case 0: 
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const DriDash()));
        break;
      case 2: 
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const DriHistoryPage()));
        break;
    }
  }

  String _formatDateForDisplay(dynamic rawDate) {
    if (rawDate == null) return 'N/A';
    DateTime? dt;
    if (rawDate is Timestamp) dt = rawDate.toDate();
    if (rawDate is String) dt = DateTime.tryParse(rawDate);
    if (dt != null) return DateFormat('dd MMM yyyy (E) • hh:mm a').format(dt);
    return rawDate.toString();
  }

  bool _isToday(dynamic rawDate) {
    if (rawDate == null) return false;
    DateTime? dt;
    if (rawDate is Timestamp) dt = rawDate.toDate();
    if (rawDate is String) dt = DateTime.tryParse(rawDate);
    if (dt != null) {
      final now = DateTime.now();
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }
    return false;
  }
  
  // FIXED: Logic to fetch LIVE status from 'approval_status' collection
  Future<List<Map<String, dynamic>>> _fetchTripsWithLiveDetails(List<QueryDocumentSnapshot> activeDocs) async {
    final List<Map<String, dynamic>> enrichedTrips = [];

    for (var doc in activeDocs) {
      final data = doc.data() as Map<String, dynamic>;
      final String bookingId = data['bookingId'] ?? 'N/A';
      final String requesterUid = data['userId'] ?? '';

      // 1. FETCH LIVE STATUS from 'approval_status' (As shown in your screenshot)
      String liveStatus = 'APPROVED'; // Default fallback
      if (bookingId != 'N/A') {
        try {
          DocumentSnapshot statusDoc = await FirebaseFirestore.instance
              .collection('approval_status')
              .doc(bookingId)
              .get();
          
          if (statusDoc.exists) {
            final statusData = statusDoc.data() as Map<String, dynamic>;
            liveStatus = (statusData['status'] ?? 'APPROVED').toString().toUpperCase();
          }
        } catch (e) {
          debugPrint("Error fetching status for $bookingId: $e");
        }
      }

      // 2. FETCH REQUESTER DETAILS
      String requesterPhone = 'N/A';
      String requesterName = data['requesterName'] ?? 'N/A';
      if (requesterUid.isNotEmpty) {
        final userSnap = await FirebaseFirestore.instance.collection('user').where('uid', isEqualTo: requesterUid).limit(1).get();
        if (userSnap.docs.isNotEmpty) {
          final uData = userSnap.docs.first.data();
          requesterPhone = uData['phoneNumber'] ?? 'N/A';
          if (requesterName == 'N/A') requesterName = uData['name'] ?? 'N/A';
        }
      }

      final isOngoing = liveStatus == 'ONGOING';
      final effectivePickupRaw = isOngoing ? data['returnDateTime'] : data['pickupDateTime'];

      enrichedTrips.add({
        ...data,
        'docId': doc.id,
        'status': liveStatus, // Overriding with the live status from approval_status
        'requester': requesterName,
        'requesterPhone': requesterPhone,
        'pickupDate': _formatDateForDisplay(effectivePickupRaw),
        'rawPickupDate': effectivePickupRaw,
        'model': data['vehicleModel'] ?? 'N/A',
        'plate': data['vehiclePlate'] ?? 'N/A',
      });
    }
    return enrichedTrips;
  }

  @override
  Widget build(BuildContext context) {
    if (_staffNo == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('My Approved Trips'),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('user')
            .doc(_staffNo!)
            .collection('assigned_trip')
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

          final docs = snapshot.data!.docs;

          return FutureBuilder<List<Map<String, dynamic>>>(
            future: _fetchTripsWithLiveDetails(docs), 
            builder: (context, tripSnapshot) {
              if (tripSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator()); 
              }
              
              final allTrips = tripSnapshot.data ?? [];

              // FILTER: Hide Completed/Rejected from "Approved" list (They move to history)
              final activeTrips = allTrips.where((t) {
                final s = t['status'];
                return s != 'COMPLETED' && s != 'COMPLETE' && s != 'REJECTED';
              }).toList();

              // Sort Ascending (Older dates first)
              activeTrips.sort((a, b) {
                DateTime da = (a['rawPickupDate'] is Timestamp) ? a['rawPickupDate'].toDate() : DateTime.fromMillisecondsSinceEpoch(0);
                DateTime db = (b['rawPickupDate'] is Timestamp) ? b['rawPickupDate'].toDate() : DateTime.fromMillisecondsSinceEpoch(0);
                return da.compareTo(db);
              });

              final todayTrips = activeTrips.where((t) => _isToday(t['rawPickupDate'])).toList();
              final displayedTrips = _currentListFilter == TripFilter.today ? todayTrips : activeTrips;

              return ListView(
                physics: const BouncingScrollPhysics(),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Row(
                      children: [
                        Expanded(child: _StatCard(count: todayTrips.length, label: 'Trips Today', color: kAssignedColor, isSelected: _currentListFilter == TripFilter.today, onTap: () => setState(() => _currentListFilter = TripFilter.today))),
                        const SizedBox(width: 16),
                        Expanded(child: _StatCard(count: activeTrips.length, label: 'Total Approved', color: Colors.orange.shade700, isSelected: _currentListFilter == TripFilter.allAssigned, onTap: () => setState(() => _currentListFilter = TripFilter.allAssigned))),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _currentListFilter == TripFilter.today ? "Scheduled for Today" : "All Active Approved Trips",
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimaryColor),
                    ),
                  ),
                  if (displayedTrips.isEmpty)
                    Center(child: Padding(padding: const EdgeInsets.all(40), child: Text(_currentListFilter == TripFilter.today ? "No trips today." : "No active trips.")))
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: displayedTrips.length,
                      itemBuilder: (context, index) => _TripAssignmentCard(trip: displayedTrips[index], adminPhoneNumber: _adminContactNumber),
                    ),
                ],
              );
            },
          );
        },
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onTabTapped,
        backgroundColor: kPrimaryColor,
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.white70,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'), 
          BottomNavigationBarItem(icon: Icon(Icons.navigation_rounded), label: 'Approved'), 
          BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'History'), 
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final int count;
  final String label;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;
  const _StatCard({required this.count, required this.label, required this.color, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.1) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isSelected ? color : Colors.transparent, width: 2),
        ),
        child: Column(
          children: [
            Text(count.toString(), style: TextStyle(color: color, fontSize: 28, fontWeight: FontWeight.bold)),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _TripAssignmentCard extends StatelessWidget {
  final Map<String, dynamic> trip;
  final String? adminPhoneNumber;
  const _TripAssignmentCard({required this.trip, this.adminPhoneNumber});

  @override
  Widget build(BuildContext context) {
    final status = trip['status'] ?? 'APPROVED';
    final color = _statusColor(status);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("Booking Id: ${trip['bookingId']}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                child: Text(status.toUpperCase(), style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11)),
              )
            ],
          ),
          const Divider(height: 24),
          Row(children: [const Icon(Icons.directions_car, size: 18, color: Colors.grey), const SizedBox(width: 8), Text("${trip['model']} (${trip['plate']})", style: const TextStyle(fontWeight: FontWeight.w600))]),
          const SizedBox(height: 8),
          Row(children: [const Icon(Icons.calendar_month, size: 18, color: Colors.grey), const SizedBox(width: 8), Text(trip['pickupDate'], style: const TextStyle(fontWeight: FontWeight.w600))]),
          const SizedBox(height: 8),
          Row(children: [const Icon(Icons.person, size: 18, color: Colors.grey), const SizedBox(width: 8), Text("Requester: ${trip['requester']}", style: const TextStyle(fontWeight: FontWeight.w600))]),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => DriBookingDetailPage(bookingDetails: trip))),
                  style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                  child: const Text("View Details", style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                onPressed: () => DriverActions.callRequester(context, trip['requesterPhone']),
                icon: const Icon(Icons.phone, color: kPhoneCallColor),
                style: IconButton.styleFrom(backgroundColor: kPhoneCallColor.withOpacity(0.1), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: kPhoneCallColor))),
              )
            ],
          )
        ],
      ),
    );
  }
}