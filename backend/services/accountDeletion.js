/**
 * Permanently deletes a user's account and the personal data linked to it
 * (Google Play "account deletion" requirement: a frozen/disabled account is
 * not a deletion).
 *
 * Order matters: the User document is removed LAST, so if anything fails part
 * way the user can still authenticate and simply retry. Every step is
 * idempotent.
 *
 * Kept on purpose:
 *  - Places the user submitted stay in the public directory but are
 *    anonymised (submittedBy / createdBy set to null).
 *  - AuditLog entries are retained for security, and expire automatically
 *    after one year (see models/AuditLog.js). Documented in the privacy policy.
 *
 * Models are injectable so the logic can be unit tested without a database.
 */
function defaultModels() {
  return {
    User: require('../models/User'),
    Review: require('../models/Review'),
    SavedPlace: require('../models/SavedPlace'),
    CustomList: require('../models/CustomList'),
    Trip: require('../models/Trip'),
    Business: require('../models/Business'),
    Place: require('../models/Place'),
    Event: require('../models/Event'),
    recalculatePlaceRating: require('./ratingService').recalculatePlaceRating,
  };
}

async function deleteUserData(userId, models = defaultModels()) {
  const {
    User, Review, SavedPlace, CustomList, Trip, Business, Place, Event,
    recalculatePlaceRating,
  } = models;

  // Places whose rating must be recomputed once this user's reviews are gone.
  const affectedPlaceIds = await Review.distinct('placeId', { userId });

  const summary = {};
  summary.reviews = (await Review.deleteMany({ userId })).deletedCount;
  summary.savedPlaces = (await SavedPlace.deleteMany({ userId })).deletedCount;
  summary.customLists = (await CustomList.deleteMany({ userId })).deletedCount;
  summary.trips = (await Trip.deleteMany({ userId })).deletedCount;
  summary.businesses = (await Business.deleteMany({ ownerId: userId })).deletedCount;

  await Place.updateMany({ submittedBy: userId }, { $set: { submittedBy: null } });
  await Event.updateMany({ createdBy: userId }, { $set: { createdBy: null } });

  for (const placeId of affectedPlaceIds) {
    await recalculatePlaceRating(placeId);
  }

  await User.deleteOne({ _id: userId });
  return summary;
}

module.exports = { deleteUserData };
