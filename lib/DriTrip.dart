// DriTrip.dart

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart'; 
// NEW: For fetching user details from Firebase
import 'package:cloud_firestore/cloud_firestore.dart'; 
// Assume these packages are added to your pubspec.yaml
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'dart:io' show Platform; // For platform-specific map URL


// --- Re-using brand guidelines for consistency ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kRejectColor = Color(0xFFdc3545); // For Emergency
const Color kApproveColor = Color(0xFF28a745); // For Call/Online Status
const Color kCompletedColor = Color(0xFF17a2b8); 

// Mock data for the map view's current location/status
const String kDriverStatusText = "You're ready for trip.";

// Re-implement or import DriverActions (RESTORED to use url_launcher)
class DriverActions {
  static const String adminPhoneNumber = '0322221111';

  static Future<void> callNumber(String phoneNumber) async {
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    if (await canLaunchUrl(launchUri)) { 
      await launchUrl(launchUri);
    } else {
      // ignore: avoid_print
      print('Could not launch $phoneNumber');
    }
  }

  static Future<void> callRequester(String phoneNumber) async {
    await callNumber(phoneNumber);
  }

  static Future<void> callAdmin() async {
    await callNumber(adminPhoneNumber);
  }
}

// ENUM to define the stages of the trip for button/map logic
enum TripStage {
  enRouteToPickup,
  arrivedAtPickup,
  enRouteToDestination,
  arrivedAtDestination,
  completed,
}


// [FIX] Converted to StatefulWidget to manage trip state and map controller
class DriTripPage extends StatefulWidget {
  final Map<String, dynamic> tripDetails;

  const DriTripPage({super.key, required this.tripDetails});

  @override
  State<DriTripPage> createState() => _DriTripPageState();
}

class _DriTripPageState extends State<DriTripPage> {
  
  // RESTORED: Map Controller
  GoogleMapController? _mapController; 
  // [MODIFIED] Start the trip at the 'arrivedAtPickup' stage
  TripStage _currentTripStage = TripStage.arrivedAtPickup; 

  // NEW: State for dynamically fetched requester name
  String _requesterName = 'Loading...';

  // RESTORED: LatLng Coordinates
  // --- DUMMY COORDINATES (Replace with actual geocoding of pickup/destination strings) ---
  final LatLng _initialPosition = const LatLng(3.1419, 101.6938); // Start/Driver's Location
  final LatLng _pickupCoords = const LatLng(3.1390, 101.6869); // Pickup Location
  final LatLng _destinationCoords = const LatLng(3.1500, 101.7100); // Final Destination

  @override
  void initState() {
    super.initState();
    // [MODIFIED] Initial state is now set to 'arrivedAtPickup' 
    _fetchRequesterName(); // NEW: Fetch requester name on load
  }

  @override
  void dispose() {
    // RESTORED: Dispose map controller
    _mapController?.dispose();
    super.dispose();
  }
  
  // NEW: Fetch requester name from Firebase User ID
  Future<void> _fetchRequesterName() async {
    final userId = widget.tripDetails['userId'];

    if (userId == null || userId.toString().isEmpty) {
      // Fallback to the requester field if userId is missing
      if (mounted) setState(() => _requesterName = widget.tripDetails['requester'] ?? 'N/A');
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance.collection('user').doc(userId).get();
      
      if (doc.exists && mounted) {
        final data = doc.data();
        setState(() {
          // Prioritize 'name', then 'username', then fallback to the user document ID
          _requesterName = data?['name'] ?? data?['username'] ?? doc.id;
        });
      } else if (mounted) {
         // Fallback to original requester field if user doc is missing
         setState(() => _requesterName = widget.tripDetails['requester'] ?? userId); 
      }
    } catch (e) {
      // ignore: avoid_print
      print('Error fetching requester name in DriTripPage: $e');
      if (mounted) setState(() => _requesterName = widget.tripDetails['requester'] ?? 'N/A');
    }
  }


