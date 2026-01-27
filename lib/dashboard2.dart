import 'package:flutter/material.dart';
import 'Vbooking.dart';
import 'myBooking2.dart';
import 'dashboard.dart'; 
import 'AppDash.dart'; // Import AppDash for Approver role
import 'DriDash.dart'; // NEW: Import DriDash for Driver role
import 'package:firebase_auth/firebase_auth.dart'; // Import for role checking

// --- COLORS UPDATED TO FOLLOW GUIDELINES ---
const Color kPrimaryBlue = Color(0xFF007DC5);
const Color kAccentColor = Color(0xFF8DC63E);

class Dashboard2Screen extends StatefulWidget {
  const Dashboard2Screen({super.key});

  @override
  _Dashboard2ScreenState createState() => _Dashboard2ScreenState();
}

class _Dashboard2ScreenState extends State<Dashboard2Screen> {
  // MODIFIED: Start at index 1 for 'Vehicle', as it's the current page
  int _selectedIndex = 1;

  final List<Map<String, String>> vehicleData = [
    {
      'model': 'Toyota Alphard',
      'plateNumber': 'BNM7729',
      'image': 'assets/car1.jpg',
      'color': 'Metallic Black',
      'pax': '7 Seater',
    },
    {
      'model': 'Toyota Camry',
      'plateNumber': 'VNH6542',
      'image': 'assets/car2.jpg',
      'color': 'Glittering Brown',
      'pax': '5 Seater',
    },
    {
      'model': 'Toyota Hiace',
      'plateNumber': 'WWJ6735', // This is the dummy unavailable van
      'image': 'assets/van1.jpg',
      'color': 'Solid White',
      'pax': '10 Seater',
    },
    {
      'model': 'Nissan Urvan',
      'plateNumber': 'BRU4484',
      'image': 'assets/van2.jpg',
      'color': 'Diamond White',
      'pax': '14 Seater',
    },
    {
      'model': 'Hino S\'elega',
      'plateNumber': 'ABC4567',
      'image': 'assets/bus.jpg',
      'color': 'Pearl White',
      'pax': '44 Seater',
    },
  ];

