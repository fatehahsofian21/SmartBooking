import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart'; 
// Ensure these imports match your actual file structure
import 'package:smartbooking/AppBookingDetail.dart'; 
import 'package:smartbooking/AppDash.dart'; 
import 'package:smartbooking/approval.dart'; 

// --- Brand Guideline Colors (Standardized) ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);

// *** Standardized Status Colors ***
const Color kApproveColor = Color(0xFF28a745);    // Green
const Color kPendingColor = Color(0xFFF39F21);    // Orange
const Color kRejectColor = Color(0xFFdc3545);     // Red
const Color kCompleteColor = Color(0xFF17a2b8);   // Teal/Cyan
const Color kWarningColor = Color(0xFFFFC107);    // Amber/Warning for HOLIDAY/Warning status

// =========================================================================
// 1. UPDATED BOOKING MODEL
// =========================================================================
class Booking {
  // IDs
  final String bookingId;
  final String userId; 

  // Vehicle Info
  final String plate;
  final String model;
  
  // Date Info
  final DateTime? createdAt; 
  final dynamic rawPickupDate; 
  final dynamic rawReturnDate;
  
  // Locations & Details
  final String destination;
  final String pickupLocation;
  final String returnLocation;
  final int pax;
  final String purpose;
  
  // Status & Logic
  final String status;
  final bool requireDriver;
  final String? driverName;
  
  // Approval/Rejection Details
  final String? rejectionReason;
  final String? rejectedBy;
  final String? uploadedDocName;
  final String? approvedBy;
  final dynamic approvalDateTime; 

  Booking({
    required this.bookingId, 
    required this.userId,
    required this.plate,
    required this.model,
    this.createdAt,
    required this.rawPickupDate,
    required this.rawReturnDate,
    required this.destination,
    required this.pickupLocation,
    required this.returnLocation,
    required this.pax,
    required this.purpose,
    required this.status,
    this.requireDriver = false,
    this.driverName,
    this.rejectionReason,
    this.rejectedBy,
    this.uploadedDocName,
    this.approvedBy,
    this.approvalDateTime,
  });

  // --- Helper: Parse Dynamic Dates ---
  DateTime? _parseDate(dynamic input) {
    if (input == null) return null;
    if (input is Timestamp) return input.toDate();
    if (input is String) return DateTime.tryParse(input);
    return null;
  }

  // --- Display Helper: Date ---
  String get displayDate {
    final dt = _parseDate(rawPickupDate);
    if (dt != null) {
      return DateFormat('dd MMM yyyy').format(dt);
    }
    return 'N/A';
  }

  // --- SORTING LOGIC: Determine "Recent Activity" ---
  DateTime get lastActivityDate {
    // 1. If Approved or Rejected, use the Approval/Decision Time
    if (status == 'APPROVED' || status == 'REJECTED') {
      final decisionTime = _parseDate(approvalDateTime);
      if (decisionTime != null) return decisionTime;
    }
    
    // 2. If Completed, use the Return Date (recently finished)
    if (status == 'COMPLETED') {
      final returnTime = _parseDate(rawReturnDate);
      if (returnTime != null) return returnTime;
    }

    // 3. Default / Pending: Use the Creation Timestamp
    return createdAt ?? DateTime(1970);
  }

  // --- Factory: From Firestore Document ---
  factory Booking.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    
    String uid = data['userId'] ?? '';
    if (uid.isEmpty && doc.reference.parent.parent != null) {
      uid = doc.reference.parent.parent!.id;
    }

    return Booking(
      bookingId: data['bookingId'] ?? doc.id, 
      userId: uid,
      plate: data['vehiclePlate'] ?? data['plate'] ?? 'N/A',
      model: data['vehicleModel'] ?? data['model'] ?? 'N/A',
      createdAt: (data['timestamp'] is Timestamp) 
          ? (data['timestamp'] as Timestamp).toDate() 
          : DateTime.tryParse(data['timestamp'].toString()),
      rawPickupDate: data['pickupDateTime'] ?? data['timestamp'],
      rawReturnDate: data['returnDateTime'],
      destination: data['destination'] ?? 'N/A',
      pickupLocation: data['pickupLocation'] ?? 'N/A',
      returnLocation: data['returnLocation'] ?? 'N/A',
      pax: (data['pax'] is int) ? data['pax'] : int.tryParse(data['pax']?.toString() ?? '0') ?? 0,
      purpose: data['purpose'] ?? 'N/A',
      status: (data['status'] as String? ?? 'PENDING').toUpperCase(),
      requireDriver: data['requireDriver'] ?? false,
      driverName: data['assignedDriver'] ?? data['driverName'],
      rejectionReason: data['rejectionReason'],
      rejectedBy: data['rejectedBy'],
      uploadedDocName: data['uploadedDocName'] ?? data['uploadedDocument'],
      approvedBy: data['approvedBy'],
      approvalDateTime: data['approvalDateTime'],
    );
  }

  // --- To Map: For Passing to Detail Page ---
  Map<String, dynamic> toDetailMap() {
    return {
      'docId': bookingId, 
      'bookingId': bookingId,
      'userId': userId, 
      'vehiclePlate': plate,
      'vehicleModel': model,
      'pickupDateTime': rawPickupDate,
      'returnDateTime': rawReturnDate,
      'timestamp': createdAt,
      'destination': destination,
      'pickupLocation': pickupLocation,
      'returnLocation': returnLocation,
      'pax': pax,
      'purpose': purpose,
      'status': status,
      'requireDriver': requireDriver,
      'assignedDriver': driverName,
      'rejectionReason': rejectionReason,
      'rejectedBy': rejectedBy,
      'uploadedDocName': uploadedDocName,
      'approvedBy': approvedBy,
      'approvalDateTime': approvalDateTime,
    };
  }
}

