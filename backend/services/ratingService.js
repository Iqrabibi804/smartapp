const Review = require('../models/Review');
const Place = require('../models/Place');

/** Recomputes a place's average rating/review count from approved reviews. */
async function recalculatePlaceRating(placeId) {
  const stats = await Review.aggregate([
    { $match: { placeId, status: 'approved' } },
    { $group: { _id: '$placeId', avgRating: { $avg: '$rating' }, count: { $sum: 1 } } },
  ]);

  const avgRating = stats[0]?.avgRating || 0;
  const count = stats[0]?.count || 0;

  await Place.findByIdAndUpdate(placeId, {
    rating: Math.round(avgRating * 10) / 10,
    reviewCount: count,
  });
}

module.exports = { recalculatePlaceRating };
