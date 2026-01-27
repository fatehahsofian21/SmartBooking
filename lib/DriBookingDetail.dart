import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smartbooking/DriTrip.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:share_plus/share_plus.dart';
import 'dart:io' if (dart.library.html) 'dart:typed_data';
import 'package:path_provider/path_provider.dart' if (dart.library.html) 'package:path_provider/path_provider.dart';
import 'package:firebase_auth/firebase_auth.dart';

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kApprovedColor = kPrimaryColor;
const Color kRejectColor = Color(0xFFdc3545);
const Color kPending = Color(0xFFF39F21);
const Color kWarning = Color(0xFFA82525);
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94);
const Color kBorder = Color(0xFFCFD6DE);
const Color kCompletedColor = Color(0xFF28a745);

Color _statusColor(String status) {
  switch (status.toUpperCase()) {
    case 'APPROVED':
    case 'ASSIGNED':
      return kApprovedColor;
    case 'COMPLETED':
    case 'COMPLETE':
      return kCompletedColor;
    case 'ONGOING':
      return kPrimaryColor;
    case 'REJECTED':
      return kRejectColor;
    case 'PENDING':
      return kPending;
    default:
      return Colors.grey;
  }
}

enum CallOption { requester, admin }
enum DocumentType { image, pdf, other, none }

class AdminContact {
  final String name;
  final String callableNumber;
  final String displayDetail;

  AdminContact({required this.name, required this.callableNumber, required this.displayDetail});
}

class DriverActions {
  static Future<void> callNumber(String phoneNumber) async {
    final String cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final Uri launchUri = Uri(scheme: 'tel', path: cleanNumber);

    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      debugPrint('Could not launch $phoneNumber');
    }
  }

  static Future<void> callRequester(String phoneNumber) async {
    debugPrint('Attempted to call Requester at $phoneNumber.');
    await callNumber(phoneNumber);
  }

  static Future<List<AdminContact>> getAdminContacts() async {
    List<AdminContact> admins = [];
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('user')
          .where('role', isEqualTo: 'approval')
          .get();

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final name = data['name']?.toString() ?? 'Admin';
        final officeNo = data['officeNo']?.toString() ?? '';
        final phone = data['phoneNumber']?.toString() ?? '';

        String finalCallableNumber = '';
        String finalDisplayDetail = '';

        if (officeNo.isNotEmpty && officeNo != 'N/A' && officeNo != '-') {
          finalCallableNumber = officeNo;
          finalDisplayDetail = 'Office No: $officeNo';
        } else if (phone.isNotEmpty && phone != 'N/A' && phone != '-') {
          finalCallableNumber = phone;
          finalDisplayDetail = 'Mobile No: $phone';
        } else {
          continue;
        }

        admins.add(AdminContact(name: name, callableNumber: finalCallableNumber, displayDetail: finalDisplayDetail));
      }
    } catch (e) {
      debugPrint('Error fetching admin contacts: $e');
    }
    return admins;
  }

  static Future<void> callAdmin(BuildContext context) async {
    final admins = await getAdminContacts();

    if (admins.isEmpty) {
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No admin contact information available.')));
      return;
    }

    // ignore: use_build_context_synchronously
    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Call Administrator'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: admins.length,
              itemBuilder: (context, index) {
                final admin = admins[index];

                return ListTile(
                  title: Text(admin.name),
                  subtitle: Text(admin.displayDetail),
                  trailing: const Icon(Icons.call, color: kApprovedColor),
                  onTap: () {
                    Navigator.pop(dialogContext);
                    callNumber(admin.callableNumber);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel', style: TextStyle(color: kRejectColor)),
            ),
          ],
        );
      },
    );
  }
}

