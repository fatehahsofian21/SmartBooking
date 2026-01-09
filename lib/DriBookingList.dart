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

// FIX: Centralized helper function to determine status color (Already correct from previous fix)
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

// --- Utility: Driver Actions (MODIFIED) ---
class DriverActions {
  // REMOVED: static const String adminPhoneNumber = '03-22221111';
  // REMOVED: static const String dummyRequesterNumber = '012-3456789'; 

  static Future<void> callNumber(BuildContext context, String phoneNumber, String targetName) async {
    final String cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final Uri launchUri = Uri(scheme: 'tel', path: cleanNumber);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Calling $targetName at $cleanNumber...'),
        // FIX 1: Corrected duration to be 'const Duration(seconds: 2)'
        duration: const Duration(seconds: 2), 
      ),
    );
    debugPrint('Simulating call to $targetName: $cleanNumber');

    try {
      if (await launchUrl(launchUri)) {
        // Successful launch
      } else {
        debugPrint('Could not launch dialer for $cleanNumber');
      }
    } catch (e) {
      debugPrint('Error launching phone call: $e');
    }
  }

  // MODIFIED to remove dummy fallback and add empty string check
  static Future<void> callRequester(BuildContext context, String phoneNumber) async {
    String numberToCall = (phoneNumber == 'N/A' || phoneNumber.isEmpty) 
        ? '' 
        : phoneNumber;
    
    if (numberToCall.isEmpty) {
         ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Requester phone number is not available.'),
            // FIX 2: Added 'const' to Duration
            duration: const Duration(seconds: 2), 
         ));
         return;
    }
    
    await callNumber(context, numberToCall, 'Requester');
  }

  // MODIFIED to accept the fetched admin number
  static Future<void> callAdmin(BuildContext context, String adminNumber) async {
    if (adminNumber.isEmpty || adminNumber == 'N/A') {
         ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Admin phone number is not available in Firestore.'),
            duration: const Duration(seconds: 2),
         ));
         return;
    }
    await callNumber(context, adminNumber, 'Admin');
  }
}

// NEW ENUM to manage list state
enum TripFilter { today, allAssigned }

class DriBookingListPage extends StatefulWidget {
  const DriBookingListPage({super.key});

  @override
  State<DriBookingListPage> createState() => _DriBookingListPageState();
}

class _DriBookingListPageState extends State<DriBookingListPage> {
  final int _currentIndex = 1; 
  String? currentDriverUid; // Renamed to clearly indicate Firebase Auth UID
  String? _staffNo; // New state to hold the staff number (P01427)
  
  // NEW: State for admin contact
  String? _adminContactNumber; 
  bool _isAdminLoading = true; 
  
  TripFilter _currentListFilter = TripFilter.today; 

  @override
  void initState() {
    super.initState();
    _getCurrentDriverId();
    _fetchAdminDetails(); // NEW: Fetch admin number
  }

  // MODIFIED: Fetch user data to get the staff number (Document ID)
  void _getCurrentDriverId() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      // Step 1: Set the UID
      currentDriverUid = user.uid;
      
