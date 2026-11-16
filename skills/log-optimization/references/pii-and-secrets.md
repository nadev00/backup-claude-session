# PII and secrets in logs

Condensed from `sources/security-pii-research.md` (full quotes, section numbers, URLs there).
Tags: **[INF]** means engineering inference, not stated by a standard.

## Contents

1. Never log
2. Log only hashed or masked
3. Payment card rules
4. Personal data handling table
5. Denylist by class (for redact paths, scrubbers, tests)
6. Companion rules
7. Log injection
8. Retention and access (for the ticket write-up)
9. Citations

## 1. Never log (no masked or hashed form either)

| Item | Basis |
|---|---|
| CVV/CVC/CID, PIN, PIN block, full track data | PCI DSS v4 3.3.1.1 to 3.3.1.3: sensitive authentication data must not be stored after authorization, even encrypted. Logs are storage. |
| Passwords, credentials, authentication factors | OWASP Logging Cheat Sheet "Data to exclude"; ASVS v4 7.1.1; ASVS v5 16.2.5; PCI 8.3.2 |
| Encryption or signing keys, client secrets, connection strings | OWASP "Data to exclude" (primary secrets); CWE-532 mitigation "Do not write secrets into the log files" |
| OTP / OTAC / one-time codes | **[INF]** from "credentials" and "authentication passwords": treat as never-log |
| Request signatures, HMACs, checksums keyed by a secret, webhook secrets | **[INF]** from "primary secrets": replayable within their validity window. Log `signatureValid` only. |
| Full DB queries, connection config, stack traces exposed to clients | CWE-532 example 3; ASVS v5 16.5.1 |

## 2. Log only hashed or masked, and only with a diagnostic need

| Item | Rule |
|---|---|
| Session ids, access and refresh tokens, JWTs, API keys, bearer values | OWASP: remove, mask, hash or encrypt. ASVS v4 7.1.1: tokens only in irreversible hashed form. ASVS v5 16.2.5: hashed or masked, full or partial. Default: do not log. If correlation is needed, a keyed HMAC or last 4 characters. |

## 3. Payment card (PAN)

- PCI 3.5.1: PAN must be unreadable anywhere it is stored, and the applicability note names
  "audit logs, exception, or troubleshooting logs". Logging a full PAN pulls Loki and its
  object storage into PCI scope **[INF]**.
- PCI 3.4.1 and FAQ 1091: at most BIN plus last 4. Baseline first 6 and last 4. 16-digit
  PAN with 8-digit BIN: at most first 8 plus any other 4. Amex (15): first 6 and last 4.
- PCI 3.5.1.1: PAN hashes must be keyed (mandatory since 31 March 2025, FAQ 1492). A plain
  SHA-256 of a PAN does not qualify.
- PCI 3.5.1: never keep both a truncated and a hashed form of the same PAN.
- Skill default: log a payment-instrument token or internal card id. If support needs
  digits, `cardLast4` only; first 6 or 8 only if the BIN is genuinely needed.
- Cardholder name and expiry are cardholder data: do not log.

## 4. Personal data handling

PDPA (Act 709) s.2(1): personal data is anything relating directly or indirectly to an
identifiable person "from that and other information in the possession of a data
controller", in respect of commercial transactions. Writing, shipping and querying a log
line is processing. No standard prescribes mask formats; the defaults below are **[INF]**.

| Field | Default | Note |
|---|---|---|
| MyKad / NRIC / passport | Omit; last 4 only if needed | OWASP names government ids. A 12-digit MyKad is enumerable, so never an unkeyed hash. |
| Bank account / biller account number | Omit; last 4 only if needed | JPDP breach guideline treats financial data as significant harm. |
| Phone | Omit; last 3 or 4 digits if needed | Low entropy. |
| Email | Omit; first character of local part plus domain if needed | |
| Full name, address, DOB | Omit | Use internal ids. |
| IP, user agent, device id | Allowed on security events | OWASP vocabulary warns IPs become personal data when combined. |
| Internal userId, customerId, merchantId | Allowed raw as the subject key | Still personal data under PDPA s.2(1) **[INF]**: protect with access control and retention, not masking. Hashing it defeats troubleshooting. |
| Free text, raw bodies, `CustomField*` | Do not log whole | Treat as unclassified. Allowlist named fields. |

Breach consequence worth stating in the ticket: PDPA s.12B (in force 1 June 2025) plus the
JPDP Data Breach Notification Guideline: notify the Commissioner within 72 hours, data
subjects within 7 days after that, when significant harm is likely (financial data,
identity-fraud combinations, or more than 1,000 data subjects). A log index readable beyond
need-to-know can qualify.

## 5. Denylist by class

Match key names case-insensitively after normalising `_`, `-` and camelCase, at any depth.
Keep the key with a `[Redacted]` value so "redacted" is distinguishable from "absent".

