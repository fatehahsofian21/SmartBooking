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
    
    // NOTE: We don't change _currentIndex here because we use pushReplacement
    // and the new screen will set its own index.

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
  
  // New method for the key pickup note and approval
  Future<void> _approveBookingWithNote({
    required String userId,
    required String docId,
    required Map<String, dynamic> bookingData,
  }) async {
    final TextEditingController noteController = TextEditingController();
    
    // 1. Get the user's email for notification
    // ASSUMPTION: 'userEmail' is stored in the booking document. 
    final String userEmail = bookingData['userEmail'] ?? 'User email not found'; 
    
    // Show the dialog
    return showDialog<void>(
      context: context,
      barrierDismissible: false, 
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Approve Booking (User Pickup)'),
          content: SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                const Text(
                  'Enter the key pickup location and time. This note will be sent to the user via email.',
                  style: TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: noteController,
                  decoration: const InputDecoration(
                    labelText: 'Key Pickup Note',
                    hintText: 'e.g., Pickup key at Security Counter, Level 1 at 9:00 AM',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
            ),
            TextButton(
              onPressed: () async {
                if (userId == 'MISSING_USER_ID') {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Error: User ID is missing in booking data.')),
                  );
                  Navigator.of(dialogContext).pop();
                  return;
                }

                if (noteController.text.trim().isEmpty) {
                   ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Pickup note is required for this type of approval.')),
                  );
                  return;
                }

                // 1. Update Firestore
                await FirebaseFirestore.instance
                    // Path: users/{userId}/bookings/{docId}
                    .collection('users')
                    .doc(userId)
                    .collection('bookings')
                    .doc(docId)
                    .update({
                      'status': 'Approved',
                      'keyPickupNote': noteController.text.trim(), // The new field
                      'driverRequired': false, // Explicitly set no driver
                      'approvalTimestamp': FieldValue.serverTimestamp(),
                    }).then((_) {
                      // 2. Trigger Email (Simulated/Placeholder)
                      _sendApprovalEmail(
                        toEmail: userEmail,
                        bookingDetails: {...bookingData, 'keyPickupNote': noteController.text.trim()},
                      );

                      // Close the dialog and show success
                      Navigator.of(dialogContext).pop(); 
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Booking approved and key pickup note sent!')),
                      );
                    }).catchError((error) {
                      // Handle errors
                      Navigator.of(dialogContext).pop(); 
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed to approve booking: $error')),
                      );
                    });
              },
              child: const Text('Approve', style: TextStyle(color: kApprovedColor, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  // PLACEHOLDER: Function to trigger email sending
  // CRITICAL: This is a placeholder. The actual email must be sent via a 
  // secure server-side component (Firebase Cloud Functions). See Part 2.
  void _sendApprovalEmail({
    required String toEmail,
    required Map<String, dynamic> bookingDetails,
  }) {
    // In a real application, the Firestore update in _approveBookingWithNote
    // would trigger a background Cloud Function that handles this securely.
    debugPrint('--- [EMAIL SIMULATION] Preparing to send email to $toEmail ---');
    debugPrint('Key Pickup Note: ${bookingDetails['keyPickupNote']}');
    debugPrint('Booking ID: ${bookingDetails['docId']}');
  }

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
                          // The path is 'users/{userId}/bookings/{docId}'
                          final String? userId = doc.reference.parent.parent?.id;

                          // Pass the approval callback
                          return _BookingApprovalCard(
                            booking: data,
                            onApproveWithoutDriver: (bookingData) {
                               // Pass all required details to the approval function
                              _approveBookingWithNote(
                                userId: userId ?? 'MISSING_USER_ID', 
                                docId: data['docId'],
                                bookingData: bookingData,
                              );
                            },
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
  // NEW: Callback function to trigger the dialog/logic in the State widget
  final void Function(Map<String, dynamic> bookingData) onApproveWithoutDriver; // MODIFIED FUNCTION SIGNATURE

  const _BookingApprovalCard({
    required this.booking, 
    required this.onApproveWithoutDriver // NEW REQUIRED FIELD
  });

  @override
  Widget build(BuildContext context) {
    // Extracting Data
    final String docId = booking['docId'] ?? 'Unknown ID';
    final String plate = booking['vehiclePlate'] ?? 'No Plate';
    final String model = booking['vehicleModel'] ?? 'Unknown Model';
    
    DateTime? startDate;
    try {
      if (booking['pickupDateTime'] != null) {
        // Assuming pickupDateTime is a String or Timestamp for parsing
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
            // --- TOP ROW: Booking ID ---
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
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.orange.shade200)
                  ),
                  child: Builder(builder: (_) {
                    final String status = (booking['status'] ?? 'Pending').toString();
                    final String s = status[0].toUpperCase() + status.substring(1);
                    Color badgeColor = Colors.grey;
                    Color textColor = Colors.white;
                    if (status.toUpperCase() == 'PENDING') {
                      badgeColor = Colors.orange.shade50;
                      textColor = Colors.orange.shade800;
                    } else if (status.toUpperCase() == 'APPROVED' || status.toUpperCase() == 'APPROVE') {
                      badgeColor = kApprovedColor.withOpacity(0.12);
                      textColor = kApprovedColor;
                    } else if (status.toUpperCase() == 'COMPLETED') {
                      badgeColor = kCompletedColor.withOpacity(0.12);
                      textColor = kCompletedColor;
                    } else {
                      badgeColor = Colors.grey.shade100;
                      textColor = Colors.grey.shade800;
                    }

                    return Container(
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
                    );
                  }),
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
            
            // --- ACTION BUTTONS (MODIFIED TO ROW) ---
            Row(
              children: [
                // 1. View Details (Existing)
                Expanded(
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
                
                const SizedBox(width: 10), // Separator

                // 2. Approve (No Driver) (New)
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      // Trigger the approval dialog with note
                      onApproveWithoutDriver(booking);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kApprovedColor, // Use the Approved Color
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Approve (No Driver)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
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