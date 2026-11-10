# BR-760 Log optimization: security, privacy and compliance evidence base

Scope: what a reusable log-optimization skill must enforce for Node.js/NestJS services that emit pino JSON to Grafana Loki at a Malaysian payments company. Primary sources only. Research date: 2026-11-10. Every claim carries a source; items that rest on inference or a non-primary source are marked **[INFERENCE]** or **[NON-PRIMARY]**. Paraphrase is used except where a short quote matters.

Source IDs used below (full URLs in the Sources table at the end): S1 OWASP Logging Cheat Sheet, S2 OWASP Logging Vocabulary, S3 OWASP ASVS v5.0.0 chapter V16, S4 OWASP ASVS v4.0.3 chapter V7, S5 OWASP Top 10 2021 A09, S6 CWE-532, S7 CWE-117, S8 PCI DSS v4.0 (SAQ D Service Provider text), S9 PCI FAQ 1091, S10 PCI FAQ 1492, S11 NIST SP 800-92, S12 NIST SP 800-92 Rev.1 IPD, S13 NIST SP 800-122, S14 PDPA Act 709 reprint (as at 15 Sep 2026), S15 Act A1727, S16 JPDP Data Breach Notification Guideline, S17 EDPB Guidelines 01/2025, S18 BNM RMiT policy document.

---

## 1. What must never be logged, and what may be logged only masked

### 1.1 Never log (no masked or hashed form is acceptable for these)

| Item | Rule and citation |
|---|---|
| Full track data, card verification code (CVV/CVC/CID), PIN, PIN block | Sensitive authentication data (SAD) must not be stored after authorization, "even if encrypted"; all SAD received must be "rendered unrecoverable" on completion of authorization. Track data: S8 Req 3.3.1.1. Card verification code: Req 3.3.1.2. PIN and PIN block: Req 3.3.1.3 (note says a re-encrypted PIN block is still not allowed to be stored). General rule: Req 3.3.1. Issuer exception (3.3.1 note, 3.3.3) does not apply to a bills/reloads/checkout merchant. Application logs are persistent storage that cannot reliably be "rendered unrecoverable per transaction", so treat SAD as never loggable at any stage. The pre-authorization storage allowance (Req 3.3.2, encrypted with strong cryptography) is not a licence to log: **[INFERENCE]** from the fact that log pipelines (pino to Loki, object storage, backups) cannot satisfy the deletion in 3.3.1. |
| Passwords, PINs used as credentials, authentication factors | S1 "Data to exclude": remove, mask, hash or encrypt "access tokens and authentication passwords". S4 ASVS v4 V7.1.1: do not log credentials or payment details (CWE-532). S3 ASVS v5 16.2.5: some data "may not be allowed to be logged" such as credentials or payment details. PCI Req 8.3.2 (S8) requires authentication factors to be unreadable in storage, which extends to logs. |
| Encryption keys, signing keys, secrets, connection strings | S1 "Data to exclude": database connection strings and "encryption keys or other primary secrets". S6 CWE-532 mitigation: "Do not write secrets into the log files." PCI Req 3.6.1 (S8) governs protection of cryptographic keys. |
| Application source code | S1 "Data to exclude". |
| Data the user opted out of, or above the logging system's classification | S1 "Data to exclude". |
| Full database queries and similar internals that aid attackers | S6 CWE-532 Demonstrative Example 3 (SQL query in error handler exposes schema); S3 ASVS v5 16.5.1 (no stack traces, queries, secret keys, tokens exposed to consumers). |

### 1.2 Never log in raw form; hashed or masked form only if there is a diagnostic need

| Item | Rule and citation |
|---|---|
| Session identifiers and access/refresh tokens, JWTs, API keys, bearer credentials | S1: remove, mask, hash or encrypt session identifiers ("a hashed value may still be useful for tracking") and access tokens. S4 ASVS v4 V7.1.1: "Session tokens should only be stored in logs in an irreversible, hashed form." S3 ASVS v5 16.2.5: session tokens may be logged "only by being hashed or masked, either in full or partially". Skill default: do not log; if correlation needed, log a keyed hash or last-4 fragment. |
| OTP / OTAC / one-time codes | No standard in the reviewed set names OTP explicitly. They are authentication factors and short-lived credentials, so S3 16.2.5 ("credentials") and S1 ("authentication passwords") apply by analogy. **[INFERENCE]** Treat as never-log. |
| Request signatures, HMACs, webhook secrets, `Authorization` and signature headers | No standard names these. They are derived from primary secrets (S1 "primary secrets") and can be replayed within a validity window. **[INFERENCE]** Never log; log only a boolean `signatureValid`. |

### 1.3 Payment card PAN

