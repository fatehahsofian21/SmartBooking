import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smartbooking/AppDash.dart';
import 'package:smartbooking/AppHistory.dart';
import 'package:smartbooking/approval.dart'; // For navigation
import 'package:intl/intl.dart'; // To format the date

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kRejectColor = Color(0xFFdc3545); // For Complaint highlighting
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94); // For Feedback highlighting

class ComfeedPage extends StatefulWidget {
  const ComfeedPage({super.key});

  @override
  State<ComfeedPage> createState() => _ComfeedPageState();
}

class _ComfeedPageState extends State<ComfeedPage> {
  final int _currentIndex = 3;
  
  // Define two collection names for the two feedback sources
  final String _userToDriverCollection = 'feedback_complaint'; 
  final String _driverToUserCollection = 'driver_feedback_complaint'; 

  // Source Filter State (Controls which collection(s) to query, including the new Rating option)
  String _selectedSourceFilter = 'All Sources'; // Options: 'All Sources', 'User to Driver', 'Driver to User', 'Driver Rating'

  // *** SEARCH IMPLEMENTATION ***
  bool _isSearching = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim();
      });
    });
  }
  
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onTabTapped(int index) {
    if (index == _currentIndex) return;

    switch (index) {
      case 0: // Home
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (context) => const AppDash()));
        break;
      case 1: // List Booking
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (context) => const ApprovalPage()));
        break;
      case 2: // History
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (context) => const AppHistoryPage()));
        break;
      case 3:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Tab length is now 3: All, Complaint, Feedback
    return DefaultTabController(
      length: 3, 
      child: Scaffold(
        backgroundColor: kBackgroundColor,
        appBar: AppBar(
          title: _isSearching
            ? TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white),
                cursorColor: Colors.white,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search Booking ID, Details, Driver ID...', 
                  hintStyle: TextStyle(color: Colors.white70, fontStyle: FontStyle.italic),
                  border: InputBorder.none,
                ),
                onSubmitted: (_) {
                  FocusScope.of(context).unfocus();
                },
              )
            : Row( // Combined title and dropdown filter
                children: [
                  const Text(' '),
                  Flexible(
                    child: DropdownButton<String>(
                      value: _selectedSourceFilter.isNotEmpty 
                        ? _selectedSourceFilter 
                        : 'All Sources',  // Ensure there's always a valid value
                      dropdownColor: kPrimaryColor,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17),
                      icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
                      underline: const SizedBox(),
                      items: <String>['All Sources', 'User to Driver', 'Driver to User', 'Driver Rating']  // List should not be empty
                            .map<DropdownMenuItem<String>>((String value) {
                              return DropdownMenuItem<String>(
                                value: value,
                                child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 15)),
                              );
                            }).toList(),
                      onChanged: (String? newValue) {
                        setState(() {
                          _selectedSourceFilter = newValue ?? 'All Sources'; // Ensure a default value is set
                          // Clear search on major filter change
                          _searchController.clear();
                          _searchQuery = '';
                          FocusScope.of(context).unfocus(); 
                        });
                      },
                    ),
                  ),
                ],
              ),
          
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
          // TabBar only appears when not viewing the Rating Summary
          bottom: _selectedSourceFilter != 'Driver Rating'
            ? const TabBar(
                isScrollable: false,
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  Tab(text: 'All'),
                  Tab(text: 'Complaint'),
                  Tab(text: 'Feedback'),
                  // Removed Rating Tab
                ],
              )
            : null, // No TabBar for Rating Summary
        ),
        body: _selectedSourceFilter == 'Driver Rating'
          // Body for Rating Summary
          ? _DriverRatingSummary(
              userToDriverCollection: _userToDriverCollection, 
              driverToUserCollection: _driverToUserCollection
            )
          // Body for All, Complaint, Feedback Tabs
          : TabBarView(
              children: [
                // Tab 1: All Type - uses the source filter
                _FeedbackTypeView(
                    selectedSourceFilter: _selectedSourceFilter,
                    filterType: 'ALL', 
                    userToDriverCollection: _userToDriverCollection, 
                    driverToUserCollection: _driverToUserCollection, 
                    searchQuery: _searchQuery
                ),
                // Tab 2: Complaint Type - uses the source filter
                _FeedbackTypeView(
                    selectedSourceFilter: _selectedSourceFilter,
                    filterType: 'COMPLAINT', 
                    userToDriverCollection: _userToDriverCollection, 
                    driverToUserCollection: _driverToUserCollection, 
                    searchQuery: _searchQuery
                ),
                // Tab 3: Feedback Type - uses the source filter
                _FeedbackTypeView(
                    selectedSourceFilter: _selectedSourceFilter,
                    filterType: 'FEEDBACK', 
                    userToDriverCollection: _userToDriverCollection, 
                    driverToUserCollection: _driverToUserCollection, 
                    searchQuery: _searchQuery
                ),
              ],
            ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: _onTabTapped,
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
      ),
    );
  }
}

