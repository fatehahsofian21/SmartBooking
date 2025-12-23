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
const Color kApprovedColor = Color(0xFF28a745);    // Green
const Color kPendingColor = Color(0xFFF39F21);    // Orange
const Color kRejectColor = Color(0xFFdc3545);     // Red
const Color kCompleteColor = Color(0xFF28a745);   // Standardized green for Completed
const Color kWarningColor = Color(0xFFFFC107);    // Amber/Warning for HOLIDAY/Warning status
const Color kOngoingColor = kPrimaryColor;        // Primary blue for Ongoing status

// =========================================================================
// 1. UPDATED BOOKING MODEL (FIXED FOR DOCUMENT RETRIEVAL ROBUSTNESS)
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

  final String? estimatedKm; 
  final String? uploadedDocumentBase64; 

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
    this.estimatedKm,
    this.uploadedDocumentBase64,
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
    // 1. If Approved, Rejected, or ONGOING, use the Approval/Decision Time (if available)
    if (status == 'APPROVED' || status == 'REJECTED' || status == 'ONGOING') {
      final decisionTime = _parseDate(approvalDateTime);
      if (decisionTime != null) return decisionTime;
    }
    
    // 2. If Completed, use the Return Date (recently finished)
    if (status == 'COMPLETED' || status == 'COMPLETE') { // Check for COMPLETE here too
      final returnTime = _parseDate(rawReturnDate);
      if (returnTime != null) return returnTime;
    }

    // 3. Default / Pending: Use the Creation Timestamp
    return createdAt ?? DateTime(1970);
  }

  // --- Factory: From Firestore Document (FIXED DOCUMENT RETRIEVAL) ---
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
          : DateTime.tryParse(data['timestamp']?.toString() ?? ''),
      rawPickupDate: data['pickupDateTime'] ?? data['timestamp'],
      rawReturnDate: data['returnDateTime'],
      destination: data['destination'] ?? 'N/A',
      pickupLocation: data['pickupLocation'] ?? 'N/A',
      returnLocation: data['returnLocation'] ?? 'N/A',
      pax: (data['pax'] is int) ? data['pax'] : int.tryParse(data['pax']?.toString() ?? '0') ?? 0,
      purpose: data['purpose'] ?? 'N/A',
      status: (data['status'] as String? ?? 'PENDING').trim().toUpperCase(), // Ensure status is clean and uppercase on creation
      requireDriver: data['requireDriver'] ?? false,
      driverName: data['assignedDriver'] ?? data['driverName'],
      rejectionReason: data['rejectionReason'],
      rejectedBy: data['rejectedBy'],
      // Standard: uploadedDocName, Fallback: uploadedDocument
      uploadedDocName: data['uploadedDocName'] ?? data['uploadedDocumentName'] ?? data['uploadedDocument'],
      approvedBy: data['approvedBy'],
      approvalDateTime: data['approvalDateTime'],
      estimatedKm: data['estimatedKm'] as String?,
      
      // *** FIX APPLIED HERE ***
      uploadedDocumentBase64: data['uploadedDocumentBase64'] as String? 
                            ?? data['documentBase64'] as String? // Common alternative key
                            ?? data['uploadedDocument'] as String?, // Fallback to old document name key
      // *** END FIX ***
    );
  }

  // --- To Map: For Passing to Detail Page (Now ensures all data is included) ---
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
      'estimatedKm': estimatedKm,
      // Key must be 'uploadedDocumentBase64' for the detail page to read it
      'uploadedDocumentBase64': uploadedDocumentBase64, 
    };
  }
}

// =========================================================================
// 2. HISTORY PAGE UI (COMPLETED FILTER FIX APPLIED)
// =========================================================================
class AppHistoryPage extends StatefulWidget {
  const AppHistoryPage({super.key});

  @override
  State<AppHistoryPage> createState() => _AppHistoryPageState();
}

class _AppHistoryPageState extends State<AppHistoryPage> with SingleTickerProviderStateMixin {
  final int _bottomNavIndex = 2;
  late TabController _tabController;

  // FIX: Added 'ONGOING' and kept 'COMPLETED'
  final List<String> _filterCategories = ['All', 'PENDING', 'APPROVED', 'ONGOING', 'COMPLETED', 'REJECTED'];

