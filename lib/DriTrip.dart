import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'dart:io' show Platform;
import 'dart:async';

const String kGoogleMapsApiKey = 'AIzaSyCARTrKnNBreG5gSj6ObaatLEaxZ9a0rekoi';

const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kRejectColor = Color(0xFFdc3545);
const Color kApprovedColor = kPrimaryColor;
const Color kCompletedColor = Color(0xFF28a745);

const String kDriverStatusText = "Loading Trip Data...";

// =========================================================
// Placeholder Class for Google Maps Platform API Logic
// =========================================================
class GoogleApiHelper {
  static const double arrivalDistanceThresholdMeters = 50.0;

  static Future<LatLng?> geocodeAddress(String address, String apiKey) async {
    const LatLng simulatedPickup = LatLng(2.9234, 101.6558);
    const LatLng simulatedDestination = LatLng(2.9340, 101.6970);

    await Future.delayed(const Duration(milliseconds: 100));

    if (address.contains('Pusat Konvensyen Antarabangsa Putrajaya') ||
        address.contains('Menara Perkeso') ||
        address.contains('Menara Berkembar Petronas')) {
      return simulatedDestination;
    } else {
      return simulatedPickup;
    }
  }

  static Future<bool> isDriverAtLocation({
    required LatLng driverLocation,
    required LatLng targetLocation,
    required String apiKey,
  }) async {
    await Future.delayed(const Duration(milliseconds: 100));
    const double tolerance = 0.00001;
    return (driverLocation.latitude - targetLocation.latitude).abs() < tolerance &&
        (driverLocation.longitude - targetLocation.longitude).abs() < tolerance;
  }
}
// =========================================================

class DriverActions {
  static Future<void> callNumber(String phoneNumber) async {
    final Uri launchUri = Uri(
      scheme: 'tel',
      path: phoneNumber.replaceAll(RegExp(r'[^0-9\+]'), ''),
    );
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

  static Future<String?> _fetchAdminPhoneNumber() async {
    try {
      final QuerySnapshot snapshot = await FirebaseFirestore.instance
          .collection('user')
          .where('role', isEqualTo: 'approval')
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        final data = snapshot.docs.first.data() as Map<String, dynamic>;
        final String? officeNo = data['officeNo'];
        final String? phoneNumber = data['phoneNumber'];

        if (officeNo != null && officeNo.isNotEmpty) {
          return officeNo;
        } else if (phoneNumber != null && phoneNumber.isNotEmpty) {
          return phoneNumber;
        }
      }
      return null;
    } catch (e) {
      // ignore: avoid_print
      print('Error fetching admin phone number: $e');
      return null;
    }
  }

  static Future<void> callAdmin() async {
    final String? fetchedNumber = await _fetchAdminPhoneNumber();
    const String fallbackNumber = '0322221111';
    final String numberToCall = fetchedNumber ?? fallbackNumber;

    // ignore: avoid_print
    print(
        'Attempting to call Admin: $numberToCall (Source: ${fetchedNumber != null ? 'Firestore' : 'Fallback'})');

    await callNumber(numberToCall);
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
  String _driverName = 'Loading...';
  String _currentDriverStatusText = kDriverStatusText;

  String _currentSegmentPickupAddress = 'Loading...';
  String _currentSegmentDestinationAddress = 'Loading...';
  String _currentSegmentLabel = 'Trip to First Destination';

  LatLng? _pickupCoords;
  LatLng? _destinationCoords;

  LatLng _currentLocation = const LatLng(3.1419, 101.6938);

  @override
  void initState() {
    super.initState();
    _fetchRequesterName();
    _fetchDriverNameFromUID();
    _initDriverLocationAndCheckArrival();
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  // =========================================================
  // Function to get the current driver's Staff No from their UID
  // =========================================================
  Future<String?> _getCurrentDriverStaffNo() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    try {
      final querySnapshot = await FirebaseFirestore.instance
          .collection('user')
          .where('uid', isEqualTo: uid)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        return querySnapshot.docs.first.id;
      }
      return null;
    } catch (e) {
      // ignore: avoid_print
      print('Error retrieving Staff No for logged-in user: $e');
      return null;
    }
  }

  // =========================================================