Map<String, dynamic> enrichBookingData(Map<String, dynamic> booking) {
  final originalPickup = booking['pickupLocation'] ?? 'N/A';
  final originalDestination = booking['destination'] ?? 'N/A';
  final originalReturnLocation = booking['returnLocation'] ?? originalPickup;

  final initialStatus = (booking['status'] ?? 'PENDING').toString().toUpperCase();

  return {
    ...booking,
    'originalPickupLocation': originalPickup,
    'originalDestination': originalDestination,
    'originalReturnLocation': originalReturnLocation,
    'originalPickupDateTime': booking['pickupDateTime'],
    'originalReturnDateTime': booking['returnDateTime'],

    'rawPickupDate': booking['pickupDateTime'],
    'requester': booking['requesterName'] ?? booking['requester'] ?? 'Loading...',
    'requesterPhone': booking['requesterPhone'] ?? booking['phoneNumber'] ?? 'N/A',
    'approvalDateTime': booking['approvalDateTime'] ?? booking['approvedDateTime'],
    'approvedBy': booking['approverName'] ?? booking['approvedBy'],
    'estimatedKm': booking['estimatedKm']?.toString() ?? 'N/A',
    'uploadedDocumentName': booking['uploadedDocumentName'] ?? booking['uploadedDocName'],
    'uploadedDocumentBase64': booking['uploadedDocumentBase64'],
    'department': booking['department'] ?? 'N/A',
    'model': booking['model'] ?? booking['vehicleModel'] ?? 'N/A',
    'plate': booking['plate'] ?? booking['vehiclePlate'] ?? 'N/A',
    'pax': booking['pax'] ?? 0,
    'purpose': booking['purpose'] ?? 'N/A',
    'rejectionReason': booking['rejectionReason'],
    'userId': booking['userId'] ?? booking['userID'],
    'bookingId': booking['bookingId'] ?? booking['docId'] ?? 'N/A',
    'assignedDriver': booking['assignedDriver'],
    'status': (() {
      final rawStatus = initialStatus;
      if (rawStatus == 'ASSIGNED') return 'APPROVED';
      if (rawStatus == 'IN_PROGRESS') return 'ONGOING';
      if (rawStatus == 'COMPLETED') return 'COMPLETE'; // normalize
      return rawStatus;
    })(),
    'effectivePickupLocation': originalPickup,
    'effectiveDestination': originalDestination,
    'effectivePickupDateTime': booking['pickupDateTime'],
  };
}

class DriBookingDetailPage extends StatefulWidget {
  final Map<String, dynamic> bookingDetails;

  const DriBookingDetailPage({
    super.key,
    required this.bookingDetails,
  });

  @override
  State<DriBookingDetailPage> createState() => _DriBookingDetailPageState();
}

enum StartTripState {
  canStart,
  lateWithConfirmation,
  cannotStart,
}

class _DriBookingDetailPageState extends State<DriBookingDetailPage> {
  late final Map<String, dynamic> bookingData;

  String _currentStatus = 'Loading...';
  String _effectivePickupLocation = 'Loading...';
  String _effectiveDestination = 'Loading...';
  dynamic _effectivePickupDateTimeRaw;

  String _displayRequesterName = 'Loading...';
  String _estimatedKm = 'N/A';
  String? _uploadedDocName;
  String? _uploadedDocumentBase64;
  String? _requesterPhoneNumber;

  static const Duration _maxLateTolerance = Duration(hours: 1);

  bool _hasSubmittedDriverFeedback = false;
  Map<String, dynamic>? _submittedFeedbackData;
  bool _showFeedbackDetails = true;

  Map<String, dynamic> _calculateEffectiveFields(String newStatus, Map<String, dynamic> baseData) {
    final statusUpper = newStatus.toUpperCase();
    final isOngoing = (statusUpper == 'ONGOING');

    final originalPickup = baseData['originalPickupLocation'] ?? 'N/A';
    final originalDestination = baseData['originalDestination'] ?? 'N/A';
    final originalReturnLocation = baseData['originalReturnLocation'] ?? originalPickup;

    final originalPickupTime = baseData['originalPickupDateTime'];
    final originalReturnTime = baseData['originalReturnDateTime'];

    return {
      'status': newStatus,
      'effectivePickupLocation': isOngoing ? originalDestination : originalPickup,
      'effectiveDestination': isOngoing ? originalReturnLocation : originalDestination,
      'effectivePickupDateTimeRaw': isOngoing ? originalReturnTime : originalPickupTime,
    };
  }

