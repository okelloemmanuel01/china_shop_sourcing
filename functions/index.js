const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getMessaging } = require('firebase-admin/messaging');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');

initializeApp();

const IOTEC_AUTH_URL = 'https://id.iotec.io/connect/token';
const IOTEC_BASE_URL = 'https://pay.iotec.io/api';

let cachedIotecToken = null;
let cachedIotecExpiry = 0;

function iotecConfig() {
  return {
    clientId: (process.env.IOTEC_CLIENT_ID || '').trim(),
    clientSecret: (process.env.IOTEC_CLIENT_SECRET || '').trim(),
    walletId: (process.env.IOTEC_WALLET_ID || '').trim(),
    authScope: (process.env.IOTEC_AUTH_SCOPE || 'payments').trim(),
    testPhone: (process.env.IOTEC_TEST_PHONE || '0111777777').trim(),
  };
}

function validateIotecConfig(cfg) {
  if (!cfg.clientId) return 'IOTEC_CLIENT_ID is not configured on Cloud Functions.';
  if (!cfg.clientSecret) return 'IOTEC_CLIENT_SECRET is not configured on Cloud Functions.';
  if (!cfg.walletId) return 'IOTEC_WALLET_ID is not configured on Cloud Functions.';
  return null;
}

function normalizeForMobileMoney(raw, testPhone) {
  const digits = String(raw || '').replace(/[\s\-()]/g, '');
  const test = String(testPhone || '').replace(/[\s\-()]/g, '');
  if (test && digits === test) return digits;
  if (/^0111\d{6,}$/.test(digits)) return digits;
  let phone = digits;
  if (phone.startsWith('+')) phone = phone.slice(1);
  if (phone.startsWith('00')) phone = phone.slice(2);
  if (phone.startsWith('0') && phone.length >= 10) return `256${phone.slice(1)}`;
  if (phone.length === 9 && /^\d+$/.test(phone)) return `256${phone}`;
  if (phone.startsWith('256')) return phone;
  return phone;
}

async function requestIotecToken(headers, body) {
  const res = await fetch(IOTEC_AUTH_URL, {
    method: 'POST',
    headers,
    body: new URLSearchParams(body).toString(),
  });
  return res;
}

async function getIotecAccessToken(cfg) {
  if (cachedIotecToken && Date.now() < cachedIotecExpiry) {
    return cachedIotecToken;
  }

  let response = await requestIotecToken(
    { 'Content-Type': 'application/x-www-form-urlencoded' },
    {
      client_id: cfg.clientId,
      client_secret: cfg.clientSecret,
      grant_type: 'client_credentials',
      ...(cfg.authScope ? { scope: cfg.authScope } : {}),
    },
  );

  if (response.status === 401 || response.status === 400) {
    const basic = Buffer.from(`${cfg.clientId}:${cfg.clientSecret}`).toString('base64');
    response = await requestIotecToken(
      {
        'Content-Type': 'application/x-www-form-urlencoded',
        Authorization: `Basic ${basic}`,
      },
      {
        grant_type: 'client_credentials',
        ...(cfg.authScope ? { scope: cfg.authScope } : {}),
      },
    );
  }

  if (!response.ok) {
    const text = await response.text();
    throw new Error(`IoTec auth failed (${response.status}): ${text.slice(0, 280)}`);
  }

  const data = await response.json();
  if (!data.access_token) throw new Error('IoTec auth returned no access_token');
  const expiresIn = Number(data.expires_in || 300);
  cachedIotecToken = data.access_token;
  cachedIotecExpiry = Date.now() + Math.max(30, expiresIn - 60) * 1000;
  return cachedIotecToken;
}

async function iotecCollect(cfg, { orderId, amount, customerPhone, customerName }) {
  const token = await getIotecAccessToken(cfg);
  const payer = normalizeForMobileMoney(customerPhone, cfg.testPhone);
  const body = {
    category: 'MobileMoney',
    currency: 'UGX',
    walletId: cfg.walletId,
    externalId: orderId,
    payer,
    payerName: customerName || 'Customer',
    payerNote: `Payment for Order #${orderId}`,
    amount: Math.round(Number(amount) || 0),
    payeeNote: `China Shop Sourcing Order #${orderId}`,
    transactionChargesCategory: 'ChargeWallet',
  };

  const response = await fetch(`${IOTEC_BASE_URL}/collections/collect`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  });

  const text = await response.text();
  let data = {};
  try {
    data = text ? JSON.parse(text) : {};
  } catch {
    data = { raw: text };
  }

  if (response.status !== 200 && response.status !== 202) {
    throw new Error(
      `Collection failed (${response.status}): ${text.slice(0, 280) || 'empty response'}`,
    );
  }

  return {
    id: data.id,
    status: data.status,
    externalId: data.externalId || orderId,
    payer,
  };
}

