// Supabase Auth "Send SMS" hook: Supabase makes the login OTP, this sends it on WhatsApp instead of SMS
// (client, Kanpur Dec 2026). Supabase signs each call (Standard Webhooks); anything unsigned is refused.
//
// Env (Vercel): SEND_SMS_HOOK_SECRET  "v1,whsec_..." from Supabase Auth > Hooks > Send SMS
//               WHATSAPP_TOKEN        Meta WhatsApp Cloud API access token
//               WHATSAPP_PHONE_ID     sender phone number id
//               WHATSAPP_OTP_TEMPLATE approved AUTHENTICATION template name (copy-code button), e.g. grazia_login_otp
//               WHATSAPP_OTP_LANG     template language code, default "en"
//   OR (current, Dec 2026): OTP_RELAY_URL + OTP_RELAY_SECRET = send through the RAGSPRO CRM from RAGSPRO's number,
//   so RAGSPRO's Meta token never sits in this project. Used when WHATSAPP_TOKEN is not set.

const crypto = require('crypto');

const MAX_AGE_S = 5 * 60;

/** Standard Webhooks check: HMAC-SHA256 of "id.timestamp.body" with the base64 secret, any "v1,<sig>" may match. */
function verifySignature(rawBody, headers, secret, nowS = Math.floor(Date.now() / 1000)) {
  const id = headers['webhook-id'];
  const ts = headers['webhook-timestamp'];
  const sigs = headers['webhook-signature'];
  if (!secret || !id || !ts || !sigs) return false;
  if (!/^\d+$/.test(ts) || Math.abs(nowS - Number(ts)) > MAX_AGE_S) return false;
  // Several secrets may be configured as "v1,whsec_a|v1,whsec_b".
  const keys = secret.split('|').map((s) => Buffer.from(s.trim().replace(/^v1,/, '').replace(/^whsec_/, ''), 'base64'));
  for (const key of keys) {
    const expected = crypto.createHmac('sha256', key).update(`${id}.${ts}.${rawBody}`).digest();
    for (const part of String(sigs).split(' ')) {
      const [ver, b64] = part.split(',');
      if (ver !== 'v1' || !b64) continue;
      const got = Buffer.from(b64, 'base64');
      if (got.length === expected.length && crypto.timingSafeEqual(got, expected)) return true;
    }
  }
  return false;
}

/** Meta AUTHENTICATION template: the code goes in the body and in the copy-code button. */
function whatsappPayload(phone, otp, template, lang) {
  return {
    messaging_product: 'whatsapp',
    to: String(phone).replace(/\D/g, ''),
    type: 'template',
    template: {
      name: template,
      language: { code: lang || 'en' },
      components: [
        { type: 'body', parameters: [{ type: 'text', text: otp }] },
        { type: 'button', sub_type: 'url', index: '0', parameters: [{ type: 'text', text: otp }] },
      ],
    },
  };
}

async function readRaw(req) {
  if (typeof req.rawBody === 'string') return req.rawBody;
  const chunks = [];
  for await (const c of req) chunks.push(typeof c === 'string' ? Buffer.from(c) : c);
  return Buffer.concat(chunks).toString('utf8');
}

function fail(res, status, message) {
  // Supabase shows hook errors in this shape.
  res.status(status).json({ error: { http_code: status, message } });
}

async function handler(req, res) {
  if (req.method !== 'POST') return fail(res, 405, 'Method not allowed');
  const raw = await readRaw(req);
  if (!verifySignature(raw, req.headers || {}, (process.env.SEND_SMS_HOOK_SECRET || '').trim())) {
    return fail(res, 401, 'Invalid signature');
  }
  let body;
  try {
    body = JSON.parse(raw);
  } catch {
    return fail(res, 400, 'Bad JSON');
  }
  const phone = body?.user?.phone;
  const otp = body?.sms?.otp;
  if (!phone || !/^\d{4,10}$/.test(String(otp || ''))) return fail(res, 400, 'Missing phone or code');

  const relayUrl = (process.env.OTP_RELAY_URL || '').trim();
  const relaySecret = (process.env.OTP_RELAY_SECRET || '').trim();
  if (!process.env.WHATSAPP_TOKEN && relayUrl && relaySecret) {
    try {
      const r = await fetch(relayUrl, {
        method: 'POST',
        headers: { Authorization: `Bearer ${relaySecret}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ phone: String(phone), code: String(otp) }),
        signal: AbortSignal.timeout(8000),
      });
      if (!r.ok) {
        console.error('[send-otp-whatsapp] relay error', r.status);
        return fail(res, 502, 'Could not send the code on WhatsApp. Please try again.');
      }
      return res.status(200).json({});
    } catch (e) {
      console.error('[send-otp-whatsapp] relay failed', e.message);
      return fail(res, 502, 'Could not send the code on WhatsApp. Please try again.');
    }
  }

  const token = (process.env.WHATSAPP_TOKEN || '').trim();
  const phoneId = (process.env.WHATSAPP_PHONE_ID || '').trim();
  const template = (process.env.WHATSAPP_OTP_TEMPLATE || '').trim();
  if (!token || !phoneId || !template) return fail(res, 500, 'WhatsApp OTP is not configured');

  try {
    const r = await fetch(`https://graph.facebook.com/v21.0/${phoneId}/messages`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(whatsappPayload(phone, String(otp), template, process.env.WHATSAPP_OTP_LANG)),
      signal: AbortSignal.timeout(8000),
    });
    if (!r.ok) {
      const detail = await r.json().catch(() => ({}));
      // Never log the code or the number.
      console.error('[send-otp-whatsapp] meta error', r.status, detail?.error?.code, detail?.error?.message);
      return fail(res, 502, 'Could not send the code on WhatsApp. Please try again.');
    }
    return res.status(200).json({});
  } catch (e) {
    console.error('[send-otp-whatsapp] failed', e.message);
    return fail(res, 502, 'Could not send the code on WhatsApp. Please try again.');
  }
}

module.exports = handler;
module.exports._test = { verifySignature, whatsappPayload };