  @override
  void initState() {
    super.initState();
    bookingData = enrichBookingData(widget.bookingDetails);

    final initialStatus = (bookingData['status'] ?? 'N/A').toString().toUpperCase();
    final initialEffectiveFields = _calculateEffectiveFields(initialStatus, bookingData);

    _currentStatus = initialStatus;
    _effectivePickupLocation = initialEffectiveFields['effectivePickupLocation'];
    _effectiveDestination = initialEffectiveFields['effectiveDestination'];
    _effectivePickupDateTimeRaw = initialEffectiveFields['effectivePickupDateTimeRaw'];

    _estimatedKm = bookingData['estimatedKm']?.toString() ?? 'N/A';
    _uploadedDocName = bookingData['uploadedDocumentName'] ?? bookingData['uploadedDocName'] ?? 'N/A';
    _uploadedDocumentBase64 = bookingData['uploadedDocumentBase64'];

    final userId = bookingData['userId'];
    if (userId != null && userId.toString().isNotEmpty) {
      _displayRequesterName = 'Loading...';
      _requesterPhoneNumber = null;
      _fetchRequesterDetails();
    } else {
      _displayRequesterName = bookingData['requester'] ?? 'N/A';
      _requesterPhoneNumber = bookingData['requesterPhone'] ?? 'N/A';
    }

    if (_currentStatus == 'COMPLETED' || _currentStatus == 'COMPLETE') {
      _checkExistingDriverFeedback();
    }

    _fetchRealtimeTripStatus();
  }

  Future<void> _fetchRealtimeTripStatus() async {
    final String? bookingId = bookingData['bookingId'];
    if (bookingId == null || bookingId == 'N/A') return;

    try {
      final doc = await FirebaseFirestore.instance.collection('trip_status').doc(bookingId).get();
      if (!doc.exists || !mounted) return;

      final data = doc.data();

      String newStatus = (data?['status'] ?? _currentStatus).toString().toUpperCase();

      const allowed = {'APPROVED', 'ASSIGNED', 'ONGOING', 'COMPLETED', 'COMPLETE', 'PENDING', 'REJECTED'};
      if (!allowed.contains(newStatus)) {
        final fallback = (data?['overallStatus'] ?? data?['bookingStatus'] ?? _currentStatus).toString().toUpperCase();
        if (allowed.contains(fallback)) newStatus = fallback;
      }

      if (newStatus == 'COMPLETED') newStatus = 'COMPLETE';

      final updatedFields = _calculateEffectiveFields(newStatus, bookingData);

      setState(() {
        _currentStatus = newStatus;
        _effectivePickupLocation = updatedFields['effectivePickupLocation'];
        _effectiveDestination = updatedFields['effectiveDestination'];
        _effectivePickupDateTimeRaw = updatedFields['effectivePickupDateTimeRaw'];
      });

      bookingData['status'] = newStatus;
      bookingData['effectivePickupDateTime'] = updatedFields['effectivePickupDateTimeRaw'];

      // If trip now complete, load feedback state
      if (_currentStatus == 'COMPLETE') {
        await _checkExistingDriverFeedback();
      }
    } catch (e) {
      debugPrint('Error fetching realtime status: $e');
    }
  }

