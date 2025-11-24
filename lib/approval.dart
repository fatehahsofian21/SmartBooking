// approval.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:intl/intl.dart';
import 'package:smartbooking/AppBookingDetail.dart';
import 'package:smartbooking/AppDash.dart';
import 'package:smartbooking/AppHistory.dart'; 

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kApproveColor = Color(0xFF28a745);
const Color kRejectColor = Color(0xFFdc3545);

class ApprovalPage extends StatefulWidget {
  const ApprovalPage({super.key});

  @override
  State<ApprovalPage> createState() => _ApprovalPageState();
}

class _ApprovalPageState extends State<ApprovalPage> {
  int _currentIndex = 0;

  void _onTabTapped(int index) {
    if (index == _currentIndex) return;
    setState(() {
      _currentIndex = index;
    });

    switch (index) {
      case 1:
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (context) => const AppDash()));
        break;
      case 2:
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (context) => const AppHistoryPage()));
        break;
    }
  }

  // Helper to check if a date is Today
  bool _isSameDay(DateTime? date1, DateTime date2) {
    if (date1 == null) return false;
    return date1.year == date2.year &&
        date1.month == date2.month &&
        date1.day == date2.day;
  }

  @override
  Widget build(BuildContext context) {
    // 1. QUERY: Use collectionGroup to find bookings inside User sub-collections.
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
            return Center(child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Text('Error loading data:\n${snapshot.error}', textAlign: TextAlign.center),
            ));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // --- Data Processing ---
          final List<QueryDocumentSnapshot> docs = snapshot.data?.docs ?? [];

          // Sort them in Memory (Newest First)
          docs.sort((a, b) {
            final dataA = a.data() as Map<String, dynamic>;
            final dataB = b.data() as Map<String, dynamic>;
            
            Timestamp? timeA = dataA['timestamp'] as Timestamp?;
            Timestamp? timeB = dataB['timestamp'] as Timestamp?;

            if (timeA == null) return 1; 
            if (timeB == null) return -1;
            return timeB.compareTo(timeA); // Descending order
          });

          // Calculate "Pending Today" count
          final now = DateTime.now();
          int pendingTodayCount = 0;

          for (var doc in docs) {
            final data = doc.data() as Map<String, dynamic>;
            if (data['timestamp'] != null && data['timestamp'] is Timestamp) {
              DateTime createdDate = (data['timestamp'] as Timestamp).toDate();
              if (_isSameDay(createdDate, now)) {
                pendingTodayCount++;
              }
            }
          }

          return Column(
            children: [
              // --- Statistics Row ---
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        count: pendingTodayCount,
                        label: 'Pending Today',
                        color: Colors.orange.shade700,
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: _ApprovedWeeklyCard(),
                    ),
                  ],
                ),
              ),

              // --- Booking List ---
              Expanded(
                child: docs.isEmpty
                    ? const Center(
                        child: Text(
                          "No pending bookings found.",
                          style: TextStyle(color: Colors.grey, fontSize: 16),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final doc = docs[index];
                          final data = doc.data() as Map<String, dynamic>;
                          data['docId'] = doc.id; // Store ID for actions
                          return _BookingApprovalCard(booking: data);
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
          BottomNavigationBarItem(
              icon: Icon(Icons.list_alt_rounded), label: 'List Booking'),
          BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded), label: 'Home'),
          BottomNavigationBarItem(
              icon: Icon(Icons.history_rounded), label: 'History'),
        ],
      ),
    );
  }
}

// --- WIDGET: Weekly Approved Card ---
class _ApprovedWeeklyCard extends StatelessWidget {
  const _ApprovedWeeklyCard();

  @override
  Widget build(BuildContext context) {
    // Only filter by Status here to keep the query simple
    final Query approvedQuery = FirebaseFirestore.instance
        .collectionGroup('bookings')
        .where('status', isEqualTo: 'Approved');

    return StreamBuilder<QuerySnapshot>(
      stream: approvedQuery.snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const _StatCard(count: 0, label: 'Approved This Week', color: kApproveColor);
        }

        final docs = snapshot.data!.docs;
        final now = DateTime.now();
        // Define "This Week" (Last 7 days)
        final sevenDaysAgo = now.subtract(const Duration(days: 7));

        int weeklyCount = 0;
        for (var doc in docs) {
           final data = doc.data() as Map<String, dynamic>;
           if (data['timestamp'] != null && data['timestamp'] is Timestamp) {
             DateTime createdDate = (data['timestamp'] as Timestamp).toDate();
             // Check if date is within the last 7 days
             if (createdDate.isAfter(sevenDaysAgo) && createdDate.isBefore(now.add(const Duration(days: 1)))) {
               weeklyCount++;
             }
           }
        }

        return _StatCard(
          count: weeklyCount, 
          label: 'Approved This Week', 
          color: kApproveColor
        );
      },
    );
  }
}

