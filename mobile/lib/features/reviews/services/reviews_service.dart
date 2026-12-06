import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/api_client.dart';
import '../models/review_model.dart';

class ReviewsService {
  ReviewsService(this._apiClient);
  final ApiClient _apiClient;

  /// Throws on network/server errors so the UI can tell "failed to load" apart
  /// from "no reviews yet". Places that are not on the server (map or offline
  /// data) have no reviews and are not requested.
  Future<List<ReviewModel>> getForPlace(String placeId) async {
    if (!RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(placeId)) return [];
    final response = await _apiClient.dio.get('/places/$placeId/reviews');
    return (response.data['reviews'] as List<dynamic>)
        .map((json) => ReviewModel.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<void> submit({required String placeId, required double rating, String? comment}) async {
    await _apiClient.dio.post('/reviews', data: {
      'placeId': placeId,
      'rating': rating,
      if (comment != null && comment.isNotEmpty) 'comment': comment,
    });
  }

  /// Reports a review for moderation. Requires login (server returns 401 otherwise).
  Future<void> report(String reviewId) async {
    await _apiClient.dio.post('/reviews/$reviewId/report');
  }

  Future<void> delete(String reviewId) async {
    await _apiClient.dio.delete('/reviews/$reviewId');
  }
}

final reviewsServiceProvider = Provider<ReviewsService>((ref) {
  return ReviewsService(ApiClient.instance);
});

final placeReviewsProvider =
FutureProvider.family<List<ReviewModel>, String>((ref, placeId) {
  return ref.watch(reviewsServiceProvider).getForPlace(placeId);
});