- PCI DSS 3.4.1 (S8): when PAN is displayed, "the BIN and last four digits are the maximum number of digits to be displayed", unless a role has documented business need. The PCI Council FAQ 1492 (S10) says this is about masking on display, distinct from 3.5.1 for storage.
- PCI DSS 3.5.1 (S8): PAN must be rendered unreadable anywhere it is stored. Permitted methods: one-way hash of the entire PAN based on strong cryptography, truncation (hashing may not replace the truncated segment), index tokens, or strong cryptography with key management. The applicability note explicitly lists "audit logs, exception, or troubleshooting logs" as storage in scope. The testing procedure says to "Examine audit logs, including payment application logs". So logs are squarely in scope.
- PCI DSS 3.5.1.1 (S8; S10 says hashes created after 31 March 2025 must be keyed): hashes of PAN must be keyed cryptographic hashes of the entire PAN with key management per 3.6 and 3.7. A plain unkeyed SHA-256 of a PAN does not qualify.
- PCI DSS 3.5.1 (S8): if hashed and truncated versions of the same PAN are both present in an environment, extra controls are needed so they cannot be correlated to reconstruct the PAN. **Skill rule: never emit both a truncated PAN and a hash of the same PAN in logs.**
- Exact truncation formats, PCI FAQ 1091 (S9): the baseline is a maximum of the first 6 and last 4 digits. For 16-digit PANs with 8-digit BINs the FAQ allows at most first 8 plus any other 4 (at least 4 digits removed). For 15-digit PANs, first 6 last 4 (at least 5 removed). Brand rules can be stricter; the FAQ refers to the brands.
- Skill default (stricter than the maximum, minimization): log last 4 only, or first6 plus last4 (or first8 plus last4 for 8-digit-BIN cards) only where support genuinely needs the BIN. Prefer a payment-instrument token or internal card id and never the PAN. **[INFERENCE]** for the "last 4 only" default; the standards give maxima, not minima.
- Cardholder name, expiry date, service code may be retained "in the normal course of business" (3.3.1.1 note) but they are cardholder data and personal data; do not log by default.
- Scope consequence: logging full PAN would pull the logging stack into PCI scope. PCI 3.4.2 note says storing PAN on additional storage devices brings them into scope. **[INFERENCE]** that this extends to Loki and its object storage.

### 1.4 Personal data that may be logged only minimised or masked

No reviewed standard prescribes a mask format for phone, email, name, address, national ID (MyKad) or bank account numbers. What the sources do say:

- S1 "Data to exclude": remove, mask, hash or encrypt "sensitive personal data, including health and government identifiers" and "payment cardholder data". Use caution with "non-sensitive personal data"; pseudonymisation or deletion helps where identity is not needed.
- S3 ASVS v5 V16 control objective: "Logs should not include sensitive personal data unless legally required". V16.2 intro: logging sensitive data makes logs themselves classified (encryption, retention, audit disclosure), so "log only what is necessary".
- S4 ASVS v4 V7.1.2: do not log other sensitive data as defined under local privacy laws.
- PDPA (S14) s.2(1) definition: personal data is information in respect of commercial transactions that relates directly or indirectly to an identified or identifiable data subject. Sensitive personal data (s.2(1)) is health, political or religious beliefs, offences, biometric data, or other data the Minister orders.
- JPDP DBN Guideline (S16) para 5.2: a breach is of "significant harm" if the data may cause financial loss or be misused, consists of sensitive personal data, or "personal data and other personal information which, when combined, could potentially enable identity fraud" (5.2.4), or is of significant scale (over 1,000 data subjects, 5.3). Combinations of name, phone, email, MyKad and account number in logs therefore carry notification risk.

Recommended handling (engineering rules for the skill; **[INFERENCE]** unless stated, since no standard gives the exact format):

| Field | Default in logs | Note |
|---|---|---|
| MyKad / NRIC / passport | Omit. If a diagnostic need exists, last 4 only | Government identifier, S1 explicitly lists these. A 12-digit MyKad is trivially enumerable if hashed without a key (see Q3). |
| Bank account number | Omit, or last 4 only | Financial information; DBN guideline example table treats a statement with financial info as notifiable (S16 para 5.4). |
| Phone number | Omit or mask all but last 3 or 4 digits | Low entropy, enumerable. |
| Email | Omit or mask local part (first char plus domain) | |
| Full name, address, DOB | Omit | Use internal ids. |
| IP address, user agent, device id | Allowed as security event attributes (S1 "Who", S2 field list) but note S2 warns IPs "can become personal data when combined with other information" and to weigh each field against privacy obligations | |
| Internal userId, customerId, merchantId | Allowed as the primary subject key (see Q3) | Still personal data under PDPA; protect by access control and retention, not by masking. |

---

## 2. What should be logged, and log injection prevention

### 2.1 Which events (OWASP S1 "Which events to log", S2 vocabulary, S3 V16.3, S8 Req 10.2)

- Input and output validation failures (malformed input, bad encodings, unknown parameters). S1; S3 16.3.3; S2 `input_validation_fail`.
- Authentication successes and failures, including metadata such as auth type or factors (S1; S3 16.3.1; S8 10.2.1.4 invalid logical access attempts; S8 10.2.1.5 changes to identification and authentication credentials).
- Authorization failures, and for ASVS L3, all authorization decisions including sensitive data access "without logging the sensitive data itself" (S3 16.3.2).
- Session management failures such as tampered or invalid tokens (S1).
- Application errors and system events: runtime errors, connectivity, third-party errors, file system errors, configuration changes (S1); unexpected errors and security control failures such as backend TLS failures (S3 16.3.4).
- Startup, shutdown, and logging lifecycle (start, stop, pause of logging) (S1; S8 10.2.1.6).
- Higher-risk functionality: admin and user management, privileged account use, sensitive data access, key operations, object creation and deletion, import/export, file upload, deserialization failures (S1; S8 10.2.1.1 all individual access to cardholder data, 10.2.1.2 admin actions, 10.2.1.7 creation and deletion of system-level objects).
- Consent events, suspicious business logic (out-of-order actions, exceeding limits) (S1; S2 `sequence_fail`, `excess_rate_limit_exceeded`).
- Access to the audit logs themselves (S8 10.2.1.3).

