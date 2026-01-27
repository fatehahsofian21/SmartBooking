import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:firebase_auth/firebase_auth.dart';     
import 'Vbooking.dart';
import 'MyBooking.dart';
import 'dashboard2.dart'; 
import 'package:intl/intl.dart'; 

// --- BOOKING DATA MODEL ---
class Booking {
  final String bookingId;
  final String userId;
  final String vehiclePlate;
  final String vehicleModel;
  final String vehicleType;
  final DateTime pickupDateTime;
  final DateTime returnDateTime;
  final String pickupLocation;
  final String returnLocation;
  final String destination;
  final int pax;
  final bool requireDriver;
  final String purpose;
  final String status;

  Booking({
    required this.bookingId,
    required this.userId,
    required this.vehiclePlate,
    required this.vehicleModel,
    required this.vehicleType,
    required this.pickupDateTime,
    required this.returnDateTime,
    required this.pickupLocation,
    required this.returnLocation,
    required this.destination,
    required this.pax,
    required this.requireDriver,
    required this.purpose,
    required this.status,
  });

  // Factory constructor to create a Booking object from a Firestore document
  factory Booking.fromFirestore(Map<String, dynamic> data) {
    // --- FIX 1: Robust Date/Time Parsing Helper ---
    // Safely parse dynamic data (String, Timestamp, or null) into a DateTime
    DateTime parseDateTime(dynamic field) {
      if (field is Timestamp) {
        return field.toDate();
      } else if (field is String) {
        // Attempt to parse the ISO 8601 string format
        return DateTime.tryParse(field) ?? DateTime.now();
      }
      return DateTime.now();
    }

    return Booking(
      bookingId: data['bookingId'] ?? 'N/A',
      userId: data['userId'] ?? 'N/A',
      vehiclePlate: data['vehiclePlate'] ?? 'N/A',
      vehicleModel: data['vehicleModel'] ?? 'N/A',
      vehicleType: data['vehicleType'] ?? 'N/A',
      // Use the robust helper for both date fields
      pickupDateTime: parseDateTime(data['pickupDateTime']), 
      returnDateTime: parseDateTime(data['returnDateTime']),
      pickupLocation: data['pickupLocation'] ?? 'N/A',
      returnLocation: data['returnLocation'] ?? 'N/A',
      destination: data['destination'] ?? 'N/A',
      pax: (data['pax'] as num?)?.toInt() ?? 1,
      requireDriver: data['requireDriver'] ?? false,
      purpose: data['purpose'] ?? 'N/A',
      status: (data['status'] as String? ?? 'PENDING').toUpperCase(), // Normalize status
    );
  }
}

// --- COLORS UPDATED & SYNCHRONIZED ---
const Color kPrimaryColor = Color(0xFF007DC5);       
const Color kBackgroundColor = Color(0xFFF5F5F5);   
const Color kApproved = Color(0xFF007DC5);          
const Color kPending = Color(0xFFF39F21);           
const Color kWarning = Color(0xFFA82525);           
const Color kBorder = Color(0xFFCFD6DE);
const Color kRejected = Color(0xFFA82525);          

// --- MODIFIED: Helper function to handle statuses from Firestore ---
Color _statusColor(String status) {
  switch (status) {
    case 'PENDING':
      return kPending;
    case 'ONGOING':
      return kApproved;
    case 'APPROVED':
      return kApproved;
    case 'HOLIDAY':
      return kWarning;
    case 'REJECTED': 
      return kRejected;
    default:
      return Colors.grey;
  }
}

class VCalendarPage extends StatefulWidget {
  const VCalendarPage({super.key});
  @override
  State<VCalendarPage> createState() => _VCalendarPageState();
}

class _VCalendarPageState extends State<VCalendarPage> {
  final PageController _pageController = PageController(initialPage: 120);
  final DateTime _baseMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // --- MODIFIED: Booking data structure now holds fetched Booking objects ---
  Map<int, List<Booking>> _bookingsByDay = {}; 
  bool _isLoading = true; // Added loading state

