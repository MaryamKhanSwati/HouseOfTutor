import 'package:flutter/material.dart';

import 'package:house_of_tutor/CompareWidgets.dart';
import 'package:house_of_tutor/StudentFavouriteTutors.dart';
import 'package:house_of_tutor/TutorMyProfile.dart';
import 'package:house_of_tutor/services/favourite_tutors_service.dart';

/// Shared building blocks of the Favourite Tutors feature:
///   * [FavouriteHeartButton] - the heart icon shown on every tutor
///     card and on the tutor profile screen,
///   * [FavouriteTutorsSection] - the Favourite Tutors block on the
///     student dashboard.
class FavouriteTutorColors {
  FavouriteTutorColors._();

  static const Color primary = CompareColors.primary;
  static const Color text = CompareColors.text;

  /// Filled heart colour.
  static const Color heart = Color(0xFFE25555);

  /// Outline heart colour.
  static const Color heartOutline = Color(0xFF90A4AE);

  static const Color cardBorder = Color(0xFFE7EDF2);
  static const Color muted = Color(0xFF607D8B);
}

// ============================================================
// HEART BUTTON
// ============================================================

/// Heart icon that saves / removes a tutor from the student's
/// favourites list.
///
/// Used on tutor listing cards (Find Tutor, Find Non-Visiting Tutor,
/// Top Tutors) and on the full tutor profile. Every instance listens
/// to [FavouriteTutorsStore] so tapping one heart instantly updates
/// the same tutor's heart everywhere else on screen.
class FavouriteHeartButton extends StatefulWidget {
  final int? tutorId;
  final String tutorName;
  final double iconSize;

  const FavouriteHeartButton({
    super.key,
    required this.tutorId,
    this.tutorName = 'this tutor',
    this.iconSize = 24,
  });

  @override
  State<FavouriteHeartButton> createState() => _FavouriteHeartButtonState();
}

class _FavouriteHeartButtonState extends State<FavouriteHeartButton> {
  @override
  void initState() {
    super.initState();

    // Warm the shared heart cache once per login.
    FavouriteTutorsStore.instance.ensureLoaded();
    FavouriteTutorsStore.instance.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    FavouriteTutorsStore.instance.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _toggle() async {
    final int? tutorId = widget.tutorId;

    if (tutorId == null) return;

    final FavouriteToggleResult result =
        await FavouriteTutorsStore.instance.toggle(
      tutorId,
      tutorName: widget.tutorName,
    );

    if (!mounted) return;

    final String name = widget.tutorName.trim().isEmpty
        ? 'Tutor'
        : widget.tutorName.trim();

    switch (result) {
      case FavouriteToggleResult.added:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$name added to your favourites.'),
            duration: const Duration(seconds: 2),
          ),
        );
        break;

      case FavouriteToggleResult.removed:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$name removed from your favourites.'),
            duration: const Duration(seconds: 2),
          ),
        );
        break;

      case FavouriteToggleResult.error:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not update favourites. Please try again.',
            ),
            duration: Duration(seconds: 2),
          ),
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final int? tutorId = widget.tutorId;

    if (tutorId == null) {
      return const SizedBox.shrink();
    }

    final bool isFavourite =
        FavouriteTutorsStore.instance.isFavourite(tutorId);

    return IconButton(
      key: ValueKey('favourite-heart-$tutorId'),
      tooltip: isFavourite
          ? 'Remove from favourites'
          : 'Add to favourites',
      onPressed: _toggle,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints(
        minWidth: widget.iconSize + 12,
        minHeight: widget.iconSize + 12,
      ),
      icon: Icon(
        isFavourite ? Icons.favorite : Icons.favorite_border_rounded,
        color: isFavourite
            ? FavouriteTutorColors.heart
            : FavouriteTutorColors.heartOutline,
        size: widget.iconSize,
      ),
    );
  }
}

// ============================================================
// DASHBOARD SECTION
// ============================================================

/// "Favourite Tutors" block on the student dashboard.
///
/// Shows the saved tutors (name, picture, qualification, experience,
/// rating, subjects summary) and a "See all" link that opens the full
/// [StudentFavouriteTutors] screen. Reloads automatically whenever a
/// heart is tapped anywhere in the app.
class FavouriteTutorsSection extends StatefulWidget {
  const FavouriteTutorsSection({super.key});