Business-domain note for this platform **[INFERENCE]**: payment state transitions (created, authorized, captured, refunded, failed with provider response code) are the "sensitive data changes / object lifecycle" events of this domain and belong in the audit stream with ids only, never card or account details.

### 2.2 Event attributes, when / where / who / what (S1 "Event attributes"; S3 16.2.1; S8 10.2.2)

- **When:** event timestamp in a standard international format (ISO 8601, UTC or explicit offset; S3 16.2.2 and S2 `datetime` ISO 8601 with UTC offset), plus log time if it differs, plus an interaction or correlation identifier linking related events (S1).
- **Where:** application name and version, host and service address, entry point or page, code location (S1); S2 fields `appid`, `host_ip`, `hostname`, `request_uri`, `request_method`, `protocol`, `port`.
- **Who:** source address, device identifier, and user identity when known, including machine or service users (S1); S2 `source_ip`, `useragent`, `userid`.
- **What:** event type, severity, security-relevant flag, description; optionally action, affected object, result, reason, HTTP status (S1). PCI 10.2.2 (S8) makes the minimum per auditable event: user identification, type of event, date and time, success or failure, origination of event, identity or name of the affected data, system component, resource or service.
- Clocks must be synchronized (S1; S3 16.2.2; S8 Req 10.6).
- ASVS v5 16.1.1 (S3): keep an inventory of what is logged at each layer, formats, storage location, access control, and retention. 16.2.3: only write logs to destinations in that inventory.
- OWASP does not tell you to drop events because the user is trusted: tag known users with a classification instead (S1 "Data to exclude").

### 2.3 Log injection prevention (CWE-117)

- CWE-117 "Improper Output Neutralization for Logs" (S7): log messages built from external input without neutralising special elements mislead anyone or any tool reading the log. Mitigations on the page: specify an output encoding the downstream reader handles; canonicalise before validating and avoid double decoding; accept-known-good input validation; strip control characters (the PHP example removes `[[:cntrl:]]`).
- OWASP S1 "Event collection" and "Log injection": sanitise all event data against injection, especially CR and LF and delimiters; encode for the output format; limit the size of user-supplied values; prefer structured formats such as JSON over free text; parameterised logging alone does not stop CR/LF injection, so an encoder that escapes values is needed.
- ASVS v5 16.4.1 and v4 7.3.1 (S3, S4): "all logging components appropriately encode data to prevent log injection" (CWE-117). OWASP Top 10 A09:2021 (S5): "Ensure log data is encoded correctly to prevent injections or attacks on the logging or monitoring systems."
- S1: validate event data from other trust zones, replace or omit malformed fields, and record the failure rather than discarding the whole event. Logging failures must not stop the app or leak information.
- Skill rules **[INFERENCE]** built on the above: (a) never concatenate user input into the message string; put it in a structured field so JSON serialisation escapes it; (b) truncate user-supplied strings (for example 256 to 1024 chars) and cap array and body sizes; (c) strip or escape C0 control characters in any field that is later rendered as text by a human tool; (d) treat Loki labels as a separate injection surface: never derive label names or values from user input (this last point is about Loki cardinality and is covered by the tooling report, not an OWASP citation).

---

## 3. Pseudonymisation, masking, redaction, hashing

### 3.1 Definitions from authoritative sources

| Term | Definition and source | Still personal data? |
|---|---|---|
| Pseudonymisation | GDPR Art. 4(5), quoted in S17 para 16: processing so that personal data can no longer be attributed to a specific data subject without additional information, which is kept separately and protected by technical and organisational measures. EDPB para 18: replace data with pseudonyms attributable only via additional information. | Yes. S17 (Introduction and Section 1): pseudonymised data that could be attributed to a person with additional information remains information on an identifiable person (Rec. 26 GDPR), even when the additional information is held by another party. It becomes anonymous only if anonymity conditions are met after the additional information is erased. |
| De-identification | S13 NIST SP 800-122 s.4.2.3: records with enough PII "removed or obscured, also referred to as masked or obfuscated" so the remainder does not identify an individual and there is no reasonable basis to believe it can. A pseudonym or code "should not be derived from other related information about the individual", and the re-identification means must be held separately. Impact level can be low only if the mapping is in a separate system with access controls and the data is not linkable via public or reasonably available records. | Treated as lower risk, not as non-personal, unless anonymised. |
| Anonymisation | S13 s.4.2.4: previously identifiable information de-identified and for which "a code or other association for re-identification no longer exists". | No (if truly irreversible). Footnote in S13 warns full anonymity is hard to achieve. |
| Masking | S13 s.4.2.3 treats masking as one way of obscuring PII. PCI 3.4.1 (S8) is display-side concealing of PAN digits; PCI FAQ 1492 (S10) separates it from storage protection (3.5.1). | Masked partial values (last 4) can still be personal data if combinable with other fields; keep to the minimum. |
| Truncation | PCI 3.5.1 (S8): permanently removes digits; cannot be combined with a hash of the same PAN without correlation controls. | Same as masking. |
| Redaction | Removal of the value, replaced with a placeholder. OWASP S1 "remove" in "remove, mask, hash, or encrypt"; S1 also says pseudonymisation or deletion can help where identity is not needed. No separate formal definition in the sources; treat as complete removal. | N/A, value is gone. |
| Hashing | S1: hashing is an accepted option for session identifiers. S13 s.4.2.3 calls a one-way hash "a common de-identification technique" with footnote 56: hashing may be inappropriate where the code is derived from the PII itself under HIPAA. S17 footnote 23: if the transformation is merely an unkeyed SHA-256 of a name, an attacker can hash all names they have elsewhere and match. S17 para 89: prefer one-way functions such as MACs (keyed) with secrets of sufficient entropy. PCI 3.5.1.1 (S8): PAN hashes must be keyed. | Yes, a keyed hash of an identifier is a pseudonym and remains personal data. |

