/**
 * Renders the shared legal text (same files the mobile app bundles) as HTML.
 * Markup: "# Title", "## Heading", "- bullet", blank line = paragraph.
 * {{SUPPORT_EMAIL}} is replaced from the SUPPORT_EMAIL environment variable.
 */
const FALLBACK_CONTACT = 'the support contact listed on our Google Play page';

const esc = (s) =>
  String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

function parseLegal(raw, supportEmail = '') {
  const contact = supportEmail.trim() || FALLBACK_CONTACT;
  const text = raw.replace(/\r\n/g, '\n').split('{{SUPPORT_EMAIL}}').join(contact);
  const blocks = [];
  let para = [];
  const flush = () => { if (para.length) { blocks.push({ type: 'paragraph', text: para.join(' ') }); para = []; } };
  for (const line of text.split('\n')) {
    const t = line.trim();
    if (!t) flush();
    else if (t.startsWith('## ')) { flush(); blocks.push({ type: 'heading', text: t.slice(3).trim() }); }
    else if (t.startsWith('# ')) { flush(); blocks.push({ type: 'title', text: t.slice(2).trim() }); }
    else if (t.startsWith('- ')) { flush(); blocks.push({ type: 'bullet', text: t.slice(2).trim() }); }
    else para.push(t);
  }
  flush();
  return blocks;
}

function blocksToHtml(blocks) {
  let out = '';
  let inList = false;
  for (const b of blocks) {
    if (b.type !== 'bullet' && inList) { out += '</ul>'; inList = false; }
    if (b.type === 'bullet') { if (!inList) { out += '<ul>'; inList = true; } out += `<li>${esc(b.text)}</li>`; }
    else if (b.type === 'title') out += `<h1>${esc(b.text)}</h1>`;
    else if (b.type === 'heading') out += `<h2>${esc(b.text)}</h2>`;
    else out += `<p>${esc(b.text)}</p>`;
  }
  if (inList) out += '</ul>';
  return out;
}

function page(title, bodyHtml) {
  return `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)} - SmartMap Punjab</title>
<style>body{font:16px/1.6 system-ui,sans-serif;max-width:760px;margin:0 auto;padding:24px;color:#0f172a}
h1{color:#065f46}h2{margin-top:28px;color:#064e3b}a{color:#047857}li{margin:4px 0}</style></head>
<body>${bodyHtml}</body></html>`;
}

module.exports = { parseLegal, blocksToHtml, page, esc, FALLBACK_CONTACT };
