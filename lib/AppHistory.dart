import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart'; 
// Ensure these imports match your actual file structure
import 'package:smartbooking/AppBookingDetail.dart'; // ASSUMED: This is the file containing AppBookingDetailPage
import 'package:smartbooking/AppDash.dart'; 
import 'package:smartbooking/approval.dart'; 
import 'package:smartbooking/comfeed.dart'; 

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
const Color kCancelledColor = kRejectColor;       // Red (Same as Reject for strong visual cue) 

// =========================================================================
// 1. BOOKING MODEL (UPDATED)
// =========================================================================
class Booking {
  // IDs
  final String bookingId;
  final String userId; // Crucial for searching the requester ID directly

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
  final String? estimatedKm; 
  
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

  final String? uploadedDocumentBase64; 
  
  // --- ADDED CANCELLATION FIELDS (CRUCIAL) ---
  final String? cancellationReason;   // <--- ADDED
  final String? cancelledBy;          // <--- ADDED
  final dynamic cancellationDateTime; // <--- ADDED
  // --- END ADDED FIELDS ---
  
  // --- ADDED FOR SEARCH/FILTERING/SORTING LOGIC ---
  String requesterName = 'N/A';
  String requesterDepartment = 'N/A';
  // --- END ADDED FIELDS ---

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
    this.cancellationReason,   // <--- ADDED TO CONSTRUCTOR
    this.cancelledBy,          // <--- ADDED TO CONSTRUCTOR
    this.cancellationDateTime, // <--- ADDED TO CONSTRUCTOR
  });

  DateTime? _parseDate(dynamic input) {
    if (input == null) return null;
    if (input is Timestamp) return input.toDate();
    if (input is String) return DateTime.tryParse(input);
    return null;
  }

  String get displayDate {
    final dt = _parseDate(rawPickupDate);
    if (dt != null) {
      return DateFormat('dd MMM yyyy').format(dt);
    }
    return 'N/A';
  }

  DateTime get lastActivityDate {
    // Check status-related timestamps for recency
    if (['APPROVED', 'REJECTED', 'ONGOING', 'CANCELLED'].contains(status)) { 
      final decisionTime = _parseDate(approvalDateTime);
      if (decisionTime != null) return decisionTime;
    }
    
    if (status == 'COMPLETED' || status == 'COMPLETE') { 
      final returnTime = _parseDate(rawReturnDate);
      if (returnTime != null) return returnTime;
    }

    return createdAt ?? DateTime(1970);
  }

  factory Booking.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    
    String uid = data['userId'] ?? '';
    if (uid.isEmpty && doc.reference.parent.parent != null) {
      uid = doc.reference.parent.parent!.id;
    }
    
    // --- START: Status Standardization Fix for 'CANCELED' -> 'CANCELLED' ---
    String rawStatus = (data['status'] as String? ?? 'PENDING').trim().toUpperCase();
    if (rawStatus == 'CANCELED') {
        rawStatus = 'CANCELLED'; // Force standardization to double-L
    }
    // --- END: Status Standardization Fix ---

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
      status: rawStatus, // Use the standardized status
      requireDriver: data['requireDriver'] ?? false,
      driverName: data['assignedDriver'] ?? data['driverName'],
      rejectionReason: data['rejectionReason'],
      rejectedBy: data['rejectedBy'],
      uploadedDocName: data['uploadedDocName'] ?? data['uploadedDocumentName'] ?? data['uploadedDocument'],
      approvedBy: data['approvedBy'],
      approvalDateTime: data['approvalDateTime'],
      estimatedKm: data['estimatedKm'] as String?,
      uploadedDocumentBase64: data['uploadedDocumentBase64'] as String? 
                            ?? data['documentBase64'] as String? 
                            ?? data['uploadedDocument'] as String?, 
      // --- ADDED CANCELLATION FIELDS TO CONSTRUCTOR ---
      cancellationReason: data['cancellationReason'] as String?,   // <--- ADDED
      cancelledBy: data['cancellationBy'] as String?,             // <--- ADDED
      cancellationDateTime: data['cancellationDateTime'],          // <--- ADDED
    );
  }

  // --- UPDATED: toDetailMap() to include cancellation fields ---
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
      'uploadedDocumentBase64': uploadedDocumentBase64, 
      // --- ADDED CANCELLATION FIELDS (THE DIRECT FIX FOR DETAIL PAGE) ---
      'cancellationReason': cancellationReason,    // <--- ADDED
      'cancellationBy': cancelledBy,              // <--- ADDED
      'cancellationDateTime': cancellationDateTime, // <--- ADDED
    };
  }
}

