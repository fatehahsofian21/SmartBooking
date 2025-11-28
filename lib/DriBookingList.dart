import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart'; // REQUIRED for calling

import 'DriBookingDetail.dart'; 
import 'DriDash.dart'; 
import 'DriHistory.dart'; 

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5); 
const Color kAssignedColor = Color(0xFF007DC5); 
const Color kCompletedColor = Color(0xFF28a745);
// CONSTANT GREEN COLOR FOR CALL BUTTON
const Color kPhoneCallColor = Color(0xFF28a745); 

// Utility class for common driver actions
class DriverActions {
  static const String adminPhoneNumber = '03-22221111'; // Dummy Admin
  static const String dummyRequesterNumber = '012-3456789'; // Dummy Requester

  // --- LOGIC TO OPEN PHONE DIALER ---
  static Future<void> callNumber(String phoneNumber) async {
    // Remove spaces, dashes, parentheses to make it a valid TEL URI
    final String cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    
    final Uri launchUri = Uri(
      scheme: 'tel',
      path: cleanNumber,
    );

    try {
      if (await canLaunchUrl(launchUri)) {
        await launchUrl(launchUri);
      } else {
        debugPrint('Could not launch dialer for $cleanNumber');
      }
    } catch (e) {
      debugPrint('Error launching phone call: $e');
    }
  }

  static Future<void> callRequester(String phoneNumber) async {
    // If phone is missing/N/A, use dummy
    String numberToCall = (phoneNumber == 'N/A' || phoneNumber.isEmpty) 
        ? dummyRequesterNumber 
        : phoneNumber;
        
    debugPrint('Calling Requester at $numberToCall');
    await callNumber(numberToCall);
  }

  static Future<void> callAdmin() async {
    debugPrint('Calling Admin at $adminPhoneNumber');
    await callNumber(adminPhoneNumber);
  }
}

class DriBookingListPage extends StatefulWidget {
  const DriBookingListPage({super.key});

  @override
  State<DriBookingListPage> createState() => _DriBookingListPageState();
}

class _DriBookingListPageState extends State<DriBookingListPage> {
  final int _currentIndex = 0;
  String? currentDriverId;

  @override
  void initState() {
    super.initState();
    _getCurrentDriverId();
  }

