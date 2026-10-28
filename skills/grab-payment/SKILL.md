---
name: integrate-grab-payment
description: >
  Guides implementation of Grab Payment API integration for Partner Apps, covering two integration
  paths: (1) GrabPay payments — HMAC signature generation, transaction initialization, frontend
  checkout triggering via SuperApp SDK, webhook setup and verification, transaction status polling,
  and refund processing; (2) offline transaction reporting — reporting charges and refunds collected
  through your own payment methods outside of Grab using OAuth 2.0 client credentials. Produces
  working code for backend API calls and frontend payment flows with correct amount formatting,
  idempotent transaction IDs, and secure authentication.

  Trigger this skill when the user asks to: integrate payments, set up GrabPay, implement checkout,
  add payment processing, handle webhooks for payments, process refunds, generate HMAC signatures
  for Grab APIs, implement the payment transaction lifecycle, report offline transactions, or report
  payments collected outside of Grab. Also trigger for: "how do I accept payments in my Partner App?",
  "set up GrabPay integration", "implement the checkout flow", "how do I handle payment webhooks?",
  "process a refund via the Grab API", "generate an HMAC signature for the Payment API",
  "what's the payment transaction lifecycle?", "how do I report offline transactions to Grab?",
  "report a payment collected outside of Grab", "how do I use the offline transactions endpoint?".
---

# Integrate Grab Payment API

## Overview

This skill helps you integrate Grab's Payment API into your Partner App. It covers two integration paths:

- **GrabPay payments**: Initializing transactions on your backend, triggering the native checkout UI via the SuperApp SDK, receiving webhook notifications, checking transaction status, and processing refunds.
- **Offline transaction reporting**: Reporting charges and refunds collected through your own payment methods outside of Grab. Uses OAuth 2.0 client credentials — no HMAC, no frontend steps.

## Reference: API Endpoints

### GrabPay

| Operation | Method | Endpoint |
|---|---|---|
| Initialize transaction | POST | `/grabpay/partner/v4/charge/init` |
| Check transaction status | GET | `/grabpay/partner/v4/one-time-charge/{partnerTxID}/status` |
| Create refund | POST | `/grabpay/partner/v4/direct/refund` |
| Check refund status | GET | `/grabpay/partner/v4/direct/refund/{partnerTxID}/status` |

### Offline transactions

| Operation | Method | Endpoint |
|---|---|---|
| Report offline transaction | POST | `/partner-app/v1/transactions/offline` |

### Environments

| Environment | Base URL |
|---|---|
| Production | `https://partner-api.grab.com` |
| Staging | `https://partner-api.stg-myteksi.com` |

## Reference: Transaction Lifecycle

Every payment flows through these stages:

1. **Initialize** — Backend calls `POST /grabpay/partner/v4/charge/init` → receives `sessionID`
2. **Present** — Frontend calls `CheckoutModule.triggerCheckout()` with the session response
3. **User action** — User selects payment method and confirms
4. **Processing** — Payment system processes the transaction (`txStatus: inProgress`)
5. **Complete** — Transaction completes (`txStatus: success` or `txStatus: failed`)
6. **Notification** — Webhook sent to your backend (if configured)
7. **Fulfillment** — Your system fulfills the order (only for successful payments)

Session timeout: 15 minutes. After expiry, you must initialize a new transaction with a new `partnerTxID`.

## Reference: Transaction Identification

Every transaction requires two identifiers. A **transaction ID** uniquely identifies a single transaction. A **group transaction ID** links related transactions together for reconciliation.

GrabPay endpoints use `partnerTxID` (transaction ID) and `partnerGroupTxID` (group transaction ID). The offline transactions endpoint uses `transaction_id` and `group_transaction_id`. Format constraints are the same: max 32 characters, alphanumeric, dashes, and underscores only.

### GrabPay: partnerTxID and partnerGroupTxID

`partnerTxID` must be unique per transaction attempt — reusing one returns an error.

Example:
- Charge: `partnerTxID` = `charge_001`, `partnerGroupTxID` = `order_12345`
- Refund: `partnerTxID` = `refund_001`, `partnerGroupTxID` = `order_12345`

### Offline: transaction_id and group_transaction_id

