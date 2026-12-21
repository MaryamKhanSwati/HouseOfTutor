import 'package:flutter/material.dart';

import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
import 'package:house_of_tutor/TutorMyProfile.dart';
import 'package:house_of_tutor/services/favourite_tutors_service.dart';

/// Favourite Tutors screen - one place with every tutor the student
/// has saved with the heart icon.
///
/// Each card shows the tutor's name, profile picture (initials avatar,
/// the Users table has no picture column), qualification, experience,
/// rating and subjects. Tapping a card opens the tutor's complete
/// profile ([TutorProfile]); the heart removes the tutor again.
///
/// Data comes from GET api/FavouriteTutor/my-favourites.
class StudentFavouriteTutors extends StatefulWidget {
  const StudentFavouriteTutors({super.key});

  @override
  State<StudentFavouriteTutors> createState() =>
      _StudentFavouriteTutorsState();
}

class _StudentFavouriteTutorsState extends State<StudentFavouriteTutors> {
  // ============================================================
  // COLORS
  // ============================================================

  static const Color primaryColor = Color(0xFF1E8E7E);
  static const Color backgroundColor = Color(0xFFF4F6F8);
  static const Color textColor = Color(0xFF263238);
  static const Color mutedColor = Color(0xFF607D8B);

  // ============================================================
  // STATE
  // ============================================================

  bool isLoading = true;
  String errorMessage = '';
  List<dynamic> favourites = <dynamic>[];

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    // Keep the screen fresh when a heart is used on this screen.
    FavouriteTutorsStore.instance.addListener(_onStoreChanged);

    loadFavourites();
  }

  @override
  void dispose() {
    FavouriteTutorsStore.instance.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    // A heart toggle happened somewhere (probably this screen's
    // cards). Refresh the list so removed tutors disappear and the
    // order reflects the latest favourites.
    loadFavourites(silent: true);
  }

  // ============================================================
  // DATA
  // ============================================================

  Future<void> loadFavourites({bool silent = false}) async {
    if (!mounted) return;

    if (!silent) {
      setState(() {
        isLoading = true;
        errorMessage = '';
      });
    }

    try {
      final List<dynamic> data =
          await FavouriteTutorsStore.instance.fetchMyFavourites();

      if (!mounted) return;

      setState(() {
        favourites = data;
        errorMessage = '';
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        favourites = <dynamic>[];
        errorMessage = e
            .toString()
            .replaceFirst('Exception: ', '');
        isLoading = false;
      });
    }
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String _initials(String name) {
    return name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .map((word) => word[0])
        .take(2)
        .join()
        .toUpperCase();
  }

  int _intOf(dynamic value) {
    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  double _doubleOf(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _textOf(dynamic value, [String fallback = 'Not provided']) {
    final String text = value?.toString().trim() ?? '';

    if (text.isEmpty || text.toLowerCase() == 'null') {
      return fallback;
    }

    return text;
  }

  // ============================================================
  // ACTIONS
  // ============================================================

  void _openProfile(Map favourite) {
    final int tutorId = _intOf(favourite['tutor_id']);

    if (tutorId <= 0) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TutorProfile(
          tutorId: tutorId,
          initialTutorName:
              _textOf(favourite['tutor_name'], 'Tutor'),
        ),
      ),
    ).then((_) => loadFavourites(silent: true));
  }

  // ============================================================
  // TUTOR CARD
  // ============================================================

  Widget _buildFavouriteCard(dynamic favourite) {
    if (favourite is! Map) {
      return const SizedBox.shrink();
    }

    final String name = _textOf(favourite['tutor_name'], 'Tutor');
    final String qualification =
        _textOf(favourite['qualification']);
    final String experience =
        _textOf(favourite['experience'], '0');
    final double rating = _doubleOf(favourite['average_rating']);
    final int reviews = _intOf(favourite['total_reviews']);
    final int tutorId = _intOf(favourite['tutor_id']);

    final List<String> subjects = <String>[];
    final dynamic rawSubjects = favourite['subjects'];

    if (rawSubjects is List) {
      for (final dynamic subject in rawSubjects) {
        final String text = subject.toString().trim();

        if (text.isNotEmpty) {
          subjects.add(text);
        }
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openProfile(favourite),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ---- HEADER: picture, name, rating, heart ----
                Row(
                  children: [
                    Container(
                      height: 52,
                      width: 52,
                      decoration: BoxDecoration(
                        color: Colors.teal.shade50,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Text(
                          _initials(name).isEmpty
                              ? 'T'
                              : _initials(name),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: primaryColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                color: Colors.amber,
                                size: 17,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  reviews > 0
                                      ? '${rating.toStringAsFixed(1)} '
                                          '($reviews reviews)'
                                      : 'New tutor - no reviews yet',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.black54,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Heart = remove from favourites.
                    FavouriteHeartButton(
                      key: ValueKey('fav-screen-heart-$tutorId'),
                      tutorId: tutorId > 0 ? tutorId : null,
                      tutorName: name,
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // ---- QUALIFICATION ----
                Row(
                  children: [
                    const Icon(
                      Icons.school_outlined,
                      size: 17,
                      color: primaryColor,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        qualification,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                // ---- EXPERIENCE ----
                Row(
                  children: [
                    const Icon(
                      Icons.workspace_premium_outlined,
                      size: 17,
                      color: primaryColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$experience year${experience == '1' ? '' : 's'} '
                      'of experience',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // ---- SUBJECTS ----
                const Text(
                  'SUBJECTS',
                  style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w700,
                    color: mutedColor,
                  ),
                ),
                const SizedBox(height: 7),
                if (subjects.isEmpty)
                  const Text(
                    'No subjects added yet.',
                    style: TextStyle(
                      fontSize: 12,
                      color: mutedColor,
                    ),
                  )
                else
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: subjects
                        .map(
                          (subject) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F5F2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              subject,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: primaryColor,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),

                const SizedBox(height: 12),

                // ---- OPEN PROFILE HINT ----
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: const [
                    Text(
                      'View complete profile',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: primaryColor,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 15,
                      color: primaryColor,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // EMPTY / ERROR VIEWS
  // ============================================================

  Widget _buildEmptyView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 86,
              width: 86,
              decoration: BoxDecoration(
                color: Colors.teal.shade50,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.favorite_border_rounded,
                size: 44,
                color: Color(0xFFE25555),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'No favourite tutors yet',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap the heart icon on any tutor to save '
              'them here for quick access.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: mutedColor,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
              ),
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.search_rounded),
              label: const Text('Find tutors'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: Colors.red.shade300,
            ),
            const SizedBox(height: 14),
            Text(
              errorMessage.isEmpty
                  ? 'Unable to load favourite tutors.'
                  : errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: mutedColor,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => loadFavourites(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: textColor,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Favourite Tutors',
          style: TextStyle(
            color: textColor,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: Color(0xFFE7EDF2)),
        ),
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: primaryColor),
            )
          : favourites.isEmpty
              ? (errorMessage.isEmpty
                  ? _buildEmptyView()
                  : _buildErrorView())
              : RefreshIndicator(
                  color: primaryColor,
                  onRefresh: () => loadFavourites(silent: true),
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    itemCount: favourites.length,
                    itemBuilder: (context, index) {
                      return _buildFavouriteCard(favourites[index]);
                    },
                  ),
                ),
    );
  }
}
