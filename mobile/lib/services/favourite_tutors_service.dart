import 'package:flutter/foundation.dart';

import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/auth_store.dart';

/// Result of tapping the favourite heart of a tutor.
enum FavouriteToggleResult {
  /// The tutor was saved to the favourites list.
  added,

  /// The tutor was removed from the favourites list.
  removed,

  /// The API call failed - the heart was rolled back to its old state.
  error,
}

/// Shared, lightweight cache of the tutors the logged-in student has
/// marked as favourite (the heart icons across every tutor screen).
///
/// Pattern mirrors [CompareSelectionStore]: a single [ChangeNotifier]
/// so all screens (tutor search, top tutors, tutor profile, dashboard)
/// stay in sync when a favourite is added or removed.
///
/// The source of truth is the database, via:
///   * GET    api/FavouriteTutor/favourite-ids
///   * POST   api/FavouriteTutor/add
///   * DELETE api/FavouriteTutor/remove/{tutorId}
///   * GET    api/FavouriteTutor/my-favourites
class FavouriteTutorsStore extends ChangeNotifier {
  FavouriteTutorsStore._();

  /// Single shared instance used by every student screen.
  static final FavouriteTutorsStore instance = FavouriteTutorsStore._();

  final Set<int> _favouriteIds = <int>{};

  bool _isLoading = false;

  /// The user the cache belongs to. Favourites are per student, so the
  /// cache is invalidated automatically when a different user logs in.
  int? _loadedUserId;

  /// Ids currently favourited by the logged-in student.
  Set<int> get favouriteIds => Set<int>.unmodifiable(_favouriteIds);

  bool isFavourite(int tutorId) => _favouriteIds.contains(tutorId);

  /// Loads the favourited tutor ids once per login.
  ///
  /// Set [force] to re-download (e.g. pull-to-refresh). Safe to call
  /// from every screen - it no-ops when the cache is already warm.
  Future<void> ensureLoaded({bool force = false}) async {
    await AuthStore.instance.hydrate();

    final int? userId = AuthStore.instance.userId;

    if (!force && _loadedUserId == userId && _loadedUserId != null) {
      return;
    }

    if (_isLoading) return;
    _isLoading = true;

    try {
      final response = await ApiClient.get(
        '/api/FavouriteTutor/favourite-ids',
      );

      final data = await ApiClient.decodeJson(response);

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data is Map) {
        final Set<int> ids = <int>{};

        final dynamic raw = data['tutor_ids'];

        if (raw is List) {
          for (final dynamic id in raw) {
            final int? parsed =
                id is int ? id : int.tryParse(id.toString());

            if (parsed != null) {
              ids.add(parsed);
            }
          }
        }

        _favouriteIds
          ..clear()
          ..addAll(ids);

        _loadedUserId = userId;

        notifyListeners();
      }
    } catch (_) {
      // Keep any previously cached ids - the hearts just stay on
      // their last known state until the next successful load.
    } finally {
      _isLoading = false;
    }
  }

  /// Adds / removes [tutorId] with an optimistic heart update.
  ///
  /// The icon flips immediately; if the API call fails the previous
  /// state is restored and [FavouriteToggleResult.error] is returned.
  Future<FavouriteToggleResult> toggle(
    int tutorId, {
    String? tutorName,
  }) async {
    await ensureLoaded();

    final bool wasFavourite = _favouriteIds.contains(tutorId);

    // ---- optimistic update (heart flips instantly) ----
    if (wasFavourite) {
      _favouriteIds.remove(tutorId);
    } else {
      _favouriteIds.add(tutorId);
    }
    notifyListeners();

    try {
      final response = wasFavourite
          ? await ApiClient.delete(
              '/api/FavouriteTutor/remove/$tutorId',
            )
          : await ApiClient.post(
              '/api/FavouriteTutor/add',
              {'tutor_id': tutorId},
            );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return wasFavourite
            ? FavouriteToggleResult.removed
            : FavouriteToggleResult.added;
      }

      _rollback(wasFavourite, tutorId);
      return FavouriteToggleResult.error;
    } catch (_) {
      _rollback(wasFavourite, tutorId);
      return FavouriteToggleResult.error;
    }
  }

  void _rollback(bool wasFavourite, int tutorId) {
    if (wasFavourite) {
      _favouriteIds.add(tutorId);
    } else {
      _favouriteIds.remove(tutorId);
    }
    notifyListeners();
  }

  /// Full favourite tutor rows for the Favourite Tutors screen and the
  /// dashboard section:
  /// tutor name, profile picture, qualification, experience, rating
  /// and subjects.
  Future<List<dynamic>> fetchMyFavourites() async {
    final response = await ApiClient.get(
      '/api/FavouriteTutor/my-favourites',
    );

    final data = await ApiClient.decodeJson(response);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (data is Map && data['favourites'] is List) {
        return List<dynamic>.from(data['favourites']);
      }

      if (data is List) {
        return List<dynamic>.from(data);
      }

      return <dynamic>[];
    }

    String message = 'Unable to load favourite tutors.';

    if (data is Map && data['message'] != null) {
      message = data['message'].toString();
    }

    throw Exception(message);
  }

  /// Drops the cache (used on logout so the next student starts clean).
  void reset() {
    _favouriteIds.clear();
    _loadedUserId = null;
    _isLoading = false;
    notifyListeners();
  }
}