class FeedbackDisplayItem {
  final String type;
  final String bookingId;
  final String message;
  final double? rating;
  final Timestamp timestamp;
  final String? category; 
  final String? severity; 
  final String? driverId;
  final String? userId;
  final String source; 

  FeedbackDisplayItem({
    required this.type,
    required this.bookingId,
    required this.message,
    this.rating,
    required this.timestamp,
    this.category,
    this.severity,
    this.driverId,
    this.userId,
    required this.source, 
  });
}

// *** SUPER SEARCH HELPER ***
bool _filterFeedback(Map<String, dynamic> data, String searchQuery) {
  if (searchQuery.isEmpty) return true;
  final queryLower = searchQuery.toLowerCase();

  if (data['bookingId']?.toString().toLowerCase().contains(queryLower) == true) return true; 
  if (data['driverId']?.toString().toLowerCase().contains(queryLower) == true) return true; 
  if (data['userId']?.toString().toLowerCase().contains(queryLower) == true) return true;
  if (data['requesterId']?.toString().toLowerCase().contains(queryLower) == true) return true; 

  final complaint = data['complaint'] as Map<String, dynamic>?;
  if (complaint != null) {
    if (complaint['category']?.toString().toLowerCase().contains(queryLower) == true) return true;
    if (complaint['details']?.toString().toLowerCase().contains(queryLower) == true) return true;
    if (complaint['type']?.toString().toLowerCase().contains(queryLower) == true) return true; 
  }

  final feedback = data['feedback'] as Map<String, dynamic>?;
  if (feedback != null) {
    if (feedback['comment']?.toString().toLowerCase().contains(queryLower) == true) return true;
    if (feedback['type']?.toString().toLowerCase().contains(queryLower) == true) return true; 
  }
  
  // Fallback for simple/legacy documents
  final simpleType = data['type'] as String?;
  final simpleComment = data['comment'] as String?;
  if (simpleType?.toLowerCase().contains(queryLower) == true) return true;
  if (simpleComment?.toLowerCase().contains(queryLower) == true) return true;

  return false;
}