### 3.2 When each is acceptable for logs (skill guidance)

- **userId / customerId (internal stable id):** acceptable raw, it is the intended "who" attribute (S1, S2, S8 10.2.2 user identification). It is a pseudonym relative to the person; its value in an incident is the ability to join to the user record. Do not hash it in app logs, because that defeats troubleshooting; control access and retention instead. **[INFERENCE]**
- **deviceId, session id, token:** log a hash (keyed HMAC with a secret held outside the log pipeline) or last few characters; S1 allows hashed session identifiers; S4 7.1.1 requires irreversible hash for session tokens.
- **email, phone, MyKad, bank account:** do not hash with plain SHA-256 or MD5 for correlation. They are low-entropy and enumerable (S17 footnote 23 describes the attack). If a correlation key is truly needed, use HMAC-SHA-256 with a secret key kept outside the log pipeline (S17 para 89-90), accept that the output is still personal data, and apply the same access and retention rules. **[INFERENCE]** on applying this to MyKad and phone numbers.
- **PAN:** only the truncation or keyed-hash options in PCI 3.5.1 and 3.5.1.1, never both for the same PAN.
- **Free-text fields and raw request/response bodies:** treat as unclassified; default to not logging (S1 "Data above the logging system's classification level").

### 3.3 Is a stable internal userId personal data under PDPA?

- Statutory test (S14 s.2(1), "personal data"): information in respect of commercial transactions that "relates directly or indirectly to a data subject, who is identified or identifiable from that information or from that and other information in the possession of a data controller". An internal userId that the controller can join to a customer record is, on the face of the text, identifiable "from that and other information in the possession of a data controller". A log line containing userId and a transaction amount is information in respect of a commercial transaction (bills and reloads fall under "supply or exchange of goods or services ... banking", s.2(1) "commercial transactions").
- Conclusion: yes, treat userId as personal data for PDPA purposes. **[INFERENCE]**: I found no JPDP guidance or case that addresses internal identifiers or pseudonyms directly; this conclusion is from the statutory definition plus the EDPB position (S17) and NIST 800-122 s.2.1 ("linked or linkable" information, and its note that an audit log of user actions "could be used to trace an individual's activities").
- PDPA has no pseudonymisation or anonymisation provision comparable to GDPR Art. 4(5). The Act text (S14, S15) contains no definition of "pseudonymisation" (searched the reprint definitions; none present). Hence there is no statutory safe harbour that takes a hashed id outside the Act while the controller keeps the mapping.

---

## 4. Retention and access control for logs

### 4.1 Retention

| Source | Expectation |
|---|---|
| PCI DSS Req 10.5.1 (S8) | Retain audit log history for at least 12 months, with at least the most recent 3 months immediately available for analysis. Applies to audit logs (Req 10.2 scope: access to cardholder data, admin actions, invalid access, credential changes, log lifecycle, system-object changes). Debug and application noise logs are not named as "audit logs" by the standard; treating them differently is a scoping decision. **[INFERENCE]** |
| PCI DSS Req 3.2.1 (S8) | Limit stored account data amount and retention time to what is required for legal, regulatory and business needs, with defined retention and secure deletion. Logs containing any account data fall under this. |
| BNM RMiT (S18) | Policy document applies to, among others, approved issuers of electronic money and registered merchant acquirers. Para 10.42: network device logs retained at least three years. Para 10.57(c): user activities in critical systems logged for audit and investigation, activity logs maintained at least three years and regularly reviewed. Appendix 3 para 1(f) (digital services): sufficient and relevant digital service logs retained at least three years. Whether the company is a RMiT-covered entity or a vendor to one was not verifiable here; confirm with Compliance. Version consulted is dated 25 September 2026 (BNM/RH/PD 028-98). |
| PDPA Retention Principle s.10 (S14) | Personal data "shall not be kept longer than is necessary for the fulfilment of that purpose"; controller must take all reasonable steps to destroy or permanently delete data no longer needed (s.10(2)). Regulatory retention (PCI, RMiT) is a legitimate purpose, but only for the logs those rules cover. |
| ASVS v4 V7 objective (S4) | "Ensuring that logs are not stored forever, but have an absolute lifetime that is as short as possible." |
| OWASP S1 "Operation, monitoring, and disposal" | Do not destroy logs before the required retention ends, and do not keep them beyond it; legal and contractual obligations may set periods. |
| NIST SP 800-92 (S11) s.4.2 and s.5.4 | Policies must define how long each log type is preserved at system and infrastructure level; archived logs must be destroyed when the retention period ends, including backups and archival media. For long retention, plan media, format, integrity checks. |
| NIST SP 800-92 Rev.1 IPD (S12) | Task TS-1.4 and TS-5 (disposal) tie retention to laws and policy; draft only, not final. |