The offline endpoint deduplicates on `transaction_id`: submitting the same ID twice returns `already_exists` without creating a duplicate. When retrying a failed request, always reuse the same `transaction_id`. Generating a new one for a retry creates a duplicate record.

`group_transaction_id` is optional but should be provided whenever you need to link this transaction to another — whether to a related offline refund or to a GrabPay transaction on the same order.

Example — offline charge and refund:
- Charge: `transaction_id` = `offline_charge_001`, `group_transaction_id` = `order_12345`
- Refund: `transaction_id` = `offline_refund_001`, `group_transaction_id` = `order_12345`

Example — offline transaction cross-linked to a GrabPay charge:
- GrabPay charge: `partnerTxID` = `grabpay_001`, `partnerGroupTxID` = `order_12345`
- Offline transaction: `transaction_id` = `offline_001`, `group_transaction_id` = `order_12345`

## Reference: Amount Formatting

Amounts must be integers in the smallest currency unit:

| Display | Currency | API Amount | Explanation |
|---|---|---|---|
| S$5.34 | SGD | `534` | 534 cents |
| RM10.50 | MYR | `1050` | 1050 sen |
| ₱100.00 | PHP | `10000` | 10000 centavos |
| Rp15,000 | IDR | `15000` | Already smallest unit |
| ฿25.75 | THB | `2575` | 2575 satang |

Rule: multiply by 100 for SGD, MYR, PHP, THB. For IDR, use the value as-is.

## Reference: HMAC Signature Generation

Every Payment API request requires an HMAC-SHA256 signature in the Authorization header.

Format: `Authorization: <partner_id>:<hmac_signature>`

Signing message structure:
```
{HTTP_METHOD}\n{CONTENT_TYPE}\n{DATE}\n{REQUEST_URL}\n{HASHED_BODY}\n
```

- `HASHED_BODY` = Base64-encoded SHA-256 hash of the raw JSON request body
- For GET requests with no body, use an empty string for `HASHED_BODY`
- The signature is computed using `HmacSHA256(message, partner_secret)` and Base64-encoded

Required headers on every request:
| Header | Value |
|---|---|
| `Authorization` | `<partner_id>:<hmac_signature>` |
| `Date` | GMT formatted (e.g., `Mon, 21 Dec 2020 08:29:58 GMT`) |
| `Content-Type` | `application/json` |

```javascript
const CryptoJS = require("crypto-js");

function generateHMAC(method, contentType, date, url, body) {
  const message = \`\${method}\\n\${contentType}\\n\${date}\\n\${url}\\n\${body}\\n\`;
  return CryptoJS.enc.Base64.stringify(CryptoJS.HmacSHA256(message, "your_partner_secret"));
}
```

## Reference: Initialize Transaction (Backend)

```javascript
async function initializeTransaction(orderData) {
  const transactionData = {
    partnerTxID: "unique_tx_id",       // Unique per transaction
    partnerGroupTxID: "group_id",      // Links related transactions
    merchantID: "your_merchant_id",
    currency: "SGD",
    amount: 1000,                      // S$10.00 = 1000 cents
    description: "Purchase description",
    isMiniApp: true,
    items: [{
      itemName: "Product A",
      quantity: 2,
      price: 500,
      category: "Electronics",
      pointAwarding: true,
      completionTime: 1721721650       // Unix timestamp for points
    }]
  };

  const date = new Date().toUTCString();
  const contentType = "application/json";
  const requestUrl = "/grabpay/partner/v4/charge/init";
  const body = CryptoJS.enc.Base64.stringify(CryptoJS.SHA256(JSON.stringify(transactionData)));
  const hmacSignature = generateHMAC("POST", contentType, date, requestUrl, body);

  const response = await fetch(
    "https://partner-api.grab.com/grabpay/partner/v4/charge/init",
    {
      method: "POST",
      headers: {
        Authorization: \`\${partnerId}:\${hmacSignature}\`,
        "Content-Type": contentType,
        Date: date,
      },
      body: JSON.stringify(transactionData),
    }
  );

  const result = await response.json();
  // Returns: { partnerTxID, request, sessionID }
  return result;
}
```

