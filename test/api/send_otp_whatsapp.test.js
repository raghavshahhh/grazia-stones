// Run: node --test test/api/send_otp_whatsapp.test.js
const test = require('node:test');
const assert = require('node:assert');
const crypto = require('crypto');

const KEY = crypto.randomBytes(32);
process.env.SEND_SMS_HOOK_SECRET = `v1,whsec_${KEY.toString('base64')}`;
process.env.WHATSAPP_TOKEN = 't';
process.env.WHATSAPP_PHONE_ID = '123';
process.env.WHATSAPP_OTP_TEMPLATE = 'grazia_login_otp';

const handler = require('../../api/send-otp-whatsapp.js');
const { verifySignature } = handler._test;

function signed(body, { ts = Math.floor(Date.now() / 1000), key = KEY } = {}) {
  const raw = JSON.stringify(body);
  const sig = crypto.createHmac('sha256', key).update(`msg_1.${ts}.${raw}`).digest('base64');
  return { method: 'POST', rawBody: raw, headers: { 'webhook-id': 'msg_1', 'webhook-timestamp': String(ts), 'webhook-signature': `v1,${sig}` } };
}
const mkRes = () => ({ code: null, body: null, status(c) { this.code = c; return this; }, json(b) { this.body = b; return this; } });
const hook = { user: { phone: '919876543210' }, sms: { otp: '123456' } };

test('signed hook sends the code as a WhatsApp authentication template', async () => {
  let sent;
  global.fetch = async (url, opts) => { sent = { url, body: JSON.parse(opts.body) }; return { ok: true, json: async () => ({}) }; };
  const res = mkRes();
  await handler(signed(hook), res);
  assert.equal(res.code, 200);
  assert.match(sent.url, /\/123\/messages$/);
  assert.equal(sent.body.to, '919876543210');
  assert.equal(sent.body.template.name, 'grazia_login_otp');
  assert.equal(sent.body.template.components[0].parameters[0].text, '123456');
  assert.equal(sent.body.template.components[1].parameters[0].text, '123456');
});

test('wrong key, old timestamp or no signature is refused and nothing is sent', async () => {
  global.fetch = async () => { throw new Error('must not send'); };
  for (const req of [
    signed(hook, { key: crypto.randomBytes(32) }),
    signed(hook, { ts: Math.floor(Date.now() / 1000) - 3600 }),
    { method: 'POST', rawBody: JSON.stringify(hook), headers: {} },
  ]) {
    const res = mkRes();
    await handler(req, res);
    assert.equal(res.code, 401);
  }
  assert.equal(verifySignature('x', {}, ''), false);
});

test('Meta failure comes back as a hook error Supabase can show', async () => {
  global.fetch = async () => ({ ok: false, status: 400, json: async () => ({ error: { code: 132001, message: 'template missing' } }) });
  const res = mkRes();
  await handler(signed(hook), res);
  assert.equal(res.code, 502);
  assert.equal(res.body.error.http_code, 502);
});