Skill implication **[INFERENCE]**: split logs into streams with different retention. (a) Operational/debug logs with minimal PII: short (days to a few weeks) to honour PDPA s.10. (b) Security/audit event stream (ids only, no card data): 12 months minimum for PCI-scoped audit events with 3 months hot, and up to 3 years if RMiT applies. The exact numbers for stream (a) are an internal decision; no source mandates a maximum.

### 4.2 Access control and integrity

- PCI 10.3.1 (S8): read access to audit log files limited to those with a job-related need. 10.3.2: protected against modification by individuals. 10.3.3: promptly backed up to a secure central internal log server or media hard to modify. 10.3.4: file integrity monitoring or change detection on audit logs. 10.2.1.3: audit logs capture all access to audit logs.
- ASVS v5 16.4.2 and 16.4.3 (S3): logs protected from unauthorised access and modification; securely transmitted to a logically separate system.
- OWASP S1 "Protection of logs": secure transport, tamper detection, restrict and periodically review read privileges, record and monitor log access, dedicated minimal-privilege account for writers, do not store in web-accessible locations, prevent logging from exhausting disk.
- NIST SP 800-92 s.2.3.2 (S11): logs may inadvertently capture sensitive information such as passwords, raising security and privacy concerns for reviewers and others who can access logs; also footnote 2 on s.2.1: if logs contain PII, involve the people responsible for privacy in log management planning. s.4.2: policies must say how inadvertent disclosure of sensitive data in logs is handled.
- NIST SP 800-122 (S13) s.3.3.2 example: an intranet audit log is analysed as PII-bearing (identifiability, quantity, context, access); safeguards scale with the PII confidentiality impact level. s.4.2.1 minimum necessary principle.
- CWE-532 (S6) mitigation "Protect log files against unauthorized read/write" (Operation phase) and "remove debug logging before production".
- Practical corollary **[INFERENCE]**: Grafana/Loki read access (Explore, dashboards, API tokens) is "read access to log files" for PCI 10.3.1 and PDPA s.9 purposes; scope data sources and tenants by team and keep an access review.

---

## 5. Malaysia PDPA specifics for application logs

All section numbers below are from the Commissioner of Law Revision reprint of Act 709 as at 15 September 2026 (S14), which incorporates Act A1727 (S15). Commencement per the reprint's "List of sections amended": A1727 general amendment, s.4, s.5, s.9 from 1 April 2025; Division 1a (s.12A DPO) and s.12B (breach notification) from 1 June 2025; s.67 and s.136 from 1 January 2025.

| Topic | Provision | Relevance to logging |
|---|---|---|
| Scope | s.2(1): applies to any person who processes, or has control over or authorises the processing of, personal data in respect of commercial transactions | Application logs with customer identifiers about payments, bills or reloads are in scope. |
| Personal data, sensitive personal data | s.2(1) definitions (see Q3). Sensitive: health, political or religious beliefs, alleged offences, biometric data, or data the Minister orders | Biometric data and health-like free text in logs are sensitive; MyKad and bank accounts are not in the statutory sensitive list, but are high-risk under the DBN guideline. |
| "Processing" | s.2(1): includes collecting, recording, holding, storing, retrieval, use, disclosure, destruction | Writing a log line is processing; shipping to Loki and querying are processing. |
| Security Principle | s.9(1): controller and processor must "take practical steps to protect the personal data from any loss, misuse, modification, unauthorized or accidental access or disclosure, alteration or destruction", having regard to nature of data and harm, storage location, security measures on equipment, reliability and competence of personnel with access, and secure transfer | Maps to log redaction, access control on Loki, TLS in transit, and who can query. s.9(1)(d) personnel access is the direct hook for Loki RBAC. |
| Processor obligations (2024 amendment) | s.5(1A): a data processor must comply with the Security Principle in s.9; s.5(2): contravention by controller of s.5(1) or by processor of s.5(1A) is an offence, fine up to RM1,000,000 or imprisonment up to 3 years or both. s.9(2): processor must give sufficient guarantees on technical and organisational measures and take reasonable steps to ensure compliance. Definition: processor processes solely on behalf of the controller and for no purposes of its own. | A SaaS log vendor (hosted Grafana Cloud or similar) that receives logs would be a processor; self-hosted Loki is the company itself. Contract and guarantees are needed either way. |
| Retention Principle | s.10(1) and (2) | Log retention must be justified by purpose, with destruction of data no longer required (see Q4). |
| Data protection officer | s.12A (in force 1 June 2025): controller and processor must appoint DPOs; controller notifies the Commissioner | Route "inadvertent PII in logs" incidents to the DPO. |
| Breach notification | s.12B(1): where a controller has reason to believe a personal data breach has occurred, notify the Commissioner as soon as practicable. s.12B(2): where likely to cause significant harm to the data subject, notify the data subject without unnecessary delay. s.12B(3): failing to notify the Commissioner is an offence, fine up to RM250,000 or imprisonment up to 2 years or both | PII or credentials exposed to unauthorised viewers via logs (for example, a log search accessible beyond need-to-know, or logs shipped to an unapproved vendor) can be a breach: "personal data breach" (s.2(1)) means any breach, loss, misuse or unauthorised access of personal data. |
| Breach guideline detail (JPDP DBN Guideline, issued 25 Feb 2025, S16) | Para 6.1: notify the Commissioner as soon as practicable and no later than 72 hours from the occurrence of the breach (6.2 and the worked examples describe when the clock starts after detection). Para 5.1-5.3: notifiable only if significant harm; criteria include financial loss, misuse, sensitive personal data, combination enabling identity fraud, or more than 1,000 data subjects. Para 9.1: notify affected data subjects without unnecessary delay and not later than 7 days after the notification to the Commissioner. Para 12.1-12.2: s.12B does not apply directly to a processor; the controller must contractually require the processor to notify promptly and assist | A leaky log index containing more than 1,000 customers' identifiers or any financial data is notifiable. Contractually bind log vendors to prompt notification. |
| Cross-border | s.129 was amended by A1727 (in force 1 April 2025) per the reprint's amendment list; JPDP also publishes a Cross-Border Transfer guideline. Not analysed here. | Relevant only if logs are shipped to a non-Malaysian region or vendor. See gaps. |

