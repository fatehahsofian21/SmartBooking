import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart'; 
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:intl/intl.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'dart:io' show Platform; // For platform-specific map URL
// For JSON decoding
// FOR ACTUAL API CALLS: In a real app, you must add 'http: ^0.13.0' (or latest) to pubspec.yaml
// import 'package:http/http.dart' as http; 

// The API Key provided by the user
const String kGoogleMapsApiKey = 'AIzaSyCARTrKnNBreG5gSj6ObaatLEaxZ9a0rekoi'; 

// --- Re-using brand guidelines for consistency ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kRejectColor = Color(0xFFdc3545); // For Emergency
const Color kApprovedColor = kPrimaryColor; 
const Color kCompletedColor = Color(0xFF28a745); 

// Status text is dynamic
const String kDriverStatusText = "Loading Trip Data...";


// =========================================================
// NEW: Placeholder Class for Google Maps Platform API Logic
// =========================================================
class GoogleApiHelper {
  static const double arrivalDistanceThresholdMeters = 50.0;

  // Function to simulate Geocoding API call (Address String -> LatLng)
  static Future<LatLng?> geocodeAddress(String address, String apiKey) async {
    // NOTE: This function SIMULATES a successful API call.
    
    // Hardcoded LatLngs based on the image's geographical region (Putrajaya, Malaysia)
    const LatLng simulatedPickup = LatLng(2.9234, 101.6558); // Near PICC/Convention Centre
    const LatLng simulatedDestination = LatLng(2.9340, 101.6970); // A different spot in Putrajaya
    
    await Future.delayed(const Duration(milliseconds: 100)); // Simulate network delay
    
    // Check for the known destination address in the image
    if (address.contains('Pusat Konvensyen Antarabangsa Putrajaya') || address.contains('Menara Perkeso')) {
       return simulatedDestination; 
    } else {
       // Assuming any other address (like a missing pickup address in the provided crop) is the pickup point
       return simulatedPickup; 
    }
  }
  
  // Function to simulate distance calculation via Google Distance Matrix API
  static Future<bool> isDriverAtLocation({
    required LatLng driverLocation, 
    required LatLng targetLocation, 
    required String apiKey
  }) async {
    // NOTE: This function SIMULATES a successful Distance Matrix API call.
    // It returns TRUE if the simulated driver location matches the target (pickup) location.
    
    await Future.delayed(const Duration(milliseconds: 100)); // Simulate network delay
    
    // Check if the current location is exactly the pickup location
    const double tolerance = 0.00001; 
    return (driverLocation.latitude - targetLocation.latitude).abs() < tolerance && 
           (driverLocation.longitude - targetLocation.longitude).abs() < tolerance;
  }
}
// =========================================================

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

enum TripStage {
  enRouteToPickup, 
  arrivedAtPickup,
  enRouteToDestination,
  arrivedAtDestination,
  completed,
}


class DriTripPage extends StatefulWidget {
  final Map<String, dynamic> tripDetails;

  const DriTripPage({super.key, required this.tripDetails});

  @override
  State<DriTripPage> createState() => _DriTripPageState();
}

class _DriTripPageState extends State<DriTripPage> {
  
  GoogleMapController? _mapController; 
  TripStage _currentTripStage = TripStage.enRouteToPickup; 
  String _requesterName = 'Loading...';
  String _currentDriverStatusText = kDriverStatusText; 

  LatLng? _pickupCoords; 
  LatLng? _destinationCoords; 
  
  LatLng _currentLocation = const LatLng(3.1419, 101.6938); 

  @override
  void initState() {
    super.initState();
    _fetchRequesterName(); 
    _initDriverLocationAndCheckArrival(); 
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }
  