// =========================================================================
// 2. HISTORY PAGE UI (SUPER SEARCH CACHE LOGIC & USER ID SEARCH FIX)
// =========================================================================
class AppHistoryPage extends StatefulWidget {
  const AppHistoryPage({super.key});

  @override
  State<AppHistoryPage> createState() => _AppHistoryPageState();
}

class _AppHistoryPageState extends State<AppHistoryPage> with SingleTickerProviderStateMixin {
  
  final int _bottomNavIndex = 2; 
  late TabController _tabController;

  // The tab name remains 'CANCELLED' (double L)
  final List<String> _filterCategories = ['All', 'PENDING', 'APPROVED', 'ONGOING', 'COMPLETED', 'REJECTED', 'CANCELLED'];

  bool _isSearching = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  
  // REQUIRED FOR SEARCHING REQUESTER NAME/DEPT
  Map<String, Map<String, String>> _requesterCache = {}; 
  bool _isLoadingCache = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _filterCategories.length, vsync: this);

    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim();
      });
    });
    
    _fetchRequesterCache(); 
  }
  
  // REQUIRED: Fetches user details for search on name/department
  Future<void> _fetchRequesterCache() async {
    if (!mounted) return;
    try {
      final userSnapshot = await FirebaseFirestore.instance.collection('user').get();
      final Map<String, Map<String, String>> cache = {};
      for (var doc in userSnapshot.docs) {
        final data = doc.data();
        // The code now uses 'name' and 'department' if they exist, or defaults to N/A
        cache[doc.id] = {
          'name': data['name'] ?? 'N/A',
          'department': data['department'] ?? 'N/A',
        };
      }
      
      if(mounted) {
        setState(() {
          _requesterCache = cache;
          _isLoadingCache = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching requester cache: $e");
      if(mounted) setState(() => _isLoadingCache = false);
    }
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
    } else if (index == 3) { 
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const ComfeedPage()));
    }
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white),
                cursorColor: Colors.white,
                autofocus: true,
                decoration: const InputDecoration(
                  // Hint reflects the super search capability
                  hintText: 'Search Requester ID, Name, Plate, Location...', 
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
        
        leading: IconButton(
          icon: Icon(
            _isSearching ? Icons.arrow_back : Icons.arrow_back_ios_new_rounded, 
            color: Colors.white
          ),
          onPressed: () {
            if (_isSearching) {
              setState(() {
                _isSearching = false;
                _searchController.clear();
                _searchQuery = '';
                FocusScope.of(context).unfocus(); 
              });
            } else {
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const AppDash()));
            }
          },
        ),

        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                if (_isSearching) {
                  _searchController.clear();
                  _searchQuery = '';
                  _isSearching = false;
                  FocusScope.of(context).unfocus(); 
                } else {
                  _isSearching = true;
                }
              });
            },
          ),
        ],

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
          if (snapshot.connectionState == ConnectionState.waiting || _isLoadingCache) {
            return const Center(child: CircularProgressIndicator(color: kPrimaryColor));
          }

          final docs = snapshot.data?.docs ?? [];
          List<Booking> allBookings = docs.map((doc) => Booking.fromSnapshot(doc)).toList();
          
          // 1. Populate Booking objects with cached Requester/Department data for search 
          for (var booking in allBookings) {
            final userData = _requesterCache[booking.userId];
            if (userData != null) {
              booking.requesterName = userData['name'] ?? 'N/A';
              booking.requesterDepartment = userData['department'] ?? 'N/A';
            }
          }

          // ** 2. SUPER SEARCH FILTER LOGIC (FIXED TO EXPLICITLY CHECK USER ID) **
          final currentSearchQuery = _searchQuery; 
          if (currentSearchQuery.isNotEmpty) {
            final queryLower = currentSearchQuery.toLowerCase();
            allBookings = allBookings.where((b) {
              return b.bookingId.toLowerCase().contains(queryLower) ||
                     b.plate.toLowerCase().contains(queryLower) ||
                     b.model.toLowerCase().contains(queryLower) ||
                     b.destination.toLowerCase().contains(queryLower) ||
                     b.pickupLocation.toLowerCase().contains(queryLower) || 
                     b.returnLocation.toLowerCase().contains(queryLower) || 
                     b.estimatedKm?.toLowerCase().contains(queryLower) == true ||
                     b.purpose.toLowerCase().contains(queryLower) ||
                     // *** FIXED: Explicitly check Requester's Firebase UID (userId) ***
                     b.userId.toLowerCase().contains(queryLower) ||
                     // Check Name/Dept (will only work if the fields exist in Firestore)
                     b.requesterName.toLowerCase().contains(queryLower) || 
                     b.requesterDepartment.toLowerCase().contains(queryLower); 
            }).toList();
          }
          // ** END: SUPER SEARCH FILTER LOGIC **

          return TabBarView(
            controller: _tabController,
            children: _filterCategories.map((status) {
              
              // 3. Filter by Status Tab
              List<Booking> filteredList;
              if (status == 'All') {
                filteredList = allBookings;
              } 
              else if (status == 'COMPLETED') { 
                 filteredList = allBookings.where((b) => 
                     b.status == 'COMPLETED' || b.status == 'COMPLETE'
                 ).toList();
              }
              // This else block handles PENDING, APPROVED, ONGOING, REJECTED, and CANCELLED
              // Note: Due to standardization in Booking.fromSnapshot, this check uses 'CANCELLED'
              else { 
                filteredList = allBookings.where((b) => b.status == status).toList();
              }

              // 4. SUPER SEARCH SORTING LOGIC (Match on top)
              bool isExactMatch(Booking b, String queryLower) {
                return b.bookingId.toLowerCase() == queryLower ||
                       b.plate.toLowerCase() == queryLower ||
                       b.model.toLowerCase() == queryLower ||
                       b.destination.toLowerCase() == queryLower ||
                       b.pickupLocation.toLowerCase() == queryLower ||
                       b.returnLocation.toLowerCase() == queryLower ||
                       b.purpose.toLowerCase() == queryLower ||
                       b.userId.toLowerCase() == queryLower || // Check Exact Match on User ID
                       b.requesterName.toLowerCase() == queryLower ||
                       b.requesterDepartment.toLowerCase() == queryLower;
              }

              filteredList.sort((a, b) {
                // Priority 1: Exact match to the top in ANY searchable field
                if (currentSearchQuery.isNotEmpty) {
                    final queryLower = currentSearchQuery.toLowerCase();
                    bool isAExactMatch = isExactMatch(a, queryLower);
                    bool isBExactMatch = isExactMatch(b, queryLower);
                    
                    if (isAExactMatch && !isBExactMatch) return -1;
                    if (!isAExactMatch && isBExactMatch) return 1;
                }
                
                // Priority 2: Recency fallback
                DateTime dateA = a.lastActivityDate;
                DateTime dateB = b.lastActivityDate;
                return dateB.compareTo(dateA); 
              });

              return _BookingList(
                bookings: filteredList, 
                searchQuery: currentSearchQuery, // Pass query for highlighting
              );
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
          BottomNavigationBarItem(icon: Icon(Icons.feedback_rounded), label: 'Feedback'),
        ],
      ),
    );
  }
}