| Class | Key patterns |
|---|---|
| Card SAD | `cvv`, `cvc`, `cvv2`, `cid`, `securityCode`, `pin`, `pinBlock`, `track1`, `track2`, `trackData`, `emv*` cryptogram or tags |
| Card PAN and details | `pan`, `cardNumber`, `cardNo`, `card_no`, `ccNumber`, `fullCard`, `cardholderName`, `expiry`, `expDate`, `expMonth`, `expYear`, `cardData` |
| Credentials | `password`, `passwd`, `pwd`, `passphrase`, `secret`, `credential(s)`, `otp`, `otac`, `otacCode`, `tac`, `verificationCode`, `mfaCode`, `securityAnswer` |
| Tokens and sessions | `token`, `accessToken`, `access-token`, `refreshToken`, `idToken`, `bearer`, `jwt`, `sessionId`, `sid`, `cookie`, `set-cookie`, `authorization`, `proxy-authorization`, `x-api-key`, `apiKey`, `api_key`, `csrf`, `xsrf` |
| Keys, signatures, secrets | `privateKey`, `secretKey`, `clientSecret`, `signingKey`, `encryptionKey`, `hmac`, `signature`, `x-signature`, `sign`, `sig`, `checksum`, `connectionString`, `mongoUri`, `dsn`, `redisUrl`, `webhookSecret` |
| Government and financial ids | `nric`, `mykad`, `icNo`, `icNumber`, `nationalId`, `passport`, `taxId`, `bankAccount`, `accountNo`, `accountNumber`, `iban`, `fpxBuyerAccount` |
| Contact and identity | `email`, `phone`, `mobile`, `msisdn`, `contactNumber`, `fullName`, `firstName`, `lastName`, `dob`, `birthDate`, `address`, `postcode`, `selfie`, `biometric` |
| Opaque payloads | `body`, `payload`, `rawRequest`, `rawResponse`, `headers`, `formData`, `customField*` (do not log whole; allowlist) |
| Platform artefacts | `err.config.headers`, `err.config.data`, `err.request`, `err.response.config` (log `message`, `code`, `status` only) |

Short keys (`sig`, `sign`, `pin`, `tac`, `cid`, `sid`) collide with innocent fields. In a
scrubber, match them exactly, not as substrings.

## 6. Companion rules

1. Allowlist at boundaries, denylist as the safety net. A denylist cannot catch a new field
   called `cardHolderName2`. Exception agreed in the api-checkout review: the existing
   request and response lines and the outbound-call line keep their bodies, because
   engineers trace with them. There the key scrubber is the control, so its key list must be
   complete and tested. Allowlisting still applies to every new log line.
2. Keyed hashes only (HMAC-SHA-256, secret outside the log pipeline). Unkeyed hashes of
   enumerable values are reversible by dictionary (EDPB 01/2025 footnote 23).
3. Optional value-pattern scan as a second line **[INF]**: Luhn-valid 13 to 19 digits,
   `eyJ` JWT shape, `Bearer `/`Basic ` prefixes, `-----BEGIN` key blocks.
4. Redact in the process, before transport. Collector-side scrubbing leaves raw data in
   stdout capture and buffers.
5. Test it: a fixture with one key per class, assert no sentinel in the output.

## 7. Log injection (CWE-117)

Never concatenate external input into `msg`; put it in a field so JSON encoding escapes it.
Cap user-supplied string length (256 to 1024) and array sizes **[INF]**. Never derive Loki
label names or values from user input. ASVS v5 16.4.1, OWASP Top 10 A09:2021.

## 8. Retention and access (context for the write-up, not app code)

- PCI 10.5.1: audit logs 12 months, last 3 months immediately available.
- BNM RMiT (Sep 2026) 10.57(c) and Appendix 3 1(f): user activity and digital service logs
  3 years, if the entity is covered. Confirm with Compliance.
- PDPA s.10: no longer than necessary. Operational logs with minimal PII should have short
  retention; audit events with ids only can be kept longer **[INF]**.
- PCI 10.3.1, PDPA s.9(1)(d): Loki read access is log-file access. Scope it by team.

## 9. Citations

OWASP Logging Cheat Sheet; OWASP Logging Vocabulary; ASVS v5.0.0 V16; ASVS v4.0.3 V7;
OWASP Top 10 2021 A09; CWE-532; CWE-117; PCI DSS v4.0 (SAQ D SP text) Req 3, 8, 10; PCI FAQ
1091 and 1492; NIST SP 800-92 and 800-92r1 IPD; NIST SP 800-122; PDPA Act 709 reprint 15 Sep
2026 and Act A1727; JPDP Data Breach Notification Guideline (25 Feb 2025); EDPB Guidelines
01/2025; BNM RMiT (25 Sep 2026). URLs: `sources/security-pii-research.md`, Sources table.
