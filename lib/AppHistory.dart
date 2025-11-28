import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart'; 
import 'AppBookingDetail.dart'; // Ensure this import points to your detail page file
import 'AppDash.dart'; // Ensure this points to your dashboard
import 'approval.dart'; // Ensure this points to your approval page

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kApproved = Color(0xFF007DC5);
const Color kPending = Color(0xFFF39F21);
const Color kWarning = Color(0xFFA82525); // For Rejected
const Color kComplete = Color(0xFF17a2b8); // For Completed

// =========================================================================
// 1. UPDATED BOOKING MODEL
// =========================================================================
class Booking {
  // IDs
  final String bookingId;
  final String userId; // Crucial for Detail Page updates

  // Vehicle Info
  final String plate;
  final String model;
  
  // Date Info (Keep raw for passing to detail, formatted for displaying in list)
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

  // --- Display Helper: Date ---
  String get displayDate {
    if (rawPickupDate == null) return 'N/A';
    DateTime? dt;
    if (rawPickupDate is Timestamp) dt = rawPickupDate.toDate();
    if (rawPickupDate is String) dt = DateTime.tryParse(rawPickupDate);
    
    if (dt != null) {
      return DateFormat('dd MMM yyyy').format(dt);
    }
    return rawPickupDate.toString();
  }

  // --- Factory: From Firestore Document ---
  factory Booking.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    
    // 1. Get User ID: Try data first, fallback to parent path (Best for collectionGroup)
    String uid = data['userId'] ?? '';
    if (uid.isEmpty && doc.reference.parent.parent != null) {
      uid = doc.reference.parent.parent!.id;
    }

    return Booking(
      bookingId: data['bookingId'] ?? doc.id, 
      userId: uid,
      
      plate: data['vehiclePlate'] ?? data['plate'] ?? 'N/A',
      model: data['vehicleModel'] ?? data['model'] ?? 'N/A',
      
      // Keep raw values to pass to Detail Page (it handles parsing internally)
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
  // This constructs the exact Map structure AppBookingDetailPage expects
  Map<String, dynamic> toDetailMap() {
    return {
      'docId': bookingId, 
      'bookingId': bookingId,
      'userId': userId, // IMPORTANT: Needed for update paths
      
      'vehiclePlate': plate,
      'vehicleModel': model,
      
      'pickupDateTime': rawPickupDate,
      'returnDateTime': rawReturnDate,
      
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
  int _bottomNavIndex = 2;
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
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const ApprovalPage()));
    } else if (index == 1) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const AppDash()));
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
      // --- Fetch Data from Firestore ---
      body: StreamBuilder<QuerySnapshot>(
        // Use collectionGroup to get bookings from ALL users
        stream: FirebaseFirestore.instance.collectionGroup('bookings')
        //.orderBy('pickupDateTime', descending: true)
        .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          
          // Convert Docs to Booking Objects
          final List<Booking> allBookings = docs.map((doc) => Booking.fromSnapshot(doc)).toList();

          return TabBarView(
            controller: _tabController,
            children: _filterCategories.map((status) {
              
              // Filter Logic
              List<Booking> filteredList;
              if (status == 'All') {
                filteredList = allBookings;
              } else {
                filteredList = allBookings.where((b) => b.status == status).toList();
              }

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
          BottomNavigationBarItem(icon: Icon(Icons.list_alt_rounded), label: 'List Booking'),
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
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
      padding: const EdgeInsets.all(16.0),
      itemCount: bookings.length,
      itemBuilder: (context, index) {
        return _HistoryCard(booking: bookings[index]);
      },
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final Booking booking;
  const _HistoryCard({required this.booking});

  Color _getStatusColor(String status) {
    switch (status) {
      case 'PENDING': return kPending;
      case 'APPROVED': return kApproved;
      case 'COMPLETED': return kComplete;
      case 'REJECTED': return kWarning;
      case 'ASSIGNED': return kApproved; // Treat assigned as approved green
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 3))
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            // --- ACTION: Navigate to Detail Page ---
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => AppBookingDetailPage(
                  bookingDetails: booking.toDetailMap(), // Pass the mapped data
                  sourcePage: 'history',
                ),
              ),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header: Vehicle Name & Status Badge
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            '${booking.model} (${booking.plate})', 
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF2E3A59)), 
                            overflow: TextOverflow.ellipsis
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _getStatusColor(booking.status).withOpacity(0.1), 
                            borderRadius: BorderRadius.circular(8)
                          ),
                          child: Text(
                            booking.status, 
                            style: TextStyle(color: _getStatusColor(booking.status), fontWeight: FontWeight.bold, fontSize: 11)
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 20, thickness: 1),
                    
                    // Info Row 1: Date
                    _InfoRow(icon: Icons.calendar_today_rounded, text: booking.displayDate),
                    const SizedBox(height: 8),
                    
                    // Info Row 2: Destination
                    _InfoRow(icon: Icons.location_on_outlined, text: booking.destination),
                  ],
                ),
              ),
              // Footer: "See More"
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.05),
                  borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(14), bottomRight: Radius.circular(14)),
                ),
                child: const Center(
                  child: Text(
                    'See More Details', 
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: kPrimaryColor)
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Colors.black87, fontSize: 14, fontWeight: FontWeight.w400),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
      ],
    );
  }
}