  @override
  State<FavouriteTutorsSection> createState() => _FavouriteTutorsSectionState();
}

class _FavouriteTutorsSectionState extends State<FavouriteTutorsSection> {
  List<dynamic> _favourites = <dynamic>[];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    FavouriteTutorsStore.instance.addListener(_onStoreChanged);
    _load();
  }

  @override
  void dispose() {
    FavouriteTutorsStore.instance.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      await FavouriteTutorsStore.instance.ensureLoaded();

      final List<dynamic> favourites =
          await FavouriteTutorsStore.instance.fetchMyFavourites();

      if (!mounted) return;

      setState(() {
        _favourites = favourites;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });
    }
  }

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

  String _subjectSummary(dynamic favourite) {
    final dynamic subjects =
        favourite is Map ? favourite['subjects'] : null;

    if (subjects is List && subjects.isNotEmpty) {
      final String first = subjects.first.toString();

      return subjects.length == 1
          ? first
          : '$first +${subjects.length - 1}';
    }

    return 'No subjects yet';
  }

  double _rating(dynamic favourite) {
    final dynamic value =
        favourite is Map ? favourite['average_rating'] : null;

    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _reviews(dynamic favourite) {
    final dynamic value =
        favourite is Map ? favourite['total_reviews'] : null;

    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  void _openAll() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const StudentFavouriteTutors(),
      ),
    ).then((_) => _load());
  }

  void _openProfile(dynamic favourite) {
    if (favourite is! Map) return;

    final dynamic raw = favourite['tutor_id'];
    final int? tutorId =
        raw is int ? raw : int.tryParse(raw?.toString() ?? '');

    if (tutorId == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TutorProfile(
          tutorId: tutorId,
          initialTutorName:
              favourite['tutor_name']?.toString() ?? 'Tutor',
        ),
      ),
    ).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ---- TITLE ROW ----
        Row(
          children: [
            const Expanded(
              child: Text(
                'Favourite Tutors',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: FavouriteTutorColors.text,
                ),
              ),
            ),
            TextButton(
              onPressed: _openAll,
              child: const Text(
                'See all',
                style: TextStyle(
                  color: FavouriteTutorColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 4),

        // ---- CONTENT ----
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: FavouriteTutorColors.primary,
                ),
              ),
            ),
          )
        else if (_favourites.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: FavouriteTutorColors.cardBorder,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.favorite_border_rounded,
                  color: FavouriteTutorColors.heartOutline,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Tap the heart on any tutor to save them here.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: FavouriteTutorColors.muted,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _openAll,
                  child: const Text('Open'),
                ),
              ],
            ),
          )
        else
          SizedBox(
            height: 148,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _favourites.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final dynamic favourite = _favourites[index];

                if (favourite is! Map) {
                  return const SizedBox.shrink();
                }

                final String name =
                    (favourite['tutor_name'] ?? 'Tutor').toString();
                final String qualification =
                    (favourite['qualification'] ?? 'Not provided')
                        .toString();
                final double rating = _rating(favourite);
                final int reviews = _reviews(favourite);

                return GestureDetector(
                  onTap: () => _openProfile(favourite),
                  child: Container(
                    width: 168,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: FavouriteTutorColors.cardBorder,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: const Color(0xFFE8F5F2),
                              child: Text(
                                _initials(name).isEmpty
                                    ? 'T'
                                    : _initials(name),
                                style: const TextStyle(
                                  color: FavouriteTutorColors.primary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const Spacer(),
                            const Icon(
                              Icons.favorite,
                              size: 15,
                              color: FavouriteTutorColors.heart,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: FavouriteTutorColors.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          qualification,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: FavouriteTutorColors.muted,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 14,
                              color: Color(0xFFF59E0B),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              reviews > 0
                                  ? '${rating.toStringAsFixed(1)} ($reviews)'
                                  : 'New',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: FavouriteTutorColors.text,
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          _subjectSummary(favourite),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: FavouriteTutorColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