Other Malaysian regulatory context, relevant but outside PDPA: BNM RMiT (S18) for logging minimums and 3-year retention if the entity is covered (see Q4).

JPDP Personal Data Protection Standard 2015 (security, retention, data integrity standards): summaries found only on the JPDP web page (security standard requires practical measures covering electronic and non-electronic data; retention standard requires reasonable effort to remove or dispose of data permanently once processing ends) and law-firm commentary. The full standard text was not retrieved, so any control-level requirement (for example user IDs and access control) is **[NON-PRIMARY]** and unverified. See gaps.

---

## 6. Denylist of field-name patterns for JSON logs (payments platform)

Match on key name, case-insensitive, after normalising `_`, `-` and camelCase to a token list, at any nesting depth (including `req.body`, `req.headers`, `res.body`, `err.config`, `err.response`, axios/HTTP-client error objects). Replace the value with `[REDACTED]` (do not delete the key, so absence of data is distinguishable from redaction). Classes and justification:

| Class | Key patterns (regex fragments) | Action | Basis |
|---|---|---|---|
| Card SAD | `cvv`, `cvc`, `cvv2`, `cid`, `securityCode`, `cardVerification`, `pin`, `pinBlock`, `track1`, `track2`, `trackData`, `magstripe`, `emv.*(cryptogram|tags)`, `kcv` | Drop always | PCI 3.3.1.1-3.3.1.3 (S8) |
| Card PAN and card details | `pan`, `cardNumber`, `card_no`, `cardNo`, `ccNumber`, `accountNumber` (when payment), `fullCard`, `cardholder(Name)?`, `expiry`, `expDate`, `expMonth`, `expYear`, `cardData` | Drop; if a diagnostic need exists emit a separate `cardLast4` (or first6/last4 per S9 formats) from a whitelist helper, never a hash alongside | PCI 3.4.1, 3.5.1, 3.5.1.1, FAQ 1091 (S8, S9) |
| Credentials | `password`, `passwd`, `pwd`, `passphrase`, `secret`, `credential(s)?`, `otp`, `otac`, `tac`, `oneTime(Code|Pass)`, `verificationCode`, `securityAnswer`, `mfa(Code|Token)`, `challenge` | Drop | S1, S3 16.2.5, S4 7.1.1, PCI 8.3.2 |
| Tokens and sessions | `token`, `accessToken`, `refreshToken`, `idToken`, `bearer`, `jwt`, `sessionId`, `sid`, `cookie`, `set-cookie`, `authorization`, `proxy-authorization`, `x-api-key`, `apiKey`, `api_key`, `xsrf`, `csrf` | Drop; if correlation needed, HMAC with a non-log secret | S1, S3 16.2.5, S4 7.1.1 |
| Keys, signatures, secrets | `privateKey`, `private_key`, `secretKey`, `clientSecret`, `client_secret`, `signingKey`, `encryptionKey`, `masterKey`, `kek`, `dek`, `hmac`, `signature`, `sign`, `sig`, `x-signature`, `checksum` (when keyed), `connectionString`, `mongoUri`, `dsn`, `redisUrl`, `webhookSecret` | Drop | S1 "primary secrets", S6 CWE-532, PCI 3.6.1; signatures **[INFERENCE]** |
| Government and financial identifiers | `nric`, `myKad`, `mykad`, `icNo`, `ic_number`, `nationalId`, `passport`, `taxId`, `tin`, `ssn`, `bankAccount`, `accountNo`, `iban`, `swift` (account-bound), `routingNumber`, `fpxBuyerAccount` | Drop, or last 4 only via helper | S1 "government identifiers"; PDPA s.9; DBN guideline 5.2 (S1, S14, S16) |
| Contact and identity PII | `email`, `phone`, `msisdn`, `mobile`, `contactNumber`, `fullName`, `firstName`, `lastName`, `name` (person), `dob`, `birthDate`, `gender`, `address`, `street`, `postcode`, `city` (when in a person address), `selfie`, `biometric`, `faceId`, `fingerprint`, `photo` | Drop or mask; log userId instead | S1, S3 V16 objective, PDPA s.2(1) definitions, biometric is statutory sensitive data |
| Opaque payloads | `body`, `payload`, `rawResponse`, `rawRequest`, `headers`, `query` (when it can carry PII), `formData`, `customField\d*` | Do not log whole; allowlist specific fields | S1 "data above classification level"; the sale-inquiry flow in this repo carries account details in `CustomField1` (see `docs/adr/0002` in this repo, cross-reference only) |
| Platform artefacts | `stack` of errors that embed query or config, `err.config.headers`, `err.config.data`, `err.request`, `connection`, `sql`, `query` (DB) | Log `message`, `code`, `status`; redact config/request sub-objects | S6 CWE-532 examples 2 and 3; S3 16.5.1 |

