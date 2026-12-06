const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const express = require('express');
const { parseLegal, blocksToHtml, FALLBACK_CONTACT } = require('../utils/legalRender');
const legalRoutes = require('../routes/legalRoutes');

test('parser: title, heading, paragraph joining, bullets', () => {
  const b = parseLegal('# T\n\n## H\nline one\nline two\n\n- a\n- b\n');
  assert.deepEqual(b, [
    { type: 'title', text: 'T' },
    { type: 'heading', text: 'H' },
    { type: 'paragraph', text: 'line one line two' },
    { type: 'bullet', text: 'a' },
    { type: 'bullet', text: 'b' },
  ]);
});

test('parser: support email token replaced, fallback when unset', () => {
  assert.equal(parseLegal('mail {{SUPPORT_EMAIL}}', 'a@b.pk')[0].text, 'mail a@b.pk');
  assert.ok(parseLegal('mail {{SUPPORT_EMAIL}}')[0].text.includes(FALLBACK_CONTACT));
});

test('html output escapes markup (no injection through env/text)', () => {
  const html = blocksToHtml(parseLegal('hello <script>alert(1)</script>'));
  assert.ok(!html.includes('<script>'));
  assert.ok(html.includes('&lt;script&gt;'));
});

test('backend copy of legal text is identical to the mobile assets', () => {
  const mobile = path.join(__dirname, '..', '..', 'mobile', 'assets', 'legal');
  if (!fs.existsSync(mobile)) return; // backend deployed on its own
  for (const f of ['privacy_policy.txt', 'terms.txt']) {
    assert.equal(
      fs.readFileSync(path.join(__dirname, '..', 'legal', f), 'utf8'),
      fs.readFileSync(path.join(mobile, f), 'utf8'),
      `${f} differs - copy mobile/assets/legal/*.txt into backend/legal/`
    );
  }
});

test('privacy/terms/delete-account pages are served publicly with real content', async () => {
  process.env.SUPPORT_EMAIL = 'support@example.test';
  const app = express();
  app.use('/legal', legalRoutes);
  const server = app.listen(0);
  const base = `http://127.0.0.1:${server.address().port}/legal`;
  try {
    for (const [p, needle] of [
      ['privacy', 'Privacy Policy'],
      ['terms', 'Terms of Use'],
      ['delete-account', 'Delete your SmartMap Punjab account'],
    ]) {
      const r = await fetch(`${base}/${p}`);
      assert.equal(r.status, 200, p);
      assert.match(r.headers.get('content-type'), /text\/html/);
      const body = await r.text();
      assert.ok(body.includes(needle), `${p} missing "${needle}"`);
      assert.ok(body.includes('support@example.test'), `${p} missing support email`);
      assert.ok(!body.includes('{{'), `${p} has unreplaced token`);
    }
  } finally {
    server.close();
  }
});

test('policy describes the real data flows (guards against drift)', () => {
  const t = fs.readFileSync(path.join(__dirname, '..', 'legal', 'privacy_policy.txt'), 'utf8');
  for (const word of ['Google Maps', 'Overpass', 'OSRM', 'Delete account', 'CNIC']) {
    assert.ok(t.includes(word), `privacy policy should mention ${word}`);
  }
});
