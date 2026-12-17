# SSL Pinning — Design Discussion

**Status:** Design agreed in outline (see §9 Decisions). No code yet. Not in 0.2.0; planned for a later release.

Legend: **[Fact]** verified or well-documented behaviour, **[Verify]** believed true but must be confirmed in a spike, **[Opinion]** my recommendation.

---

## 1. What we are protecting against (and what we are not)

| Threat | Pinning helps? |
|---|---|
| MITM via a rogue/compromised public CA, corporate TLS proxy, captive portal | Yes, this is the main value |
| User or attacker installs their own CA on the device to read/modify traffic | Yes |
| Attacker on their **own** rooted/jailbroken device with Frida/reFlutter patching BoringSSL in `libflutter.so` | **No.** Pinning is bypassable on a device the attacker controls. Hook detection (0.2.0) is the complement, not pinning. |
| Traffic from WebViews, Firebase, other native SDKs | No, unless native config also pins (see §3) |

**[Opinion]** We should say this plainly in the docs. Pinning raises the cost of passive interception; it is not anti-tampering.

## 2. The core technical problem

Flutter apps have (at least) two separate TLS stacks:

1. **Dart's `dart:io` `HttpClient`** (used by `package:http`'s `IOClient` and `dio`'s default adapter). TLS is BoringSSL inside the Flutter engine. It does **not** go through Android's `NetworkSecurityConfig` or iOS ATS. **[Fact]**
2. **Native stacks** (`OkHttp`/`HttpURLConnection`, `URLSession`, WebViews, `cronet_http`, `cupertino_http`, Firebase etc.). These honour platform pinning config. **[Fact]**