Companion rules, not field names:

1. **Value-pattern scan as second line of defence** **[INFERENCE]**: redact values that look like a PAN (13 to 19 digits passing Luhn, with optional spaces or dashes), a JWT (`eyJ...` three dot-separated base64url parts), a `Bearer` or `Basic` credential, a private key block (`-----BEGIN`), or a Malaysian 12-digit national ID shape (format knowledge is **[NON-PRIMARY]**, not verified from a primary source here).
2. **Allowlist over denylist at boundaries**: log request and response bodies only through explicit per-endpoint allowlists. A denylist cannot catch a new field called `cardHolderName2`. Denylist is the safety net, allowlist is the policy. **[INFERENCE]**
3. **Never emit both a truncated and a hashed form of the same PAN** (PCI 3.5.1, S8).
4. **Keyed hashes only** for any identifier hash: HMAC with a secret kept outside the log pipeline (S17 para 89-90; S8 3.5.1.1 for PAN).
5. **Redact before serialisation and before any transport**, so that a failed or stalled shipper cannot leave raw data in a local buffer or stdout capture. Pino redaction and Loki-side filtering are tooling choices covered by the separate tooling report; from the standards' viewpoint the control is "do not write it" (S6 mitigation), not "scrub later".
6. **Test it**: a unit test that logs a fixture with every denylist class and asserts no raw value appears in the serialised output; ASVS v5 16.1.1 inventory should list these fields (S3).

---

## Sources

| ID | Title | Publisher | URL | Used for |
|---|---|---|---|---|
| S1 | Logging Cheat Sheet | OWASP | https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html | Events to log, event attributes, data to exclude, log injection, protection, retention/disposal |
| S2 | Logging Vocabulary Cheat Sheet | OWASP | https://cheatsheetseries.owasp.org/cheatsheets/Logging_Vocabulary_Cheat_Sheet.html | Event name scheme, standard fields, IP privacy caution |
| S3 | ASVS v5.0.0, V16 Security Logging and Error Handling | OWASP | https://raw.githubusercontent.com/OWASP/ASVS/v5.0.0/5.0/en/0x25-V16-Security-Logging-and-Error-Handling.md | 16.1.1, 16.2.1-16.2.5, 16.3.x, 16.4.x, 16.5.x |
| S4 | ASVS v4.0.3, V7 Error Handling and Logging | OWASP | https://raw.githubusercontent.com/OWASP/ASVS/v4.0.3/4.0/en/0x15-V7-Error-Logging.md | 7.1.1, 7.1.2, 7.3.1, retention objective |
| S5 | A09:2021 Security Logging and Monitoring Failures | OWASP Top 10 | https://top10.owasp.org/2021/A09_2021-Security_Logging_and_Monitoring_Failures | Log encoding prevention, CWE mapping (117, 223, 532, 778) |
| S6 | CWE-532 Insertion of Sensitive Information into Log File | MITRE CWE | https://cwe.mitre.org/data/definitions/532.html | Definition, mitigations, examples |
| S7 | CWE-117 Improper Output Neutralization for Logs | MITRE CWE | https://cwe.mitre.org/data/definitions/117.html | Definition, encoding and sanitisation mitigations |
| S8 | PCI DSS v4.0 SAQ D for Service Providers (full Requirements 3 and 10 text), April 2022 | PCI SSC | https://listings.pcisecuritystandards.org/documents/PCI-DSS-v4-0-SAQ-D-Service-Provider.pdf | Req 3.2.1, 3.3.1-3.3.3, 3.4.1, 3.5.1, 3.5.1.1, 3.6.1, 8.3.2, 10.2.x, 10.3.x, 10.5.1 text. This is the v4.0 edition; the v4.0.1 main standard PDF returned HTTP 403, see gaps |
| S9 | FAQ 1091, What are acceptable formats for truncation of primary account numbers? | PCI SSC | https://www.pcisecuritystandards.org/faq/articles/Frequently_Asked_Question/What-are-acceptable-formats-for-truncation-of-primary-account-numbers/ | First 6 / last 4 baseline, 8-digit BIN format |
| S10 | FAQ 1492, PAN masking and truncation with 8-digit BINs | PCI SSC | https://www.pcisecuritystandards.org/faqs/1492/ | 3.4.1 vs 3.5.1, keyed hashes after 31 March 2025 |
| S11 | SP 800-92 Guide to Computer Security Log Management (2006) | NIST | https://nvlpubs.nist.gov/nistpubs/Legacy/SP/nistspecialpublication800-92.pdf | s.2.3.2 log protection, s.4.2 policies, s.5.4 long-term storage and disposal |
| S12 | SP 800-92 Rev. 1 (Initial Public Draft), Cybersecurity Log Management Planning Guide, Oct 2023 | NIST | https://csrc.nist.gov/pubs/sp/800/92/r1/ipd (PDF https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-92r1.ipd.pdf) | Target-state tasks TS-2.4, TS-4.3 on sensitive data in logs. Draft status, no final found |
| S13 | SP 800-122 Guide to Protecting the Confidentiality of PII (2010) | NIST | https://nvlpubs.nist.gov/nistpubs/legacy/sp/nistspecialpublication800-122.pdf | PII definition (s.2.1), minimisation (s.4.2.1), de-identification (s.4.2.3), anonymisation (s.4.2.4), audit-log example (s.3.3.2) |
| S14 | Personal Data Protection Act 2010 [Act 709], Reprint as at 15 September 2026 | Commissioner of Law Revision, Malaysia (AGC) | https://lom.agc.gov.my/ilims/upload/portal/akta/outputaktap/3301061_BI/Act%20709%20(Reprint%202026).pdf | s.2(1) definitions, s.5, s.9, s.10, s.12A, s.12B, commencement table |
| S15 | Personal Data Protection (Amendment) Act 2024 [Act A1727] | JPDP / Percetakan Nasional | https://www.pdp.gov.my/ppdpv1/wp-content/uploads/2024/11/Act-A1727.pdf | Amendment text, cross-check of S14 |
| S16 | Personal Data Protection Guideline on Data Breach Notification, issued 25 Feb 2025 | JPDP (PDP Commissioner) | https://www.pdp.gov.my/wp-content/uploads/2025/08/GP_DBN_ENG.pdf | 72-hour and 7-day timelines, significant harm criteria, processor handling |
| S17 | Guidelines 01/2025 on Pseudonymisation (adopted 16 Jan 2025, version for public consultation) | EDPB | https://www.edpb.europa.eu/system/files/2025-01/edpb_guidelines_202501_pseudonymisation_en.pdf | Art. 4(5) text, pseudonymised data remains personal, keyed MACs, unkeyed hash attack. Used only for definitions, GDPR is not binding in Malaysia |
| S18 | Risk Management in Technology (RMiT), issued 25 September 2026, BNM/RH/PD 028-98 | Bank Negara Malaysia | https://www.bnm.gov.my/documents/20124/938039/pd-rmit-sep26.pdf | Para 10.42, 10.57, Appendix 3 para 1(f): three-year log retention; applicability list includes approved issuers of e-money |

