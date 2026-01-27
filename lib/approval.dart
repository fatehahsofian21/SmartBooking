import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:intl/intl.dart';
// Ensure these imports match your actual file structure
import 'package:smartbooking/AppBookingDetail.dart';
import 'package:smartbooking/AppDash.dart';
import 'package:smartbooking/AppHistory.dart'; 
import 'package:smartbooking/comfeed.dart'; // <--- ADDED IMPORT

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kApprovedColor = Color(0xFF28a745);
const Color kRejectColor = Color(0xFFdc3545);
const Color kCompletedColor = Color(0xFF28a745);
const Color kPending = Color(0xFFF39F21); // Added missing color from reference
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94); // Added missing color from reference

class ApprovalPage extends StatefulWidget {
  const ApprovalPage({super.key});

  @override
  State<ApprovalPage> createState() => _ApprovalPageState();
}

class _ApprovalPageState extends State<ApprovalPage> {
  // Current index set to 1 for 'List Booking'
  final int _currentIndex = 1;

  // Navigation Logic
  void _onTabTapped(int index) {
    if (index == _currentIndex) return;
    
    switch (index) {
      case 0: // NEW INDEX: Home
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (context) => const AppDash()));
        break;
      case 1:
        // Current Page: List Booking (No action needed)
        break;
      case 2: // INDEX: History
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (context) => const AppHistoryPage()));
        break;
      case 3: // INDEX: Feedback/Complaint <--- ADDED CASE
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (context) => const ComfeedPage()));
        break;
    }
  }
  
  // REMOVED: _approveBookingSelfPickup, _handleApprovalAction, _sendApprovalEmail
  // as the approve button is removed from the list item.

  @override
  Widget build(BuildContext context) {
    // 1. QUERY: Get ALL 'Pending' bookings across ALL users using collectionGroup
    final Query pendingQuery = FirebaseFirestore.instance
        .collectionGroup('bookings')
        .where('status', isEqualTo: 'Pending');

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('Pending Approvals'),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pushReplacement(
              context, MaterialPageRoute(builder: (context) => const AppDash())),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: pendingQuery.snapshots(),
        builder: (context, snapshot) {
          // --- Error Handling ---
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // --- Data Processing ---
          final List<QueryDocumentSnapshot> docs = snapshot.data?.docs ?? [];

          // 1. Sort List by Newest First
          docs.sort((a, b) {
            final dataA = a.data() as Map<String, dynamic>;
            final dataB = b.data() as Map<String, dynamic>;
            
            Timestamp? timeA = dataA['timestamp'] as Timestamp?;
            Timestamp? timeB = dataB['timestamp'] as Timestamp?;

            if (timeA == null) return 1; 
            if (timeB == null) return -1;
            return timeB.compareTo(timeA); // Descending
          });

          // 2. Total Pending Count (All time)
          int totalPendingCount = docs.length;

          return Column(
            children: [
              // --- Statistics Row ---
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    // Card 1: Pending Booking (All Time)
                    Expanded(
                      child: _StatCard(
                        count: totalPendingCount,
                        label: 'Pending Booking', 
                        color: Colors.orange.shade700,
                      ),
                    ),
                    const SizedBox(width: 16),
                    // Card 2: Approved This Week (Mon-Sun)
                    const Expanded(
                      child: _ApprovedWeeklyCard(),
                    ),
                  ],
                ),
              ),

              // --- Booking List ---
              Expanded(
                child: docs.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.check_circle_outline, size: 60, color: Colors.grey[300]),
                            const SizedBox(height: 10),
                            const Text(
                              "No pending approvals.",
                              style: TextStyle(color: Colors.grey, fontSize: 16),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final doc = docs[index];
                          final data = doc.data() as Map<String, dynamic>;
                          data['docId'] = doc.id; 
                          
                          // CRITICAL: Extract userId from the collection group path
                          final String? userId = doc.reference.parent.parent?.id;

                          // Pass the approval callback
                          return _BookingApprovalCard(
                            booking: data,
                            // REMOVED: onApprove callback
                          );
                        },
                      ),
              ),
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
          // Home is now index 0
          BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded), label: 'Home'), 
          // List Booking is now index 1 (Current)
          BottomNavigationBarItem(
              icon: Icon(Icons.list_alt_rounded), label: 'List Booking'),
          BottomNavigationBarItem(
              icon: Icon(Icons.history_rounded), label: 'History'),
          // ADDED ITEM: Feedback/Complaint
          BottomNavigationBarItem(
              icon: Icon(Icons.feedback_rounded), label: 'Feedback'),
        ],
      ),
    );
  }
}

