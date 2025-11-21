import 'package:flutter/material.dart';
import 'Vbooking.dart';
import 'MyBooking.dart'; // Import your MyBooking.dart
import 'dashboard2.dart'; // Import Dashboard2Page

// --- COLORS UPDATED & SYNCHRONIZED WITH MyBooking.dart ---
const Color kPrimaryColor = Color(0xFF007DC5);       // PERKESO's primary blue
const Color kBackgroundColor = Color(0xFFF5F5F5);   // Standard light gray background
const Color kApproved = Color(0xFF007DC5);     // Blue (matches primary)
const Color kPending = Color(0xFFF39F21);     // Mustard yellow
const Color kWarning = Color(0xFFA82525);     // Red for holiday/canceled/errors
const Color kBorder = Color(0xFFCFD6DE);

// --- MODIFIED: Helper function simplified to handle only required statuses ---
Color _statusColor(String status) {
  switch (status) {
    case 'PENDING':
      return kPending;
    case 'APPROVED':
      return kApproved;
    case 'HOLIDAY':
      return kWarning;
    // 'REJECTED' and 'COMPLETE' cases are removed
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

  // --- MODIFIED: Dummy data now only contains PENDING, APPROVED, and HOLIDAY statuses ---
  final Map<int, List<Map<String, String>>> bookingsByDay = {
    5: [
      {'plate': 'WPC1234', 'name': 'SHERA', 'department': 'Engineering', 'time': '10:00 AM – 3:00 PM', 'status': 'APPROVED', 'vehicle': 'Car'},
    ],
    9: [
      {'plate': 'VAN9988', 'name': 'SAMIR', 'department': 'HR', 'time': '2:00 PM – 5:00 PM', 'status': 'PENDING', 'vehicle': 'Van'},
    ],
    14: [
      {'plate': 'BUS1122', 'name': 'AMIRUL', 'department': 'Admin', 'time': '9:00 AM – 1:00 PM', 'status': 'APPROVED', 'vehicle': 'Bus'},
      {'plate': 'CAR7788', 'name': 'RIZAL', 'department': 'Admin', 'time': '2:00 PM – 4:00 PM', 'status': 'PENDING', 'vehicle': 'Car'},
    ],
    // Day 18 with 'REJECTED' status is removed
    // Day 20 with 'COMPLETE' status is removed
    25: [
      {'name': 'PUBLIC HOLIDAY', 'department': '', 'time': '', 'status': 'HOLIDAY', 'vehicle': ''},
    ],
  };

  static const _monthNames = <String>[
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  DateTime _monthForPage(int page) {
    final offset = page - 120;
    return DateTime(_baseMonth.year, _baseMonth.month + offset, 1);
  }

  DateTime? _selectedDate;
  List<Map<String, String>>? _bookingsForSelectedDate;

  int _bottomNavIndex = 0;
  // This variable was not used, but it's kept in case you have plans for it.
  // bool _hasUserSelectedBottomNav = false;

  void _onDateTapped(DateTime month, int day) {
    final selectedDate = DateTime(month.year, month.month, day);

    setState(() {
      _selectedDate = selectedDate;
      if (bookingsByDay.containsKey(day)) {
        _bookingsForSelectedDate = bookingsByDay[day];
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
        title: const Text('Vehicle', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
                    onPageChanged: (_) => setState(() {}),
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
              if (_selectedDate != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Text(
                          '${_selectedDate?.day}/${_selectedDate?.month}/${_selectedDate?.year}',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2E3A59), fontSize: 16),
                        ),
                      ),
                      if (_bookingsForSelectedDate != null &&
                          _bookingsForSelectedDate!.length == 1 &&
                          _bookingsForSelectedDate!.first['status'] == 'HOLIDAY') ...[
                        const Text(
                          'PUBLIC HOLIDAY',
                          style: TextStyle(color: kWarning, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ] else if (_bookingsForSelectedDate != null) ...[
                        ..._bookingsForSelectedDate!.map((b) {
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
                                        if ((b['plate'] ?? '').isNotEmpty)
                                          Text(b['plate'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                        const SizedBox(height: 6),
                                        Text(b['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                                        const SizedBox(height: 4),
                                        Text(b['department'] ?? '', style: const TextStyle(color: Colors.black54)),
                                        const SizedBox(height: 6),
                                        if (b['time'] != null && b['time']!.isNotEmpty)
                                          Text(b['time']!, style: const TextStyle(color: Colors.black87)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: _statusColor(b['status'] ?? ''),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(b['status'] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                  )
                                ],
                              ),
                            ),
                          );
                        }),
                      ] else ...[
                        const Text('No bookings for this date', style: TextStyle(color: Colors.black54)),
                      ],
                    ],
                  ),
                )
              else
                Container(),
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

        final bookingsForDay = bookingsByDay[day];

        // --- MODIFIED: Removed checks for 'REJECTED' and 'COMPLETE' ---
        final isHoliday = bookingsForDay?.any((b) => (b['status'] ?? '') == 'HOLIDAY') ?? false;
        final isApproved = bookingsForDay?.any((b) => (b['status'] ?? '') == 'APPROVED') ?? false;
        final isPending = bookingsForDay?.any((b) => (b['status'] ?? '') == 'PENDING') ?? false;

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
          borderColor = kWarning;
          borderWidth = 2.6;
        } 
        // --- MODIFIED: Simplified logic to only handle APPROVED and PENDING ---
        else if (isApproved || isPending) {
          borderColor = isApproved ? kApproved : kPending;
          borderWidth = 2.6;
        }
        // The 'else if (isRejected)' block has been removed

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