import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:firebase_auth/firebase_auth.dart';     
import 'DriBookingDetail.dart'; 
import 'DriDash.dart'; 
import 'DriBookingList.dart'; 

// --- Brand Guideline Colors (from DriBookingList.dart / reference) ---
const Color kPrimaryColor = Color(0xFF007DC5);       
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94); 
const Color kBackgroundColor = Color(0xFFF5F5F5);   
const Color kAssignedColor = Color(0xFF007DC5);     
const Color kCompletedColor = Color(0xFF28a745);    
const Color kBorder = Color(0xFFCFD6DE);
const Color kHoliday = Color(0xFFE74C3C);           

// FIX 1: Centralized helper function to determine status color
Color _statusColor(String status) {
  switch (status.toUpperCase()) {
    case 'APPROVED':
    // FIX: Treat APPROVED as the driver-side standard (Blue)
    case 'ONGOING':
    case 'ASSIGNED': // Also include ASSIGNED status which is common for assigned trips
      return kAssignedColor;
    case 'COMPLETED': // Check for COMPLETED
    case 'COMPLETE':  // <<< FIX: Check for COMPLETE (as seen in screenshot)
      return kCompletedColor;
    case 'HOLIDAY':
      return kHoliday; 
    case 'REJECTED': 
        return Colors.red;
    default:
      return Colors.grey;
  }
}

// Function to parse the specific date string, ISO String, or a Firestore Timestamp (Unchanged)
DateTime? _parseDriverTripDate(dynamic dtField) { 
  if (dtField == null) return null;
  
  if (dtField is Timestamp) { 
    return dtField.toDate();
  }
  
  final dtString = dtField.toString();
  
  try {
    final parts = dtString.split('•');
    if (parts.length == 2) {
        final datePart = parts[0].trim().split(' (')[0]; 
        final timePart = parts[1].trim(); 
        
        final timeParts = timePart.split(' ');
        if (timeParts.length != 2) return null;
        
        final timeStr = timeParts[0]; 
        final ampm = timeParts[1]; 
        final hourMinute = timeStr.split(':');
        if (hourMinute.length != 2) return null;

        int hour = int.parse(hourMinute[0]);
        int minute = int.parse(hourMinute[1]);

        if (ampm.toUpperCase() == 'PM' && hour < 12) {
          hour += 12;
        } else if (ampm.toUpperCase() == 'AM' && hour == 12) {
          hour = 0; 
        }
        
        final dateComponents = datePart.split(' '); 
        final day = int.parse(dateComponents[0]);
        final year = int.parse(dateComponents[2]);
        final monthMap = {
          'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
          'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12
        };
        final month = monthMap[dateComponents[1]] ?? 1;

        return DateTime(year, month, day, hour, minute);
    }
    
    final isoParse = DateTime.tryParse(dtString);
    if (isoParse != null) return isoParse;

    if (dtString.contains('/')) {
      final parts = dtString.split('/');
      if (parts.length == 3) {
        final day = int.tryParse(parts[0].trim());
        final month = int.tryParse(parts[1].trim());
        final year = int.tryParse(parts[2].trim());
        if (day != null && month != null && year != null) {
          return DateTime(year, month, day);
        }
      }
    }

    return null; 

  } catch (e) {
    debugPrint('Date Parsing Error for "$dtString": $e');
    return null; 
  }
}

// Simple time formatter for the list (Unchanged)
String _formatTime(DateTime? dt) {
  if (dt == null) return '';
  final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, "0");
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '$hour:$minute $ampm';
}

// Simple date formatter for the list (Unchanged)
String _formatDate(DateTime? dt) {
  if (dt == null) return '';
  final day = dt.day.toString().padLeft(2, '0');
  final month = dt.month.toString().padLeft(2, '0');
  final year = dt.year.toString();
  return '$day/$month/$year';
}

// General full date/time formatter for the assignment date (Unchanged)
String _formatDateTime(DateTime? dt) {
  if (dt == null) return 'N/A';
  return '${_formatDate(dt)} ${_formatTime(dt)}'; 
}


// The main page for Driver's History
class DriHistoryPage extends StatefulWidget {
  const DriHistoryPage({super.key}); 