// =========================================================================
// 2. HISTORY PAGE UI
// =========================================================================
class AppHistoryPage extends StatefulWidget {
  const AppHistoryPage({super.key});

  @override
  State<AppHistoryPage> createState() => _AppHistoryPageState();
}

class _AppHistoryPageState extends State<AppHistoryPage> with SingleTickerProviderStateMixin {
  final int _bottomNavIndex = 2;
  late TabController _tabController;

  final List<String> _filterCategories = ['All', 'PENDING', 'APPROVED', 'COMPLETED', 'REJECTED'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _filterCategories.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _onBottomNavTapped(int index) {
    if (index == _bottomNavIndex) return;
    if (index == 0) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const AppDash()));
    } else if (index == 1) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const ApprovalPage()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('Booking History', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () {
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const AppDash()));
          },
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white.withOpacity(0.7),
          indicatorColor: Colors.white,
          indicatorWeight: 3.0,
          tabs: _filterCategories.map((category) => Tab(text: category)).toList(),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collectionGroup('bookings').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          final List<Booking> allBookings = docs.map((doc) => Booking.fromSnapshot(doc)).toList();

          return TabBarView(
            controller: _tabController,
            children: _filterCategories.map((status) {
              
              // 1. Filter
              List<Booking> filteredList;
              if (status == 'All') {
                filteredList = allBookings;
              } else {
                filteredList = allBookings.where((b) => b.status == status).toList();
              }

              // 2. Sort (Recent Activity)
              filteredList.sort((a, b) {
                DateTime dateA = a.lastActivityDate;
                DateTime dateB = b.lastActivityDate;
                return dateB.compareTo(dateA);
              });

              return _BookingList(bookings: filteredList);
            }).toList(),
          );
        },
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _bottomNavIndex,
        onTap: _onBottomNavTapped,
        backgroundColor: kPrimaryColor,
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.white70,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.list_alt_rounded), label: 'List Booking'),
          BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'History'),
        ],
      ),
    );
  }
}

// =========================================================================
// 3. WIDGETS
// =========================================================================

class _BookingList extends StatelessWidget {
  final List<Booking> bookings;
  const _BookingList({required this.bookings});

  @override
  Widget build(BuildContext context) {
    if (bookings.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.folder_open_rounded, size: 60, color: Colors.grey),
            SizedBox(height: 16),
            Text('No bookings found', style: TextStyle(fontSize: 16, color: Colors.grey)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      itemCount: bookings.length,
      itemBuilder: (context, index) {
        return _HistoryCard(booking: bookings[index]);
      },
    );
  }
}

// --- HISTORY CARD: EXACT LAYOUT AS APPROVAL.DART ---
class _HistoryCard extends StatelessWidget {
  final Booking booking;
  const _HistoryCard({required this.booking});

  // *** STANDARDIZED STATUS COLOR LOGIC ***
  // Helper for Status Foreground Colors (Text Color)
  Color _getStatusColor(String status) {
    switch (status) {
      case 'PENDING': return kPendingColor; // Orange
      case 'APPROVED': return kPrimaryColor; // Blue (Requested Standard)
      case 'COMPLETED': return kCompleteColor; // Teal/Cyan
      case 'REJECTED': return kRejectColor; // Red
      case 'ASSIGNED': return kApproveColor; // Green (Assigned/Driver flow)
      case 'HOLIDAY': return kWarningColor; // Amber
      default: return Colors.grey.shade700;
    }
  }

  // Helper for Status Background Colors
  Color _getStatusBgColor(String status) {
    // Use the foreground color and apply 10% opacity
    return _getStatusColor(status).withOpacity(0.1);
  }
  // *** END STANDARDIZED STATUS COLOR LOGIC ***

  @override
  Widget build(BuildContext context) {
    final statusColor = _getStatusColor(booking.status);
    final statusBg = _getStatusBgColor(booking.status);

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
                    "Booking Id: ${booking.bookingId}",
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
                    booking.status, // e.g. "PENDING", "APPROVED"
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
                    "${booking.model} (${booking.plate})",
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
                    booking.displayDate,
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
            
            // --- ACTION BUTTON ---
            SizedBox(
              width: double.infinity, 
              child: ElevatedButton(
                onPressed: () {
                   Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AppBookingDetailPage(
                        bookingDetails: booking.toDetailMap(), 
                        sourcePage: 'history',
                      ),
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
          ],
        ),
      ),
    );
  }
}