// --- WIDGET: Stat Card UI ---
class _StatCard extends StatelessWidget {
  final int count;
  final String label;
  final Color color;
  const _StatCard(
      {required this.count, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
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
        children: [
          Text(count.toString(),
              style: TextStyle(
                  color: color, fontSize: 28, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                  color: Colors.grey[700],
                  fontSize: 14,
                  fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

// --- WIDGET: Approval Card Details ---
class _BookingApprovalCard extends StatelessWidget {
  final Map<String, dynamic> booking;
  const _BookingApprovalCard({required this.booking});

  @override
  Widget build(BuildContext context) {
    // 1. Extract Vehicle Info
    final String plate = booking['vehiclePlate'] ?? 'No Plate';
    final String model = booking['vehicleModel'] ?? 'Unknown Model';
    final String requesterId = booking['userId'] ?? 'Unknown User';

    // 2. Parse Dates for "Start - End"
    DateTime? startDate;
    DateTime? endDate;

    try {
      if (booking['pickupDateTime'] != null) {
        startDate = DateTime.parse(booking['pickupDateTime']);
      } else if (booking['timestamp'] != null) {
        // Fallback to request time if pickup time missing
        startDate = (booking['timestamp'] as Timestamp).toDate();
      }

      if (booking['returnDateTime'] != null) {
        endDate = DateTime.parse(booking['returnDateTime']);
      }
    } catch (e) {
      // Handle parsing errors silently
    }

    // 3. Format Strings
    final dateFormat = DateFormat('dd MMM yyyy');
    final timeFormat = DateFormat('hh:mm a');

    String dateRange = "N/A";
    String timeRange = "N/A";

    if (startDate != null && endDate != null) {
      dateRange = "${dateFormat.format(startDate)} - ${dateFormat.format(endDate)}";
      timeRange = "${timeFormat.format(startDate)} - ${timeFormat.format(endDate)}";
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
            // --- TOP: Vehicle Info ---
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(model,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 18)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          plate,
                          style: TextStyle(
                            color: Colors.grey.shade800,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Status Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.orange.shade200)
                  ),
                  child: Text(
                    "Pending",
                    style: TextStyle(color: Colors.orange.shade800, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                )
              ],
            ),
            
            const SizedBox(height: 12),
            const Divider(height: 1, color: Colors.black12),
            const SizedBox(height: 12),

            // --- MIDDLE: Requester ---
            Row(
              children: [
                const Icon(Icons.person, size: 16, color: Colors.grey),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    requesterId, // Replace with Name if you fetch it
                    style: const TextStyle(fontWeight: FontWeight.w500, color: Colors.black87),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // --- BOTTOM: Date & Time Ranges ---
            // Date Row
            Row(
              children: [
                const Icon(Icons.calendar_today, size: 16, color: kPrimaryColor),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(color: Colors.black87, fontSize: 14),
                      children: [
                        const TextSpan(text: "Date: ", style: TextStyle(fontWeight: FontWeight.bold)),
                        TextSpan(text: dateRange),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Time Row
            Row(
              children: [
                const Icon(Icons.access_time, size: 16, color: kPrimaryColor),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(color: Colors.black87, fontSize: 14),
                      children: [
                        const TextSpan(text: "Time: ", style: TextStyle(fontWeight: FontWeight.bold)),
                        TextSpan(text: timeRange),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),
            
            // --- BUTTON: "View Detail" (Blue, Full Width) ---
            SizedBox(
              width: double.infinity, 
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          AppBookingDetailPage(bookingDetails: booking),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor, // Changed to BLUE
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                  elevation: 2,
                ),
                child: const Text(
                  'View Detail',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}