// --- WIDGET: Weekly Approved Card (Unchanged) ---
class _ApprovedWeeklyCard extends StatelessWidget {
  const _ApprovedWeeklyCard();
  // ... (implementation) ...
  @override
  Widget build(BuildContext context) {
    // FIX: Added "APPROVED" to the list to match your Firestore data
    final Query approvedQuery = FirebaseFirestore.instance
        .collectionGroup('bookings')
        .where('status', whereIn: ['Approved', 'approved', 'APPROVED']);

    return StreamBuilder<QuerySnapshot>(
      stream: approvedQuery.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
           return const _StatCard(count: 0, label: 'Approved This Week', color: kApprovedColor);
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const _StatCard(count: 0, label: 'Approved This Week', color: kApprovedColor);
        }

        final docs = snapshot.data!.docs;
        final now = DateTime.now();

        // LOGIC: Calculate "This Week" (Monday 00:00 to Next Monday 00:00)
        final todayStart = DateTime(now.year, now.month, now.day);
        
        // Find Monday of the current week
        // now.weekday: 1=Mon ... 7=Sun
        final startOfWeek = todayStart.subtract(Duration(days: now.weekday - 1)); 
        
        // Find start of NEXT week
        final endOfWeek = startOfWeek.add(const Duration(days: 7));

        int weeklyCount = 0;

        for (var doc in docs) {
           final data = doc.data() as Map<String, dynamic>;
           
           DateTime? createdDate;
           
           // Check 'timestamp' (which exists in your screenshot)
           if (data['timestamp'] != null && data['timestamp'] is Timestamp) {
             createdDate = (data['timestamp'] as Timestamp).toDate();
           } 
           // Fallback to 'pickupDateTime' if timestamp is missing
           else if (data['pickupDateTime'] != null) {
             createdDate = DateTime.tryParse(data['pickupDateTime'].toString());
           }

           // Only count if valid date found
           if (createdDate != null) {
             // Check: Date is >= Monday 00:00 AND < Next Monday 00:00
             if (createdDate.isAtSameMomentAs(startOfWeek) || 
                (createdDate.isAfter(startOfWeek) && createdDate.isBefore(endOfWeek))) {
               weeklyCount++;
             }
           }
        }

        return _StatCard(
          count: weeklyCount, 
          label: 'Approved This Week', 
          color: kApprovedColor
        );
      },
    );
  }
}


// --- WIDGET: Stat Card UI (Unchanged) ---
class _StatCard extends StatelessWidget {
  final int count;
  final String label;
  final Color color;
  const _StatCard(
      {required this.count, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(count.toString(),
              style: TextStyle(
                  color: color, fontSize: 32, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                  color: Colors.grey[700],
                  fontSize: 13,
                  fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

// --- WIDGET: Approval Card Details (MODIFIED) ---
class _BookingApprovalCard extends StatelessWidget {
  final Map<String, dynamic> booking;
  // REMOVED: final void Function(Map<String, dynamic> bookingData) onApprove; 

  const _BookingApprovalCard({
    required this.booking, 
    // REMOVED: required this.onApprove 
  });

  // Helper function to determine the color of the status badge
  Color _statusColor(String? status) {
    switch (status?.toUpperCase()) {
      case 'PENDING': return kPending;
      case 'APPROVED': return kApprovedColor;
      case 'COMPLETED': return kCompletedColor; 
      case 'REJECTED': return kRejectColor;
      default: return Colors.grey;
    }
  }


  @override
  Widget build(BuildContext context) {
    // Extracting Data
    final String docId = booking['docId'] ?? 'Unknown ID';
    final String plate = booking['vehiclePlate'] ?? 'No Plate';
    final String model = booking['vehicleModel'] ?? 'Unknown Model';
    
    // Status Logic
    final String status = (booking['status'] ?? 'Pending').toString();
    final String s = status[0].toUpperCase() + status.substring(1).toLowerCase();
    final Color textColor = _statusColor(status);
    final Color badgeColor = textColor.withOpacity(0.1);

    DateTime? startDate;
    try {
      if (booking['pickupDateTime'] != null) {
        if (booking['pickupDateTime'] is String) {
          startDate = DateTime.tryParse(booking['pickupDateTime']);
        } else if (booking['pickupDateTime'] is Timestamp) {
          startDate = (booking['pickupDateTime'] as Timestamp).toDate();
        }
      } else if (booking['timestamp'] != null && booking['timestamp'] is Timestamp) {
        startDate = (booking['timestamp'] as Timestamp).toDate();
      }
    } catch (e) {
       // Parsing error ignored
    }

    final dateFormat = DateFormat('dd MMM yyyy');
    
    String pickupDateText = "N/A";
    if (startDate != null) {
      pickupDateText = dateFormat.format(startDate);
    }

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
            // --- TOP ROW: Booking ID and Status Badge (Restored) ---
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    "Booking Id: $docId",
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
                // Status Badge (Restored to original placement/logic)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: badgeColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: badgeColor.withOpacity(0.6)),
                  ),
                  child: Text(
                    s,
                    style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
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
                    pickupDateText,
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
            
            // --- ACTION BUTTONS (MODIFIED: Only View Details, Full Width) ---
            Row(
              children: [
                // 1. View Details (Now Full Width)
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              AppBookingDetailPage(bookingDetails: {...booking, 'docId': docId}),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                    child: const Text(
                      'View Details',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                
                // REMOVED: SizedBox(width: 10) and the Approve button
              ],
            ),
          ],
        ),
      ),
    );
  }
}