  // ** START: SEARCH FUNCTIONALITY VARIABLES **
  bool _isSearching = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  // ** END: SEARCH FUNCTIONALITY VARIABLES **

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _filterCategories.length, vsync: this);

    // Update search query state whenever the text changes
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim();
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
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
        // Toggle Title based on search state (Original design kept)
        title: _isSearching
            ? TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white),
                cursorColor: Colors.white,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Insert Booking ID...', // User request
                  hintStyle: TextStyle(color: Colors.white70, fontStyle: FontStyle.italic),
                  border: InputBorder.none,
                ),
                onSubmitted: (_) {
                  FocusScope.of(context).unfocus();
                },
              )
            : const Text('Booking History', style: TextStyle(fontWeight: FontWeight.bold)),
        
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        
        // Custom Leading Icon (Original design icon used when not searching)
        leading: IconButton(
          icon: Icon(
            _isSearching ? Icons.arrow_back : Icons.arrow_back_ios_new_rounded, 
            color: Colors.white
          ),
          onPressed: () {
            if (_isSearching) {
              // Exit search mode
              setState(() {
                _isSearching = false;
                _searchController.clear();
                _searchQuery = '';
              });
            } else {
              // Original back navigation
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const AppDash()));
            }
          },
        ),

        // Search icon action on the top right
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                if (_isSearching) {
                  // Cancel search
                  _searchController.clear();
                  _searchQuery = '';
                  _isSearching = false;
                } else {
                  // Start search mode
                  _isSearching = true;
                }
              });
            },
          ),
        ],

        bottom: TabBar( // Original TabBar design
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
          List<Booking> allBookings = docs.map((doc) => Booking.fromSnapshot(doc)).toList();

          // ** Apply Search Filter: ONLY DISPLAY MATCHING BOOKINGS **
          final currentSearchQuery = _searchQuery; // Capture for use in filtering
          if (currentSearchQuery.isNotEmpty) {
            allBookings = allBookings.where((b) => 
              b.bookingId.toLowerCase().contains(currentSearchQuery.toLowerCase())
            ).toList();
          }
          // ** End Search Filter **

          return TabBarView(
            controller: _tabController,
            children: _filterCategories.map((status) {
              
              // 1. Filter by Status Tab (applied to the search-filtered list)
              List<Booking> filteredList;
              if (status == 'All') {
                filteredList = allBookings;
              } 
              // FIX: Explicitly check for both 'COMPLETED' and 'COMPLETE' when filtering the COMPLETED tab.
              else if (status == 'COMPLETED') { 
                 filteredList = allBookings.where((b) => 
                     b.status == 'COMPLETED' || b.status == 'COMPLETE'
                 ).toList();
              }
              else {
                // For all other singular statuses (PENDING, APPROVED, ONGOING, REJECTED)
                // b.status is already cleaned and uppercased in the Booking factory
                filteredList = allBookings.where((b) => b.status == status).toList();
              }

              // 2. Sort Logic: Perfect match first, then by Recency
              filteredList.sort((a, b) {
                // Priority 1: Exact match to the top
                if (currentSearchQuery.isNotEmpty) {
                    final queryLower = currentSearchQuery.toLowerCase();
                    bool isAExactMatch = a.bookingId.toLowerCase() == queryLower;
                    bool isBExactMatch = b.bookingId.toLowerCase() == queryLower;
                    
                    if (isAExactMatch && !isBExactMatch) return -1;
                    if (!isAExactMatch && isBExactMatch) return 1;
                }

                // Priority 2: Recency fallback
                DateTime dateA = a.lastActivityDate;
                DateTime dateB = b.lastActivityDate;
                return dateB.compareTo(dateA);
              });

              // Pass the current search query to the list widget for highlighting
              return _BookingList(
                bookings: filteredList, 
                searchQuery: currentSearchQuery, // Pass query for highlighting
              );
            }).toList(),
          );
        },
      ),
      bottomNavigationBar: BottomNavigationBar( // Original BottomNavigationBar design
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
  final String searchQuery; // New parameter
  
  const _BookingList({required this.bookings, this.searchQuery = ''}); // Added default value

  @override
  Widget build(BuildContext context) {
    if (bookings.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.folder_open_rounded, size: 60, color: Colors.grey),
            const SizedBox(height: 16),
            Text(
              searchQuery.isNotEmpty 
                ? 'No bookings found for ID: "$searchQuery"'
                : 'No bookings found', 
              style: const TextStyle(fontSize: 16, color: Colors.grey)
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      itemCount: bookings.length,
      itemBuilder: (context, index) {
        return _HistoryCard(
          booking: bookings[index],
          searchQuery: searchQuery, // Pass query to the card
        );
      },
    );
  }
}

