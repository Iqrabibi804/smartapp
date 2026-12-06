const express = require('express');
const fs = require('fs');
const path = require('path');
const { parseLegal, blocksToHtml, page, esc, FALLBACK_CONTACT } = require('../utils/legalRender');

const router = express.Router();
const LEGAL_DIR = path.join(__dirname, '..', 'legal');

function render(file, title) {
  const raw = fs.readFileSync(path.join(LEGAL_DIR, file), 'utf8');
  return page(title, blocksToHtml(parseLegal(raw, process.env.SUPPORT_EMAIL || '')));
}

router.get('/privacy', (req, res) => res.type('html').send(render('privacy_policy.txt', 'Privacy Policy')));
router.get('/terms', (req, res) => res.type('html').send(render('terms.txt', 'Terms of Use')));

// Public account-deletion page (required by Google Play, must work without the app).
router.get('/delete-account', (req, res) => {
  const email = esc((process.env.SUPPORT_EMAIL || '').trim() || FALLBACK_CONTACT);
  res.type('html').send(
    page(
      'Delete your account',
      `<h1>Delete your SmartMap Punjab account</h1>
<h2>Option 1: in the app</h2>
<p>Open the app, go to Profile &amp; settings, tap Delete account and confirm with your password. Deletion is immediate.</p>
<h2>Option 2: by email</h2>
<p>If you cannot open the app, email ${email} from the address you registered with and ask us to delete your account. We process requests within 30 days.</p>
<h2>What is deleted</h2>
<ul><li>Your account (name, email, password hash, preferences).</li>
<li>Your reviews, saved places, custom lists and trips.</li>
<li>Business listings you registered.</li></ul>
<h2>What is kept</h2>
<ul><li>Places you submitted to the public directory stay, but are no longer linked to you.</li>
<li>Security audit records of administrator actions are kept for up to one year, then removed automatically.</li></ul>`
    )
  );
});

module.exports = router;