// =========================================================================
// 3. WIDGETS (MINIMAL CARD VIEW: ID, DATE, DESTINATION)
// =========================================================================

class _BookingList extends StatelessWidget {
  final List<Booking> bookings;
  final String searchQuery; 
  
  const _BookingList({required this.bookings, this.searchQuery = ''}); 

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
                ? 'No bookings found for: "$searchQuery"'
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

// --- HISTORY CARD: MINIMAL VIEW with Highlighting on visible fields ---
class _HistoryCard extends StatelessWidget {
  final Booking booking;
  final String searchQuery; 
  
  const _HistoryCard({required this.booking, required this.searchQuery}); 

  // Since Booking.fromSnapshot standardizes 'CANCELED' to 'CANCELLED', 
  // we only need to check for 'CANCELLED' here.
  Color _getStatusColor(String status) {
    final String cleanStatus = status.trim().toUpperCase();
    
    switch (cleanStatus) {
      case 'PENDING': return kPendingColor; 
      case 'APPROVED': return kApprovedColor; 
      case 'ONGOING': return kOngoingColor; 
      case 'COMPLETE': 
      case 'COMPLETED': return kCompleteColor; 
      case 'REJECTED': return kRejectColor; 
      case 'CANCELLED': return kCancelledColor; 
      case 'HOLIDAY': return kWarningColor; 
      default: return Colors.grey.shade700;
    }
  }

  Color _getStatusBgColor(String status) {
    return _getStatusColor(status).withOpacity(0.1);
  }