  Future<void> _checkExistingDriverFeedback() async {
    final String? bookingId = bookingData['bookingId'];
    final User? currentUser = FirebaseAuth.instance.currentUser;

    if (bookingId == null || currentUser == null) return;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('driver_feedback_complaint')
          .doc(bookingId)
          .get();

      if (!mounted) return;

      setState(() {
        final data = doc.data();
        if (doc.exists && (data?['driverId'] == currentUser.uid)) {
          _hasSubmittedDriverFeedback = true;
          _submittedFeedbackData = data;
          _showFeedbackDetails = true;
        } else {
          _hasSubmittedDriverFeedback = false;
          _submittedFeedbackData = null;
        }
      });
    } catch (e) {
      debugPrint('Error checking driver feedback: $e');
    }
  }

  Future<void> _fetchRequesterDetails() async {
    final userId = bookingData['userId'];
    if (userId == null || userId.toString().isEmpty) {
      if (mounted) setState(() => _displayRequesterName = 'N/A');
      return;
    }
    try {
      final userQuery = await FirebaseFirestore.instance
          .collection('user')
          .where('uid', isEqualTo: userId)
          .limit(1)
          .get();

      if (userQuery.docs.isNotEmpty && mounted) {
        final data = userQuery.docs.first.data();
        setState(() {
          _displayRequesterName = data['name'] ?? data['username'] ?? userId;
          _requesterPhoneNumber = data['phoneNumber'];
        });
      } else if (mounted) {
        setState(() {
          _displayRequesterName = userId;
          _requesterPhoneNumber = null;
        });
      }
    } catch (e) {
      debugPrint("Error fetching requester details: $e");
      if (mounted) setState(() => _displayRequesterName = userId);
    }
  }

  // ⭐️ Feedback submit/update
  Future<void> _submitDriverFeedback(String type, String comment) async {
    final String? bookingId = bookingData['bookingId'];
    final String? requesterId = bookingData['userId'];
    final User? driverUser = FirebaseAuth.instance.currentUser;

    if (bookingId == null || requesterId == null || driverUser == null) {
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot submit: Missing trip or user ID.')));
      return;
    }

    if (comment.trim().isEmpty) {
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a comment before submitting.')));
      return;
    }

    final submissionData = {
      'bookingId': bookingId,
      'driverId': driverUser.uid,
      'requesterId': requesterId,
      'comment': comment,
      'type': type.toUpperCase(),
      'submittedAt': FieldValue.serverTimestamp(),
    };

    try {
      await FirebaseFirestore.instance
          .collection('driver_feedback_complaint')
          .doc(bookingId)
          .set(submissionData, SetOptions(merge: true));

      if (!mounted) return;

      final doc = await FirebaseFirestore.instance.collection('driver_feedback_complaint').doc(bookingId).get();

      setState(() {
        _hasSubmittedDriverFeedback = true;
        _submittedFeedbackData = doc.data();
        _showFeedbackDetails = true;
      });

      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$type submitted successfully! You can now view/update it below.')),
      );
    } catch (e) {
      debugPrint('Error submitting driver $type: $e');
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to submit $type. Please try again.')),
      );
    }
  }

  // ⭐️ Feedback dialog
  void _showDriverFeedbackDialog() {
    final TextEditingController commentController = TextEditingController();
    String selectedType = 'Feedback';

    if (_hasSubmittedDriverFeedback && _submittedFeedbackData != null) {
      selectedType = (_submittedFeedbackData!['type'] as String?)?.toLowerCase() == 'complaint' ? 'Complaint' : 'Feedback';
      commentController.text = _submittedFeedbackData!['comment'] ?? '';
    }

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: Text('Driver $selectedType/Complaint'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Select Type:'),
                    Row(
                      children: [
                        Expanded(
                          child: RadioListTile<String>(
                            title: const Text('Feedback'),
                            value: 'Feedback',
                            groupValue: selectedType,
                            onChanged: (value) => setStateDialog(() => selectedType = value!),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        Expanded(
                          child: RadioListTile<String>(
                            title: const Text('Complaint'),
                            value: 'Complaint',
                            groupValue: selectedType,
                            onChanged: (value) => setStateDialog(() => selectedType = value!),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: commentController,
                      minLines: 3,
                      maxLines: 5,
                      maxLength: 250,
                      decoration: InputDecoration(
                        labelText: 'Your Comment/Details (${_hasSubmittedDriverFeedback ? 'Updating' : 'Submitting'})',
                        border: const OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel', style: TextStyle(color: kRejectColor)),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(dialogContext);
                    await _submitDriverFeedback(selectedType, commentController.text);
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
                  child: Text('Submit/Update $selectedType', style: const TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ⭐️ Submitted feedback card helpers
  Widget _buildSubmittedDetailRow(String title, String value, [Color valueColor = const Color(0xFF2E3A59)]) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$title:', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 15, color: valueColor)),
        ],
      ),
    );
  }

  String? _formatTimestamp(dynamic item) {
    if (item == null) return null;

    DateTime? date;
    if (item is Timestamp) {
      date = item.toDate();
    } else if (item is String) {
      date = DateTime.tryParse(item);
    } else if (item is DateTime) {
      date = item;
    }

    if (date != null) {
      String day = date.day.toString();
      String month = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][date.month - 1];
      String year = date.year.toString();
      String weekday = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][date.weekday - 1];

      final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
      final minute = date.minute.toString().padLeft(2, "0");
      final ampm = date.hour >= 12 ? 'PM' : 'AM';

      return "$day $month $year ($weekday) • $hour:$minute $ampm";
    }

    return item.toString();
  }

  Widget _buildSubmittedDriverFeedback() {
    if (!_hasSubmittedDriverFeedback || _submittedFeedbackData == null) {
      return const SizedBox.shrink();
    }

    final data = _submittedFeedbackData!;
    final type = (data['type'] ?? 'FEEDBACK').toString();
    final comment = data['comment'] ?? 'No comment provided.';
    final date = data['submittedAt'] is Timestamp ? _formatTimestamp(data['submittedAt']) : (data['submittedAt'] is String ? data['submittedAt'] : 'N/A');

    final color = type.toUpperCase() == 'COMPLAINT' ? kWarning : kPrimaryColor;

    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () {
              setState(() {
                _showFeedbackDetails = !_showFeedbackDetails;
              });
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Your Submitted ${type.toUpperCase()}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
                Icon(_showFeedbackDetails ? Icons.expand_less : Icons.expand_more, color: color, size: 24),
              ],
            ),
          ),
          if (_showFeedbackDetails) ...[
            const Divider(height: 20),
            _buildSubmittedDetailRow('Comment', comment),
            _buildSubmittedDetailRow('Submitted On', date ?? 'N/A'),
          ],
        ],
      ),
    );
  }

  DocumentType _getDocumentType(String? docName) {
    if (docName == null || docName.isEmpty || docName == 'N/A') return DocumentType.none;
    final name = docName.toLowerCase();
    if (name.endsWith('.pdf')) return DocumentType.pdf;
    if (name.endsWith('.jpg') || name.endsWith('.jpeg') || name.endsWith('.png')) return DocumentType.image;
    return DocumentType.other;
  }

  Future<void> _downloadDocumentDirectly(BuildContext context, String docName, String? base64Data) async {
    if (Navigator.canPop(context)) Navigator.of(context).pop();
    if (base64Data == null || base64Data.isEmpty) return;

    String cleanedBase64Data = base64Data.contains(',') ? base64Data.split(',').last : base64Data;
    Uint8List bytes = base64Decode(cleanedBase64Data);

    try {
      if (kIsWeb) {
        final String mimeType = base64Data.split(':').first.replaceAll('data:', '');
        final href = 'data:$mimeType;base64,$cleanedBase64Data';
        final Uri launchUri = Uri.parse(href);
        // ignore: use_build_context_synchronously
        if (await canLaunchUrl(launchUri)) await launchUrl(launchUri, mode: LaunchMode.externalApplication);
      } else {
        final directory = await getTemporaryDirectory();
        final filePath = '${directory.path}/$docName';
        final file = File(filePath);
        await file.writeAsBytes(bytes);
        await Share.shareXFiles([XFile(filePath)], text: 'Sharing document: $docName');
      }
    } catch (e) {
      debugPrint('File error: $e');
    }
  }

  Future<void> _showDocumentContentDialog(BuildContext context, String docName, String? base64Data) async {
    final docType = _getDocumentType(docName);
    Widget contentWidget;

    if (docType == DocumentType.image && base64Data != null && base64Data.isNotEmpty) {
      String cleanedBase64Data = base64Data.contains(',') ? base64Data.split(',').last : base64Data;
      final bytes = base64Decode(cleanedBase64Data);
      contentWidget = SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Image Preview:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Image.memory(bytes, fit: BoxFit.contain),
          ],
        ),
      );
    } else {
      contentWidget = const Text('Direct preview not supported. Use the Download button.');
    }

    // ignore: use_build_context_synchronously
    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(docName),
          content: contentWidget,
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Exit')),
            TextButton.icon(
              icon: const Icon(Icons.download, color: kApprovedColor),
              label: const Text('Download'),
              onPressed: () => _downloadDocumentDirectly(dialogContext, docName, base64Data),
            ),
          ],
        );
      },
    );
  }

  DateTime? _getPickupDateTime() {
    final rawData = _effectivePickupDateTimeRaw;
    if (rawData != null) {
      if (rawData is Timestamp) return rawData.toDate();
      if (rawData is String) return DateTime.tryParse(rawData);
      if (rawData is DateTime) return rawData;
    }
    return null;
  }

  StartTripState _getStartTripState() {
    final currentStatus = _currentStatus;

    if (!(currentStatus == 'APPROVED' || currentStatus == 'ONGOING' || currentStatus == 'ASSIGNED')) {
      return StartTripState.cannotStart;
    }

    final pickupDateTime = _getPickupDateTime();
    if (pickupDateTime == null) return StartTripState.cannotStart;

    final now = DateTime.now();

    if (pickupDateTime.year != now.year || pickupDateTime.month != now.month || pickupDateTime.day != now.day) {
      if (currentStatus == 'ONGOING') return StartTripState.canStart;
      return StartTripState.cannotStart;
    }

    final Duration timeDifference = now.difference(pickupDateTime);
    if (timeDifference > _maxLateTolerance) return StartTripState.cannotStart;

    if (now.isBefore(pickupDateTime)) return StartTripState.canStart;
    return StartTripState.lateWithConfirmation;
  }

  int _calculateLateMinutes() {
    final pickupDateTime = _getPickupDateTime();
    if (pickupDateTime == null) return 0;
    final now = DateTime.now();
    final difference = now.difference(pickupDateTime);
    if (difference.isNegative) return 0;
    return difference.inMinutes.clamp(0, _maxLateTolerance.inMinutes);
  }

  void _showLateStartConfirmationDialog(int lateMinutes) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        const baseTextStyle = TextStyle(fontSize: 15, color: Colors.black);
        final boldTextStyle = baseTextStyle.copyWith(fontWeight: FontWeight.bold);

        final isReturnTrip = _currentStatus == 'ONGOING';

        final String minuteText = lateMinutes <= 0
            ? 'less than a minute'
            : (lateMinutes == 1 ? '1 minute' : '$lateMinutes minutes');

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: Row(
            children: const [
              Icon(Icons.info_outline, color: kWarning),
              SizedBox(width: 8),
              Expanded(
                child: Text('Late Start Confirmation', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          content: RichText(
            text: TextSpan(
              style: baseTextStyle,
              children: <TextSpan>[
                const TextSpan(text: 'You are currently '),
                TextSpan(text: minuteText, style: boldTextStyle),
                TextSpan(text: ' late for the scheduled ${isReturnTrip ? 'return trip' : 'pickup'}.\n\nAre you sure you want to start navigation now?'),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel', style: TextStyle(color: kRejectColor)),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            TextButton(
              child: Text(isReturnTrip ? 'Start Return Trip' : 'Start Trip',
                  style: const TextStyle(color: kApprovedColor, fontWeight: FontWeight.bold)),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                if (mounted) {
                  Navigator.push(context, MaterialPageRoute(builder: (context) => DriTripPage(tripDetails: bookingData)));
                }
              },
            ),
          ],
        );
      },
    );
  }

  String _getStartTripErrorReason() {
    final currentStatus = _currentStatus;
    final pickupDateTime = _getPickupDateTime();

    if (currentStatus != 'APPROVED' && currentStatus != 'ONGOING' && currentStatus != 'ASSIGNED') {
      return 'Status is $currentStatus. Trip must be APPROVED, ASSIGNED, or ONGOING.';
    }
    if (pickupDateTime == null) return 'Error: Missing or invalid pickup date/time.';

    final now = DateTime.now();
    if (currentStatus != 'ONGOING' &&
        (pickupDateTime.year != now.year || pickupDateTime.month != now.month || pickupDateTime.day != now.day)) {
      return 'Trip is not scheduled for today.';
    }

    return 'Scheduled time was over 1 hour ago. Call admin for more.';
  }

  void _showStartTripErrorDialog(String reason) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: Row(
            children: const [
              Icon(Icons.warning_rounded, color: kRejectColor),
              SizedBox(width: 8),
              Expanded(child: Text('Cannot Start Trip', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
          ),
          content: Text('Reason: $reason\n\nPlease check the scheduled date/time.'),
          actions: <Widget>[
            TextButton(
              child: const Text('Call Admin', style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                DriverActions.callAdmin(context);
              },
            ),
            TextButton(
              child: const Text('OK', style: TextStyle(color: kRejectColor)),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        );
      },
    );
  }

  void _showCallOptionsModal(BuildContext context, String requesterPhone, String requesterName) async {
    final String status = _currentStatus;
    final bool canCallRequester = (status == 'APPROVED' || status == 'ONGOING' || status == 'ASSIGNED');

    final admins = await DriverActions.getAdminContacts();

    // ignore: use_build_context_synchronously
    showModalBottomSheet(
      context: context,
      builder: (modalContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.person),
                title: const Text('Call Requester'),
                subtitle: Text(requesterPhone.isNotEmpty && requesterPhone != 'N/A' ? requesterPhone : 'Phone No: N/A'),
                trailing: Icon(Icons.call, color: canCallRequester ? kApprovedColor : Colors.grey),
                onTap: canCallRequester
                    ? () {
                        Navigator.pop(modalContext);
                        DriverActions.callRequester(requesterPhone);
                      }
                    : null,
              ),
              ...admins.map((admin) => ListTile(
                    leading: const Icon(Icons.support_agent),
                    title: Text(admin.name),
                    subtitle: Text(admin.displayDetail),
                    trailing: const Icon(Icons.call, color: kApprovedColor),
                    onTap: () {
                      Navigator.pop(modalContext);
                      DriverActions.callNumber(admin.callableNumber);
                    },
                  )),
              if (admins.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16.0),
                  child: Text('No admin contacts loaded.'),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPhoneIconButton() {
    final String? requesterPhone = _requesterPhoneNumber;
    final String requesterName = _displayRequesterName;

    return IconButton(
      onPressed: () => _showCallOptionsModal(context, requesterPhone ?? 'N/A', requesterName),
      icon: const Icon(Icons.phone_rounded, color: kPrimaryColor),
      padding: const EdgeInsets.all(8),
    );
  }

  Widget _buildDriverHeader(String? pickupDate, String? status) {
    final dateParts = (pickupDate ?? 'N/A • N/A').split('•');
    final String currentStatus = status?.toUpperCase() ?? 'N/A';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(dateParts[0].trim(), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kPrimaryColor)),
              const SizedBox(height: 4),
              Text(dateParts.length > 1 ? dateParts[1].trim() : 'N/A', style: TextStyle(fontSize: 16, color: Colors.grey.shade700)),
            ]),
          ),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(6)),
              child: Text(currentStatus, style: TextStyle(color: _statusColor(currentStatus), fontSize: 12, fontWeight: FontWeight.bold)),
            ),
            if (currentStatus == 'APPROVED' || currentStatus == 'ONGOING' || currentStatus == 'ASSIGNED') _buildPhoneIconButton(),
          ]),
        ],
      ),
    );
  }

  Widget _buildDriverActionButtons() {
    final String currentStatus = _currentStatus;

    // 1. Start/Return Trip button for APPROVED/ASSIGNED/ONGOING
    if (currentStatus == 'APPROVED' || currentStatus == 'ONGOING' || currentStatus == 'ASSIGNED') {
      final state = _getStartTripState();
      VoidCallback onPressedAction;
      Color buttonColor = kPrimaryColor;

      if (state == StartTripState.canStart) {
        onPressedAction = () {
          if (mounted) {
            Navigator.push(context, MaterialPageRoute(builder: (context) => DriTripPage(tripDetails: bookingData)));
          }
        };
      } else if (state == StartTripState.lateWithConfirmation) {
        onPressedAction = () => _showLateStartConfirmationDialog(_calculateLateMinutes());
      } else {
        onPressedAction = () => _showStartTripErrorDialog(_getStartTripErrorReason());
        buttonColor = Colors.grey.shade600;
      }

      final buttonLabel = currentStatus == 'ONGOING' ? 'Start Return Trip' : 'Start Trip';

      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(buttonLabel),
          onPressed: onPressedAction,
          style: ElevatedButton.styleFrom(backgroundColor: buttonColor, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
        ),
      );
    }

    // 2. Feedback/Complaint buttons for COMPLETE
    if ((currentStatus == 'COMPLETE') && !_hasSubmittedDriverFeedback) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.rate_review),
          label: const Text('Submit Feedback/Complaint'),
          onPressed: _showDriverFeedbackDialog,
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
        ),
      );
    }

    if ((currentStatus == 'COMPLETE') && _hasSubmittedDriverFeedback) {
      final type = (_submittedFeedbackData?['type'] ?? 'Feedback').toString();
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.edit_note),
          label: Text('View/Update Your $type'),
          onPressed: _showDriverFeedbackDialog,
          style: ElevatedButton.styleFrom(backgroundColor: kCompletedColor, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildApprovedByInfoRow(String? approvedBy, String? approvalDateTime) {
    if (approvedBy == null || approvedBy.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kApprovedColor.withOpacity(0.05), borderRadius: BorderRadius.circular(8), border: Border.all(color: kApprovedColor.withOpacity(0.3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('APPROVAL DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kApprovedColor)),
          const Divider(height: 12, color: Colors.transparent),
          Text('Approved by: $approvedBy', style: const TextStyle(fontSize: 15, color: kApprovedColor, fontWeight: FontWeight.w500)),
          Text('Date/Time: ${approvalDateTime ?? 'N/A'}', style: const TextStyle(fontSize: 15, color: kApprovedColor, fontWeight: FontWeight.w500)),
        ]),
      ),
    );
  }

  Widget _buildInfoRow(String title, String? value) {
    final displayValue = value == 'Loading...' ? 'Loading...' : (value ?? 'N/A');
    if (displayValue == 'N/A' || displayValue.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        Text(displayValue, style: const TextStyle(fontSize: 16, color: Color(0xFF2E3A59))),
        const Divider(height: 16),
      ]),
    );
  }

  Widget _buildDownloadableInfoRow(String title, String? docName, String? base64Data) {
    if (docName == null || docName == 'N/A' || docName.trim().isEmpty) return _buildInfoRow(title, 'No Document Uploaded');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        InkWell(
          onTap: () => _showDocumentContentDialog(context, docName, base64Data),
          child: Row(children: [
            const Icon(Icons.description, color: kPrimaryColor, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(docName, style: const TextStyle(fontSize: 16, color: kPrimaryColor, decoration: TextDecoration.underline))),
            const Icon(Icons.open_in_new, color: kPrimaryColor, size: 18),
          ]),
        ),
        const Divider(height: 16),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String currentStatus = _currentStatus;
    final String? pickupDateSafe = _formatTimestamp(_effectivePickupDateTimeRaw);
    final String? returnDateSafe = _formatTimestamp(bookingData['originalReturnDateTime']);

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryColor,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white), onPressed: () => Navigator.pop(context)),
        title: const Text('Trip Details', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(children: [
            _buildDriverHeader(pickupDateSafe, currentStatus),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8)]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (bookingData['approvedBy'] != null) _buildApprovedByInfoRow(bookingData['approvedBy'], _formatTimestamp(bookingData['approvalDateTime'])),
                _buildInfoRow('Booking ID', bookingData['bookingId']),
                _buildInfoRow('Requester', _displayRequesterName),
                _buildInfoRow('Requester Phone', _requesterPhoneNumber),
                _buildInfoRow('Vehicle Type', bookingData['model']),
                _buildInfoRow('Plate Number', bookingData['plate']),
                _buildInfoRow('Pick-Up Date & Time (Current)', pickupDateSafe),
                _buildInfoRow('Return Date & Time (Original)', returnDateSafe),
                _buildInfoRow('Number of Pax', bookingData['pax']?.toString()),
                _buildInfoRow('Pick-Up Location (Current)', _effectivePickupLocation),
                _buildInfoRow('Destination (Current)', _effectiveDestination),
                _buildInfoRow('Purpose', bookingData['purpose']),
                _buildInfoRow('Estimated KM', _estimatedKm),
                _buildDownloadableInfoRow('Supported Document', _uploadedDocName, _uploadedDocumentBase64),
              ]),
            ),

            // ⭐️ Permanent feedback display
            if (currentStatus == 'COMPLETE') _buildSubmittedDriverFeedback(),
          ]),
        ),
      ),
      bottomNavigationBar: Padding(padding: const EdgeInsets.all(16.0), child: _buildDriverActionButtons()),
    );
  }
}