  Future<void> _fetchDriverNameFromUID() async {
    final String? assignedDriverUid = widget.tripDetails['assignedDriver'];
    if (assignedDriverUid == null || assignedDriverUid.isEmpty || !mounted) return;
    try {
      final querySnapshot = await FirebaseFirestore.instance
          .collection('user')
          .where('uid', isEqualTo: assignedDriverUid)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty && mounted) {
        final data = querySnapshot.docs.first.data() as Map<String, dynamic>?;
        setState(() {
          _driverName = data?['name'] ?? querySnapshot.docs.first.id;
        });
      } else if (mounted) {
        setState(() => _driverName = assignedDriverUid);
      }
    } catch (e) {
      // ignore: avoid_print
      print('Error fetching driver name: $e');
      if (mounted) setState(() => _driverName = assignedDriverUid);
    }
  }

  // =========================================================
  // Core init that decides which segment is active (Outbound vs Return)
  // =========================================================
  Future<void> _initDriverLocationAndCheckArrival() async {
    final bool isOngoing = widget.tripDetails['status']?.toString().toUpperCase() == 'ONGOING';

    final String initialPickupAddress;
    final String initialDestinationAddress;

    if (isOngoing) {
      initialPickupAddress = widget.tripDetails['destination'] ?? 'N/A';
      initialDestinationAddress = widget.tripDetails['returnLocation'] ?? 'N/A';
    } else {
      initialPickupAddress = widget.tripDetails['pickupLocation'] ?? 'N/A';
      initialDestinationAddress = widget.tripDetails['destination'] ?? 'N/A';
    }

    final pickup = await GoogleApiHelper.geocodeAddress(initialPickupAddress, kGoogleMapsApiKey);
    final destination = await GoogleApiHelper.geocodeAddress(initialDestinationAddress, kGoogleMapsApiKey);

    if (mounted) {
      setState(() {
        _pickupCoords = pickup;
        _destinationCoords = destination;
        _currentSegmentPickupAddress = initialPickupAddress;
        _currentSegmentDestinationAddress = initialDestinationAddress;
        _currentSegmentLabel = isOngoing ? 'Return Trip' : 'Trip to First Destination';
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

    if (mounted) {
      setState(() {
        _currentLocation = _pickupCoords!;
      });
    }

    _mapController?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: _currentLocation, zoom: 16.0),
      ),
    );

    final bool hasArrived = await GoogleApiHelper.isDriverAtLocation(
      driverLocation: _currentLocation,
      targetLocation: _pickupCoords!,
      apiKey: kGoogleMapsApiKey,
    );

    TripStage initialStage;
    String statusMessage;

    if (hasArrived) {
      initialStage = TripStage.arrivedAtPickup;
      statusMessage = isOngoing ? "Arrived at Return Pickup." : "Arrived at First Pickup.";
    } else {
      initialStage = TripStage.enRouteToPickup;
      statusMessage = isOngoing ? "Route to Return Pickup." : "Route to First Pickup.";
    }

    if (mounted) {
      setState(() {
        _currentTripStage = initialStage;
        _currentDriverStatusText = statusMessage;
      });
    }

    await _updateTripStatusInFirebase(_currentTripStage);
  }

  Future<void> _fetchRequesterName() async {
    final userId = widget.tripDetails['userId'];
    final String initialRequesterName =
        widget.tripDetails['requesterName'] ?? widget.tripDetails['requester'] ?? 'Loading...';

    if (userId == null || userId.toString().isEmpty) {
      if (mounted) setState(() => _requesterName = initialRequesterName);
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance.collection('user').doc(userId).get();
      if (doc.exists && mounted) {
        final data = doc.data();
        setState(() {
          _requesterName = data?['name'] ?? data?['username'] ?? doc.id;
        });
      } else {
        final querySnapshot = await FirebaseFirestore.instance
            .collection('user')
            .where('uid', isEqualTo: userId)
            .limit(1)
            .get();

        if (querySnapshot.docs.isNotEmpty && mounted) {
          final data = querySnapshot.docs.first.data() as Map<String, dynamic>?;
          setState(() {
            _requesterName = data?['name'] ?? querySnapshot.docs.first.id;
          });
        } else {
          if (mounted) setState(() => _requesterName = initialRequesterName);
        }
      }
    } catch (e) {
      // ignore: avoid_print
      print('Error fetching requester name in DriTripPage: $e');
      if (mounted) setState(() => _requesterName = initialRequesterName);
    }
  }

  // =========================================================
  // ✅ BIG FIX:
  // - Firestore field `status` = OVERALL booking status (APPROVED/ONGOING/COMPLETE)
  // - Firestore field `driverStage` = driver progress enum (enRouteToPickup, etc)
  // - When outbound completes -> set status ONGOING and switch UI to Return Trip
  // - When return completes -> set status COMPLETE and pop
  // =========================================================
  Future<void> _updateTripStatusInFirebase(TripStage stage) async {
    final String bookingId = widget.tripDetails['bookingId'] ?? widget.tripDetails['docId'] ?? 'NO_BOOKING_ID';
    if (bookingId == 'NO_BOOKING_ID') {
      // ignore: avoid_print
      print('Error: Cannot update trip status. bookingId/docId is missing.');
      return;
    }

    // Logged-in driver UID (may be null)
    final String? loggedInDriverUid = FirebaseAuth.instance.currentUser?.uid ?? widget.tripDetails['assignedDriver'];

    // Resolve current driver Staff No (doc ID). Try helper, then fallback to tripDetails value.
    String? currentDriverStaffNo = await _getCurrentDriverStaffNo();
    currentDriverStaffNo = (currentDriverStaffNo != null && currentDriverStaffNo.isNotEmpty)
        ? currentDriverStaffNo
        : (widget.tripDetails['assignedDriverStaffNo'] ?? '');

    if (loggedInDriverUid == null || currentDriverStaffNo == null || currentDriverStaffNo.toString().isEmpty) {
      // ignore: avoid_print
      print('FIREBASE WRITE ERROR: Missing required driver UID or Staff No. Aborting write.');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error: Driver UID or Staff No not found. Cannot proceed.')),
        );
      }
      return;
    }

    // Resolve requester document ID (staffNo doc id) from stored userId (which might be UID)
    final dynamic rawRequesterId = widget.tripDetails['userId'];
    String requesterDocId = rawRequesterId?.toString() ?? '';
    String requesterUidValue = ''; // keep original UID if available

    if (requesterDocId.isNotEmpty) {
      try {
        // If userId is a UID, find the doc id
        final q = await FirebaseFirestore.instance
            .collection('user')
            .where('uid', isEqualTo: requesterDocId)
            .limit(1)
            .get();
        if (q.docs.isNotEmpty) {
          requesterUidValue = requesterDocId;
          requesterDocId = q.docs.first.id;
        } else {
          // If query returned nothing, maybe userId already is the staff doc id
          // Try to read that document to confirm existence
          final doc = await FirebaseFirestore.instance.collection('user').doc(requesterDocId).get();
          if (!doc.exists) {
            // Unknown requester id, clear to avoid invalid writes
            requesterUidValue = '';
            requesterDocId = '';
          }
        }
      } catch (e) {
        // ignore: avoid_print
        print('Error resolving requester doc id: $e');
        requesterDocId = '';
      }
    }

    if (requesterDocId.isEmpty) {
      // We can still proceed with some writes (trip_status / approval_status) but skip per-user booking path
      // warn and continue
      // ignore: avoid_print
      print('Warning: Requester docId not resolved. Skipping update to user/<staffNo>/bookings path.');
    }

    final String driverStage = stage.toString().split('.').last;
    final bool isReturnTripUI = _currentSegmentLabel == 'Return Trip';

    // Determine final vs ongoing (existing logic)
    DateTime? originalReturnDT;
    try {
      if (widget.tripDetails['returnDateTime'] is Timestamp) {
        originalReturnDT = (widget.tripDetails['returnDateTime'] as Timestamp).toDate();
      } else if (widget.tripDetails['returnDateTime'] is String) {
        originalReturnDT = DateTime.tryParse(widget.tripDetails['returnDateTime']);
      }
    } catch (_) {}

    final bool hasReturnTrip = (widget.tripDetails['returnLocation'] != null &&
        widget.tripDetails['returnLocation'].toString().trim().isNotEmpty &&
        widget.tripDetails['returnLocation'].toString() != 'N/A');

    final bool isFinalCompletion = isReturnTripUI || !hasReturnTrip;

    String overallStatusToWrite = (widget.tripDetails['status'] ?? 'APPROVED').toString().toUpperCase();

    if (!isReturnTripUI && (stage == TripStage.enRouteToDestination || stage == TripStage.arrivedAtDestination)) {
      overallStatusToWrite = 'ONGOING';
      widget.tripDetails['status'] = 'ONGOING';
    }

    if (stage == TripStage.completed) {
      overallStatusToWrite = isFinalCompletion ? 'COMPLETE' : 'ONGOING';
      widget.tripDetails['status'] = overallStatusToWrite;
    }

    final statusMap = {
      'bookingId': bookingId,
      'status': overallStatusToWrite,
      'driverStage': driverStage,
      'timestamp': FieldValue.serverTimestamp(),
      'statusTimestamp': FieldValue.serverTimestamp(),
      // keep the assignedDriver as UID for traceability and also store staffNo separately
      'assignedDriver': loggedInDriverUid,
      'assignedDriverStaffNo': currentDriverStaffNo,
      'driverName': _driverName,
      'requesterName': _requesterName,
      'pickupLocation': _currentSegmentPickupAddress,
      'pickupDateTime': widget.tripDetails['pickupDateTime'],
      'destination': _currentSegmentDestinationAddress,
      'dropOffLocation': _currentSegmentDestinationAddress,
      'returnDateTime': widget.tripDetails['returnDateTime'],
      'segmentLabel': _currentSegmentLabel,
    };

    final approvalStatusUpdateMap = {
      'status': overallStatusToWrite,
      'driverStage': driverStage,
      'timestamp': FieldValue.serverTimestamp(),
      'statusTimestamp': FieldValue.serverTimestamp(),
      'assignedDriver': loggedInDriverUid,
      'userId': requesterUidValue.isNotEmpty ? requesterUidValue : rawRequesterId,
    };

    try {
      final tripStatusRef = FirebaseFirestore.instance.collection('trip_status').doc(bookingId);
      await tripStatusRef.set(statusMap, SetOptions(merge: true));

      await FirebaseFirestore.instance
          .collection('approval_status')
          .doc(bookingId)
          .set(approvalStatusUpdateMap, SetOptions(merge: true));

      // Only update bookings subcollections at segment completed (existing logic)
      if (stage == TripStage.completed) {
        final requesterUpdate = <String, dynamic>{
          'timestamp': FieldValue.serverTimestamp(),
          'statusTimestamp': FieldValue.serverTimestamp(),
          'assignedDriver': loggedInDriverUid,
          'userId': requesterUidValue.isNotEmpty ? requesterUidValue : rawRequesterId,
          'status': overallStatusToWrite,
        };

        final driverUpdate = <String, dynamic>{
          'timestamp': FieldValue.serverTimestamp(),
          'statusTimestamp': FieldValue.serverTimestamp(),
          'assignedDriver': loggedInDriverUid,
          'status': overallStatusToWrite,
        };

        if (!isFinalCompletion) {
          requesterUpdate['pickupTripCompleted'] = true;
          requesterUpdate['pickupTripCompletedTimestamp'] = FieldValue.serverTimestamp();

          driverUpdate['pickupTripCompleted'] = true;
          driverUpdate['pickupTripCompletedTimestamp'] = FieldValue.serverTimestamp();

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Outbound complete — switched to ONGOING (Return Trip).')),
            );
          }
        } else {
          requesterUpdate['pickupTripCompleted'] = true;
          requesterUpdate['returnTripCompleted'] = true;
          requesterUpdate['returnTripCompletedTimestamp'] = FieldValue.serverTimestamp();

          driverUpdate['pickupTripCompleted'] = true;
          driverUpdate['returnTripCompleted'] = true;
          driverUpdate['returnTripCompletedTimestamp'] = FieldValue.serverTimestamp();

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Trip fully complete.')));
          }
        }

        // Update requester bookings ONLY if we resolved a requesterDocId
        if (requesterDocId.isNotEmpty) {
          await FirebaseFirestore.instance
              .collection('user')
              .doc(requesterDocId)
              .collection('bookings')
              .doc(bookingId)
              .set(requesterUpdate, SetOptions(merge: true));
        }

        // Update driver assigned_trip using driver staffNo doc id
        if (currentDriverStaffNo.isNotEmpty) {
          await FirebaseFirestore.instance
              .collection('user')
              .doc(currentDriverStaffNo)
              .collection('assigned_trip')
              .doc(bookingId)
              .set(driverUpdate, SetOptions(merge: true));
        }

        // Update approval_status final state
        await FirebaseFirestore.instance
            .collection('approval_status')
            .doc(bookingId)
            .set({'status': overallStatusToWrite, 'statusTimestamp': FieldValue.serverTimestamp()}, SetOptions(merge: true));

        // status history (optional)
        await FirebaseFirestore.instance.collection('trip_status').doc(bookingId).set({
          'statusHistory': FieldValue.arrayUnion([
            {
              'status': overallStatusToWrite,
              'timestamp': FieldValue.serverTimestamp(),
              'segment': _currentSegmentLabel,
            }
          ])
        }, SetOptions(merge: true));
      }
    } on FirebaseException catch (e) {
      // ignore: avoid_print
      print('FIREBASE WRITE ERROR: Failed to update status for $bookingId: ${e.code} - ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Firebase Write FAILED: ${e.code}')),
        );
      }
    } catch (e) {
      // ignore: avoid_print
      print('GENERAL ERROR: Failed to update status for $bookingId: $e');
    }
  }

  // ✅ Switch UI segment to Return Trip (no pop)
  Future<void> _switchToReturnTripSegment() async {
    final String pickupForReturn = widget.tripDetails['destination'] ?? 'N/A';
    final String destForReturn = widget.tripDetails['returnLocation'] ?? 'N/A';

    final pickup = await GoogleApiHelper.geocodeAddress(pickupForReturn, kGoogleMapsApiKey);
    final destination = await GoogleApiHelper.geocodeAddress(destForReturn, kGoogleMapsApiKey);

    if (!mounted) return;

    setState(() {
      widget.tripDetails['status'] = 'ONGOING';

      _currentSegmentLabel = 'Return Trip';
      _currentSegmentPickupAddress = pickupForReturn;
      _currentSegmentDestinationAddress = destForReturn;

      _pickupCoords = pickup;
      _destinationCoords = destination;

      if (_pickupCoords != null) {
        _currentLocation = _pickupCoords!;
      }

      _currentTripStage = TripStage.enRouteToPickup;
      _currentDriverStatusText = 'Route to Return Pickup.';
    });

    if (_pickupCoords != null) {
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(_pickupCoords!, 16.0));
    }

    // Write a stage update (overall status already ONGOING)
    await _updateTripStatusInFirebase(TripStage.enRouteToPickup);
  }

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

  void _handleEmergency(BuildContext context) async {
    await DriverActions.callAdmin();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Attempting to call Emergency Admin Line...')),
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
              const Text('Choose Navigation App',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kPrimaryColor)),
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

  void _handleMainAction() async {
    final String effectiveDropOff = _currentSegmentDestinationAddress;
    TripStage nextStage = _currentTripStage;

    final bool isReturnTrip = _currentSegmentLabel == 'Return Trip';

    // ignore: avoid_print
    print('DEBUG: Button Click from Stage: ${_currentTripStage.toString().split('.').last}');

    switch (_currentTripStage) {
      case TripStage.enRouteToPickup:
        nextStage = TripStage.arrivedAtPickup;
        setState(() {
          _currentDriverStatusText = isReturnTrip ? 'Arrived at Return Pickup.' : 'Arrived at First Pickup.';
        });
        break;

      case TripStage.arrivedAtPickup:
        nextStage = TripStage.enRouteToDestination;
        setState(() {
          _currentDriverStatusText = isReturnTrip ? 'Route to Final Drop-off.' : 'Route to First Destination.';
        });
        if (_destinationCoords != null) {
          _showNavigationOptions(_destinationCoords!, effectiveDropOff);
        }
        break;

      case TripStage.enRouteToDestination:
        nextStage = TripStage.arrivedAtDestination;
        setState(() {
          _currentDriverStatusText =
              isReturnTrip ? 'Arrived at Final Drop-off. Final step.' : 'Arrived at First Destination. Final step.';
        });
        break;

      case TripStage.arrivedAtDestination:
        nextStage = TripStage.completed;
        break;

      case TripStage.completed:
        nextStage = TripStage.completed;
        break;
    }

    setState(() {
      _currentTripStage = nextStage;
    });

    await _updateTripStatusInFirebase(nextStage);

    // ✅ If a segment completed:
    if (nextStage == TripStage.completed) {
      final bool isFinal = (isReturnTrip ||
          (widget.tripDetails['returnLocation'] == null ||
              widget.tripDetails['returnLocation'].toString().trim().isEmpty ||
              widget.tripDetails['returnLocation'].toString() == 'N/A'));

      if (isFinal) {
        if (mounted) Navigator.pop(context);
      } else {
        // ✅ Outbound done -> switch UI to Return Trip (NO POP)
        await _switchToReturnTripSegment();
      }
    }
  }

  Map<String, dynamic> _getMainButtonDetails() {
    final bool isReturnTrip = _currentSegmentLabel == 'Return Trip';

    switch (_currentTripStage) {
      case TripStage.enRouteToPickup:
        return {'text': 'CONFIRM ARRIVAL AT PICKUP', 'color': Colors.orange};
      case TripStage.arrivedAtPickup:
        return {'text': isReturnTrip ? 'START RETURN TRIP' : 'START TRIP TO DESTINATION', 'color': kPrimaryColor};
      case TripStage.enRouteToDestination:
        return {
          'text': isReturnTrip ? 'ARRIVED AT RETURN DROP-OFF' : 'ARRIVED AT FIRST DESTINATION',
          'color': kApprovedColor
        };
      case TripStage.arrivedAtDestination:
        return {'text': 'COMPLETE TRIP', 'color': kCompletedColor};
      case TripStage.completed:
        return {'text': 'TRIP COMPLETED', 'color': Colors.grey};
    }
  }

  @override
  Widget build(BuildContext context) {
    final String effectiveDropOff = _currentSegmentDestinationAddress;
    final String requester = _requesterName;
    final String pickupLocation = _currentSegmentPickupAddress;
    final String requesterPhone = widget.tripDetails['phone'] ?? widget.tripDetails['requesterPhone'] ?? 'N/A';

    final buttonDetails = _getMainButtonDetails();
    final bool isMapReady =
        _pickupCoords != null && _destinationCoords != null && _currentSegmentPickupAddress != 'Loading...';

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: !isMapReady
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 10),
                        Text(_currentDriverStatusText),
                      ],
                    ),
                  )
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
                      Marker(
                        markerId: const MarkerId('driver'),
                        position: _currentLocation,
                        infoWindow: const InfoWindow(title: 'Your Current Location'),
                        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
                      ),
                      Marker(
                        markerId: const MarkerId('destination'),
                        position: _destinationCoords!,
                        infoWindow: InfoWindow(title: 'Destination: $effectiveDropOff'),
                        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
                      ),
                    },
                  ),
          ),

          Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                automaticallyImplyLeading: false,
                toolbarHeight: 0,
              )),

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
                              decoration: BoxDecoration(
                                color: _currentTripStage == TripStage.enRouteToPickup ? Colors.orange : kApprovedColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _currentDriverStatusText,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 30),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 20, thickness: 1),
                  const SizedBox(height: 16),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Trip Details',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: kPrimaryColor),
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
                              child: Text(' $_currentSegmentLabel', style: const TextStyle(fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        _buildInfoRowWithIcon(Icons.flag_circle, 'Current Drop-off', effectiveDropOff),
                        _buildInfoRowWithIcon(Icons.person, 'Passenger Name', requester),
                        const SizedBox(height: 15),

                        const Text(
                          'Route:',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Colors.black87),
                        ),
                        _buildRouteInfo(Icons.arrow_circle_up_rounded, 'Pick Up', pickupLocation, Colors.green),
                        _buildRouteInfo(Icons.arrow_circle_down_rounded, 'Drop Off', effectiveDropOff, Colors.red),

                        const SizedBox(height: 20),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildActionPill(
                              Icons.message_rounded,
                              'Message',
                              Colors.teal,
                              () => _launchWhatsApp(
                                requesterPhone,
                                'Hello $requester, this is your driver. I am currently ${_currentTripStage == TripStage.arrivedAtPickup ? 'waiting at your pickup location.' : 'route to your destination.'}',
                              ),
                            ),
                            _buildActionPill(
                              Icons.phone_in_talk_rounded,
                              'Call',
                              kApprovedColor,
                              () => DriverActions.callRequester(requesterPhone),
                            ),
                            _buildActionPill(
                              Icons.warning_rounded,
                              'Emergency',
                              kRejectColor,
                              () => _handleEmergency(context),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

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
                            child: Text(
                              buttonDetails['text'] as String,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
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
          Text('$title: ', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
          Expanded(
            child: Text(value, style: const TextStyle(color: Colors.black54), overflow: TextOverflow.ellipsis),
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
                Text(label, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: color)),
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
}