      // Step 2: Fetch the user document using the UID to get the Staff No. (Document ID)
      try {
        final userQuery = await FirebaseFirestore.instance
            .collection('user')
            .where('uid', isEqualTo: user.uid)
            .limit(1)
            .get();
            
        if (userQuery.docs.isNotEmpty) {
          setState(() {
            _staffNo = userQuery.docs.first.id; // Use Document ID (Staff ID)
          });
        }
      } catch (e) {
        debugPrint('Error fetching staff number: $e');
      }
    }
  }
  
  // NEW: Fetch the first admin's contact number (prioritizing officeNo)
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
        // Prioritize 'officeNo' then 'phoneNumber'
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
      
      if (mounted) {
        setState(() {
          _adminContactNumber = null;
          _isAdminLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching admin details for driver page: $e");
      if (mounted) {
        setState(() {
          _adminContactNumber = null;
          _isAdminLoading = false;
        });
      }
    }
  }


  void _onTabTapped(int index) {
    if (index == _currentIndex) return;

    switch (index) {
      case 0: 
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const DriDash()));
        break; // Home
      case 1: 
        break; // Current page (Approved Trip)
      case 2: 
        Navigator.pushReplacement(
            context, 
            MaterialPageRoute(builder: (context) => const DriHistoryPage())
        );
        break; // History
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
  
  // Helper to fetch requester's phone number using the stored requester's UID
  Future<List<Map<String, dynamic>>> _fetchTripsWithUserDetails(List<QueryDocumentSnapshot> activeDocs) async {
    // Collect the user UIDs (Firebase Auth UIDs) from the assigned_trip documents
    final userUids = activeDocs.map((doc) => (doc.data() as Map<String, dynamic>)['userId'] as String?)
        .where((id) => id != null && id.isNotEmpty).toSet().toList();
    
    Map<String, Map<String, dynamic>> userDetailsMap = {};

    if (userUids.isNotEmpty) {
      const int chunkSize = 10;
      for (var i = 0; i < userUids.length; i += chunkSize) {
        final end = (i + chunkSize > userUids.length) ? userUids.length : i + chunkSize;
        final subList = userUids.sublist(i, end);
        
        // Query the 'user' collection by the 'uid' field to get requester's details (phone number)
        final userSnap = await FirebaseFirestore.instance
            .collection('user')
            .where('uid', whereIn: subList)
            .get();
           
        for (var uDoc in userSnap.docs) {
          final uid = uDoc.data()['uid'] as String?;
          if (uid != null) {
            userDetailsMap[uid] = uDoc.data(); 
          }
        }
      }
    }

    final List<Map<String, dynamic>> allMappedTrips = activeDocs.map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      
      String requesterUid = data['userId'] ?? ''; // Requester's UID
      
      // FIX: Use status from Firestore if available, otherwise default to APPROVED.
      String status = (data['status'] ?? 'APPROVED').toString().toUpperCase();

      // Look up requester details using their UID.
      final userData = userDetailsMap[requesterUid];
      
      // Requester name is now in the trip document thanks to previous fix, use it.
      final requesterName = data['requesterName'] ?? userData?['name'] ?? 'N/A'; 
      final requesterPhone = userData?['phoneNumber'] ?? 'N/A'; // Fetches requester's phone
      
      // If the booking is ONGOING then the next actionable datetime for the
      // driver is the return trip. Use returnDateTime as the effective
      // pickupDate for list/card display and for today's filtering.
      final isOngoing = status == 'ONGOING';
      final effectivePickupRaw = isOngoing ? data['returnDateTime'] : data['pickupDateTime'];
      final effectivePickupDisplay = _formatDateForDisplay(effectivePickupRaw);

      return {
        'docId': doc.id,
        'bookingId': data['bookingId'] ?? 'N/A',
        'userId': requesterUid, // This is the requester's UID
        'requester': requesterName,
        'requesterPhone': requesterPhone,
        'model': data['vehicleModel'] ?? 'N/A',
        'plate': data['vehiclePlate'] ?? 'N/A',
        'pickupDate': effectivePickupDisplay,
        'returnDate': _formatDateForDisplay(data['returnDateTime']),
        'rawPickupDate': effectivePickupRaw,
        'destination': data['destination'] ?? 'N/A',
        'pickupLocation': data['pickupLocation'] ?? 'N/A',
        'status': status,
        'pax': data['pax'] ?? 0,
        'driverName': data['assignedDriver'] ?? 'Me', // The assignedDriver field holds the driver's NAME
        ...data
      };
    }).toList();
    
    return allMappedTrips;
  }

  @override
  Widget build(BuildContext context) {
    // Wait until the staff number is fetched
    if (_staffNo == null) {
      return const Scaffold(appBar: null, body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('My Approved Trips'),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        // FIX: The query now targets the driver's specific 'assigned_trip' subcollection
        stream: FirebaseFirestore.instance
            .collection('user')
            .doc(_staffNo!) // Use the driver's Staff ID (P01427)
            .collection('assigned_trip') // Target the local trip subcollection
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting || _isAdminLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          
          final activeDocs = docs.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final status = (data['status'] ?? 'APPROVED').toString().toUpperCase();
            // FILTER: Still filter out completed/rejected to show only active trips
            return status != 'COMPLETED' && status != 'COMPLETE' && status != 'REJECTED'; 
          }).toList();

          return FutureBuilder<List<Map<String, dynamic>>>(
            future: _fetchTripsWithUserDetails(activeDocs), 
            builder: (context, userDetailsSnapshot) {
              if (userDetailsSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator()); 
              }
              if (userDetailsSnapshot.hasError) {
                return Center(child: Text('Error loading user details: ${userDetailsSnapshot.error}'));
              }
              
              final List<Map<String, dynamic>> allMappedTrips = userDetailsSnapshot.data ?? [];

              // Helper function to get the date for sorting
              DateTime? pickupFor(Map<String, dynamic> t) {
                final raw = t['rawPickupDate'];
                if (raw == null) return null;
                if (raw is Timestamp) return raw.toDate().toLocal();
                if (raw is String) {
                  final parsed = DateTime.tryParse(raw);
                  if (parsed != null) return parsed.toLocal();
                }
                return null;
              }

              // --- FIX: Sort allMappedTrips in INCREASING order (oldest date/soonest action first) ---
              allMappedTrips.sort((a, b) {
                final da = pickupFor(a) ?? DateTime.fromMillisecondsSinceEpoch(0);
                final db = pickupFor(b) ?? DateTime.fromMillisecondsSinceEpoch(0);
                // Ascending order: compare a to b
                return da.compareTo(db); 
              });
              // -----------------------------------------------------------------------------------------

              final int totalUpcoming = allMappedTrips.length; 
              final now = DateTime.now();

              // Filter for today's trips
              final List<Map<String, dynamic>> todayTrips = allMappedTrips
                  .where((t) => _isToday(t['rawPickupDate']))
                  .toList();
                  
              // Note: todayTrips is already sorted ascending due to allMappedTrips sort

              final int todayCount = todayTrips.length;

              final List<Map<String, dynamic>> displayedTrips = 
                  _currentListFilter == TripFilter.today 
                      ? todayTrips 
                      : allMappedTrips;
              
              final String listTitle = _currentListFilter == TripFilter.today
                  ? 'Trips Scheduled for Today ($todayCount)'
                  : 'All Active Approved Trips ($totalUpcoming)';
                  
              final String emptyMessage = _currentListFilter == TripFilter.today
                  ? 'No trips scheduled for today.'
                  : 'No active trips approved.';


              return ListView(
                physics: const BouncingScrollPhysics(),
                children: [
                  // --- Stats Row (Interactive) ---
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            count: todayCount, 
                            label: 'Trips Today', 
                            color: kAssignedColor,
                            isSelected: _currentListFilter == TripFilter.today,
                            onTap: () => setState(() => _currentListFilter = TripFilter.today),
                          )
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _StatCard(
                            count: totalUpcoming, 
                            label: 'Total Approved', 
                            color: Colors.orange.shade700,
                            isSelected: _currentListFilter == TripFilter.allAssigned,
                            onTap: () => setState(() => _currentListFilter = TripFilter.allAssigned),
                          )
                        ),
                      ],
                    ),
                  ),

                  // --- List Header ---
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Text(
                      listTitle, 
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: kPrimaryColor
                      ),
                    ),
                  ),
                  
                  // --- Dynamic List of Cards ---
                  displayedTrips.isEmpty
                      ? Container(
                          padding: const EdgeInsets.all(32),
                          alignment: Alignment.center,
                          child: Column(
                            children: [
                              Icon(Icons.event_busy, size: 50, color: Colors.grey.shade300),
                              const SizedBox(height: 10),
                              Text(emptyMessage, style: const TextStyle(color: Colors.grey, fontSize: 16)),
                            ],
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          itemCount: displayedTrips.length,
                          itemBuilder: (context, index) {
                            return _TripAssignmentCard(
                              trip: displayedTrips[index],
                              adminPhoneNumber: _adminContactNumber, // PASS THE FETCHED NUMBER
                            );
                          },
                        ),
                  const SizedBox(height: 16),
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
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'), 
          BottomNavigationBarItem(icon: Icon(Icons.navigation_rounded), label: 'Approved Trip'), 
          BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'History'), 
        ],
      ),
    );
  }
}