// --- HELPER FUNCTION: Process Documents from a Single Collection ---
List<FeedbackDisplayItem> _processDocuments(List<QueryDocumentSnapshot> docs, String source, String searchQuery, String filterType) {
  final List<FeedbackDisplayItem> items = [];
  final bool filterAll = filterType == 'ALL';
  final bool filterComplaint = filterType == 'COMPLAINT';
  final bool filterFeedback = filterType == 'FEEDBACK';
  
  for (var doc in docs) {
    final data = doc.data() as Map<String, dynamic>;
    if (!_filterFeedback(data, searchQuery)) continue;

    final bookingId = data['bookingId'] ?? doc.id;
    final driverId = data['driverId'];
    final userId = data['userId'] ?? data['requesterId']; 

    final complaint = data['complaint'] as Map<String, dynamic>?;
    final feedback = data['feedback'] as Map<String, dynamic>?;
    
    // Check for Complaint data
    if (complaint != null && complaint.isNotEmpty && (filterAll || filterComplaint)) {
      items.add(FeedbackDisplayItem(
        type: complaint['type'] ?? 'COMPLAINT',
        bookingId: bookingId,
        message: complaint['details'] ?? 'No complaint details.',
        rating: (complaint['rating'] as num?)?.toDouble(),
        timestamp: complaint['submittedAt'] as Timestamp? ?? Timestamp.now(),
        category: complaint['category'],
        driverId: driverId,
        userId: userId,
        source: source, 
      ));
    }

    // Check for Feedback data
    if (feedback != null && feedback.isNotEmpty && (filterAll || filterFeedback)) {
      items.add(FeedbackDisplayItem(
        type: feedback['type'] ?? 'FEEDBACK', 
        bookingId: bookingId,
        message: feedback['comment'] ?? 'No feedback comment.',
        rating: (feedback['rating'] as num?)?.toDouble(),
        timestamp: feedback['submittedAt'] as Timestamp? ?? Timestamp.now(),
        driverId: driverId,
        userId: userId,
        source: source, 
      ));
    }
    
    // Fallback for simple/legacy documents (must match type filter)
    if (complaint == null && feedback == null) {
       final simpleType = data['type'] as String?;
       final simpleComment = data['comment'] as String?;
       final isSimpleComplaint = simpleType?.toUpperCase() == 'COMPLAINT';
       final isSimpleFeedback = simpleType?.toUpperCase() == 'FEEDBACK';

       if (simpleType != null && simpleComment != null) {
          if (filterAll || (filterComplaint && isSimpleComplaint) || (filterFeedback && isSimpleFeedback)) {
             items.add(FeedbackDisplayItem(
              type: simpleType,
              bookingId: bookingId,
              message: simpleComment,
              rating: (data['rating'] as num?)?.toDouble(),
              timestamp: data['submittedAt'] as Timestamp? ?? Timestamp.now(),
              driverId: driverId,
              userId: userId,
              source: source,
            ));
          }
       }
    }
  }
  return items;
}


// --- WIDGET: Combined Type/Source View (Replaces All/Complaint/Feedback Tabs) ---
class _FeedbackTypeView extends StatelessWidget {
  final String selectedSourceFilter;
  final String filterType; 
  final String userToDriverCollection;
  final String driverToUserCollection;
  final String searchQuery;
  
  const _FeedbackTypeView({
    required this.selectedSourceFilter,
    required this.filterType,
    required this.userToDriverCollection, 
    required this.driverToUserCollection, 
    required this.searchQuery
  });