  // RESTORED: Utility to launch WhatsApp
  Future<void> _launchWhatsApp(String phoneNumber, String message) async {
    String whatsappNumber = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    if (whatsappNumber.startsWith('0')) {
        whatsappNumber = '6$whatsappNumber';
    } else if (!whatsappNumber.startsWith('6') && whatsappNumber.length == 9) {
        whatsappNumber = '60$whatsappNumber';
    } else if (whatsappNumber.length == 10 && whatsappNumber.startsWith('1')) {
        whatsappNumber = '60$whatsappNumber';
    }

    final Uri url = Uri.parse("https://wa.me/$whatsappNumber?text=${Uri.encodeComponent(message)}");
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      // ignore: avoid_print
      print('Could not launch WhatsApp for $whatsappNumber');
    }
  }

  // Emergency Call Action (Remains the same, uses the RESTORED DriverActions.callAdmin)
  void _handleEmergency(BuildContext context) {
    DriverActions.callAdmin();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Calling Emergency Admin Line (0322221111)')),
    );
  }

  // =========================================================
  // NEW/MODIFIED: NAVIGATION LAUNCHERS
  // =========================================================

  // Helper to launch Waze for navigation
  Future<void> _launchWaze(LatLng target) async {
    final String lat = target.latitude.toString();
    final String lng = target.longitude.toString();
    // Use the ll parameter for coordinates and navigate=yes to start immediately
    final String wazeUrl = 'waze://?ll=$lat,$lng&navigate=yes';
    final Uri wazeUri = Uri.parse(wazeUrl);

    if (await canLaunchUrl(wazeUri)) {
      await launchUrl(wazeUri, mode: LaunchMode.externalApplication);
    } else {
      // Fallback for when Waze is not installed
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Waze app not found. Please select Google Maps or install Waze.')),
      );
    }
  }

  // Helper to launch Google Maps (or Apple Maps on iOS) for navigation
  Future<void> _launchGoogleMaps_PlatformSpecific(LatLng target) async {
    final String lat = target.latitude.toString();
    final String lng = target.longitude.toString();
    
    String url = '';
    if (Platform.isAndroid) {
      // Google Maps navigation deep link: d for driving
      url = 'google.navigation:q=$lat,$lng&mode=d'; 
    } else if (Platform.isIOS) {
      // iOS Apple Maps navigation deep link: dirflg=d for driving
      url = 'maps://?daddr=$lat,$lng&dirflg=d'; 
    } else {
      // Web Fallback
      url = 'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving';
    }

    final Uri launchUri = Uri.parse(url);

    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri, mode: LaunchMode.externalApplication);
    } else {
      // ignore: avoid_print
      print('Could not launch map app for navigation.');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not start navigation. Please ensure a map app is installed.')),
      );
    }
  }

  // Modal to let the driver choose the navigation app
  void _showNavigationOptions(LatLng target, String destinationName) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text('Choose Navigation App', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kPrimaryColor)),
              const SizedBox(height: 8),
              Text('Destination: $destinationName', style: const TextStyle(fontSize: 16, color: Colors.black87)),
              const Divider(),
              
              // Waze Option
              ListTile(
                leading: const Icon(Icons.near_me_rounded, color: Colors.blue),
                title: const Text('Waze', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Start turn-by-turn navigation in Waze.'),
                onTap: () {
                  Navigator.pop(context);
                  _launchWaze(target);
                },
              ),
              
              // Google Maps Option
              ListTile(
                leading: const Icon(Icons.map_rounded, color: Colors.green),
                title: const Text('Google Maps / Apple Maps', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Start navigation in ${Platform.isIOS ? 'Apple Maps' : 'Google Maps'}.'),
                onTap: () {
                  Navigator.pop(context);
                  _launchGoogleMaps_PlatformSpecific(target);
                },
              ),
              
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  // =========================================================

  // [MODIFIED] Main button logic handler
  void _handleMainAction() {
    final String destination = widget.tripDetails['destination'] ?? 'N/A';
    
    setState(() {
      switch (_currentTripStage) {
        
        case TripStage.arrivedAtPickup:
          // Action: Driver confirms arrival at pickup
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Status updated: Arrived at Pickup!')),
          );
          // Next state: Start trip to final destination
          _currentTripStage = TripStage.enRouteToDestination;
          break;
        case TripStage.enRouteToDestination:
          // Action: Show navigation options to final destination
          // MODIFIED: Call modal sheet here
          _showNavigationOptions(_destinationCoords, destination); 
          // After the driver selects, they will be taken to the map app.
          // The state transition happens logically *after* they confirm they are navigating.
          // For simplicity/UX, we transition the state right after launching the chooser.
          _currentTripStage = TripStage.arrivedAtDestination;
          break;
        case TripStage.arrivedAtDestination:
          // Action: Complete the trip
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Trip Completed! Navigating back...')),
          );
          _currentTripStage = TripStage.completed;
          // In a real app, you would pop to the root/history page after confirming completion
          Navigator.pop(context); 
          break;
        case TripStage.completed:
          // Should not happen, but for safety
          break;
        
        default:
          break;
      }
    });
  }

  // [MODIFIED] Helper to get button text and color based on current stage
  Map<String, dynamic> _getMainButtonDetails() {
    switch (_currentTripStage) {
      case TripStage.enRouteToPickup:
      case TripStage.arrivedAtPickup: // New effective starting state
        return {'text': 'ARRIVED AT PICKUP', 'color': Colors.blueGrey};
      case TripStage.enRouteToDestination:
        return {'text': 'LAUNCH NAVIGATION TO DESTINATION', 'color': kApproveColor};
      case TripStage.arrivedAtDestination:
        return {'text': 'ARRIVED AT DESTINATION / COMPLETE TRIP', 'color': kCompletedColor};
      case TripStage.completed:
        return {'text': 'TRIP COMPLETED', 'color': Colors.grey};
    }
  }


  @override
  Widget build(BuildContext context) {
    final String destination = widget.tripDetails['destination'] ?? 'N/A';
    // MODIFIED: Use the state variable for the requester name
    final String requester = _requesterName; 
    final String pickupLocation = widget.tripDetails['pickupLocation'] ?? 'N/A';
    // final String returnLocation = widget.tripDetails['returnLocation'] ?? 'N/A'; // No longer needed for display
    final String requesterPhone = widget.tripDetails['requesterPhone'] ?? 'N/A';
    
    final buttonDetails = _getMainButtonDetails();
    
    return Scaffold(
      body: Stack(
        children: [
          // 1. Google Map View (RESTORED)
          Positioned.fill(
            child: GoogleMap(
              mapType: MapType.normal,
              initialCameraPosition: CameraPosition(
                target: _initialPosition,
                zoom: 14.0,
              ),
              onMapCreated: (GoogleMapController controller) {
                _mapController = controller;
              },
              // Add markers for pickup and destination
              markers: {
                Marker(
                  markerId: const MarkerId('pickup'),
                  position: _pickupCoords,
                  infoWindow: InfoWindow(title: 'Pickup: $pickupLocation'),
                  icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
                ),
                Marker(
                  markerId: const MarkerId('destination'),
                  position: _destinationCoords,
                  infoWindow: InfoWindow(title: 'Destination: $destination'),
                  icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
                ),
              },
              // Add other map configurations as needed (e.g., polyline for route)
            ),
          ),

          // 2. AppBar like status bar on top of the map
          // (Keeping the placeholder for the transparent status bar overlay)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AppBar(
              backgroundColor: Colors.transparent, // Transparent background
              elevation: 0,
              automaticallyImplyLeading: false,
              toolbarHeight: 0, // Zero height for the toolbar part
            )
          ),
          
          // 3. Bottom Card (Mimicking the image's bottom section)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.only(top: 20),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 10,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status/Online Switch (from image)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: kApproveColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              kDriverStatusText,
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ],
                        ),
                        // Back/Close Button
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 30),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 20, thickness: 1),
                  
                  // Quick Action Icons (Removed 4 button at top section as requested, using just empty row here)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        // Quick action buttons are removed as requested.
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  // Trip Details and Action Buttons
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentTripStage == TripStage.arrivedAtDestination 
                            ? 'Trip Drop-off Details' 
                            : 'Trip Details',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: kPrimaryColor),
                        ),
                        const SizedBox(height: 10),
                        
                        // Destination and Passenger
                        _buildInfoRowWithIcon(Icons.flag_circle, 'Final Destination', destination),
                        _buildInfoRowWithIcon(Icons.person, 'Passenger Name', requester),
                        
                        const SizedBox(height: 15),

                        // Pickup and Destination (Full Detail)
                        const Text(
                          'Route:',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Colors.black87),
                        ),
                        _buildRouteInfo(Icons.arrow_circle_up_rounded, 'Pick Up', pickupLocation, Colors.green),
                        // [FIXED] Drop Off is correctly set to 'destination'
                        _buildRouteInfo(Icons.arrow_circle_down_rounded, 'Drop Off', destination, Colors.red),
                        
                        const SizedBox(height: 20),

                        // Action Buttons (Call, Message, Emergency)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // 1. Message (WhatsApp)
                            _buildActionPill(
                              Icons.message_rounded, 
                              'Message', 
                              Colors.teal, 
                              () => _launchWhatsApp(
                                requesterPhone, 
                                'Hello $requester, this is your driver. I am currently ${_currentTripStage == TripStage.enRouteToPickup ? 'heading to your pickup location.' : 'en route to your final destination.'}'
                              ),
                            ),
                            
                            // 2. Call
                            _buildActionPill(
                              Icons.phone_in_talk_rounded, 
                              'Call', 
                              kApproveColor, 
                              () => DriverActions.callRequester(requesterPhone),
                            ),
                            
                            // 3. Emergency
                            _buildActionPill(
                              Icons.warning_rounded, 
                              'Emergency', 
                              kRejectColor, 
                              () => _handleEmergency(context),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // Bottom Button (Contextual based on TripStage)
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _currentTripStage == TripStage.completed ? null : _handleMainAction,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: buttonDetails['color'] as Color,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(buttonDetails['text'] as String, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Helper for generic trip info rows 
  Widget _buildInfoRowWithIcon(IconData icon, String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: kPrimaryColor),
          const SizedBox(width: 10),
          Text(
            '$title: ',
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: value == 'Loading...' ? Colors.grey : Colors.black54,
                fontStyle: value == 'Loading...' ? FontStyle.italic : FontStyle.normal,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
  
  // Helper for route info 
  Widget _buildRouteInfo(IconData icon, String label, String location, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: color),
                ),
                Text(
                  location,
                  style: const TextStyle(fontSize: 16, color: Colors.black87),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
                if (label == 'Pick Up') const SizedBox(height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Helper for action buttons (Call/Message/Emergency)
  Widget _buildActionPill(IconData icon, String label, Color color, VoidCallback onPressed) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0),
        child: OutlinedButton.icon(
          icon: Icon(icon, size: 18),
          label: Text(label),
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            side: BorderSide(color: color),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
      ),
    );
  }

  // Helper for the quick action buttons on the bottom sheet (kept as an empty placeholder row in build method)
  Widget _buildQuickActionButton(IconData icon, String label, VoidCallback onPressed) {
    return InkWell(
      onTap: onPressed,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: Colors.black87),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}