Response fields:
- `sessionID` — Used for frontend checkout (valid 15 minutes)
- `partnerTxID` — Echoes your transaction ID
- `request` — JWT token (not used in Partner App flow)

## Reference: Trigger Checkout (Frontend)

The `CheckoutModule.triggerCheckout()` method requires the `mobile.checkout` OAuth scope. This scope is auto-granted, so users are not prompted for separate consent, but you must still include `mobile.checkout` in your authorization request. After authorization, call `ScopeModule.reloadScopes()` so the SDK loads the granted permission. Without a synchronized scope, the call returns `403 Forbidden`. See [Auto-granted scopes](#auto-granted-scopes) for details.

```javascript
import { CheckoutModule, ScopeModule } from "@grabjs/superapp-sdk";

const scopeModule = new ScopeModule();
const checkoutModule = new CheckoutModule();

async function processPayment(orderData) {
  // 1. Reload scopes for required permissions (including mobile.checkout)
  await scopeModule.reloadScopes({});

  // 2. Initialize transaction on backend
  const responseParams = await initializeTransaction(orderData);

  // 3. Trigger native checkout
  const checkoutResult = await checkoutModule.triggerCheckout(responseParams);

  if (checkoutResult.result) {
    const { transactionID, status, errorReason, errorCode } = checkoutResult.result;

    if (status === "Success") {
      // Verify on backend before fulfilling
      await verifyPaymentOnBackend(transactionID);
    } else if (status === "Failure") {
      // Only check errorCode when status is "Failure"
      console.error("Payment failed:", errorCode, errorReason);
    } else if (status === "Cancel") {
      // errorCode is NOT present when status is "Cancel"
      console.log("User cancelled payment");
    } else if (status === "Pending") {
      console.log("Payment is processing");
    }
  }
}
```

Important: When status is `Cancel`, the `errorCode` field is not present. Only check `errorCode` when status is `Failure`.

## Reference: Webhook Setup

Webhooks deliver real-time payment status notifications. Your endpoint must be publicly accessible via HTTPS and respond with HTTP 200 immediately.

### Webhook Payload Structure

```json
{
  "txType": "Charge",
  "txStatus": "success",
  "partnerID": "partner_abc123",
  "partnerTxID": "order_20250723_001",
  "txID": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "origTxID": "",
  "amount": 534,
  "currency": "SGD",
  "createdAt": 1721721600,
  "completed": 1721721650,
  "payload": {
    "partnerGroupTxID": "order_group_001",
    "reason": "",
    "paymentMethod": "GPWALLET"
  }
}
```

Key fields:
- `txType`: `Charge`, `Refund`, `Capture`
- `txStatus`: `success`, `failed`, `inProgress`
- `origTxID`: For refunds, references the original charge's `txID`
- `payload.paymentMethod`: `GPWALLET`, `POSTPAID`, `INSTALMENT_4`, `CARD`
- `payload.reason`: Error code for failed transactions (e.g., `insufficient_balance`)

### HMAC Verification

Always verify webhook signatures before processing. Dynamically extract the `Content-Type` header from the incoming request to handle environment discrepancies (Staging uses `application/json; charset=utf-8,application/json`, Production uses `application/json; charset=utf-8`).

```javascript
function verifyWebhookSignature(req) {
  const authHeader = req.headers.authorization;
  const [partnerId, receivedSignature] = authHeader.split(":");

  if (partnerId !== process.env.PARTNER_ID) return false;

  const dateHeader = req.headers.date;
  // Important: extract Content-Type dynamically from the request headers
  const contentType = req.headers["content-type"];
  const method = "POST";
  const requestUrl = "/webhooks/payment"; // Your webhook path
  const body = CryptoJS.enc.Base64.stringify(CryptoJS.SHA256(req.body));

  const signature = generateHMAC(method, contentType, dateHeader, requestUrl, body);

  return crypto.timingSafeEqual(
    Buffer.from(signature),
    Buffer.from(receivedSignature)
  );
}
```

Important: When generating the HMAC signature for comparison, add a newline character after the hashed body payload.

### Response Handling

Respond with 200 OK immediately, then process asynchronously:
```javascript
app.post("/webhooks/payment", (req, res) => {
  if (!verifyWebhookSignature(req)) {
    return res.status(401).send("Unauthorized");
  }
  res.status(200).send(); // Acknowledge immediately
  processWebhookAsync(req.body); // Process in background
});
```

Non-200 responses trigger retries with exponential backoff.

## Reference: Check Transaction Status

```
GET /grabpay/partner/v4/one-time-charge/{partnerTxID}/status?currency=SGD&partnerGroupTxID={groupTxID}&isMiniApp=true
```

Response:
```json
{
  "txID": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "paymentMethod": "GPWALLET",
  "txStatus": "success",
  "reason": "",
  "statusDetails": {
    "status": "success",
    "statusCode": "BUS-TXN-SUC",
    "statusReason": ""
  }
}
```

Status codes:
| Code | Description |
|---|---|
| `BUS-TXN-SUC` | Success |
| `BUS-TXN-NTF` | Transaction not found |
| `BUS-TXN-201` | Failed in Auth step |
| `BUS-TXN-202` | Failed in Payout step |
| `BUS-TXN-206` | Failed in Charge step |
| `BUS-TXN-207` | Failed in Capture step |
| `COM-TXN-001` | Rejected by compliance rule |
| `RSK-TXN-001` | Rejected by risk rule |

## Reference: Process Refunds

Refunds return funds to the customer's original payment method. Use the same `partnerGroupTxID` as the original charge but a new unique `partnerTxID`.

```javascript
async function issueRefund(originalTransaction) {
  const refundData = {
    partnerTxID: \`refund_\${Date.now()}\`,              // New unique ID
    partnerGroupTxID: originalTransaction.partnerGroupTxID, // Same as charge
    merchantID: "your_merchant_id",
    currency: originalTransaction.currency,
    amount: originalTransaction.amount,                    // Full or partial
    description: "Customer requested refund",
    isMiniApp: true,
  };

  const date = new Date().toUTCString();
  const requestUrl = "/grabpay/partner/v4/direct/refund";
  const body = JSON.stringify(refundData);
  const hmacSignature = generateHMAC("POST", "application/json", date, requestUrl, body);

  const response = await fetch(
    "https://partner-api.grab.com/grabpay/partner/v4/direct/refund",
    {
      method: "POST",
      headers: {
        Authorization: \`\${partnerId}:\${hmacSignature}\`,
        "Content-Type": "application/json",
        Date: date,
      },
      body: body,
    }
  );

  const result = await response.json();
  // Check result.statusDetails.status for "success" or "failed"
  return result;
}
```

Refund status codes:
| Code | Description | Solution |
|---|---|---|
| `BUS-TXN-SUC` | Refund successful | — |
| `BUS-TXN-NTF` | Transaction not found | Verify `partnerGroupTxID` |
| `BUS-TXN-004` | Concurrent refund in progress | Wait for current refund to complete |
| `BUS-TXN-005` | Currency mismatch | Use same currency as original |
| `BUS-TXN-009` | Refund exceeds original amount | Check original amount |
| `BUS-TXN-023` | Insufficient merchant balance | Top up merchant wallet |

Check refund status:
```
GET /grabpay/partner/v4/direct/refund/{partnerTxID}/status?currency=SGD&partnerGroupTxID={groupTxID}&isMiniApp=true
```

## Reference: Report Offline Transaction

Use this endpoint to report a charge or refund collected through your own payment method. Authentication uses OAuth 2.0 bearer tokens — not HMAC. No frontend steps are required.

### Step 1: Get an access token

Exchange your OAuth 2.0 client credentials for an access token with `scope=partner_app.offline_transaction`. Cache the token and re-request before it expires using `expires_in`.

```javascript
async function getAccessToken(clientId, clientSecret) {
  const response = await fetch(
    "https://partner-api.grab.com/grabid/v1/oauth2/token",
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        client_id: clientId,
        client_secret: clientSecret,
        grant_type: "client_credentials",
        scope: "partner_app.offline_transaction",
      }),
    }
  );
  const result = await response.json();
  return result.access_token;
}
```

### Step 2: Report the transaction

Call `POST /partner-app/v1/transactions/offline` immediately after each successful payment or refund is confirmed in your system. Set exactly one of `amount_in_minor_units` or `refunded_amount_in_minor_units` to a value greater than zero.

- **Charge**: `amount_in_minor_units` = charged amount, `refunded_amount_in_minor_units` = `0`
- **Refund**: `refunded_amount_in_minor_units` = refunded amount, `amount_in_minor_units` = `0`

```javascript
async function reportOfflineTransaction(accessToken, transactionData) {
  const payload = {
    transaction_id: transactionData.transactionId,
    group_transaction_id: transactionData.groupTransactionId,
    partner_user_safe_id: transactionData.userSafeId,   // sub claim from user's ID token
    currency: "SGD",
    amount_in_minor_units: transactionData.isCharge ? transactionData.amount : 0,
    refunded_amount_in_minor_units: transactionData.isCharge ? 0 : transactionData.amount,
    event_created_at: Math.floor(Date.now() / 1000),    // Unix timestamp — report immediately
    payment_method_name: "Direct bank transfer",         // Free-form label for the payment method
  };

  const response = await fetch(
    "https://partner-api.grab.com/partner-app/v1/transactions/offline",
    {
      method: "POST",
      headers: {
        Authorization: \`Bearer \${accessToken}\`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(payload),
    }
  );
  return await response.json();
}
```

### Offline transaction field reference

| Field | Required | Description |
|---|---|---|
| `transaction_id` | Yes | Unique ID for this transaction. Max 32 chars. Endpoint deduplicates on this — reuse the same ID when retrying. |
| `group_transaction_id` | No | Links related transactions for reconciliation. Provide whenever linking to another offline or GrabPay transaction. |
| `partner_user_safe_id` | Yes | The user's `sub` claim from their verified ID token. If not stored, complete the OAuth login flow first. Max 256 chars. |
| `currency` | Yes | Three-letter ISO currency code (e.g., `SGD`, `MYR`). Must be supported by your partner configuration. |
| `amount_in_minor_units` | Yes | Charged amount in smallest currency unit. Set to `0` for refunds. |
| `refunded_amount_in_minor_units` | Yes | Refunded amount in smallest currency unit. Set to `0` for charges. |
| `event_created_at` | Yes | Unix timestamp (seconds) of when the transaction occurred. Must be within the last 24 hours. Must not be in the future. |
| `payment_method_name` | No | Free-form label for the payment method (e.g., `"Direct bank transfer"`, `"Stripe credit card"`). |
| `merchant_id` | No | Optional. You may omit this field. |

### Offline transaction response handling

| Status | Reason | Action |
|---|---|---|
| `200` with `status: created` | — | Transaction recorded. No further action needed. |
| `200` with `status: already_exists` | — | Already recorded. No retry needed. Investigate duplicate event source. |
| `400` | `invalid_argument` | Validation failed — fix parameters and retry with the same `transaction_id`. |
| `401` | `unauthorised` | Access token missing or invalid. Verify your access token and `Authorization` header, then retry. |
| `403` | `forbidden` | Partner not authorized for offline transactions. Contact your Grab point of contact. |
| `429` | — | Rate limited — use exponential backoff with jitter. |
| `500` | — | Server error — retry with exponential backoff and jitter. |

## Reference: Error Handling (GrabPay)

| Status | Action |
|---|---|
| `200` | Success — proceed with next step |
| `400` | Bad request — fix parameters and retry with new `partnerTxID` |
| `401` | Unauthorized — check HMAC signature and credentials |
| `403` | Forbidden — verify merchant permissions |
| `409` | Conflict — check error reason (e.g., invalid merchant) |
| `429` | Rate limited — use exponential backoff with jitter |
| `500` | Server error — retry with new `partnerTxID` using exponential backoff |

## Reference: Verify Your HMAC Signature with curl

Use these curl commands to verify your HMAC implementation is correct before writing the full integration. If the API returns `401 Unauthorized`, your signature generation has a bug.

### Test: Initialize a transaction

```bash
# 1. Set your credentials
PARTNER_ID="your_partner_id"
PARTNER_SECRET="your_partner_secret"
MERCHANT_ID="your_merchant_id"
BASE_URL="https://partner-api.stg-myteksi.com"  # Use staging for testing

# 2. Build the request body
BODY='{"partnerTxID":"test_'$(date +%s)'","partnerGroupTxID":"group_test_001","merchantID":"'$MERCHANT_ID'","currency":"SGD","amount":100,"description":"Test charge","isMiniApp":true}'

# 3. Generate the signature components
DATE=$(date -u '+%a, %d %b %Y %H:%M:%S GMT')
CONTENT_TYPE="application/json"
URL="/grabpay/partner/v4/charge/init"
BODY_HASH=$(echo -n "$BODY" | openssl dgst -sha256 -binary | base64)

# 4. Construct the signing message and generate HMAC
MESSAGE="POST\n$CONTENT_TYPE\n$DATE\n$URL\n$BODY_HASH\n"
HMAC=$(echo -ne "$MESSAGE" | openssl dgst -sha256 -hmac "$PARTNER_SECRET" -binary | base64)

# 5. Make the request
curl -X POST "$BASE_URL$URL" \
  -H "Authorization: $PARTNER_ID:$HMAC" \
  -H "Content-Type: $CONTENT_TYPE" \
  -H "Date: $DATE" \
  -d "$BODY"
```

Expected results:
- **200** with `sessionID` in response — your HMAC is correct
- **401 Unauthorized** — signature mismatch; double-check: message format includes trailing newlines, body is SHA-256 hashed then Base64-encoded (not raw), and the secret is correct
- **400 Bad Request** — signature is fine but request body is invalid; check required fields
- **403 Forbidden** — credentials valid but payment scopes not assigned; contact Grab

### Test: Check transaction status

```bash
TX_ID="your_partner_tx_id"
GROUP_TX_ID="your_group_tx_id"
URL="/grabpay/partner/v4/one-time-charge/$TX_ID/status?currency=SGD&partnerGroupTxID=$GROUP_TX_ID&isMiniApp=true"
DATE=$(date -u '+%a, %d %b %Y %H:%M:%S GMT')

# GET requests use empty string for body hash
MESSAGE="GET\napplication/json\n$DATE\n$URL\n\n"
HMAC=$(echo -ne "$MESSAGE" | openssl dgst -sha256 -hmac "$PARTNER_SECRET" -binary | base64)

curl "$BASE_URL$URL" \
  -H "Authorization: $PARTNER_ID:$HMAC" \
  -H "Content-Type: application/json" \
  -H "Date: $DATE"
```

Use these to confirm your credentials and HMAC logic work before building out the full integration.

## Reference: Prerequisites

### GrabPay payments

Before integrating GrabPay payments, ensure you have:
- **Merchant account** per country/currency (contact Grab point of contact)
- **Merchant ID** for each configured merchant account
- **Partner credentials**: `partnerID` and `partnerSecret` for HMAC signing
- **Payment scopes**: `payment.online_acceptance`, `payment.one_time_charge` assigned to your `partnerID`
- **Webhook endpoint** (optional): publicly accessible HTTPS URL

Each merchant account corresponds to one currency. Multiple currencies require multiple merchant accounts.

### Offline transaction reporting

Before integrating offline transaction reporting, ensure you have:
- **OAuth 2.0 client**: A client ID and secret with the `partner_app.offline_transaction` scope assigned (contact Grab point of contact)
- **User identifiers**: The `partner_user_safe_id` (the `sub` claim from the user's verified ID token) stored and accessible at the time of each transaction

No merchant account or HMAC credentials are required for offline transaction reporting.

## Instructions

When the user asks for help with Grab payment integration:

### Pre-flight checklist

First, identify which integration path the user needs:

**For GrabPay payments**, ask the user to confirm the following before writing any code:

1. **Credentials** — Do you have your \`partnerID\`, \`partnerSecret\`, and \`merchantID\`? (If not, they must contact their Grab point of contact first — no integration is possible without these.)
2. **Environment** — Are you targeting staging (\`partner-api.stg-myteksi.com\`) or production (\`partner-api.grab.com\`)?
3. **Currency/country** — Which currency will you charge in? (Determines amount formatting and which merchant account to use.)
4. **Scope of work** — Are you implementing the full payment flow from scratch, or do you need help with a specific part (e.g., just webhooks, just refunds, debugging an existing integration)?
5. **Payment scopes** — Have \`payment.online_acceptance\` and \`payment.one_time_charge\` been assigned to your \`partnerID\`? (If unsure, suggest they confirm with their Grab contact.)
6. **Webhook endpoint** — Do you have a publicly accessible HTTPS endpoint for receiving payment notifications? (If developing locally, suggest using a tunneling tool like ngrok.)

**For offline transaction reporting**, ask:

1. **OAuth 2.0 client** — Do you have a client ID and secret with the \`partner_app.offline_transaction\` scope assigned? (If not, contact your Grab point of contact.)
2. **User identifiers** — Is the \`partner_user_safe_id\` (the \`sub\` claim from the user's verified ID token) stored in your system and available at the time of each transaction? (If not, the user must complete the OAuth login flow first.)
3. **Environment** — Staging or production?

Once confirmed, proceed with implementation.

### Implementation flow

1. **Identify the task** — Are they implementing GrabPay payments, offline transaction reporting, or both? Are they setting up from scratch, debugging, or implementing a specific part?

2. **For new GrabPay integrations**, walk them through in order:
   - Prerequisites check (credentials, merchant ID, scopes)
   - HMAC signature generation
   - Transaction initialization (backend)
   - Checkout triggering (frontend)
   - Webhook setup and verification
   - Status polling as fallback
   - Refund handling

3. **For new offline transaction reporting integrations**, walk them through in order:
   - Prerequisites check (OAuth client, `partner_app.offline_transaction` scope, user identifiers)
   - Get access token using client credentials grant
   - Report a charge
   - Report a refund for the same order
   - Handle `already_exists` responses correctly

4. **For specific questions**, provide the relevant reference section with working code examples adapted to their situation.

5. **Common pitfalls to watch for:**
   - **GrabPay**: Reusing `partnerTxID` across transactions (must be unique each time)
   - **GrabPay**: Hardcoding the content type in webhook HMAC verification instead of extracting it dynamically (Staging and Production use different values)
   - **GrabPay**: Missing newline after hashed body in HMAC signing message
   - **GrabPay**: Checking `errorCode` when checkout status is `Cancel` (field doesn't exist in that case)
   - **GrabPay**: Not calling `ScopeModule.reloadScopes()` after authorization — `triggerCheckout()` returns 403 until the scope is synchronized
   - **GrabPay**: Omitting `mobile.checkout` from authorization scopes — auto-granted scopes still must be requested
   - **GrabPay**: Initiating concurrent refunds for the same transaction
   - **Both**: Amounts as decimals instead of smallest currency unit integers
   - **Offline**: Using HMAC authentication instead of OAuth bearer tokens
   - **Offline**: Generating a new `transaction_id` when retrying a failed request — this creates a duplicate record; always reuse the same ID
   - **Offline**: Reporting transactions with `event_created_at` older than 24 hours or in the future — both are rejected
   - **Offline**: Not storing `partner_user_safe_id` (the user's `sub` claim) at authentication time — it is required for every report

6. **Always remind them to:**
   - **GrabPay**: Verify transaction status on the backend before fulfilling orders
   - **GrabPay**: Use constant-time comparison for HMAC signature verification
   - **GrabPay**: Respond to webhooks with 200 immediately, then process asynchronously
   - **GrabPay**: Generate unique `partnerTxID` for every transaction attempt
   - **GrabPay**: Test their HMAC signature with the provided curl commands before building the full integration
   - **Offline**: Cache the access token and re-request before it expires (check `expires_in`), rather than fetching a new token for every request
   - **Offline**: Report each transaction immediately after the payment is confirmed in their system

## Examples

- "How do I accept payments in my Partner App?"
- "Set up GrabPay integration for my app."
- "Generate an HMAC signature for the Payment API."
- "How do I handle payment webhooks from Grab?"
- "Process a refund for a completed transaction."
- "My payment initialization is returning 401 — help me debug."
- "What's the correct format for the webhook HMAC verification?"
- "Implement the full checkout flow with the SuperApp SDK."
- "How do I report offline transactions to Grab?"
- "Report a payment collected outside of Grab."
- "How do I use the offline transactions endpoint?"