async function iotecGetStatus(cfg, requestId) {
  const token = await getIotecAccessToken(cfg);
  const response = await fetch(`${IOTEC_BASE_URL}/collections/status/${requestId}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!response.ok) return null;
  return response.json();
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

/**
 * Web/mobile payment bridge.
 * Create a doc in `iotec_queue` with:
 *   type: 'collect'
 *   status: 'pending'
 *   order_tracking_id, amount, customer_phone, customer_name
 *
 * The function initiates MoMo collection then polls until success/failure/timeout.
 */
exports.processIotecPayment = onDocumentCreated(
  {
    document: 'iotec_queue/{docId}',
    timeoutSeconds: 240,
    memory: '256MiB',
  },
  async (event) => {
  const snap = event.data;
  if (!snap) return;
  const data = snap.data() || {};
  if (data.type !== 'collect' || data.status !== 'pending') return;

  const ref = snap.ref;
  const cfg = iotecConfig();
  const configError = validateIotecConfig(cfg);
  if (configError) {
    await ref.update({
      status: 'error',
      error: configError,
      updated_at: FieldValue.serverTimestamp(),
    });
    return;
  }

  try {
    await ref.update({
      status: 'processing',
      updated_at: FieldValue.serverTimestamp(),
    });

    const collection = await iotecCollect(cfg, {
      orderId: String(data.order_tracking_id || data.orderId || snap.id),
      amount: data.amount,
      customerPhone: data.customer_phone || data.phone,
      customerName: data.customer_name || data.name || 'Customer',
    });

    await ref.update({
      status: 'awaiting_payment',
      transaction_id: collection.id,
      iotec_status: collection.status || 'Pending',
      payer: collection.payer,
      updated_at: FieldValue.serverTimestamp(),
    });

    const txId = collection.id;
    if (!txId) {
      await ref.update({
        status: 'error',
        error: 'IoTec returned no transaction id',
        updated_at: FieldValue.serverTimestamp(),
      });
      return;
    }

    const deadline = Date.now() + 3 * 60 * 1000;
    while (Date.now() < deadline) {
      await sleep(3000);
      const result = await iotecGetStatus(cfg, txId);
      const status = String(result?.status || '').toLowerCase();
      if (status === 'success') {
        await ref.update({
          status: 'success',
          iotec_status: result.status,
          updated_at: FieldValue.serverTimestamp(),
        });
        return;
      }
      if (status === 'failed' || status === 'failure' || status === 'cancelled') {
        await ref.update({
          status: 'failed',
          iotec_status: result.status,
          error: `Payment ${result.status}`,
          updated_at: FieldValue.serverTimestamp(),
        });
        return;
      }
      await ref.update({
        iotec_status: result?.status || 'Pending',
        updated_at: FieldValue.serverTimestamp(),
      });
    }

    await ref.update({
      status: 'timeout',
      error: 'Still waiting for Mobile Money PIN confirmation',
      updated_at: FieldValue.serverTimestamp(),
    });
  } catch (err) {
    console.error('IoTec payment error:', err);
    await ref.update({
      status: 'error',
      error: err.message || String(err),
      updated_at: FieldValue.serverTimestamp(),
    });
  }
},
);

/**
 * Triggered when a document is created in fcm_queue.
 * Handles all FCM pushes: ride requests, new orders, delivery assignments.
 *
 * Required fields in each fcm_queue doc:
 *   type        : 'topic' | 'token'
 *   topic       : string  (required when type === 'topic')
 *   token       : string  (required when type === 'token')
 *   title       : string
 *   body        : string
 *   data        : object  (optional key-value pairs)
 *   channel_id  : string  (Android notification channel)
 *   priority    : 'high' | 'normal'  (default 'high')
 *   status      : 'pending' (set by app, updated here to 'sent'|'error')
 */
exports.sendFcmNotification = onDocumentCreated('fcm_queue/{docId}', async (event) => {
  const doc = event.data;
  if (!doc) return;
  const data = doc.data();
  if (!data || data.status !== 'pending') return;

  const { type, topic, token, title, body, data: msgData, channel_id, priority } = data;
  if (!title || !body) return;
  if (type === 'topic' && !topic) return;
  if (type === 'token' && !token) return;

  const androidPriority = priority === 'normal' ? 'normal' : 'high';
  const channelId = channel_id ?? 'orders_channel';

  const message = {
    notification: { title, body },
    data: msgData ?? {},
    android: {
      priority: androidPriority,
      notification: {
        channelId,
        sound: 'default',
        priority: androidPriority === 'high' ? 'high' : 'default',
      },
    },
    apns: {
      headers: { 'apns-priority': androidPriority === 'high' ? '10' : '5' },
      payload: { aps: { sound: 'default', badge: 1, contentAvailable: true } },
    },
  };

  if (type === 'token') {
    message.token = token;
  } else {
    message.topic = topic;
  }

  const ref = getFirestore().collection('fcm_queue').doc(event.params.docId);
  try {
    await getMessaging().send(message);
    await ref.update({ status: 'sent', sent_at: FieldValue.serverTimestamp() });
  } catch (err) {
    console.error('FCM send error:', err);
    await ref.update({ status: 'error', error: err.message });
  }
});