// --- MODIFIED STAT CARD (Unchanged) ---
class _StatCard extends StatelessWidget {
  final int count;
  final String label;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;
  
  const _StatCard({
    required this.count, 
    required this.label, 
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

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
      ),
    );
  }
}

enum CallOption { requester, admin }

// --- TRIP CARD (MODIFIED) ---
class _TripAssignmentCard extends StatelessWidget {
  final Map<String, dynamic> trip;
  final String? adminPhoneNumber; // NEW FIELD
  
  const _TripAssignmentCard({
    required this.trip,
    this.adminPhoneNumber, 
  });

  void _onCallOptionSelected(BuildContext context, CallOption result, String requesterPhone) {
    if (result == CallOption.requester) {
      DriverActions.callRequester(context, requesterPhone); 
    } else if (result == CallOption.admin) {
      // Use the dynamically passed number
      DriverActions.callAdmin(context, adminPhoneNumber ?? 'N/A'); 
    }
  }

  @override
  Widget build(BuildContext context) {
    // Data Extraction
    final String bookingId = trip['bookingId'] ?? 'N/A';
    final String status = trip['status'] ?? 'APPROVED'; 
    final String plate = trip['plate'] ?? 'N/A';
    final String model = trip['model'] ?? 'N/A';
    final String dateStr = trip['pickupDate'] ?? 'N/A';
    final String requesterName = trip['requester'] ?? 'N/A';
    
    // Phone Logic
    String rawPhone = trip['requesterPhone'] ?? '';
    final bool hasRequesterNumber = rawPhone != 'N/A' && rawPhone.isNotEmpty;
    final String adminPhoneDisplay = adminPhoneNumber ?? 'N/A (Not Found)';

    // Use dynamic color based on status
    final Color statusColor = _statusColor(status);
    final Color statusBg = statusColor.withOpacity(0.1);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.grey.withOpacity(0.08),
                blurRadius: 10,
                offset: const Offset(0, 4))
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- TOP ROW: Booking ID + Status ---
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    "Booking Id: $bookingId",
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.black87
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: statusColor.withOpacity(0.3))
                  ),
                  child: Text(
                    status.toUpperCase(), 
                    style: TextStyle(
                      color: statusColor, 
                      fontWeight: FontWeight.bold, 
                      fontSize: 11
                    ),
                  ),
                )
              ],
            ),
            
            const SizedBox(height: 12),
            const Divider(height: 1, color: Colors.black12),
            const SizedBox(height: 12),

            // --- TYPE OF CAR (PLATE) ---
            Row(
              children: [
                const Icon(Icons.directions_car_filled, size: 20, color: Colors.grey),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "$model ($plate)",
                    style: const TextStyle(
                      fontWeight: FontWeight.w600, 
                      fontSize: 15, 
                      color: Colors.black87
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // --- DATE OF PICKUP ---
            Row(
              children: [
                const Icon(Icons.calendar_month_rounded, size: 20, color: Colors.grey),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    dateStr,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600, 
                      fontSize: 15, 
                      color: Colors.black87
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 8),

            // --- REQUESTER NAME (New Row) ---
            Row(
              children: [
                const Icon(Icons.person, size: 20, color: Colors.grey),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Requester: $requesterName",
                    style: const TextStyle(
                      fontWeight: FontWeight.w600, 
                      fontSize: 15, 
                      color: Colors.black87
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),
            
            // --- ACTION BUTTONS (Detail + Call) ---
            Row(
              crossAxisAlignment: CrossAxisAlignment.center, 
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => DriBookingDetailPage(
                            bookingDetails: enrichBookingData(trip), 
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                    child: const Text(
                      'View Details',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                
                // Call Popup Button
                SizedBox(
                  width: 48, 
                  height: 48,
                  child: PopupMenuButton<CallOption>(
                    onSelected: (result) => _onCallOptionSelected(context, result, rawPhone), 
                    itemBuilder: (BuildContext context) => <PopupMenuEntry<CallOption>>[
                      PopupMenuItem<CallOption>(
                        value: CallOption.requester,
                        child: ListTile(
                          leading: const Icon(Icons.phone, color: kPhoneCallColor),
                          title: const Text('Call Requester'),
                          subtitle: Text(hasRequesterNumber ? rawPhone : 'N/A (Number not set)'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                        ),
                      ),
                      PopupMenuItem<CallOption>(
                        value: CallOption.admin,
                        // Admin call option enabled/disabled based on availability
                        enabled: adminPhoneNumber != null && adminPhoneNumber!.isNotEmpty,
                        child: ListTile(
                          leading: Icon(Icons.support_agent, color: adminPhoneNumber != null && adminPhoneNumber!.isNotEmpty ? kRejectColor : Colors.grey),
                          title: const Text('Call Admin'),
                          subtitle: Text(adminPhoneDisplay),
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
                        color: kPhoneCallColor.withOpacity(0.1),
                        shape: BoxShape.rectangle,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: kPhoneCallColor),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.phone,
                          color: kPhoneCallColor,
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

Map<String, dynamic> enrichBookingData(Map<String, dynamic> trip) {
    return trip;
}