  // =========================================================
  // Location Initialization, Geocoding & API Check
  // =========================================================
  Future<void> _initDriverLocationAndCheckArrival() async {
    // --- STEP 1: Get Geocoded LatLngs from Address Strings (Uses API Key) ---
    // The image doesn't show the pickup address, so we use a placeholder or assume it's also in tripDetails
    // Prefer effective fields when provided (return leg / ONGOING)
    final String pickupAddress = widget.tripDetails['effectivePickupLocation'] ?? widget.tripDetails['pickupLocation'] ?? 'Pickup Address Placeholder';
    final String destinationAddress = widget.tripDetails['effectiveDestination'] ?? widget.tripDetails['destination'] ?? 'N/A';

    final pickup = await GoogleApiHelper.geocodeAddress(pickupAddress, kGoogleMapsApiKey);
    final destination = await GoogleApiHelper.geocodeAddress(destinationAddress, kGoogleMapsApiKey);
    
    // --- STEP 2: Update State with Geocoded LatLngs ---
    if (mounted) {
      setState(() {
        _pickupCoords = pickup;
        _destinationCoords = destination;
      });
    }

    if (_pickupCoords == null || _destinationCoords == null) {
      if (mounted) {
        setState(() {
          _currentDriverStatusText = "ERROR: Could not get LatLngs (Geocoding API failed).";
        });
      }
      return;
    }


    // --- STEP 3: Get Real GPS Location (Simulated) & Assume Arrival ---
    // Simulating driver is AT pickup location, as requested
    if (mounted) {
       setState(() {
         _currentLocation = _pickupCoords!; 
       });
    }
    
    // Move map camera to the current (simulated) driver location
    _mapController?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: _currentLocation, zoom: 16.0),
      ),
    );

    // --- STEP 4: Use Google Maps API (Distance Matrix) to Check Arrival ---
    TripStage nextStage;
    
    final bool hasArrived = await GoogleApiHelper.isDriverAtLocation(
      driverLocation: _currentLocation, 
      targetLocation: _pickupCoords!, 
      apiKey: kGoogleMapsApiKey,
    );

    if (hasArrived) {
      nextStage = TripStage.arrivedAtPickup;
      _currentDriverStatusText = "Arrived at Pickup.";
    } else {
      nextStage = TripStage.enRouteToPickup;
      _currentDriverStatusText = "En Route to Pickup.";
    }

    // --- STEP 5: Final State Transition & Firebase Update ---
    if (mounted) {
      setState(() {
        _currentTripStage = nextStage;
      });
    }
    
    // FIXED: Ensure initial status is written immediately after successful geocoding
    _updateTripStatusInFirebase(_currentTripStage);
  }

  // =========================================================

  Future<void> _fetchRequesterName() async {
    final userId = widget.tripDetails['userId'];
    if (userId == null || userId.toString().isEmpty) {
      if (mounted) setState(() => _requesterName = widget.tripDetails['requester'] ?? 'N/A');
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance.collection('user').doc(userId).get();
      if (doc.exists && mounted) {
        final data = doc.data();
        setState(() {
          _requesterName = data?['name'] ?? data?['username'] ?? doc.id;
        });
      } else if (mounted) {
         setState(() => _requesterName = widget.tripDetails['requester'] ?? userId); 
      }
    } catch (e) {
      // ignore: avoid_print
      print('Error fetching requester name in DriTripPage: $e');
      if (mounted) setState(() => _requesterName = widget.tripDetails['requester'] ?? 'N/A');
    }
  }

  // FIREBASE STATUS UPDATE IMPLEMENTATION (MODIFIED TO UPDATE ALL THREE LOCATIONS ON COMPLETE)
  Future<void> _updateTripStatusInFirebase(TripStage stage) async {
    // Ensure the key is consistently extracted from the data, preferring bookingId
    final String bookingId = widget.tripDetails['bookingId'] ?? widget.tripDetails['docId'] ?? 'NO_BOOKING_ID';

    if (bookingId == 'NO_BOOKING_ID') {
      // ignore: avoid_print
      print('Error: Cannot update trip status. bookingId/docId is missing.');
      return;
    }

    // Driver status will be 'enRouteToPickup', 'arrivedAtPickup', etc.
    final String driverStatus = stage.toString().split('.').last; 
    final String? requesterId = widget.tripDetails['userId']; // Get the user who made the booking
    // Get the driver's UserID from the trip details
    final String? assignedDriverId = widget.tripDetails['assignedDriver'];

    // Push structured trip info (no coordinates) so trip_status shows human-friendly fields
    final statusMap = {
      'status': driverStatus,
      // general last update time
      'timestamp': FieldValue.serverTimestamp(),
      // dedicated timestamp for this status change
      'statusTimestamp': FieldValue.serverTimestamp(),
      'bookingId': bookingId,
      'assignedDriver': assignedDriverId,
      // FIX: Use effective pickup location and time for the current segment from the enhanced data
      'pickupLocation': widget.tripDetails['effectivePickupLocation'] ?? widget.tripDetails['pickupLocation'] ?? '', 
      'pickupDateTime': widget.tripDetails['effectivePickupDateTime'] ?? widget.tripDetails['pickupDateTime'],
      // FIX: Use effective destination (which is the dropOff for the current segment)
      'destination': widget.tripDetails['effectiveDestination'] ?? widget.tripDetails['destination'] ?? '', 
      'dropOffLocation': widget.tripDetails['returnLocation'] ?? widget.tripDetails['dropOffLocation'] ?? '', // Original return location
      'returnDateTime': widget.tripDetails['returnDateTime'],
    };

    try {
      // Explicitly log the start of the attempt
      // ignore: avoid_print
      print('Attempting to write to Firestore: trip_status/$bookingId with status $driverStatus');

      // 1. Update the 'trip_status' collection (Driver's real-time tracking)
      await FirebaseFirestore.instance
          .collection('trip_status')
          .doc(bookingId)
          .set(statusMap, SetOptions(merge: true)); 
      
      // Explicitly log the success for driver status
      // ignore: avoid_print
      print('SUCCESS: Firebase trip_status updated for $bookingId: $driverStatus');


      // 2. ⭐ Update booking documents depending on whether this was the 'go' or 'return' completion ⭐
      if (stage == TripStage.completed) {
          // Determine return/pickup times from tripDetails
          DateTime? pickupDT;
          DateTime? returnDT;
          try {
            if (widget.tripDetails['pickupDateTime'] is Timestamp) {
              pickupDT = (widget.tripDetails['pickupDateTime'] as Timestamp).toDate();
            } else if (widget.tripDetails['pickupDateTime'] is String) {
              pickupDT = DateTime.tryParse(widget.tripDetails['pickupDateTime']);
            }

            if (widget.tripDetails['returnDateTime'] is Timestamp) {
              returnDT = (widget.tripDetails['returnDateTime'] as Timestamp).toDate();
            } else if (widget.tripDetails['returnDateTime'] is String) {
              returnDT = DateTime.tryParse(widget.tripDetails['returnDateTime']);
            }
          } catch (e) {
            // ignore parsing errors
          }

          // Helper: check if return is scheduled and in the future (or same day later time)
          bool hasReturnPending = false;
          if (returnDT != null) {
            final now = DateTime.now();
            // If return is after now, it's pending; if same day but later time, also pending
            // This is a simplified check. A more robust check should consider if pickupTripCompleted is already true.
            if (returnDT.isAfter(now)) hasReturnPending = true;
          }

          // We will track per-booking flags: 'pickupTripCompleted' and 'returnTripCompleted'
          final requesterUpdate = <String, dynamic>{
            'timestamp': FieldValue.serverTimestamp(),
            'statusTimestamp': FieldValue.serverTimestamp(),
          };
          final driverUpdate = <String, dynamic>{
            'timestamp': FieldValue.serverTimestamp(),
            'statusTimestamp': FieldValue.serverTimestamp(),
          };

          if (hasReturnPending && (widget.tripDetails['pickupTripCompleted'] != true)) {
            // This completion is the 'go' trip; mark pickup completed and set overall status to ONGOING
            requesterUpdate['pickupTripCompleted'] = true;
            requesterUpdate['pickupTripCompletedTimestamp'] = FieldValue.serverTimestamp();
            requesterUpdate['status'] = 'ONGOING';
            requesterUpdate['statusTimestamp'] = FieldValue.serverTimestamp();

            driverUpdate['pickupTripCompleted'] = true;
            driverUpdate['pickupTripCompletedTimestamp'] = FieldValue.serverTimestamp();
            driverUpdate['status'] = 'ONGOING';
            driverUpdate['statusTimestamp'] = FieldValue.serverTimestamp();

            // Notify user in-app
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Trip marked Ongoing — return trip pending on ${returnDT != null ? DateFormat('dd MMM yyyy (EEE) • h:mm a').format(returnDT) : 'N/A'}')),
              );
            }
          } else {
            // No return pending, or the first leg was already completed — mark fully completed
            // FIX: Set status to 'complete' as requested
            requesterUpdate['status'] = 'complete'; 
            requesterUpdate['statusTimestamp'] = FieldValue.serverTimestamp();
            requesterUpdate['pickupTripCompleted'] = true;
            requesterUpdate['pickupTripCompletedTimestamp'] = FieldValue.serverTimestamp();
            requesterUpdate['returnTripCompleted'] = true;
            requesterUpdate['returnTripCompletedTimestamp'] = FieldValue.serverTimestamp();

            // FIX: Set status to 'complete' as requested
            driverUpdate['status'] = 'complete'; 
            driverUpdate['statusTimestamp'] = FieldValue.serverTimestamp();
            driverUpdate['pickupTripCompleted'] = true;
            driverUpdate['pickupTripCompletedTimestamp'] = FieldValue.serverTimestamp();
            driverUpdate['returnTripCompleted'] = true;
            driverUpdate['returnTripCompletedTimestamp'] = FieldValue.serverTimestamp();

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Trip fully complete.')));
            }
          }

          // Also ensure the realtime `trip_status` document reflects the
          // overall booking state: 'ONGOING' when return is pending, or
          // 'complete' when fully finished. This keeps `trip_status` in
          // sync with the booking documents above.
          try {
            // FIX: Set status to 'complete' as requested
            // Note: the check for 'pickupTripCompleted' is needed to correctly transition from ongoing to complete
            final bool isFinalCompletion = !hasReturnPending || (hasReturnPending && (widget.tripDetails['pickupTripCompleted'] == true));
            final String tripStatusToWrite = isFinalCompletion ? 'complete' : 'ONGOING';
            
            await FirebaseFirestore.instance
                .collection('trip_status')
                .doc(bookingId)
                .set({
              'status': tripStatusToWrite,
              'statusTimestamp': FieldValue.serverTimestamp(),
              'timestamp': FieldValue.serverTimestamp(),
              'bookingId': bookingId,
            }, SetOptions(merge: true));

            // Append a simple statusHistory entry for auditing
            await FirebaseFirestore.instance
                .collection('trip_status')
                .doc(bookingId)
                .update({
              'statusHistory': FieldValue.arrayUnion([
                {
                  'status': tripStatusToWrite,
                  'timestamp': FieldValue.serverTimestamp(),
                }
              ])
            });

            // ignore: avoid_print
            print('SUCCESS: trip_status updated to $tripStatusToWrite for $bookingId');
          } catch (e) {
            // ignore: avoid_print
            print('WARNING: Failed to set trip_status state for $bookingId: $e');
          }

          // A. Update the Requester's booking subcollection
          if (requesterId != null && requesterId.isNotEmpty) {
              await FirebaseFirestore.instance
                  .collection('user')
                  .doc(requesterId)
                  .collection('bookings')
                  .doc(bookingId)
                  .update(requesterUpdate);
              // ignore: avoid_print
              print('SUCCESS: Requester booking status updated for $requesterId/$bookingId');
          } else {
              // ignore: avoid_print
              print('WARNING: Cannot update requester status. userId is missing in tripDetails.');
          }

          // B. Update the Driver's assigned_trip subcollection
          if (assignedDriverId != null && assignedDriverId.isNotEmpty) {
              await FirebaseFirestore.instance
                  .collection('user')
                  .doc(assignedDriverId)
                  .collection('assigned_trip')
                  .doc(bookingId)
                  .update(driverUpdate);
              // ignore: avoid_print
              print('SUCCESS: Driver assigned_trip status updated for $assignedDriverId/$bookingId');
          } else {
              // ignore: avoid_print
              print('WARNING: Cannot update driver assigned_trip status. assignedDriver is missing.');
          }
      }
      
    } on FirebaseException catch (e) {
      // IMPORTANT: Log any Firestore-specific error that prevents the write
      // ignore: avoid_print
      print('FIREBASE WRITE ERROR: Failed to update status for $bookingId: ${e.code}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Firebase Write FAILED: ${e.code}')),
        );
      }
    } catch (e) {
      // General error handling
      // ignore: avoid_print
      print('GENERAL ERROR: Failed to update status for $bookingId: $e');
    }
  }
  
  // ... (DriverActions, Navigation Launchers remain the same) ...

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

  void _handleEmergency(BuildContext context) {
    DriverActions.callAdmin();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Calling Emergency Admin Line (0322221111)')),
    );
  }

  Future<void> _launchWaze(LatLng target) async {
    final String lat = target.latitude.toString();
    final String lng = target.longitude.toString();
    final String wazeUrl = 'waze://?ll=$lat,$lng&navigate=yes';
    final Uri wazeUri = Uri.parse(wazeUrl);

    if (await canLaunchUrl(wazeUri)) {
      await launchUrl(wazeUri, mode: LaunchMode.externalApplication);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Waze app not found. Please select Google Maps or install Waze.')),
      );
    }
  }

  Future<void> _launchGoogleMaps_PlatformSpecific(LatLng target) async {
    final String lat = target.latitude.toString();
    final String lng = target.longitude.toString();
    String url = '';
    if (Platform.isAndroid) {
      url = 'google.navigation:q=$lat,$lng&mode=d'; 
    } else if (Platform.isIOS) {
      url = 'maps://?daddr=$lat,$lng&dirflg=d'; 
    } else {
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
              ListTile(
                leading: const Icon(Icons.near_me_rounded, color: Colors.blue),
                title: const Text('Waze', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Start turn-by-turn navigation in Waze.'),
                onTap: () {
                  Navigator.pop(context);
                  _launchWaze(target);
                },
              ),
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
  
  void _handleMainAction() {
    // FIX: Use the effective destination for the navigation modal display
    final String effectiveDropOff = widget.tripDetails['effectiveDestination'] ?? widget.tripDetails['destination'] ?? 'N/A';
    TripStage nextStage = _currentTripStage; 

    setState(() {
      switch (_currentTripStage) {
        
        case TripStage.enRouteToPickup:
          // API check failed or waiting, manual override to confirm arrival
          nextStage = TripStage.arrivedAtPickup;
          _currentDriverStatusText = 'Arrived at Pickup.';
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Status overridden to: Arrived at Pickup!')),
          );
          break;
        
        case TripStage.arrivedAtPickup:
          // Confirmed pickup, start trip to final destination
          nextStage = TripStage.enRouteToDestination;
          _currentDriverStatusText = 'En Route to Final Destination.';
          // Launch navigation to final destination automatically
          if (_destinationCoords != null) {
            _showNavigationOptions(_destinationCoords!, effectiveDropOff); 
          }
          break;

        case TripStage.enRouteToDestination:
          // Driver confirms arrival at final destination
          nextStage = TripStage.arrivedAtDestination; 
          _currentDriverStatusText = 'Arrived at Destination. Complete Trip.';
          break;
          
        case TripStage.arrivedAtDestination:
          // Complete the trip
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Trip Completed! Navigating back...')),
          );
          nextStage = TripStage.completed;
          break;
          
        case TripStage.completed:
          nextStage = TripStage.completed;
          break;
      }
      
      _updateTripStatusInFirebase(nextStage); 

      _currentTripStage = nextStage;

      if (_currentTripStage == TripStage.completed) {
          Navigator.pop(context); 
      }
    });
  }

  Map<String, dynamic> _getMainButtonDetails() {
    switch (_currentTripStage) {
      case TripStage.enRouteToPickup: 
        return {'text': 'CONFIRM ARRIVAL AT PICKUP', 'color': Colors.orange};
      case TripStage.arrivedAtPickup: 
        return {'text': 'START TRIP', 'color': kPrimaryColor}; 
      case TripStage.enRouteToDestination: 
        return {'text': 'ARRIVED AT DESTINATION', 'color': kApprovedColor};
      case TripStage.arrivedAtDestination: 
        return {'text': 'COMPLETE TRIP', 'color': kCompletedColor};
      case TripStage.completed:
        return {'text': 'TRIP COMPLETED', 'color': Colors.grey};
    }
  }

  // Determine whether this page represents the 'GO' (pickup->dropoff) segment
  // or the 'RETURN' segment. Uses flags if available, otherwise infers from timestamps.
  String _getTripSegmentLabel() {
    // Provide user-friendly segment labels
    try {
      // If the overall status is ONGOING, we are on the return leg
      if (widget.tripDetails['status']?.toUpperCase() == 'ONGOING') return 'Return Trip';
      
      // Default: outbound / first-leg trip
      return 'Trip to First Destination';
    } catch (e) {
      return 'Trip to First Destination';
    }
  }


  @override
  Widget build(BuildContext context) {
    // FIX: Use the effective destination (which is the return location for ONGOING status)
    final String effectiveDropOff = widget.tripDetails['effectiveDestination'] ?? widget.tripDetails['destination'] ?? 'N/A';
    
    final String requester = _requesterName; 
    // pickupLocation correctly uses 'effectivePickupLocation' which is original destination for ONGOING
    final String pickupLocation = widget.tripDetails['effectivePickupLocation'] ?? widget.tripDetails['pickupLocation'] ?? 'N/A';
    final String requesterPhone = widget.tripDetails['phone'] ?? widget.tripDetails['requesterPhone'] ?? 'N/A';
    
    final buttonDetails = _getMainButtonDetails();

    // Determine if the map is ready to display
    final bool isMapReady = _pickupCoords != null && _destinationCoords != null;

    return Scaffold(
      body: Stack(
        children: [
          // 1. Google Map View 
          Positioned.fill(
            child: !isMapReady
                ? Center(child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 10),
                        Text(_currentDriverStatusText),
                    ],
                  ))
                : GoogleMap(
                    mapType: MapType.normal,
                    initialCameraPosition: CameraPosition(
                      target: _currentLocation, 
                      zoom: 14.0,
                    ),
                    onMapCreated: (GoogleMapController controller) {
                      _mapController = controller;
                      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(_currentLocation, 16.0));
                    },
                    markers: {
                      // DRIVER CURRENT LOCATION MARKER (BLUE)
                      Marker(
                        markerId: const MarkerId('driver'),
                        position: _currentLocation, 
                        infoWindow: const InfoWindow(title: 'Your Current Location'),
                        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue), 
                      ),
                      // FINAL DESTINATION MARKER (RED)
                      Marker(
                        markerId: const MarkerId('destination'),
                        position: _destinationCoords!,
                        // FIX: Use effectiveDropOff for the marker's info window title
                        infoWindow: InfoWindow(title: 'Destination: $effectiveDropOff'), 
                        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
                      ),
                    },
                  ),
          ),

          // 2. AppBar like status bar on top of the map
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AppBar(
              backgroundColor: Colors.transparent, 
              elevation: 0,
              automaticallyImplyLeading: false,
              toolbarHeight: 0, 
            )
          ),
          
          // 3. Bottom Card 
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
                              // ⭐ FIX: Combined color and shape into BoxDecoration
                              decoration: BoxDecoration(
                                color: _currentTripStage == TripStage.enRouteToPickup ? Colors.orange : kApprovedColor, 
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            // FIXED: Use the contextual status text
                            Text(
                              _currentDriverStatusText,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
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
                  
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [],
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
                          'Trip Details',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: kPrimaryColor),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(' ${_getTripSegmentLabel()}', style: const TextStyle(fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        
                        // Destination and Passenger
                        // FIX: Use effectiveDropOff
                        _buildInfoRowWithIcon(Icons.flag_circle, 'Final Destination', effectiveDropOff),
                        _buildInfoRowWithIcon(Icons.person, 'Passenger Name', requester),
                        
                        const SizedBox(height: 15),

                        // Pickup and Destination (Full Detail)
                        const Text(
                          'Route:',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Colors.black87),
                        ),
                        // pickupLocation already uses effectivePickupLocation
                        _buildRouteInfo(Icons.arrow_circle_up_rounded, 'Pick Up', pickupLocation, Colors.green),
                        // FIX: Use effectiveDropOff
                        _buildRouteInfo(Icons.arrow_circle_down_rounded, 'Drop Off', effectiveDropOff, Colors.red),
                        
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
                                'Hello $requester, this is your driver. I am currently ${_currentTripStage == TripStage.arrivedAtPickup ? 'waiting at your pickup location.' : 'en route to your final destination.'}'
                              ),
                            ),
                            
                            // 2. Call
                            _buildActionPill(
                              Icons.phone_in_talk_rounded, 
                              'Call', 
                              kApprovedColor, 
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
                            onPressed: !isMapReady || _currentTripStage == TripStage.completed ? null : _handleMainAction,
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
              style: const TextStyle(color: Colors.black54),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
  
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