  @override
  State<DriHistoryPage> createState() => _DriHistoryPageState();
}

class _DriHistoryPageState extends State<DriHistoryPage> {
  
  List<Map<String, dynamic>> _allDriverTrips = []; 
  bool _isLoading = true;
  
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final String _driverIdFallback = 'p8esfUAUUoNdBko3DNGf2G4p133'; 

  final PageController _pageController = PageController(initialPage: 120);
  final DateTime _baseMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  static const _monthNames = <String>[
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  DateTime? _selectedDate;
  List<Map<String, dynamic>>? _bookingsForSelectedDate;
  final Map<int, List<Map<String, dynamic>>> bookingsByDay = {}; 

  @override
  void initState() {
    super.initState();
    _fetchDriverTrips();
  }
  
  // Function to fetch driver's approved trips from Firebase (Unchanged logic for fetching)
  Future<void> _fetchDriverTrips() async {
    // Resolve the driver's document id (staffNo) under `user` collection.
    String currentDriverId = _driverIdFallback;
    final firebaseUser = _auth.currentUser;
    if (firebaseUser != null) {
      try {
        final userQuery = await FirebaseFirestore.instance
            .collection('user')
            .where('uid', isEqualTo: firebaseUser.uid)
            .limit(1)
            .get();

        if (userQuery.docs.isNotEmpty) {
          currentDriverId = userQuery.docs.first.id; // document id (staffNo)
        } else {
          // If we couldn't find the staffNo doc, fall back to UID (best-effort)
          currentDriverId = firebaseUser.uid;
          debugPrint('Driver staffNo not found, falling back to UID: ${firebaseUser.uid}');
        }
      } catch (e) {
        debugPrint('Error resolving driver document id: $e');
        currentDriverId = _driverIdFallback;
      }
    }

    setState(() => _isLoading = true);

    try {
      // 1. Get local assigned_trip docs
      final assignedSnapshot = await FirebaseFirestore.instance
          .collection('user')
          .doc(currentDriverId)
          .collection('assigned_trip')
          .get();

      // 2. For each trip, fetch LIVE status from approval_status
      final fetchedTrips = <Map<String, dynamic>>[];
      
      for (var doc in assignedSnapshot.docs) {
        final data = doc.data();
        final bookingId = data['bookingId'] ?? doc.id;
        
        // ✅ FIX: Fetch live status from master collection
        try {
          final liveStatusDoc = await FirebaseFirestore.instance
              .collection('approval_status')
              .doc(bookingId)
              .get();
          
          if (liveStatusDoc.exists) {
            final liveData = liveStatusDoc.data() as Map<String, dynamic>;
            // Update local data with live status
            data['status'] = liveData['status'] ?? data['status'];
            
            // For ONGOING trips, also sync the return details
            if (liveData['status']?.toString().toUpperCase() == 'ONGOING') {
              data['returnDate'] = liveData['returnDateTime'] ?? data['returnDateTime'] ?? data['returnDate'];
              data['returnLocation'] = liveData['returnLocation'] ?? data['returnLocation'];
              data['originalPickupLocation'] = data['pickupLocation'];
              data['originalDestination'] = data['destination'];
              data['isReturnLeg'] = true;
            }
          }
        } catch (e) {
          debugPrint('Error fetching live status for $bookingId: $e');
        }
        
        data.putIfAbsent('bookingId', () => doc.id);
        data.putIfAbsent('status', () => 'Approved'); 
        data.putIfAbsent('returnDate', () => data['returnDateTime'] ?? data['pickupDateTime']); 
        data.putIfAbsent('pickupDate', () => data['pickupDateTime']);
        data.putIfAbsent('userId', () => data['userID'] ?? 'N/A'); 
        
        fetchedTrips.add(data);
      }

      if(mounted) {
        setState(() {
          _allDriverTrips = fetchedTrips;
          _isLoading = false;
        });

        _rebuildCalendarBookingsMap();
      }

    } catch (e) {
      debugPrint('Error fetching approved trips: $e');
      if(mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Maps all driver trips (Assigned and Completed) to their pickup day for the calendar dots (Unchanged)
  void _rebuildCalendarBookingsMap() {
    bookingsByDay.clear();
    for (final b in _allDriverTrips) { 
      try {
        final pickup = _parseDriverTripDate(b['pickupDate']); 
        if (pickup != null) {
          final day = pickup.day;
          bookingsByDay.putIfAbsent(day, () => []).add(b);
        }
      } catch (e) {
         debugPrint('Error rebuilding booking map: $e');
      }
    }
    // Set initial selection to today
    final today = DateTime.now();
    _onDateTapped(today, today.day);
  }

  DateTime _monthForPage(int page) => DateTime(_baseMonth.year, _baseMonth.month + (page - 120), 1);

  void _onDateTapped(DateTime month, int day) {
    setState(() {
      _selectedDate = DateTime(month.year, month.month, day);
      
      final currentMonthTrips = _allDriverTrips.where((trip) { 
        final date = _parseDriverTripDate(trip['pickupDate']);
        return date != null && date.year == month.year && date.month == month.month;
      }).toList();

      _bookingsForSelectedDate = currentMonthTrips.where((trip) {
        final date = _parseDriverTripDate(trip['pickupDate']);
        return date != null && date.day == day;
      }).toList();
      
    });
  }

  Future<void> _navigateToBookingDetails(Map<String, dynamic> booking) async {
    // Fetch requester name from Firebase if userId exists
    String requesterName = booking['requester'] ?? 'N/A';
    final userId = booking['userId'] ?? booking['userID'];
    
    // FIX: The logic here is fine, it ensures the requester name is fetched if not present in the trip doc
    if (userId != null && userId.toString().isNotEmpty && requesterName == 'N/A') {
      try {
        final userDoc = await FirebaseFirestore.instance.collection('user').doc(userId).get();
        if (userDoc.exists) {
          final userData = userDoc.data();
          requesterName = userData?['name'] ?? userData?['username'] ?? userId;
        }
      } catch (e) {
        debugPrint('Error fetching requester name: $e');
        requesterName = userId;
      }
    }
    
    // Update booking with fetched requester name
    booking['requester'] = requesterName;
    
    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          // FIX: Pass the updated booking with the resolved requester name to the detail page
          builder: (context) => DriBookingDetailPage(
            bookingDetails: booking, // Pass the original/updated map, enrichBookingData is called inside detail page
          ),
        ),
      );
    }
  }

  // FIX: Swapped logic to match the new item positions
  void _onTabTapped(int index) {
    if (index == 2) return; // History tab
    
    if (index == 0) { // Home tab (New position)
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DriDash()));
    } else if (index == 1) { // Approved Trip tab (New position)
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DriBookingListPage()));
    }
  }

  // Helper widget to build the detail rows consistently (Unchanged)
  Widget _buildDetailRow({required IconData icon, required String label, Color color = Colors.black87, bool isBold = false}) {
    return Row(
      children: [
        Icon(icon, size: 14, color: Colors.black54),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            label, 
            style: TextStyle(
              color: color, 
              fontSize: 13,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1, 
          ),
        ),
      ],
    );
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('My Trip History', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 3)),
                  ],
                ),
                child: SizedBox(
                  height: _calendarHeightForPage(context), 
                  child: PageView.builder(
                    controller: _pageController,
                    onPageChanged: (pageIndex) {
                      final month = _monthForPage(pageIndex);
                      _rebuildCalendarBookingsMap(); 
                      setState(() {
                         _selectedDate = DateTime(month.year, month.month, 1); 
                         _onDateTapped(month, 1); 
                      });
                    },
                    itemBuilder: (context, page) {
                      final month = _monthForPage(page);
                      return Column(
                        children: [
                          _monthHeader(month),
                          const SizedBox(height: 8),
                          _weekHeader(),
                          const SizedBox(height: 8),
                          Expanded(
                            child: _monthGrid(month),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(color: const Color(0xFFE9EDF3), borderRadius: BorderRadius.circular(8)),
                alignment: Alignment.center,
                child: const Text('PERKESO JALAN AMPANG', style: TextStyle(color: kPrimaryDarkColor, fontWeight: FontWeight.bold, letterSpacing: 0.7)),
              ),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(20.0),
                  child: CircularProgressIndicator(color: kPrimaryColor),
                )
              else 
                _buildCalendarDetails(), 
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 2, 
        onTap: _onTabTapped,
        type: BottomNavigationBarType.fixed,
        backgroundColor: kPrimaryColor,
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.white70,
        // FIX: Swapped 'Home' and 'Approved Trip'
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.navigation_rounded),
            label: 'Approved Trip',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_rounded),
            label: 'History',
          ),
        ],
      ),
    );
  }

  Widget _monthHeader(DateTime month) {
    final title = '${_monthNames[month.month - 1]} ${month.year}';
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          color: kPrimaryColor,
          onPressed: () {
            if (_pageController.hasClients) {
              _pageController.previousPage(duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
            }
          },
        ),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kPrimaryDarkColor)),
        IconButton(
          icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
          color: kPrimaryColor,
          onPressed: () {
            if (_pageController.hasClients) {
              _pageController.nextPage(duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
            }
          },
        ),
      ],
    );
  }

  Widget _weekHeader() {
    const days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: days.map((d) => Text(d, style: const TextStyle(color: Color(0xFF8B97A6), fontWeight: FontWeight.bold, fontSize: 13))).toList(),
    );
  }
  
  // FIX 2: Updated _monthGrid to treat APPROVED and ASSIGNED the same (Blue border)
  Widget _monthGrid(DateTime month) {
    if (_isLoading) {
       return const Center(child: CircularProgressIndicator(color: kPrimaryColor));
    }
    
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday % 7;
    final totalCells = ((firstWeekday + daysInMonth + 6) ~/ 7) * 7;
    
    final Map<int, List<Map<String, dynamic>>> currentMonthBookings = {};
    for (final trip in _allDriverTrips) { 
        final date = _parseDriverTripDate(trip['pickupDate']);
        if (date != null && date.year == month.year && date.month == month.month) {
            currentMonthBookings.putIfAbsent(date.day, () => []).add(trip);
        }
    }
    
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: totalCells,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, crossAxisSpacing: 8, mainAxisSpacing: 8),
      itemBuilder: (_, i) {
        final day = i - firstWeekday + 1;
        if (day < 1 || day > daysInMonth) return const SizedBox();

        final isSelected = _selectedDate != null &&
            _selectedDate!.year == month.year &&
            _selectedDate!.month == month.month &&
            _selectedDate!.day == day;
        
        final bookingsForDay = currentMonthBookings[day];
        
        // FIX: Also check for 'COMPLETE'
        final isCompleted = bookingsForDay?.any((b) => (b['status'] as String? ?? '').toUpperCase() == 'COMPLETED' || (b['status'] as String? ?? '').toUpperCase() == 'COMPLETE') ?? false;
        final isAssignedOrApproved = bookingsForDay?.any((b) => (b['status'] as String? ?? '').toUpperCase() == 'APPROVED' || (b['status'] as String? ?? '').toUpperCase() == 'ASSIGNED') ?? false;

        Color backgroundColor = Colors.transparent;
        Color borderColor = kBorder;
        double borderWidth = 1.25;
        Color textColor = kPrimaryDarkColor;

        if (isSelected) {
          backgroundColor = kPrimaryColor;
          borderColor = kPrimaryColor;
          textColor = Colors.white;
        } else if (isCompleted) {
          borderColor = kCompletedColor;
          borderWidth = 2.6;
        // Group Assigned and Approved for the blue border
        } else if (isAssignedOrApproved) { 
          borderColor = kAssignedColor;
          borderWidth = 2.6;
        }

        return GestureDetector(
          onTap: () => _onDateTapped(month, day),
          child: Container(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor, width: borderWidth),
            ),
            alignment: Alignment.center,
            child: Text('$day', style: TextStyle(color: textColor, fontWeight: FontWeight.w700)),
          ),
        );
      },
    );
  }
  
  Widget _buildCalendarDetails() {
    if (_selectedDate == null) return const SizedBox.shrink();
    
    final selectedDateStr = '${_selectedDate!.day.toString().padLeft(2, '0')}/${_selectedDate!.month.toString().padLeft(2, '0')}/${_selectedDate!.year}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Text(
                selectedDateStr,
                style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryDarkColor, fontSize: 16),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_bookingsForSelectedDate != null && _bookingsForSelectedDate!.isNotEmpty)
            ..._bookingsForSelectedDate!.map((b) {
                
                final pickupDate = _parseDriverTripDate(b['pickupDate']);
                final returnDate = _parseDriverTripDate(b['returnDate']);
                
                final timeRange = pickupDate != null && returnDate != null
                  ? '${_formatTime(pickupDate)} - ${_formatTime(returnDate)}'
                  : 'N/A';
                  
                final status = b['status'] ?? '';
                
                final destination = b['destination'] ?? b['returnLocation'] ?? 'N/A';
                
                final vehiclePlate = b['vehiclePlate'] ?? 'N/A';
                
                // FIX 3: Get the correct userId for the booked by display
                final bookedByIdFull = b['userId'] ?? b['userID'] ?? 'N/A'; 
                final bookedByIdDisplay = bookedByIdFull != 'N/A' && bookedByIdFull.length > 10
                    ? '${bookedByIdFull.substring(0, 5)}...${bookedByIdFull.substring(bookedByIdFull.length - 5)}'
                    : bookedByIdFull;
                
                return GestureDetector(
                  onTap: () => _navigateToBookingDetails(b),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      // Now correctly uses the updated _statusColor function (will be green/blue)
                      border: Border.all(color: _statusColor(status).withOpacity(0.5), width: 1.5), 
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // FIX 4: Status pill placement and color fix for the history card
                              Row( 
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      destination, 
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold, 
                                        fontSize: 16, 
                                        color: kPrimaryDarkColor
                                      ),
                                      overflow: TextOverflow.ellipsis, 
                                      maxLines: 2, 
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  // Status Container 
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      // This now ensures the correct color for the status
                                      color: _statusColor(status), 
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      status.toUpperCase(), 
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                      maxLines: 1, 
                                      overflow: TextOverflow.ellipsis, 
                                    ),
                                  ),
                                ],
                              ),
                              // END FIX 4

                              const SizedBox(height: 8),

                              _buildDetailRow(
                                icon: Icons.access_time_filled,
                                label: 'Time: $timeRange', 
                                isBold: true,
                              ),
                              
                              const SizedBox(height: 4),

                              _buildDetailRow(
                                icon: Icons.directions_car_filled_rounded,
                                label: 'Vehicle Plate: $vehiclePlate',
                              ),

                              const SizedBox(height: 4),
                              
                              _buildDetailRow(
                                icon: Icons.person_2_rounded,
                                label: 'Booked By (ID): $bookedByIdDisplay', // Display the shortened ID
                              ),
                              
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
            })
          else
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: Text('No trips found for this date.', style: TextStyle(color: Colors.black54)),
            ),
        ],
      ),
    );
  }
  
  double _calendarHeightForPage(BuildContext context) {
    final month = _monthForPage(_pageController.hasClients ? _pageController.page?.round() ?? 120 : 120);
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday % 7;
    final rows = ((firstWeekday + daysInMonth + 6) ~/ 7);

    final screenW = MediaQuery.of(context).size.width;
    final availableWidth = screenW - 48; 
    final totalCrossSpacing = 8.0 * (7 - 1);
    final cellWidth = (availableWidth - totalCrossSpacing) / 7.0;
    final cellHeight = cellWidth * 0.87; 

    const headerHeight = 44.0;
    const weekHeaderHeight = 28.0;
    const verticalGaps = 8.0 + 8.0;
    final gridSpacing = 8.0 * (rows > 0 ? (rows - 1) : 0);
    
    const containerVerticalPadding = 16.0 + 20.0;
    const extraMargin = 6.0;

    final totalHeight = headerHeight + weekHeaderHeight + verticalGaps + (rows * cellHeight) + gridSpacing + containerVerticalPadding + extraMargin;

    const maxHeight = 480.0;
    return totalHeight.clamp(300.0, maxHeight);
  }
}