  // Fetch data based on the selected filter
  Future<List<FeedbackDisplayItem>> _fetchData() async {
    final firestore = FirebaseFirestore.instance;
    List<QuerySnapshot> snapshots = [];

    if (selectedSourceFilter == 'All Sources') {
      snapshots = await Future.wait([
        firestore.collection(userToDriverCollection).get(),
        firestore.collection(driverToUserCollection).get(),
      ]);
    } else if (selectedSourceFilter == 'User to Driver') {
      snapshots = [await firestore.collection(userToDriverCollection).get()];
    } else if (selectedSourceFilter == 'Driver to User') {
      snapshots = [await firestore.collection(driverToUserCollection).get()];
    } else {
      return []; 
    }

    final List<FeedbackDisplayItem> combinedItems = [];
    if (selectedSourceFilter == 'All Sources') {
      combinedItems.addAll(_processDocuments(snapshots[0].docs, 'User to Driver', searchQuery, filterType));
      combinedItems.addAll(_processDocuments(snapshots[1].docs, 'Driver to User', searchQuery, filterType));
    } else if (selectedSourceFilter == 'User to Driver') {
      combinedItems.addAll(_processDocuments(snapshots[0].docs, 'User to Driver', searchQuery, filterType));
    } else if (selectedSourceFilter == 'Driver to User') {
      combinedItems.addAll(_processDocuments(snapshots[0].docs, 'Driver to User', searchQuery, filterType));
    }
    
    return combinedItems;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<FeedbackDisplayItem>>(
      future: _fetchData(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));

        final List<FeedbackDisplayItem> displayItems = snapshot.data ?? [];

        // Apply sorting (timestamp desc)
        if (searchQuery.isNotEmpty) {
           displayItems.sort((a, b) {
             final aMatch = a.bookingId.toLowerCase().contains(searchQuery.toLowerCase());
             final bMatch = b.bookingId.toLowerCase().contains(searchQuery.toLowerCase());
             if (aMatch && !bMatch) return -1;
             if (!aMatch && bMatch) return 1;
             return b.timestamp.compareTo(a.timestamp);
           });
        } else {
             displayItems.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        }
        
        final filterLabel = filterType == 'ALL' ? 'items' : filterType.toLowerCase();
        final noItemsMessage = searchQuery.isEmpty 
          ? "No $filterLabel found for $selectedSourceFilter."
          : "No matches for \"$searchQuery\" in $selectedSourceFilter.";

        if (displayItems.isEmpty) return _NoItemsFound(message: noItemsMessage);

        return ListView.builder(
          padding: const EdgeInsets.all(8.0),
          itemCount: displayItems.length,
          itemBuilder: (context, index) {
            return _FeedbackCard(item: displayItems[index], searchQuery: searchQuery);
          },
        );
      },
    );
  }
}

// --- WIDGET: Individual Card with Highlighting (from previous step) ---
class _FeedbackCard extends StatefulWidget {
  final FeedbackDisplayItem item;
  final String searchQuery;
  const _FeedbackCard({required this.item, required this.searchQuery});

  @override
  State<_FeedbackCard> createState() => _FeedbackCardState();
}

class _FeedbackCardState extends State<_FeedbackCard> {
  bool _isExpanded = false;
  
  Widget _buildHighlightedText(String fullText, String highlightText, {TextStyle? defaultStyle}) {
    defaultStyle = defaultStyle ?? const TextStyle(fontSize: 14.5, color: Colors.black87);
    if (highlightText.isEmpty || !fullText.toLowerCase().contains(highlightText.toLowerCase())) {
        return Text(fullText, style: defaultStyle);
    }

    final String baseText = fullText;
    final String target = highlightText;
    final targetLower = target.toLowerCase();
    List<TextSpan> spans = [];
    int current = 0;
    
    while (current < baseText.length) {
      final matchIndex = baseText.toLowerCase().indexOf(targetLower, current);
      if (matchIndex == -1) {
        spans.add(TextSpan(text: baseText.substring(current), style: defaultStyle));
        break;
      }
      if (matchIndex > current) {
        spans.add(TextSpan(text: baseText.substring(current, matchIndex), style: defaultStyle));
      }
      final matchEnd = matchIndex + target.length;
      spans.add(TextSpan(
        text: baseText.substring(matchIndex, matchEnd),
        style: defaultStyle.copyWith(
          fontWeight: FontWeight.w900,
          backgroundColor: Colors.yellow,
          color: Colors.black, 
        ),
      ));
      current = matchEnd;
    }
    return RichText(text: TextSpan(style: defaultStyle, children: spans));
  }