Constraints in Dart:
- `badCertificateCallback` only fires when normal chain validation **fails**. A valid MITM cert from a trusted CA never reaches it, so it can't be used for pinning. **[Fact]**
- `X509Certificate` exposes `.der`, `.pem`, `.sha1`, subject/issuer, but **no public key** (dart-lang/sdk#35981). SPKI pinning needs us to parse the DER ourselves. **[Fact]**
- Dart exposes only the **leaf** certificate (`SecureSocket.peerCertificate`), not the chain. So SPKI pinning in Dart = leaf-key pinning, unless we use the trust-anchor approach (Option B). **[Fact]**

## 3. Options

### Option A — Leaf SPKI pin check in a custom `HttpClient.connectionFactory` (Dart)
- Plugin returns an `HttpClient` whose `connectionFactory` opens `SecureSocket.connect(...)` with normal validation, then hashes the leaf's SubjectPublicKeyInfo (SHA-256 over the DER-extracted SPKI) and compares against the pin set **before returning the socket**, so no HTTP bytes (headers, tokens) are sent to an unpinned peer. **[Verify]** `connectionFactory` behaviour incl. proxies and connection reuse.
- Needs a small, self-contained DER/ASN.1 reader (~100–150 lines) to walk `Certificate → TBSCertificate → subjectPublicKeyInfo`. Bounded, testable with fixture certs.
- Pros: precise pin (survives cert renewal **if the server key is reused**), standard `sha256/…` pin format (same as OkHttp / Android NSC / TrustKit), works with dio and `http`.
- Cons: leaf-only; custom DER parsing is security-critical code; proxy (`CONNECT`) handling needs care.

### Option B — Trust-anchor pinning via `SecurityContext(withTrustedRoots: false)`
- Only the pinned CA/intermediate certs are trusted; BoringSSL does chain validation for us.
- Pros: no custom parsing, robust, survives leaf rotation.
- Cons: pins the **certificate**, not the key; ties the app to a CA. Using an intermediate as trust anchor may need partial-chain support. **[Verify]**. Weaker than A against a compromised pinned CA.

### Option C — Native pinning config only (Android `network_security_config` `<pin-set>`, iOS `NSPinnedDomains`)
- Covers native stacks only, **not Dart's `HttpClient`**. Also: NSC needs API 24+ (our min is 21); both are app-level files a plugin can't safely own (manifest-merge conflicts).
- **[Opinion]** Not a solution on its own. Ship docs/a generator snippet so apps can pin native traffic with the same pins.

### Option D — Native HTTP via platform channel
- Route requests through OkHttp `CertificatePinner` / `URLSession` delegate.
- Cons: we'd be writing and maintaining an HTTP client, streaming, cancellation, multipart… Large scope, and it conflicts with how apps already use dio/http. **[Opinion]** Reject.

## 4. Recommendation **[Opinion]**

**A + B as two pin types in one API, plus C as documentation.** Simplest thing that covers Dart traffic properly:

```
PinningConfig(
  domains: {
    'api.example.com': PinSet(
      spki: ['sha256/AAAA…', 'sha256/BBBB…'],   // Option A; ≥2 required
      // or caCertificates: [derBytes]          // Option B
      includeSubdomains: false,
    ),
  },
  expiresAt: DateTime(2027, 6, 1),   // after this, pins are not enforced
  mode: PinningMode.enforce,          // or .reportOnly
  onPinFailure: (PinFailure f) { … }, // host app decides what to do/report
)
final client = DeviceShield.pinnedHttpClient(config);  // plug into IOClient / dio
```

(API sketch only, to anchor discussion; not final.)

Rules baked in:
1. **At least two pins per domain**, and at least one must not match the currently served key (a backup). Enforced at config time, like TrustKit. Prevents the single-pin lockout.
2. **Expiry date** (same idea as Android NSC `expiration`). Old app versions that nobody updates stop enforcing instead of bricking forever.
3. **Report-only mode** for rollout: compute and report mismatches without blocking.
4. **Unlisted hosts are not pinned** (passthrough with normal validation), so third-party calls through the same client don't break.
5. Fail **closed** in enforce mode; the error type is distinct (`PinningException`) so apps can show a specific message.
6. Normal chain validation always runs first. Pinning only adds a check, never replaces it.

### Network rule
Pinning itself needs **no network access by the SDK**: it only checks connections the app already makes. The no-network rule only matters if we add (a) failure reporting to a backend or (b) remote pin updates. **[Opinion]** For v1, expose `onPinFailure` and let the app report through its own pipeline. No SDK network calls, nothing to secure about our own endpoint. Revisit if you want a managed reporting service.

### Remote pin updates **[Opinion: not in v1]**
Fetching new pins needs a signed pin list (signing key in the app, verification, anti-rollback) and a fetch channel that itself can't be MITM'd. It's the most error-prone part and the main way pinning SDKs lock users out. Backup pins + expiry + app update cover rotation for most teams.

## 5. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Wrong/missing pin, key rotated without backup | **All users locked out** until app update | ≥2 pins enforced, expiry date, report-only rollout, pre-release check tool (§6) |
| Certificate lifetimes are shrinking (200 days since Mar 2026, 100 in 2027, 47 by 2029) | Leaf rotation becomes frequent; leaf-key pins break if the server generates new keys on renewal | Pin SPKI and require key reuse on the server, **or** use Option B (CA pin). This is an ops decision for each app, needs to be in docs |
| Bug in DER parser | False pass (security hole) or false fail (lockout) | Small strict parser, reject on any parse error, fuzz + fixtures (RSA, EC P-256/P-384, Ed25519) |
| Apps also use native HTTP / WebViews | Unpinned traffic, false sense of security | Clearly documented coverage matrix, native config snippets |
| Proxy / `CONNECT` handling in `connectionFactory` | Breaks for users behind proxies | Spike first; decide supported behaviour explicitly |
| CDN / multi-host APIs (Cloudflare, CloudFront) change keys/CAs without notice | Lockout | Docs: pin your own origin's key, or CA; don't pin CDN-managed leaves without a contract |
| Bypass on rooted devices | Expected | State in docs; pair with hook detection |

## 6. Testing

- **Unit (Dart):** DER parser with real cert fixtures across key types; malformed/truncated input; pin matching; config validation (single pin rejected, expiry logic, subdomain matching).
- **Integration (local, CI):** `dart:io` test HTTPS server with self-generated CA and leaf certs:
  - correct pin → success; wrong pin → `PinningException` and **no request bytes received by the server**;
  - backup pin only → success; expired config → passthrough; report-only → success + callback;
  - unlisted host → passthrough.
- **Device (manual, MANUAL_TEST_PLAN.md):** Android + iOS, real backend, with mitmproxy/Charles and a user-installed CA → blocked; key rotation drill using the backup pin.
- **Pre-release CLI** (`dart run device_shield:pins https://api.example.com`): prints the live SPKI hashes and warns if the config has no backup. Cheap and prevents most lockouts. **[Opinion]** worth it.

## 7. Open questions for Vikas

1. **Pin type:** SPKI (A), CA cert (B), or both? Recommendation: both, documented trade-off.
2. **Native traffic:** is docs + snippets for NSC/`NSPinnedDomains` enough, or must the plugin actively pin native stacks too?
3. **Failure reporting:** callback only (no SDK network), or do you want the SDK to POST failures to an app-provided URL? The second is what actually needs the no-network rule lifted.
4. **Remote pin updates:** agree to leave out of v1?
5. **Default when expired:** stop enforcing (my rec) or keep enforcing?
6. **Clients:** which must work in v1: `package:http`, `dio`, both? Any `cronet_http`/`cupertino_http` users?
7. **Proxies:** must pinned clients work behind HTTP proxies?
8. **Min platform:** Android NSC pin-sets need API 24; fine to document native pinning as 24+ only?

## 8. What other implementations do (for reference)

- **OkHttp `CertificatePinner`**, **Android NSC `<pin-set>`**, **iOS TrustKit / `NSPinnedDomains`:** all pin `sha256` of SPKI, all recommend a backup pin; NSC and TrustKit support an expiration date; TrustKit enforces ≥2 pins and has report-only + report URI.
- Android docs and OWASP MASTG both warn pinning carries lockout risk and recommend backup keys and expiry. The design above follows the same pattern rather than inventing a new one.

## 9. Decisions (2026-12-10, Vikas)

| # | Question | Decision |
|---|---|---|
| 1 | Pin type | Both SPKI and CA-certificate pins |
| 2 | Native traffic | Docs + snippets for `network_security_config` / `NSPinnedDomains`; the plugin does not pin native stacks. The `pins` CLI can print those snippets from the same pins. |
| 3 | Failure reporting | `onPinFailure` callback only; the SDK makes no network calls |
| 4 | Remote pin updates | Not in v1 |
| 5 | After expiry | Stop enforcing |
| 6 | Clients | `package:http` and `dio` |
| 7 | Proxies | Must work behind HTTP proxies (`CONNECT` tunnels). TLS-intercepting proxies are blocked by design. |
| 8 | Native pin-sets | Documented as Android API 24+ only |
| — | Key rotation | Owned by the app developer. The SDK still requires ≥2 pins and an expiry date, because a rotation without a pre-shipped backup pin locks out every installed version. |
| — | WebViews / other SDKs | Not covered; the docs must say so |

### What SPKI is

A certificate holds: the domain names, validity dates, the issuer's signature, and the server's **public key**. The public key plus its algorithm identifier is the *SubjectPublicKeyInfo* (SPKI) block. An SPKI pin is `sha256/` + base64(SHA-256 of that block).

When a certificate is renewed, the dates and signature always change, so a hash of the whole certificate changes. The SPKI stays the same **only if the server keeps the same private key**. Certbot, for example, makes a new key on each renewal unless it is told to reuse the key. Managed services (cloud load balancers, CDNs) usually control the key, and the app team can't guarantee it stays the same. For those, use a CA pin instead.

## 10. Troubleshooting entries for the docs site (draft)

These go on the website's troubleshooting page when pinning ships.

| If you… | What happens | Fix |
|---|---|---|
| Ship only one pin | Config is rejected at startup | Add a backup pin for a key you hold but don't serve yet |
| Change the server key without having shipped its pin | Every installed version fails all pinned requests until users update or the pins expire | Ship the new key's pin as a backup one release ahead; keep a force-update path |
| Pin the SPKI of a server that makes a new key on renewal (Certbot default, cloud load balancers, CDNs) | Requests fail after the next certificate renewal | Reuse the key on renewal, or use a CA pin |
| Pin a CDN-managed certificate | Breaks when the CDN changes its key or CA | Pin your own origin, or use a CA pin with the CDN's documented CA |
| Use `HttpClient()` / default `dio` instead of the pinned client | Requests are not pinned | Pass `DeviceShield.pinnedHttpClient(...)` to `IOClient` / dio's adapter |
| Load pages in a WebView, or use Firebase/native SDKs | That traffic is not pinned | Use native config (`network_security_config`, `NSPinnedDomains`); WebViews are the app's responsibility |
| Test with Charles/mitmproxy or behind a TLS-inspecting corporate proxy | Pinned requests fail (expected) | Use report-only mode or a debug-only config in development |
| Let the pin expiry date pass | Pinning silently stops being enforced | Move the expiry date forward in each release |
| Set native pin-sets on Android below API 24 | Ignored on those devices | Documented limitation |