  static const _monthNames = <String>[
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  DateTime _monthForPage(int page) {
    final offset = page - 120;
    return DateTime(_baseMonth.year, _baseMonth.month + offset, 1);
  }

  DateTime? _selectedDate;
  List<Booking>? _bookingsForSelectedDate;

  int _bottomNavIndex = 0;

  @override
  void initState() {
    super.initState();
    // Fetch bookings for the current month on init
    _fetchBookings(_monthForPage(_pageController.initialPage));
  }
  
  // --- NEW: Function to fetch bookings for the current user and month ---
  Future<void> _fetchBookings(DateTime month) async {
    // **CRITICAL: Use FirebaseAuth UID for the currently logged-in user.**
    // The fallback is the ID from your screenshot (OVBrnOJZSkfLqCAV7sPGf2G4p133) for testing.
    final String currentUserId = _auth.currentUser?.uid ?? 'OVBrnOJZSkfLqCAV7sPGf2G4p133'; 
    
    // Check if the current user document ID is a null/default value
    if (currentUserId.isEmpty || currentUserId == 'OVBrnOJZSkfLqCAV7sPGf2G4p133') { // Consider adding more robust null checks if Auth is required
         setState(() {
            _isLoading = false;
         });
         // In a real app, you might navigate to a login screen here
         // print('No authenticated user ID or using fallback.');
         return; 
    }

    setState(() {
      // Only show loading if we are fetching for a *new* month
      if (_bookingsByDay.isEmpty || month.month != (_selectedDate?.month ?? -1)) {
          _isLoading = true;
      }
    });

    try {
      // Calculate start and end of the month
      final startOfMonth = DateTime(month.year, month.month, 1);
      // The end of the month is the last day at 23:59:59.999
      final endOfMonth = DateTime(month.year, month.month + 1, 0).add(const Duration(hours: 23, minutes: 59, seconds: 59, milliseconds: 999));

      // Fetch from nested collection: user/[userId]/bookings
      final snapshot = await FirebaseFirestore.instance
          .collection('user')
          .doc(currentUserId) // Use the determined user ID
          .collection('bookings')
          // Query by pickupDateTime
          // Use string comparison as your data uses ISO 8601 strings
          .where('pickupDateTime', isGreaterThanOrEqualTo: startOfMonth.toIso8601String().substring(0, 10)) // YYYY-MM-DD
          .where('pickupDateTime', isLessThanOrEqualTo: endOfMonth.toIso8601String())
          .get();

      final newBookingsByDay = <int, List<Booking>>{};

      for (var doc in snapshot.docs) {
        final booking = Booking.fromFirestore(doc.data());
        final day = booking.pickupDateTime.day; // Key the booking by its pickup date

        if (!newBookingsByDay.containsKey(day)) {
          newBookingsByDay[day] = [];
        }
        newBookingsByDay[day]!.add(booking);
      }
      
      // FIX: Only fetched data is used. No dummy data is added here.

      setState(() {
        _bookingsByDay = newBookingsByDay;
        _isLoading = false;
        
        // Update selected day details only if the selected date is in the *newly fetched* month
        if (_selectedDate != null && _selectedDate!.month == month.month) {
             _bookingsForSelectedDate = _bookingsByDay[_selectedDate!.day];
        } else {
             _bookingsForSelectedDate = null;
        }
      });

    } catch (e) {
      // print("Error fetching bookings: $e");
      setState(() {
        _isLoading = false;
        // Optionally show an error message
      });
    }
  }

  void _onDateTapped(DateTime month, int day) {
    final selectedDate = DateTime(month.year, month.month, day);

    setState(() {
      _selectedDate = selectedDate;
      if (_bookingsByDay.containsKey(day)) {
        _bookingsForSelectedDate = _bookingsByDay[day];
      } else {
        _bookingsForSelectedDate = null;
      }
    });
  }

  void _navigateToDashboard2() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const Dashboard2Screen()),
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
        title: const Text('Booking Calendar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), 
        actions: [
          IconButton(
            icon: const Icon(Icons.arrow_forward, color: Colors.white),
            onPressed: _navigateToDashboard2,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              _buildTabSelection(),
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
                  height: _calendarHeightForPage(context, compact: true),
                  child: PageView.builder(
                    controller: _pageController,
                    onPageChanged: (page) {
                       final month = _monthForPage(page);
                       // Fetch new bookings when month changes
                       _fetchBookings(month); 
                       setState(() {
                          _selectedDate = null; // Clear selection on month change
                       });
                    },
                    itemBuilder: (context, page) {
                      final month = _monthForPage(page);
                      return Column(
                        children: [
                          _monthHeader(month),
                          const SizedBox(height: 6),
                          _weekHeader(),
                          const SizedBox(height: 6),
                          Expanded(child: _monthGrid(month)),
                        ],
                      );
                    },
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFE9EDF3),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'PERKESO JALAN AMPANG',
                  style: TextStyle(
                    color: Color(0xFF2E3A59),
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              // --- MODIFIED: Display Loading or Booking Details ---
              _isLoading && _bookingsByDay.isEmpty
                  ? const Center(child: Padding(padding: EdgeInsets.all(20.0), child: CircularProgressIndicator(color: kPrimaryColor)))
                  : _buildBookingDetails(),
              // --- END MODIFIED BLOCK ---
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _bottomNavIndex,
        onTap: (i) {
          setState(() {
            _bottomNavIndex = i;
          });

          if (i == 0) {
            // Vehicle List - on this page already
          } else if (i == 1) {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VBookingPage()));
          } else if (i == 2) {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyBookingPage()));
          }
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: kPrimaryColor,
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.white70,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.grid_view_outlined), label: 'Vehicle List'),
          BottomNavigationBarItem(icon: Icon(Icons.add), label: 'Booked Vehicle'),
          BottomNavigationBarItem(icon: Icon(Icons.calendar_today_outlined), label: 'My Booking'),
        ],
      ),
    );
  }
  
  // --- NEW: Tab Selection Widget (Corrected logic for 'My Calendar' to be selected) ---
  Widget _buildTabSelection() {
    return Container(
      margin: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kBackgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _tabButton('Super Calendar', false), // This page is acting as 'My Calendar'
          _tabButton('My Calendar', true),      
        ],
      ),
    );
  }

  Widget _tabButton(String text, bool isSelected) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          // Add navigation logic here if needed
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? kPrimaryColor : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: kPrimaryColor, width: isSelected ? 0 : 1),
          ),
          child: Center(
            child: Text(
              text,
              style: TextStyle(
                color: isSelected ? Colors.white : kPrimaryColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --- NEW: Widget to build the booking details section ---
  Widget _buildBookingDetails() {
    if (_selectedDate == null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: const Text('Select a date on the calendar to view bookings.', style: TextStyle(color: Colors.black54)),
      );
    }
    
    final dateTitle = DateFormat('dd/MM/yyyy').format(_selectedDate!);
    final details = _bookingsForSelectedDate;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(
              dateTitle,
              style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2E3A59), fontSize: 16),
            ),
          ),
          const SizedBox(height: 12),
          if (details != null && details.isNotEmpty)
            ...details.map((b) {
              final isHoliday = b.status == 'HOLIDAY';
              
              if (isHoliday) {
                return const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'PUBLIC HOLIDAY',
                    style: TextStyle(color: kWarning, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                );
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kBorder),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Booking ID: ${b.bookingId}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.black54)), 
                            const SizedBox(height: 4),
                            // Assuming 'name' and 'department' would come from a separate user lookup
                            Text('Vehicle: ${b.vehicleModel} (${b.vehiclePlate})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            Text('Pax: ${b.pax}', style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14)),
                            const SizedBox(height: 6),
                            Text('Purpose: ${b.purpose}', style: const TextStyle(fontWeight: FontWeight.w600)), 
                            const SizedBox(height: 4),
                            Text('Pick-Up: ${b.pickupLocation}', style: const TextStyle(color: Colors.black54)),
                            Text('Return: ${b.returnLocation}', style: const TextStyle(color: Colors.black54)),
                            const SizedBox(height: 6),
                            Text(
                              'Time: ${DateFormat('hh:mm a').format(b.pickupDateTime)} - ${DateFormat('hh:mm a').format(b.returnDateTime)}', 
                              style: const TextStyle(color: Colors.black87)
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _statusColor(b.status), // Use dynamic status color
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(b.status, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      )
                    ],
                  ),
                ),
              );
            })
          else
            const Text('No bookings for this date', style: TextStyle(color: Colors.black54)),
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
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF2E3A59))),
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
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: days
          .map(
            (d) => Expanded(
              child: Center(
                child: Text(
                  d,
                  style: const TextStyle(color: Color(0xFF8B97A6), fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _monthGrid(DateTime month) {
    if (_isLoading && _bookingsByDay.isEmpty) {
      // Show loading indicator while the data for the month is being fetched
      return const Center(child: CircularProgressIndicator(color: kPrimaryColor));
    }
    
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday % 7;
    final totalCells = ((firstWeekday + daysInMonth + 6) ~/ 7) * 7;

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: totalCells,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7, crossAxisSpacing: 8, mainAxisSpacing: 8),
      itemBuilder: (_, i) {
        final day = i - firstWeekday + 1;
        if (day < 1 || day > daysInMonth) {
          return const SizedBox();
        }
        final isSelected = _selectedDate != null
            && _selectedDate!.year == month.year
            && _selectedDate!.month == month.month
            && _selectedDate!.day == day;

        // Use the actual fetched bookings
        final bookingsForDay = _bookingsByDay[day];

        // Check the status of the bookings for the day
        final hasBookings = bookingsForDay != null && bookingsForDay.isNotEmpty;
        final isHoliday = bookingsForDay?.any((b) => b.status == 'HOLIDAY') ?? false;
        final isApproved = bookingsForDay?.any((b) => b.status == 'APPROVED') ?? false;
        final isPending = bookingsForDay?.any((b) => b.status == 'PENDING') ?? false;
        final isRejected = bookingsForDay?.any((b) => b.status == 'REJECTED') ?? false;


        Color backgroundColor = Colors.transparent;
        Color borderColor = kBorder;
        double borderWidth = 1.25;
        Color textColor = const Color(0xFF2E3A59);

        if (isSelected) {
          backgroundColor = kPrimaryColor;
          borderColor = kPrimaryColor;
          borderWidth = 1.25;
          textColor = Colors.white;
        } else if (isHoliday) {
          borderColor = kWarning; // Holiday/Canceled/Rejected color
          borderWidth = 2.6;
        } 
        else if (hasBookings) {
          // Prioritize colors: Rejected > Approved > Pending
          if (isRejected) {
             borderColor = kRejected;
          } else if (isApproved) {
             borderColor = kApproved;
          } else if (isPending) {
             borderColor = kPending;
          }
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
            child: Text(
              '$day',
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      },
    );
  }

  double _calendarHeightForPage(BuildContext context, {bool compact = false}) {
    final month = _monthForPage(_pageController.hasClients ? _pageController.page?.round() ?? 120 : 120);
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday % 7;
    final rows = ((firstWeekday + daysInMonth + 6) ~/ 7);

    final screenW = MediaQuery.of(context).size.width;
    final availableWidth = screenW - 48;
    final totalCrossSpacing = 8.0 * (7 - 1);
    final cellWidth = (availableWidth - totalCrossSpacing) / 7.0;
    final cellHeight = cellWidth * 0.87;

    final headerHeight = compact ? 40.0 : 44.0;
    final weekHeaderHeight = compact ? 24.0 : 28.0;
    final verticalGaps = (compact ? 6.0 : 8.0) + (compact ? 6.0 : 8.0);
    final gridSpacing = 8.0 * (rows > 0 ? (rows - 1) : 0);
    final containerVerticalPadding = 16.0 + 20.0;
    final totalHeight = headerHeight + weekHeaderHeight + verticalGaps + (rows * cellHeight) + gridSpacing + containerVerticalPadding + 6.0;

    final maxHeight = 480.0;
    return totalHeight.clamp(300.0, maxHeight);
  }
}