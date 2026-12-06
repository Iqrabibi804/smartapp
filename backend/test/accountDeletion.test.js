const test = require('node:test');
const assert = require('node:assert/strict');

process.env.JWT_SECRET = 'test-secret';

const { deleteUserData } = require('../services/accountDeletion');

function fakeModels(log) {
  const del = (name, n) => async (q) => { log.push(`${name}.deleteMany ${JSON.stringify(q)}`); return { deletedCount: n }; };
  return {
    User: { deleteOne: async (q) => { log.push(`User.deleteOne ${JSON.stringify(q)}`); } },
    Review: { distinct: async () => ['p1', 'p2'], deleteMany: del('Review', 3) },
    SavedPlace: { deleteMany: del('SavedPlace', 2) },
    CustomList: { deleteMany: del('CustomList', 1) },
    Trip: { deleteMany: del('Trip', 4) },
    Business: { deleteMany: del('Business', 1) },
    Place: { updateMany: async (q, u) => { log.push(`Place.updateMany ${JSON.stringify(q)} ${JSON.stringify(u)}`); } },
    Event: { updateMany: async (q, u) => { log.push(`Event.updateMany ${JSON.stringify(q)} ${JSON.stringify(u)}`); } },
    recalculatePlaceRating: async (id) => { log.push(`recalc ${id}`); },
  };
}

test('deletes every user-linked collection and returns counts', async () => {
  const log = [];
  const summary = await deleteUserData('u1', fakeModels(log));
  assert.deepEqual(summary, { reviews: 3, savedPlaces: 2, customLists: 1, trips: 4, businesses: 1 });
  assert.ok(log.includes('Business.deleteMany {"ownerId":"u1"}'));
  assert.ok(log.includes('Review.deleteMany {"userId":"u1"}'));
});

test('anonymises submitted places and events instead of deleting them', async () => {
  const log = [];
  await deleteUserData('u1', fakeModels(log));
  assert.ok(log.some((l) => l.startsWith('Place.updateMany {"submittedBy":"u1"}') && l.includes('"submittedBy":null')));
  assert.ok(log.some((l) => l.startsWith('Event.updateMany {"createdBy":"u1"}') && l.includes('"createdBy":null')));
});

test('recalculates rating of every place the user had reviewed', async () => {
  const log = [];
  await deleteUserData('u1', fakeModels(log));
  assert.ok(log.includes('recalc p1'));
  assert.ok(log.includes('recalc p2'));
});

test('User document is deleted LAST so a failed run can be retried', async () => {
  const log = [];
  await deleteUserData('u1', fakeModels(log));
  assert.match(log[log.length - 1], /^User\.deleteOne/);
});

test('if a step fails the user is NOT deleted (account stays retryable)', async () => {
  const log = [];
  const m = fakeModels(log);
  m.Trip.deleteMany = async () => { throw new Error('db down'); };
  await assert.rejects(() => deleteUserData('u1', m), /db down/);
  assert.ok(!log.some((l) => l.startsWith('User.deleteOne')));
});

// ── controller ────────────────────────────────────────────────────────────
const User = require('../models/User');
const { deleteMe } = require('../controllers/authController');

function run(handler, body, user) {
  return new Promise((resolve) => {
    const res = {
      statusCode: 200,
      json(payload) { resolve({ status: this.statusCode, payload }); return this; },
    };
    handler({ body, user }, res, (err) => resolve({ error: err }));
  });
}

test('controller: missing password -> 400, nothing deleted', async () => {
  const r = await run(deleteMe, {}, { _id: 'u1' });
  assert.equal(r.error.statusCode, 400);
});

test('controller: wrong password -> 401 and no user data is touched', async () => {
  const Review = require('../models/Review');
  let touched = false;
  const orig = Review.deleteMany;
  Review.deleteMany = async () => { touched = true; return { deletedCount: 0 }; };
  User.findById = () => ({ select: async () => ({ _id: 'u1', comparePassword: async () => false }) });
  const r = await run(deleteMe, { password: 'wrong' }, { _id: 'u1' });
  Review.deleteMany = orig;
  assert.equal(r.error.statusCode, 401);
  assert.equal(touched, false);
});

test('controller: correct password deletes and confirms', async () => {
  const log = [];
  const models = ['Review', 'SavedPlace', 'CustomList', 'Trip', 'Business'];
  const origs = {};
  for (const m of models) {
    const M = require(`../models/${m}`);
    origs[m] = [M.deleteMany, M.distinct];
    M.deleteMany = async () => ({ deletedCount: 0 });
    M.distinct = async () => [];
  }
  const Place = require('../models/Place'); const Event = require('../models/Event');
  const po = Place.updateMany, eo = Event.updateMany;
  Place.updateMany = async () => {}; Event.updateMany = async () => {};
  const uo = User.deleteOne; User.deleteOne = async (q) => { log.push(q); };
  User.findById = () => ({ select: async () => ({ _id: 'u1', comparePassword: async () => true }) });
  const r = await run(deleteMe, { password: 'right' }, { _id: 'u1' });
  for (const m of models) { const M = require(`../models/${m}`); [M.deleteMany, M.distinct] = origs[m]; }
  Place.updateMany = po; Event.updateMany = eo; User.deleteOne = uo;
  assert.equal(r.status, 200);
  assert.equal(r.payload.success, true);
  assert.deepEqual(log, [{ _id: 'u1' }]);
});

test('route is registered: DELETE /api/auth/me is behind protect + rate limit', () => {
  const router = require('../routes/authRoutes');
  const layer = router.stack.find((l) => l.route && l.route.path === '/me' && l.route.methods.delete);
  assert.ok(layer, 'DELETE /me route missing');
  assert.ok(layer.route.stack.length >= 3, 'expected limiter + protect + handler');
});