  void _getCurrentDriverId() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      setState(() {
        currentDriverId = user.uid;
      });
    }
  }

  void _onTabTapped(int index) {
    if (index == _currentIndex) return;

    switch (index) {
      case 0: 
        break;
      case 1: 
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const DriDash()));
        break;
      case 2: 
        Navigator.pushReplacement(
            context, 
            MaterialPageRoute(builder: (context) => const DriHistoryPage())
        );
        break;
    }
  }

  String _formatDateForDisplay(dynamic rawDate) {
    if (rawDate == null) return 'N/A';
    DateTime? dt;
    if (rawDate is Timestamp) dt = rawDate.toDate();
    if (rawDate is String) dt = DateTime.tryParse(rawDate);

    if (dt != null) {
      return DateFormat('dd MMM yyyy (E) • hh:mm a').format(dt);
    }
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

  @override
  Widget build(BuildContext context) {
    if (currentDriverId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('My Assigned Trips'),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collectionGroup('bookings')
            .where('assignedDriver', isEqualTo: currentDriverId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          
          final activeTrips = docs.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final status = (data['status'] ?? '').toString().toUpperCase();
            return status == 'ASSIGNED' || status == 'APPROVED';
          }).toList();

          final List<Map<String, dynamic>> mappedTrips = activeTrips.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            
            String uid = data['userId'] ?? '';
            if (uid.isEmpty && doc.reference.parent.parent != null) {
              uid = doc.reference.parent.parent!.id;
            }

            String status = (data['status'] ?? 'ASSIGNED').toString().toUpperCase();
            if (status == 'APPROVED') status = 'ASSIGNED'; 

            return {
              'docId': doc.id,
              'bookingId': data['bookingId'] ?? 'N/A',
              'userId': uid,
              'requester': 'Loading...', 
              'department': 'N/A',
              'model': data['vehicleModel'] ?? 'N/A',
              'plate': data['vehiclePlate'] ?? 'N/A',
              'pickupDate': _formatDateForDisplay(data['pickupDateTime']),
              'returnDate': _formatDateForDisplay(data['returnDateTime']),
              'rawPickupDate': data['pickupDateTime'],
              'destination': data['destination'] ?? 'N/A',
              'pickupLocation': data['pickupLocation'] ?? 'N/A',
              'returnLocation': data['returnLocation'] ?? 'N/A',
              'requesterPhone': data['requesterPhone'] ?? 'N/A',
              'purpose': data['purpose'] ?? 'N/A',
              'status': status,
              'pax': data['pax'] ?? 0,
              'uploadedDocName': data['uploadedDocName'] ?? 'N/A',
              'approvedBy': data['approvedBy'],
              'approvalDateTime': _formatDateForDisplay(data['approvalDateTime']),
              'driverName': data['driverName'] ?? 'Me',
            };
          }).toList();

          final int todayCount = mappedTrips.where((t) => _isToday(t['rawPickupDate'])).length;
          final int totalUpcoming = mappedTrips.length;

          return ListView(
            physics: const BouncingScrollPhysics(),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(child: _StatCard(count: todayCount, label: 'Trips Today', color: kAssignedColor)),
                    const SizedBox(width: 16),
                    Expanded(child: _StatCard(count: totalUpcoming, label: 'Assigned Trips', color: Colors.orange.shade700)),
                  ],
                ),
              ),
              
              mappedTrips.isEmpty
                  ? Container(
                      padding: const EdgeInsets.all(32),
                      alignment: Alignment.center,
                      child: const Text('No assigned trips found.', style: TextStyle(color: Colors.grey, fontSize: 16)),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      itemCount: mappedTrips.length,
                      itemBuilder: (context, index) {
                        return _TripAssignmentCard(trip: mappedTrips[index]);
                      },
                    ),
              const SizedBox(height: 16),
            ],
          );
        },
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onTabTapped,
        backgroundColor: kPrimaryColor,
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.white70,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.navigation_rounded), label: 'Assigned Trip'),
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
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
  const _StatCard({required this.count, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(count.toString(), style: TextStyle(color: color, fontSize: 28, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: Colors.grey[700], fontSize: 14, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

enum CallOption { requester, admin }

class _TripAssignmentCard extends StatelessWidget {
  final Map<String, dynamic> trip;
  const _TripAssignmentCard({required this.trip});

  void _onCallOptionSelected(BuildContext context, CallOption result, String requesterPhone) {
    switch (result) {
      case CallOption.requester:
        DriverActions.callRequester(requesterPhone); 
        break;
      case CallOption.admin:
        DriverActions.callAdmin(); 
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String plate = trip['plate'] ?? 'N/A';
    final String model = trip['model'] ?? 'N/A';
    
    // --- PHONE LOGIC ---
    // If phone is missing, use dummy for display
    String rawPhone = trip['requesterPhone'] ?? '';
    final String displayPhone = (rawPhone == 'N/A' || rawPhone.isEmpty) 
        ? DriverActions.dummyRequesterNumber 
        : rawPhone;

    final pickupDateParts = (trip['pickupDate'] as String).split('•');
    final pickupDate = pickupDateParts.isNotEmpty ? pickupDateParts[0].trim() : 'N/A';
    
    String timeRange = 'N/A';
    if (pickupDateParts.length > 1) {
      String pTime = pickupDateParts[1].trim();
      String rTime = 'N/A';
      if (trip['returnDate'] != null) {
         final returnParts = (trip['returnDate'] as String).split('•');
         if (returnParts.length > 1) rTime = returnParts[1].trim();
      }
      timeRange = '$pTime - $rTime';
    }
    
    final String destination = trip['destination'] ?? 'N/A';
    final String pickupLocation = trip['pickupLocation'] ?? 'N/A';
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$model ($plate)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kPrimaryColor)),
                      const SizedBox(height: 8), 
                      Row(
                        children: [
                          const Icon(Icons.calendar_today, size: 14, color: Colors.black54),
                          const SizedBox(width: 6),
                          Text(pickupDate, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w500)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.access_time_filled, size: 14, color: Colors.black54),
                          const SizedBox(width: 6),
                          Text(timeRange, style: const TextStyle(color: Colors.black87)), 
                        ],
                      ),
                      const SizedBox(height: 4),
                       Row(
                        children: [
                          const Icon(Icons.location_on, size: 14, color: Colors.black54),
                          const SizedBox(width: 6),
                          Expanded(child: Text('Destination: $destination', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis)),
                        ],
                      ),
                      const SizedBox(height: 4),
                       Row(
                        children: [
                          const Icon(Icons.outbound, size: 14, color: Colors.black54), 
                          const SizedBox(width: 6),
                          Expanded(child: Text('Pickup: $pickupLocation', style: const TextStyle(color: Colors.black87), overflow: TextOverflow.ellipsis)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center, 
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.info_outline),
                    label: const Text('View Details', style: TextStyle(fontSize: 14)), 
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => DriBookingDetailPage(
                            bookingDetails: trip, 
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14), 
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 56, 
                  height: 56,
                  child: PopupMenuButton<CallOption>(
                    onSelected: (result) => _onCallOptionSelected(context, result, displayPhone),
                    itemBuilder: (BuildContext context) => <PopupMenuEntry<CallOption>>[
                      // 1. Call Requester (Always shown, uses dummy if missing)
                      PopupMenuItem<CallOption>(
                        value: CallOption.requester,
                        child: ListTile(
                          leading: const Icon(Icons.phone, color: kPhoneCallColor),
                          title: const Text('Call Requester'),
                          subtitle: Text(displayPhone),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                        ),
                      ),
                      // 2. Call Admin (Always shown)
                      const PopupMenuItem<CallOption>(
                        value: CallOption.admin,
                        child: ListTile(
                          leading: Icon(Icons.support_agent, color: Colors.red),
                          title: Text('Call Admin'),
                          subtitle: Text(DriverActions.adminPhoneNumber),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                        ),
                      ),
                    ],
                    offset: const Offset(0, -110), 
                    color: Colors.white,
                    elevation: 8,
                    child: Container(
                      decoration: BoxDecoration(
                        color: kPhoneCallColor, // ALWAYS GREEN
                        shape: BoxShape.circle, 
                        boxShadow: [BoxShadow(color: kPhoneCallColor.withOpacity(0.4), blurRadius: 8)],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.phone,
                          color: Colors.white,
                          size: 24, 
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}