Non-authoritative sources used: none for any conclusion. Law-firm commentary surfaced in search results about the JPDP 2015 Standards and commencement dates was not relied on except where flagged **[NON-PRIMARY]** in Q5.

---

## Confidence and gaps

High confidence (verified in primary text retrieved and read):
- PCI 3.3.1.x, 3.4.1, 3.5.1, 3.5.1.1, 10.2.x, 10.3.x, 10.5.1 wording (from the v4.0 SAQ D text); FAQ 1091 and 1492 truncation and masking statements.
- OWASP S1, S2, ASVS v5 V16 and v4 V7 content; CWE-532 and CWE-117 mitigations.
- PDPA s.2(1), s.5(1A), s.5(2), s.9, s.10, s.12A, s.12B wording and commencement dates (reprint as at 15 Sep 2026). DBN Guideline timelines (72 hours, 7 days) and processor handling.
- RMiT three-year log retention paragraphs.

Medium confidence:
- PCI DSS v4.0.1 wording. The v4.0.1 main standard (docs-prv.pcisecuritystandards.org) and the v4.0.1 SAQ PDFs returned HTTP 403 to automated fetch. I used v4.0 SAQ D text. A search tool summary of the v4.0.1 SAQ stated 3.3.1 reads "stored" instead of "retained" and that 3.4.1 and the other future-dated requirements became mandatory after 31 March 2025; this was not read from the v4.0.1 PDF by me. Requirement numbers and substance are the same. Re-verify exact 4.0.1 phrasing before quoting verbatim in the skill.
- EDPB Guidelines 01/2025 are the consultation version (adopted 16 Jan 2025); a final version may exist and was not checked.
- NIST SP 800-92 Rev.1 is still an Initial Public Draft per the CSRC page; the 2006 original remains the only final text.

Not verified from a primary source, or not available:
- **No standard gives a mask format for phone, email, name, address, MyKad or bank account numbers.** The recommendations in Q1.4 are engineering judgement. I did not find JPDP, BNM or OWASP guidance that prescribes them.
- **OTP/OTAC, request signatures and HMAC values** are not named in any reviewed standard; never-log is inferred from "credentials" and "primary secrets".
- **Whether an internal userId is personal data under PDPA** has no direct JPDP guidance found; conclusion rests on the s.2(1) definition (identifiable "from that and other information in the possession of a data controller") plus analogies.
- **JPDP Personal Data Protection Standard 2015** full text not retrieved (the pdp.gov.my page carries only a summary and no PDF link). Whether it contains specific log or access-control controls is unknown. Secondary commentary that it requires user IDs, passwords and access control is **[NON-PRIMARY]**.
- **JPDP Cross-Border Transfer guideline** and the **Data Protection by Design guideline** (consultation paper 2/2025 suggests controllers decide retention for backups and logs) not analysed. Relevant if logs leave Malaysia or if a vendor hosts Loki.
- **PDPA applicability caveat:** s.2(1) limits the Act to personal data in respect of commercial transactions; edge cases such as purely technical telemetry without any customer link are not discussed in the sources.
- **Whether the company is covered by BNM RMiT** (as e-money issuer, acquirer or vendor to one) and by PCI DSS (merchant vs service provider, SAQ level) is a fact about the company, not established here. The 3-year and 12-month retention numbers apply only if those regimes cover the relevant systems.
- **Grafana Loki specifics** (labels, structured metadata, tenancy, retention configuration) belong to the tooling report; no official Loki doc was reviewed for this brief.
- The CWE pages fetched report "CWE version 5.0 (released 2026-10-28)" as extracted by the fetch tool; I did not independently check the release date.