// --- HISTORY CARD: COLOR FIX APPLIED ---
class _HistoryCard extends StatelessWidget {
  final Booking booking;
  final String searchQuery; // New parameter
  
  const _HistoryCard({required this.booking, required this.searchQuery}); // Updated constructor

  // *** STANDARDIZED STATUS COLOR LOGIC (NOW ROBUSTLY TRIMS/UPPERCASES, INCLUDES ONGOING) ***
  Color _getStatusColor(String status) {
    // FIX: Trim whitespace and convert to uppercase for robust matching
    final String cleanStatus = status.trim().toUpperCase();
    
    switch (cleanStatus) {
      case 'PENDING': return kPendingColor; 
      case 'APPROVED': return kApprovedColor; 
      case 'ONGOING': return kOngoingColor; 
      case 'COMPLETE': 
      case 'COMPLETED': return kCompleteColor; 
      case 'REJECTED': return kRejectColor; 
      case 'HOLIDAY': return kWarningColor; 
      default: return Colors.grey.shade700;
    }
  }

  Color _getStatusBgColor(String status) {
    return _getStatusColor(status).withOpacity(0.1);
  }
  // *** END STANDARDIZED STATUS COLOR LOGIC ***

  // ** NEW HELPER: Build RichText with Highlighting **
  Widget _buildHighlightedText(String fullText, String highlightText) {
    if (highlightText.isEmpty) {
      return Text(
        fullText,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 16,
          color: Colors.black87
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    final String baseText = fullText;
    final String target = highlightText;
    final targetLower = target.toLowerCase();
    
    // Split the full string by the match (case-insensitive)
    List<TextSpan> spans = [];
    int start = 0;
    
    // Search only in the booking ID part, not the 'Booking Id: ' prefix
    final idStartIndex = baseText.indexOf(booking.bookingId); 
    final idPart = booking.bookingId;
    
    if (idStartIndex == -1) {
        // Fallback if ID structure is unexpected
        return Text(
            baseText, 
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
        );
    }
    
    // Add the prefix 'Booking Id: '
    if (idStartIndex > 0) {
      spans.add(TextSpan(
        text: baseText.substring(0, idStartIndex), 
        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)
      ));
    }
    
    // Process the actual booking ID for highlights
    int currentIdIndex = 0;
    final idLower = idPart.toLowerCase();
    
    while (currentIdIndex < idPart.length) {
      final matchIndex = idLower.indexOf(targetLower, currentIdIndex);
      
      if (matchIndex == -1) {
        // No more matches, add remaining text
        spans.add(TextSpan(
          text: idPart.substring(currentIdIndex),
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)
        ));
        break;
      }

      // Add text before the match
      if (matchIndex > currentIdIndex) {
        spans.add(TextSpan(
          text: idPart.substring(currentIdIndex, matchIndex),
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)
        ));
      }

      // Add the highlighted text
      final matchEnd = matchIndex + target.length;
      spans.add(TextSpan(
        text: idPart.substring(matchIndex, matchEnd),
        style: const TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 16,
          backgroundColor: Color(0xFFFFFF00), // Yellow Highlight
          color: Colors.black, // Ensure text is black on yellow
        ),
      ));
      
      currentIdIndex = matchEnd;
    }

    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: const TextStyle(fontSize: 16, color: Colors.black87),
        children: spans,
      ),
    );
  }
  // ** END NEW HELPER **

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
            // --- TOP ROW: Booking ID - NOW WITH HIGHLIGHTING ---
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: _buildHighlightedText(
                    "Booking Id: ${booking.bookingId}",
                    searchQuery, // Use the current search query for highlighting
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

            // --- TYPE OF CAR (PLATE) - NO CHANGE ---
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

            // --- DATE OF PICKUP - NO CHANGE ---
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
            
            // --- ACTION BUTTON - NO CHANGE ---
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