  // ** GENERIC HELPER: Builds Row with Icon and RichText (Highlights if match found in fullText) **
  Widget _buildGenericHighlightedText(String fullText, String highlightText, {TextStyle? defaultStyle, IconData? icon}) {
    defaultStyle = defaultStyle ?? const TextStyle(fontSize: 15, color: Colors.black87);
    
    // 1. Check if highlighting is needed for this specific field
    if (highlightText.isEmpty || !fullText.toLowerCase().contains(highlightText.toLowerCase())) {
        // No match in this specific field or no search query: just display the text
        return Row(
            children: [
                if (icon != null) ...[
                    Icon(icon, size: 20, color: Colors.grey),
                    const SizedBox(width: 10),
                ],
                Expanded(
                    child: Text(
                        fullText,
                        style: defaultStyle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                    ),
                ),
            ],
        );
    }

    // 2. Build RichText with highlighting
    final String baseText = fullText;
    final String target = highlightText;
    final targetLower = target.toLowerCase();
    
    List<TextSpan> spans = [];
    int current = 0;
    
    while (current < baseText.length) {
      final matchIndex = baseText.toLowerCase().indexOf(targetLower, current);
      
      if (matchIndex == -1) {
        spans.add(TextSpan(
          text: baseText.substring(current),
          style: defaultStyle
        ));
        break;
      }

      if (matchIndex > current) {
        spans.add(TextSpan(
          text: baseText.substring(current, matchIndex),
          style: defaultStyle
        ));
      }

      final matchEnd = matchIndex + target.length;
      spans.add(TextSpan(
        text: baseText.substring(matchIndex, matchEnd),
        style: defaultStyle.copyWith(
          fontWeight: FontWeight.w900,
          backgroundColor: const Color(0xFFFFFF00), // Yellow Highlight
          color: Colors.black, 
        ),
      ));
      
      current = matchEnd;
    }
    
    // Wrap RichText in a Row with the optional icon
    return Row(
        children: [
            if (icon != null) ...[
                Icon(icon, size: 20, color: Colors.grey),
                const SizedBox(width: 10),
            ],
            Expanded(
                child: RichText(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                        style: defaultStyle,
                        children: spans,
                    ),
                ),
            ),
        ],
    );
  }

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
            // --- 1. Booking ID (Highlighted if matches) ---
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: _buildGenericHighlightedText( 
                    "Booking Id: ${booking.bookingId}",
                    searchQuery, 
                    defaultStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87)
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
                    booking.status, 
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

            // --- 2. DATE (No highlighting, pure display) ---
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

            const SizedBox(height: 8),

            // --- 3. DESTINATION (Highlighted if matches) ---
            _buildGenericHighlightedText(
              booking.destination,
              searchQuery,
              icon: Icons.location_on_rounded, 
              defaultStyle: const TextStyle(
                fontWeight: FontWeight.w600, 
                fontSize: 15, 
                color: Colors.black87
              ),
            ),
            
            const SizedBox(height: 16),
            
            // --- ACTION BUTTON ---
            SizedBox(
              width: double.infinity, 
              child: ElevatedButton(
                onPressed: () async { // <--- FIXED: Made onPressed ASYNC
                   
                  Map<String, dynamic> detailData = booking.toDetailMap();
                  
                  // ** FIXED: Fetch cancellation/rejection data from approval_status on tap **
                  if (booking.status == 'CANCELLED' || booking.status == 'REJECTED' || booking.status == 'COMPLETED') {
                      try {
                          final approvalDoc = await FirebaseFirestore.instance
                              .collection('approval_status')
                              .doc(booking.bookingId)
                              .get();
                          
                          if (approvalDoc.exists) {
                              final approvalData = approvalDoc.data();
                              if (approvalData != null) {
                                  // Merge the cancellation/rejection/completion details into the detailData map
                                  detailData['cancellationReason'] = approvalData['cancellationReason'];
                                  detailData['cancellationBy'] = approvalData['cancellationBy'];
                                  detailData['cancellationDateTime'] = approvalData['cancellationDateTime'];
                                  detailData['rejectionReason'] = approvalData['rejectionReason'];
                                  detailData['approvedBy'] = approvalData['approvedBy'];
                                  detailData['approvalDateTime'] = approvalData['approvalDateTime'];
                                  // Note: The status and status-related info must be kept from the main doc.
                              }
                          }
                      } catch (e) {
                          debugPrint('Error fetching approval status for details: $e');
                          // Continue with incomplete data
                      }
                  }
                  // ** END FIXED DATA FETCH **

                   Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AppBookingDetailPage(
                        bookingDetails: detailData, // <--- Use the merged data
                        sourcePage: 'history',
                        searchQuery: searchQuery, 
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