  // Function to show the vehicle details pop-up
  void _showVehicleDetailsDialog(BuildContext context, Map<String, String> vehicle, bool isUnavailable) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.0)),
          contentPadding: EdgeInsets.zero,
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20.0),
                    topRight: Radius.circular(20.0),
                  ),
                  child: Opacity( // MODIFIED: Use Opacity to fade the image
                    opacity: isUnavailable ? 0.6 : 1.0,
                    child: Image.asset(
                      vehicle['image']!,
                      height: 180,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return const SizedBox(
                          height: 180,
                          child: Icon(Icons.directions_car_filled, size: 80, color: Colors.grey),
                        );
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title now shows the vehicle model
                      Text(
                        vehicle['model']!,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 22,
                          color: isUnavailable ? Colors.grey.shade700 : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Model name now includes the plate number
                      _buildDetailRow(Icons.directions_car, 'Model', '${vehicle['model']!} (${vehicle['plateNumber']!})'),
                      const SizedBox(height: 10),
                      _buildDetailRow(Icons.color_lens, 'Color', vehicle['color']!),
                      const SizedBox(height: 10),
                      _buildDetailRow(Icons.people, 'Capacity', vehicle['pax']!),
                      
                      if (isUnavailable) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'This vehicle is temporarily unavailable for booking.',
                          style: TextStyle(color: Color(0xFF555555), fontWeight: FontWeight.bold),
                        ),
                      ]
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            // Conditionally disable or change the "Book" button
            TextButton(
              onPressed: isUnavailable ? null : () {
                Navigator.of(context).pop();
                // FIX 1: Corrected MaterialPageRoute syntax (missing builder)
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VBookingPage( // <-- ADDED builder
                      preSelectedPlate: vehicle['plateNumber']!,
                    ),
                  ),
                );
              },
              child: Text(
                'Book', 
                style: TextStyle(
                  color: isUnavailable ? Colors.grey : kAccentColor, 
                  fontWeight: FontWeight.bold
                )
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: const Text('Close', style: TextStyle(color: kPrimaryBlue, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  // Helper widget for a single row of detail in the dialog
  Widget _buildDetailRow(IconData icon, String title, String value) {
    return Row(
      children: [
        Icon(icon, color: kPrimaryBlue, size: 20),
        const SizedBox(width: 12),
        Text(
          '$title: ',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey[700]),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(color: Colors.grey[700]),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  // Bottom navigation bar handling (MODIFIED for 4 items)
  void _onItemTapped(int index) {
    if (_selectedIndex == index) return; // Do nothing if tapping the current screen

    // Only update state if index is not 0 (Home) or a new page we are navigating to.
    if (index != 0) {
      setState(() {
        _selectedIndex = index;
      });
    }

    if (index == 0) { // Home (Index 0) - FIX APPLIED HERE
      final currentUserEmail = FirebaseAuth.instance.currentUser?.email ?? '';
      Widget targetScreen;
      
      // Determine the correct Home dashboard based on the logged-in user's role
      if (currentUserEmail.startsWith("approver@")) {
        // Approver role
        targetScreen = const AppDash();
      } else if (currentUserEmail.startsWith("driver@")) {
        // FIX: Driver role now goes to dedicated DriDash
        targetScreen = const DriDash(); 
      } else {
        // Default to the regular user dashboard for others
        targetScreen = const DashboardScreen();
      }

      // Navigate to the correct home screen and clear the navigation stack
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => targetScreen),
        (Route<dynamic> route) => false, // Clear all routes below targetScreen
      );
      
    } else if (index == 2) { // Book Vehicle (Index 2)
      // Navigate to the unselected booking page
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const VBookingPage()),
      );
    } else if (index == 3) { // My Booking (Index 3)
      // Navigates to the approver/driver's booking list
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MyBooking2Page()),
      );
    }
    // index == 1 (Vehicle List) is the current page, and the page is not reloaded.
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: kPrimaryBlue,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () {
            // This is the App Bar back button, which is fine to pop the page
            Navigator.pop(context);
          },
        ),
        // AppBar title remains descriptive
        title: const Text("Vehicle List", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16.0),
        itemCount: vehicleData.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 1,
          crossAxisSpacing: 16.0,
          mainAxisSpacing: 16.0,
          childAspectRatio: 1.8, // Adjusted for single-column layout
        ),
        itemBuilder: (context, index) {
          final vehicle = vehicleData[index];
          final bool isUnavailable = vehicle['plateNumber'] == 'WWJ6735'; // Check for the specific van

          return AbsorbPointer( // Disable tap interaction if unavailable
            absorbing: isUnavailable,
            child: GestureDetector(
              onTap: () {
                _showVehicleDetailsDialog(context, vehicle, isUnavailable);
              },
              child: Card(
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16.0),
                  // Added a subtle grey border when unavailable
                  side: isUnavailable ? BorderSide(color: Colors.grey.shade400, width: 2) : BorderSide.none,
                ),
                elevation: 5,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Background Image
                    Opacity( // MODIFIED: Use Opacity to fade the image
                      opacity: isUnavailable ? 0.6 : 1.0,
                      child: Image.asset(
                        vehicle['image']!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Center(
                            child: Icon(Icons.directions_car_filled, size: 60, color: isUnavailable ? Colors.grey.shade400 : Colors.grey),
                          );
                        },
                      ),
                    ),
                    
                    // Plate Number Overlay
                    Positioned(
                      top: 12,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.65),
                          borderRadius: BorderRadius.circular(8.0),
                        ),
                        child: Text(
                          vehicle['plateNumber']!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                    
                    // Unavailable Tag at Bottom Right (Dark Gray)
                    if (isUnavailable)
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            // Dark gray background
                            color: Colors.grey.shade700, 
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(10.0),
                              bottomRight: Radius.circular(16.0),
                            ),
                          ),
                          child: const Text(
                            'UNAVAILABLE',
                            style: TextStyle(
                              color: Colors.white, 
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        items: const <BottomNavigationBarItem>[
          // NEW: Home Item (Index 0)
          BottomNavigationBarItem(
            icon: Icon(Icons.home_filled),
            label: 'Home',
          ),
          // MODIFIED: Vehicle Item (Index 1)
          BottomNavigationBarItem(
            icon: Icon(Icons.directions_car), // Changed icon
            label: 'Vehicle', // Changed label from 'Vehicle List'
          ),
          // Book Vehicle Item (Index 2, original index 1)
          BottomNavigationBarItem(
            icon: Icon(Icons.add),
            label: 'Book Vehicle', // Changed label for clarity
          ),
          // My Booking Item (Index 3, original index 2)
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today_outlined),
            label: 'My Booking',
          ),
        ],
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.white70,
        backgroundColor: kPrimaryBlue,
        type: BottomNavigationBarType.fixed, // Added to prevent item shifting
      ),
    );
  }
}