  @override
  Widget build(BuildContext context) {
    final isComplaint = widget.item.type.toUpperCase().contains('COMPLAINT');
    Color iconColor = isComplaint ? Colors.red.shade700 : Colors.blue.shade700;
    
    final submittedDate = DateFormat('dd MMM yyyy, hh:mm a').format(widget.item.timestamp.toDate());

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 8.0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHighlightedText(
                        'Booking ID: ${widget.item.bookingId}',
                        widget.searchQuery,
                        defaultStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.black87),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Source: ${widget.item.source}', 
                        style: TextStyle(fontSize: 12, color: Colors.grey[600], fontStyle: FontStyle.italic)
                      ),
                    ],
                  ),
                ),
                Text(
                  isComplaint ? 'Complaint' : 'Feedback',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: iconColor),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: AnimatedCrossFade(
              duration: const Duration(milliseconds: 300),
              crossFadeState: _isExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              firstChild: const SizedBox(height: 10),
              secondChild: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 20),
                  Row(
                    children: [
                      Icon(Icons.calendar_month_rounded, size: 18, color: Colors.grey[600]),
                      const SizedBox(width: 8),
                      Text('Submitted: $submittedDate', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (widget.item.driverId != null) ...[
                     Row(
                      children: [
                        Icon(Icons.local_taxi_rounded, size: 18, color: Colors.grey[600]),
                        const SizedBox(width: 8),
                        _buildHighlightedText('Driver ID: ${widget.item.driverId}', widget.searchQuery, defaultStyle: TextStyle(color: Colors.grey[600], fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (widget.item.userId != null) ...[
                     Row(
                      children: [
                        Icon(Icons.person_rounded, size: 18, color: Colors.grey[600]),
                        const SizedBox(width: 8),
                        _buildHighlightedText('User ID: ${widget.item.userId}', widget.searchQuery, defaultStyle: TextStyle(color: Colors.grey[600], fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (isComplaint && widget.item.category != null) ...[
                    Row(
                      children: [
                        Icon(Icons.category_rounded, size: 18, color: Colors.grey[600]),
                        const SizedBox(width: 8),
                        _buildHighlightedText('Category: ${widget.item.category ?? 'N/A'}', widget.searchQuery, defaultStyle: TextStyle(color: Colors.grey[600], fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (widget.item.rating != null) ...[
                    Row(
                      children: [
                        Icon(Icons.star_rounded, size: 18, color: Colors.amber),
                        const SizedBox(width: 8),
                        Text('Rating: ${widget.item.rating!.toStringAsFixed(1)} / 5', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  const Text('Details:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 4),
                  _buildHighlightedText(widget.item.message, widget.searchQuery),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
          
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: GestureDetector(
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(_isExpanded ? 'Show Less' : 'Show More', style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.w600)),
                  Icon(_isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: kPrimaryColor, size: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// --- WIDGET: Rating Summary with Batch Updates (FIXED document data access) ---
class _DriverRatingSummary extends StatelessWidget {
  final String userToDriverCollection;
  final String driverToUserCollection;
  
  const _DriverRatingSummary({
    required this.userToDriverCollection,
    required this.driverToUserCollection,
  });

  Future<void> _updateDriverRatingsInFirebase(Map<String, List<double>> driverRatings, List<MapEntry<String, double>> averageRatings) async {
    if (averageRatings.isEmpty) return;
    final firestore = FirebaseFirestore.instance;
    final usersCollection = firestore.collection('user');
    final batch = firestore.batch();

    try {
      final driverQuerySnapshot = await usersCollection.where('role', isEqualTo: 'driver').get();
      final Set<String> validDriverIds = driverQuerySnapshot.docs.map((doc) => doc.id).toSet();
      
      int driversToUpdate = 0;
      for (var entry in averageRatings) {
        final driverId = entry.key;
        final averageRating = entry.value;

        if (driverId != 'DRIVER_N/A' && validDriverIds.contains(driverId)) {
          final driverDocRef = usersCollection.doc(driverId);
          final totalReviews = driverRatings[driverId]!.length;
          batch.set(driverDocRef, {
              'averageRating': double.parse(averageRating.toStringAsFixed(2)), 
              'totalReviews': totalReviews, 
            }, SetOptions(merge: true));
          driversToUpdate++;
        }
      }
      if (driversToUpdate > 0) await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        debugPrint("PERMISSION DENIED FOR RATING UPDATE: ${e.message}");
      }
      rethrow;
    }
  }
  
  Future<List<MapEntry<String, double>>> _fetchAndCalculateRatings() async {
     final firestore = FirebaseFirestore.instance;
     
    final results = await Future.wait([
        firestore.collection(userToDriverCollection).get(),
        firestore.collection(driverToUserCollection).get(), 
    ]);
    
    final allDocs = [...results[0].docs, ...results[1].docs];

    final Map<String, List<double>> driverRatings = {};
    for (var doc in allDocs) {
      final data = doc.data();
      final driverId = data['driverId'] as String? ?? 'DRIVER_N/A'; 
      if (driverId == 'DRIVER_N/A') continue; 

      final f = data['feedback'] as Map<String, dynamic>?;
      if (f != null && f['rating'] != null) {
        driverRatings.putIfAbsent(driverId, () => []).add((f['rating'] as num).toDouble());
      }
      final c = data['complaint'] as Map<String, dynamic>?;
      if (c != null && c['rating'] != null) {
        driverRatings.putIfAbsent(driverId, () => []).add((c['rating'] as num).toDouble());
      }
      
       if (f == null && c == null && data['rating'] != null) {
         driverRatings.putIfAbsent(driverId, () => []).add((data['rating'] as num).toDouble());
       }
    }
    
    final averageRatings = driverRatings.entries.map((e) => MapEntry(e.key, e.value.reduce((a, b) => a + b) / e.value.length)).toList();
    
    _updateDriverRatingsInFirebase(driverRatings, averageRatings);
    
    return averageRatings;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MapEntry<String, double>>>(
      future: _fetchAndCalculateRatings(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) {
          if (snapshot.error.toString().contains('permission-denied')) {
            return const _NoItemsFound(
              message: "Permission Denied: Cannot update/read driver ratings. Check Firestore rules.", 
              icon: Icons.security_rounded
            );
          }
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        
        final averageRatings = snapshot.data ?? [];
        averageRatings.sort((a, b) => b.value.compareTo(a.value));
        
        if (averageRatings.isEmpty) return const _NoItemsFound(message: "No driver ratings yet.");

        return ListView.builder(
          padding: const EdgeInsets.all(8.0),
          itemCount: averageRatings.length,
          itemBuilder: (context, index) {
            final entry = averageRatings[index];
            final firestore = FirebaseFirestore.instance;

            return FutureBuilder<DocumentSnapshot>(
              future: firestore.collection('user').doc(entry.key).get(),
              builder: (context, userSnapshot) {
                 
                 final exists = userSnapshot.hasData && userSnapshot.data!.exists;
                 final docData = exists ? userSnapshot.data!.data() as Map<String, dynamic>? : null;

                 final totalReviews = exists && docData!.containsKey('totalReviews')
                    ? docData['totalReviews']?.toString() ?? '...' 
                    : '...';
                 
                 // FIX: Logic to use Driver ID as the primary fallback, checking for 'name' first
                 String driverIdentifier = 'Driver ID: ${entry.key}';
                 if (exists && docData != null) {
                   if (docData.containsKey('name') && docData['name'] != null) {
                     // Use name if it exists
                     driverIdentifier = docData['name'].toString();
                   } else {
                     // Fallback to Driver ID (already set)
                     driverIdentifier = 'Driver ID: ${entry.key}';
                   }
                 }

                return Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: const CircleAvatar(backgroundColor: kPrimaryColor, child: Icon(Icons.person, color: Colors.white)),
                    title: Text(driverIdentifier, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('$totalReviews reviews'),
                    trailing: Text(entry.value.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: kPrimaryColor)),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

// --- FIXED UTILITY WIDGET ---
class _NoItemsFound extends StatelessWidget {
  final String message;
  final IconData icon;

  const _NoItemsFound({
    this.message = "No items found.",
    this.icon = Icons.info_outline, 
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 60, color: Colors.grey[300]),
          const SizedBox(height: 10),
          Text(message, style: const TextStyle(color: Colors.grey, fontSize: 16)),
        ],
      ),
    );
  }
}