# macOS Sunshine Live Acceptance Matrix

## 2026-12-15 Sustained decode and local stop

Runtime task 5.8 passed on `fbc90ada7d3c33509f7c586e19c4c6def04b5db5`
using `tanmy-white` Desktop, HEVC, macOS 27.0 arm64 on Mac Studio, Xcode
27.2 and the Debug file identity. The strictly verified XCTest executable
SHA-256 was `01a1bcc4c01fbdd0a68d707326d9ae6e9ffad492e736ed7ebdf84f5985ce7169`.
The one opted-in run passed in 15.129 s. The ordinary focused suite passed
166 tests with the live test skipped before this separate run.

| Check | Observed result |
|---|---|
| Ten consecutive one-second samples | 651 more frames published, at least 64 per sample, audio runtime running |
| Two seconds after simulated visibility loss | 924 packets drained, zero new submissions or publications, latest frame cleared, session and audio still running |
| Restored visibility and focus | 33 new frames by the check, same session and media generation, one pause and one resume, three IDR requests total with zero send failures |
| Production coverage over the whole test | 734 assembled units, 733 submitted and decoded, 732 published, zero frame loss events or counted decoder failures |
| Local cleanup | One resume, zero launches, zero host cancels, local stop succeeded, repeated stop idempotent, session and presentation ownership cleared |

The isolated `/private/tmp/LuneX-live-fbc90ad.profdata` profile recorded
four tracked task cancellations, four task removals with outcomes, five
resource shutdowns, one final pipeline stop, and a completed teardown report.
The pre-stop receipt is sampled earlier than whole-test coverage. Its shadow
assembler continues during the intentional decoder pause. Local state file
modes, sizes and modification times were unchanged, and no client or test
process remained. The same contactsd XPC warning appeared during XCTest.

This closes the sustained decode and clean local stop check only. The
visibility change came from the test harness. Real AppKit transitions,
display timing, physical audio synchronization, visible input feedback and
the PC-20260610OBZH black screen remain separate checks.

## 2026-12-15 Desktop recovery check

On `20a2eed7f58861d736ed167e3b9f496012b7a7d9`, the macOS 27.0 arm64
Debug XCTest on Mac Studio with Xcode 27.2 passed the single `tanmy-white`
Desktop gate in 3.420 s. Executable SHA-256
`2f00e63cb69a5139b3a6b06f81f81a345832c2373093a455b6a7ac47dfc5ebf7`
passed strict code signature verification. The isolated coverage profile
`/private/tmp/LuneX-live-20a2eed.profdata` recorded one resume, zero launches
or remote cancels, 483 packets entering assembly, 47 complete access units,
47 submissions, 47 decode callbacks counted, 46 frames published, one IDR
request, no frame loss events and no counted decoder failures. The audio
runtime reached running. Relative +1/-1, input release, local stop, repeated
stop and observable teardown assertions passed. Local state file sizes,
modes and modification times were unchanged. The test emitted a contactsd
XPC warning and completed without an XCTest failure.

This run used the test-owned active lifecycle. There was no loss to exercise
the retry interval. It does not establish physical presentation, audio sync,
the October PC-20260610OBZH failure cause, or real window behavior.

## Evidence Boundary

This document is the execution and evidence authority for M1 Tasks 2.2 and
2.3. Host and application names are retained because they identify the actual
test target and are not secrets in this environment. Repository evidence must
still exclude private keys, certificate bytes, credentials, tokens, pairing
material, and unreviewed raw payloads or logs.

Inventory timestamp: `2026-08-26 04:48 CST`

Repository candidate at inventory time:

- Git SHA: `11a9b8502d52f5d9a6c2cee86b32c238e6380621`
- Branch/remote: `main`, `git@github.com:ruabbit/LuneX.git`
- Build tier: unsigned deterministic/generic-build evidence only
- Client hardware: Mac Studio (`Mac13,2`), Apple M1 Ultra, 20 cores, 128 GB
- Client software: macOS `27.0 (26A5416b)`, Xcode `26.4 (17E192)`, Swift `6.3`

The inventory used existing imported LuneX/Moonlight host and catalog records
plus bounded reads of configured endpoints. It did not perform discovery,
pairing, unpairing, catalog refresh, launch, resume, cancel, input delivery,
configuration changes, Simulator operations, Keychain access, signing, or
physical acceptance.

## Compatibility Policy

LuneX does not use a Sunshine package-version allowlist. Compatibility is
determined from server-advertised Moonlight/GameStream protocol and codec
capabilities, the requirements selected during negotiation, and observed live
behavior. A Sunshine package version may be attached to a defect or acceptance
receipt when readily available, but an unknown or previously unseen package
version is not a reason to reject a host or block Task 2.3.

## Host And Catalog Inventory

| Host | Read-only status | Cached applications | Interpretation |
|---|---|---|---|
| `PC-20260610OBZH` | Configured endpoint timed out | `Desktop`, `Steam Big Picture` | Expected offline result; only one of the three imported hosts was online |
| `tanmy-deck` | Configured endpoint timed out | `Desktop` | Expected offline result; not a failure or Task 2.2 blocker |
| `tanmy-white` | GameStream endpoint accepted TCP and returned HTTP `200` from `GET /serverinfo` | `Desktop`, `Steam Big Picture`, `War Thunder` | Sole online candidate; selected for Task 2.3 |

`Desktop` is the designated non-destructive Task 2.3 application on
`tanmy-white`. Its cached presence was directly verified; it is not an unknown
or arbitrary application requiring a separate approval gate.

## tanmy-white Capability Inventory

| Field | Read-only result | Status |
|---|---|---|
| Imported trust state | Previously imported paired record with a persisted server certificate pin | Existing state reused; not rewritten |
| Certificate continuity | Sunshine Web TLS peer certificate SHA-256 matched the imported pin | Pin match proved |
| GameStream protocol version | Server-advertised `appversion` `7.1.431.-1` | Capability/diagnostic field recorded |
| Compatibility field | Server-advertised `GfeVersion` `3.23.0.74` | Capability/diagnostic field recorded |
| Video codec modes | `0x00070301`: H.264, HEVC Main8/Main10, AV1 Main8/Main10, H.264 High8 4:4:4 | Advertised capability recorded |
| HEVC luma limit | `1869449984` | Advertised capability recorded |
| Sunshine package version | Not exposed by the read-only unauthenticated pinned endpoints | Not required; optional diagnostic metadata only |
| Host state | Server reported busy with `currentgame=881448767`, matching `Desktop` | Selects `/resume` for this request; busy is neither an exclusive client-capacity signal nor a session-admission gate |
| Web configuration API | Pinned TLS succeeded; unauthenticated `GET /` and `GET /api/config` returned `401` | No credentials guessed, requested, or retrieved |

## M1 Live Matrix

| Scenario | Required observation | Current result |
|---|---|---|
| Host inventory | `tanmy-white` advertised protocol/codec modes and current application state | Capabilities recorded; matching busy `Desktop` permits a concurrent `/resume` session |
| Pairing or identity reuse | Existing isolated LuneX identity authenticates, or one bounded pairing operation completes, without changing unrelated clients | Passed at 18:14 CST: the imported Moonlight-qt identity completed live production pinned-mTLS authentication without pairing or local-state mutation |
| Catalog | Live pinned HTTPS catalog succeeds and contains `Desktop` | Passed at 18:14 CST: production `/applist` became current and contained exactly one matching `Desktop` entry with app ID `881448767` |
| Initial session | Exactly one `Desktop` client session starts through production `/launch` or `/resume` routing | Passed again on exact SHA `df76fa5`: matching busy selected `/resume`; automated gate required zero remote `/cancel` |
| RTSP negotiation | Launch URL, DESCRIBE, audio/video/control SETUP, negotiated endpoints, and control readiness succeed | Passed through the production session on exact SHA `df76fa5`; decoded video and running audio subsequently became ready |
| Sustained video | Decoded and presented frames remain continuous for the fixed duration; frame/loss counters are recorded | `fbc90ad` passed ten successive samples of decoded frame publication followed by pause and recovery. Physical display and long-run performance remain pending. |
| Audible synchronized audio | Audio is audible, synchronized, and stops cleanly on the selected route | Runtime stage reached `running` on exact SHA `df76fa5`; physical audibility, synchronization, selected-route observation, and interruption behavior remain pending |
| Remote input and feedback | Harmless keyboard, pointer, scroll, controller, and feedback sequence is observed in `Desktop` | Automated no-button relative pointer `+1/-1` and input release passed on exact SHA `df76fa5`; visible host feedback and the broader keyboard/scroll/controller matrix remain pending |
| Reconnect | One bounded interruption uses fresh authenticated material and resumes without a second launch | Not run |
| Remote termination | Host-side termination is observed without redundant remote cancel | Not run |
| Repeated stop | Local stop is repeated and remains idempotent | Passed in the exact SHA `df76fa5` automated gate: first local stop succeeded, repeated stop returned false, and remote `/cancel` remained zero |
| Clean teardown | Socket/task/decoder/audio/input/resource ownership returns to zero and relaunch remains possible | Model-owned session/audio/video teardown passed on exact SHA `df76fa5`; full process/resource instrumentation and relaunch proof remain pending |

## Task 2.3 Preconditions

The read-only catalog portion may run while the host is busy. A `Desktop`
session may start after all of these are true:

1. `tanmy-white` is reachable. Matching running `Desktop` state selects
   `/resume`; every other, missing, unknown, or inconsistent state attempts
   the user-selected `Desktop` through `/launch`. The authenticated Sunshine
   response, not a client-side free/busy assumption, determines whether the
   request is supported. LuneX never calls `/cancel` to manufacture a free
   state.
2. Reuse the imported Moonlight-qt identity from the Debug file fallback. The
   fallback has passed local Codable, certificate/private-key match, and
   signing verification plus live production pinned-mTLS catalog
   authentication. Do not pair again unless a later authenticated request
   actually rejects this identity. No existing client may be removed or
   disabled.
3. The harmless input sequence, reconnect interruption, remote-termination
   action, sustained-media duration, and abort conditions are fixed before the
   first `Desktop` launch or resume.
4. Normal disconnect, consumer cancellation, replacement, and local failure
   cleanup release only this client's resources. They must issue zero Sunshine
   `/cancel` requests; quitting the shared remote application is a separate,
   explicitly confirmed action and is not part of the automated session stop.

A Sunshine package version is not a precondition. The two expected offline-host
timeouts are not preconditions or failures either.

## Explicit Live Harness

`AppModelWorkflowTests.testLiveTanmyWhiteProductionAcceptanceWhenExplicitlyEnabled`
is the only automated Task 2.3 entry point. It hard-codes the persisted
`tanmy-white` host ID, name, and address plus the exact `Desktop` app ID and
name. With neither opt-in set it skips before loading local state. The normal
suite therefore keeps both live variables unset.

The catalog-only gate performs exactly one HTTP server-info preflight. An
unreachable or malformed response fails. A correctly identified host proceeds
to the production pinned-mTLS catalog client even when busy because `/applist`
is read-only and does not alter the existing session. The catalog snapshot
repository is in memory so the gate does not rewrite hosts, settings, catalog,
or identity files:

```bash
LLVM_PROFILE_FILE=/private/tmp/LuneX-live-catalog-%p.profraw \
LUNEX_RUN_LIVE_HOST_TEST=1 \
xcrun xctest \
  -XCTest AppModelWorkflowTests/testLiveTanmyWhiteProductionAcceptanceWhenExplicitlyEnabled \
  /path/to/DerivedData/Build/Products/Debug/LuneXCoreTests.xctest
```

The `Desktop` session is admitted only when both exact opt-ins equal `1`.
Matching running-application state selects `/resume`; otherwise LuneX attempts
`/launch`. Server state is not used as a global connection-availability or
client-capacity gate:

```bash
LLVM_PROFILE_FILE=/private/tmp/LuneX-live-session-%p.profraw \
LUNEX_RUN_LIVE_HOST_TEST=1 \
LUNEX_RUN_LIVE_DESKTOP_SESSION=1 \
xcrun xctest \
  -XCTest AppModelWorkflowTests/testLiveTanmyWhiteProductionAcceptanceWhenExplicitlyEnabled \
  /path/to/DerivedData/Build/Products/Debug/LuneXCoreTests.xctest
```

That automated session observes production launch-or-resume negotiation,
streaming state,
decoded-frame growth, a running audio runtime, a no-button relative-pointer
`+1/-1` round trip, input release, zero remote cancels, repeated local stop, and
observable model teardown. After the initial 30-frame check, ten successive
one-second samples must each show frame growth with audio running. The test
applies an invisible, unfocused lifecycle, allows three seconds for decoder
pause, and checks for two seconds of continued packet arrival without new
submissions or published frames. On visible focus restoration, at least 30
new frames must publish within ten seconds on the original session and media
generation with a fresh IDR request. The normal local teardown also runs on
failed checks. This simulated lifecycle does not verify AppKit notifications.
It does not prove that audio was physically audible
and synchronized, that the host visibly received the pointer movement, or that
real reconnect and host-side termination worked. Those rows remain manual live
acceptance requirements even if the automated session passes.

The first actual catalog-only run at 17:41 CST on 2026-08-26 inherited the
explicit opt-in and made one request. Its retained NSError shows the generated
URL was `http://10.1.100.69/serverinfo`, without Sunshine's `:47989`, so it
reached TCP 80 and timed out at the five-second boundary. This was an endpoint
construction defect, not evidence that the host was unreachable or that TCC
denied the request. No pinned catalog, launch, resume, cancel, stop, or input
request followed, and the four local data-file hashes and modes were unchanged.

At 17:51 CST, one read-only terminal request to the correct
`http://10.1.100.69:47989/serverinfo` endpoint returned HTTP `200` and reported
`SUNSHINE_SERVER_BUSY` with current game `881448767` (`Desktop`). LuneX did not
send catalog or session operations. The earlier conclusion that LuneX had to
wait for that application to end was invalidated: this matching busy state is a
valid `/resume` target for another client session. The endpoint fix keeps the
UI/persistence form unchanged while
always including the actual port in the network URL. The macOS product also
declares its Local Network purpose and `_nvstream._tcp` Bonjour browse type;
final live evidence must still run under the actual app's stable signed identity
rather than treating a bare ad-hoc XCTest bundle as product TCC acceptance.

After the endpoint and product-privacy fix, the one permitted corrected
catalog-only preflight ran at 18:03 CST from a fresh Debug test product. It
reached the production `serverInfoURL` on `:47989`, received
`SUNSHINE_SERVER_BUSY` with current game `881448767`, and skipped in 0.020
seconds before pinned catalog. The four local state-file hashes and modes were
identical before and after. This proves the corrected URL is reachable in the
direct test context; it does not substitute for stable signed-App TCC or live
catalog/session acceptance.

The 18:12 CST continuation preflight again returned
`SUNSHINE_SERVER_BUSY/currentgame=881448767` and skipped before catalog under
the original conservative gate. That result prompted the narrower admission
rule above. The further assumption that busy must block the session tier was
also invalidated after upstream Qt, iOS, and Sunshine source review: matching
busy selects `/resume`, while normal local stop never selects `/cancel`.

At 18:14 CST, the revised catalog-only gate passed through the production
pinned HTTPS provider in 0.053 seconds. The test requires server-info to
identify `tanmy-white`, requires the production catalog to become current with
no catalog issue, and requires exactly one app matching ID `881448767` and name
`Desktop`; therefore the passing result proves the imported Moonlight-qt
identity was accepted for live mTLS and `/applist` returned that exact entry.
The in-memory catalog repository prevented persistence, and SHA-256 plus mode
receipts for `hosts.json`, `settings.json`, `app_catalog.json`, and
`client_identity.debug.json` were identical before and after. No launch,
resume, input, cancel, or stop path ran. This direct XCTest evidence still does
not prove Local Network TCC acceptance by the actual App under a stable signing
identity.

After the catalog-admission batch was committed and pushed as
`f9cefd74f8584de123541724b952e4b0d4650208`, one bounded read-only preflight
again identified `tanmy-white` as `SUNSHINE_SERVER_BUSY` with current game
`881448767`. The double-opt-in session gate was therefore not run under the
then-current, now-invalidated free-host gate, and no
launch, input, cancel, or stop request was sent. M1 remains at Task 2.3 until
the matching busy `Desktop` session passes the corrected `/resume` live matrix.

The third bounded session attempt was run from exact pushed SHA
`74056ca92d1067742969496ab83517e3c7db6494`. Its production recorder reported
`launch=0`, `resume=1`, `cancel=0`, and session-control stage
`launch_accepted`, followed by `NetworkChannelError.posixFailure(96)` before
`rtspReady`. Darwin errno 96 is `ENODATA`. This is positive live evidence that
Sunshine accepted the additional-client `/resume`; it is not a busy-host or
concurrency rejection. The remaining failure is in the first RTSP transaction:
LuneX reused one TCP channel while Sunshine closes each RTSP response
connection, and its Network.framework adapter could discard response bytes
when terminal error and data arrived together. A further live attempt is held
until the per-transaction connection and terminal-byte behavior pass fresh
deterministic and build gates.

## Debug Identity Reuse

Normal Debug testing uses the file fallback and does not access Keychain. The
existing Moonlight-qt client identity is imported explicitly and without
rewriting current LuneX hosts, settings, or catalog data:

```bash
python3 Tools/import_moonlight_qt_data.py \
  --include-client-identity \
  --identity-only
```

Without `--include-client-identity`, the importer does not copy private-key
material. `--identity-only` is rejected unless the explicit identity flag is
also present. The importer converts the Qt PKCS#8 PEM private key to the DER
format consumed by Security, checks the certificate/private-key public-key
match and expected subject, then atomically writes
`~/Library/Application Support/LuneX/client_identity.debug.json`. The directory
mode is `0700` and the file mode is `0600`.

Local acceptance on 2026-08-26 proved Foundation decoding, Security certificate
and private-key parsing, matching public keys, a fresh signature/verification
round trip, and the expected certificate subject. The production pinned HTTPS
executor now requires this persisted identity, validates it before network
access, preserves the server leaf pin, and answers the client-certificate TLS
challenge for catalog, artwork, launch, resume, and cancel. Deterministic tests
also prove missing or invalid material fails before network access. The 18:14
CST live catalog acceptance proves Sunshine accepted this identity for the
production pinned-mTLS `/applist` request. It does not yet prove authenticated
launch/resume/cancel, a full session, or Local Network TCC acceptance by the
actual App under a stable signing identity.

## Permitted And Prohibited Operations

Permitted for the explicit Task 2.3 gate:

- bounded pinned reads of `tanmy-white` server info and live app catalog;
- at most one identity operation if the imported identity cannot authenticate;
- exactly one initial `/resume` when `Desktop` is already identified as
  running, otherwise one `/launch` attempt whose server response is
  authoritative;
- the predeclared harmless input sequence and one bounded reconnect scenario;
- local stop with zero `/cancel`, one host-side remote termination, repeated
  local stop, and teardown verification.

Prohibited:

- host discovery or scanning outside persisted configured endpoints;
- `unpair-all`, removal, or disablement of unrelated clients;
- Sunshine app/config/password edits, restart, service changes, OS settings,
  display changes, or driver installation;
- launching a non-`Desktop` application during this matrix or interrupting the
  session that was already active during inventory;
- calling `/cancel` as part of disconnect, cancellation, replacement, failure
  cleanup, or automated teardown;
- copying credentials, private keys, certificate bytes, tokens, pairing
  material, or unreviewed raw payloads/logs into the repository.

## Evidence Format

Every result must bind to the exact Git SHA and include start/end time,
environment class, host name, application name, scenario identifier, bounded
counts/durations, typed result, and cleanup outcome. Evidence may include
`tanmy-white`, `Desktop`, server-advertised protocol/software fields, codec
names, dimensions, frame/audio/input counters, and stable error codes. It must
exclude credentials, private keys, certificate bytes, tokens, pairing material,
and unreviewed raw payloads or logs.

## Exact-SHA RTSP Close-Delimited Receipt

The next bounded session attempt ran from exact pushed SHA
`92e9d9e7fb19ecda0361f6d0fd5d2253a0ae7b16`. The production recorder reported
`launch=0`, `resume=1`, `cancel=0`, `controlEvents=launch_accepted`, and
`controlFailure=SunshineRTSPNegotiationError.descriptionTooLarge`. This proves
the per-request connection and terminal-byte fix advanced past the preceding
first-transaction `ENODATA(96)`: Sunshine accepted `/resume`, and RTSP OPTIONS
and DESCRIBE transport completed. It does not prove a negotiated session or any
video, audio, input, reconnect, termination, or repeated-stop acceptance row.

The new failure is a plaintext response-delimiting defect. Sunshine's DESCRIBE
response omits `Content-Length` and uses closure of that request's TCP
connection to delimit the SDP payload. LuneX currently publishes the response
as soon as its headers are complete, so the generic parser supplies an empty
body and later SDP bytes are discarded. The session-description parser then
mislabels that empty body as `descriptionTooLarge`. The fix must preserve exact
`Content-Length` semantics when the header exists, accumulate absent-length
plaintext bodies through peer close, and leave encrypted RTSP frame-length
handling unchanged.

The wrapper for this attempt used `xctest ... | tee` without `pipefail`; its
shell exit `0` was therefore the status of `tee`, while XCTest itself clearly
reported failure. This receipt is recorded as a failed live attempt. It will
not be rerun, and subsequent live wrappers must propagate the upstream XCTest
exit status with `set -o pipefail` or an equivalent explicit status capture.

The close-delimited fix was committed and pushed as exact SHA
`c105414288ce3b2978f839ecf697c7d9b81a52da`. A fresh warnings-as-errors live
bundle build had zero structured errors, warnings, or analyzer warnings. Its
single double-opt-in session gate used `pipefail` and correctly returned XCTest
exit `1` after 11.507 seconds. The receipt was `launch=0`, `resume=1`,
`cancel=0`, `controlEvents=launch_accepted,rtsp_ready`, and
`controlFailure=ENetTransportError.connectionFailed`.

This is positive exact-SHA evidence that close-delimited DESCRIBE processing is
fixed: OPTIONS, DESCRIBE, all three SETUP transactions, SDP parsing, and
negotiated port extraction completed. The next isolated failure is the ENet
control-channel connection. The four local state files retained identical
mode, size, and SHA-256 before and after the attempt, and no xctest process
remained. This exact attempt must not be rerun before the ENet stage is fixed.

## Exact-SHA ANNOUNCE And PLAY Receipt

The ANNOUNCE/PLAY fix was committed and pushed as exact SHA
`05aa8771a15446ae82d925782fc6947b9dc4901b`. A fresh warnings-as-errors live
bundle build had zero structured errors, warnings, or analyzer warnings. The
single double-opt-in session gate used `pipefail`, returned XCTest exit `1`
after 4.703 seconds, and recorded `launch=0`, `resume=1`, `cancel=0`,
`controlEvents=launch_accepted,rtsp_ready,negotiated,channels_1,video_color_metadata`,
and `controlFailure=none`.

This proves the production path completed pinned-mTLS catalog, matching-busy
`/resume`, OPTIONS, DESCRIBE, all three SETUP transactions, ANNOUNCE, PLAY,
ENet control connection, negotiated session publication, control readiness,
and video color metadata publication. It does not prove streaming, decoded
video, audible audio, input delivery, reconnect, host-side termination, or
repeated-stop acceptance. The automated failure cleanup issued zero `/cancel`,
all four local state files retained identical `0600` mode, size, and SHA-256,
and no xctest process remained.

The next deterministic defect is in the generic byte-channel state machine.
Network.framework reports `isComplete=true` for each complete UDP datagram,
but LuneX interpreted that flag as TCP end-of-stream and changed the media
channel to `closed`; the following receive therefore failed before media could
become ready. TCP must retain its current close semantics, while UDP complete
messages must leave the channel ready for subsequent datagrams. No further
live attempt is permitted until this transport distinction passes fresh tests,
normal regression, product builds, and repository gates on a new exact SHA.

The current repair passes that deterministic boundary: focused network-channel
tests are `17/17`, the related media/session matrix is `225 total / 224 passed /
1 explicit live skip / 0 failed`, and macOS normal is `1311 total / 1309 passed /
2 explicit opt-in skips / 0 failed`. All associated structured build diagnostics
are zero, five product compatibility builds succeed, both macOS executables are
universal `x86_64 arm64`, the project generator is stable, and the repository
gate ends in `FINAL_UDP_REPOSITORY_GATE_OK`. These results do not replace the
next single bounded exact-SHA live attempt or any still-pending Task 2.3 row.

The UDP complete-message repair was committed and pushed as exact SHA
`f7c059bda4765923c8b67ebbf71ffa9a249356f3`. Its fresh warnings-as-errors live
bundle build at `/private/tmp/LuneX-M1-2_3-udp-live-build.glscZj` succeeded with
zero structured errors, warnings, or analyzer warnings. The only double-opt-in
session gate ran from `2026-08-26T16:42:23Z` through `16:42:26Z`, correctly
propagated XCTest exit `1`, and failed after 1.981 seconds with
`issue=media_presentation_failed`, `diagnostic=video_pipeline_failed`, and
`subsystem=stream.video`. The recorder reported `launch=0`, `resume=1`,
`cancel=0`, `controlEvents=launch_accepted,rtsp_ready,negotiated,channels_1,video_color_metadata`,
and no control failure.

This proves the live path crossed the former UDP channel closure and reached
video packet processing; it does not prove decoded presentation or any later
Task 2.3 row. All four local state files retained mode `0600`, size, and SHA-256,
and no build or test process remained. This exact attempt must not be repeated.
The next deterministic repair targets Sunshine-generated video parity shards:
Sunshine writes `multiFecFlags=0x10` into data shards before Reed-Solomon
encoding, then rewrites parity RTP/FEC indexing fields but not the parity
`multiFecFlags` byte. LuneX must therefore require the marker for data shards
without rejecting an otherwise bounded parity envelope whose generated byte is
not `0x10`.

## Exact-SHA Parity Envelope Receipt

The parity-envelope repair was committed and pushed as exact SHA
`3533b8078fe9c4eef634d3e840a2dc8dc3f1d28d`. Its fresh warnings-as-errors live
bundle at `/private/tmp/LuneX-M1-2_3-parity-live-build.VB3UP5` built with zero
structured errors, warnings, or analyzer warnings. A first wrapper invocation
failed during the pre-run state snapshot because a zsh local named `path`
overrode the shell command-search array. It produced no `LIVE_START`, launched
no xctest process, and accessed neither host nor session, so it is not a live
attempt.

The only actual double-opt-in gate ran from `2026-08-26T17:01:21Z` through
`17:01:29Z`, propagated XCTest exit `1`, and failed after 6.571 test seconds
with `issue=stream_interrupted`, `diagnostic=transport_failed`, and
`subsystem=stream.transport`. The recorder reported `launch=0`, `resume=1`,
`cancel=0`,
`controlEvents=launch_accepted,rtsp_ready,negotiated,channels_1,video_color_metadata`,
and no control failure. All four local state files retained mode `0600`, size,
and SHA-256, and no build or test process remained.

This receipt does not invalidate the deterministic parity correction, but it
does not prove live decoded video either. The aggregate transport diagnostic
does not identify whether video receive, audio receive, ping/send, or another
session-media resource failed. This exact attempt must not be repeated. The
next repair must first add a privacy-bounded typed media failure stage recorder
and deterministic mapping tests so a future exact-SHA receipt can isolate the
failing production resource without exposing arbitrary error text.

## Typed Media Failure Receipt Harness

The macOS Debug live XCTest now wraps the production
`MoonlightVideoReceiveProvider` and `MoonlightAudioReceiveProvider` in test-only
forwarding providers. They preserve yielded events, original thrown errors,
stop calls, cancellation, and consumer-termination behavior while recording
only `video_receive` or `audio_receive` plus a finite cause code. Network
timeouts distinguish the production `connect`, `send`, and `receive`
operations; unknown operation strings map to `network_other_timed_out` rather
than entering the receipt. Numeric transport details, packet payloads,
endpoints, certificates, credentials, and arbitrary error descriptions are not
stored or formatted. `CancellationError` and
`NetworkChannelError.cancelled` produce no failure row.

Deterministic coverage proves video and audio attribution, event and stop
forwarding, original error propagation, parser and transport mapping, arbitrary
text exclusion, cancellation suppression, and upstream cancellation after
consumer termination. The final focused gate passed `4/4`. The related
AppModel/media gate passed `159 total / 158 passed / 1 live skip / 0 failed`,
and the final normal macOS gate passed `1316 total / 1314 passed / 2 explicit
skips / 0 failed`; every successful xcresult had zero structured errors,
warnings, and analyzer warnings. The two final skips were the explicit live
Sunshine and real-Keychain opt-ins. No new live attempt has been made, and Task
2.3 remains pending.

## Host-State Admission Correction

The client no longer interprets Sunshine's advertised free/busy state as an
exclusive client-capacity contract. If the server identifies the selected
application as already running, LuneX uses `/resume` to attach another stream
session. Every other free, busy-with-another-application, missing, unknown, or
inconsistent state results in one authenticated `/launch` attempt for the
user-selected application. The server response is authoritative; LuneX does
not reject the selection locally or call `/cancel` to manufacture a free
state.

Fresh deterministic evidence for this policy passed `35/35` focused tests and
the full macOS suite at `1316 total / 1314 passed / 2 explicit opt-in skips / 0
failed`. The focused and normal xcresults both report zero structured errors,
warnings, and analyzer warnings. macOS Debug and Release plus generic
iOS/iPadOS, tvOS, and visionOS builds all report
`succeeded / 0 errors / 0 warnings / 0 analyzer warnings`; both macOS products
are universal `x86_64 arm64`, and each build produced its Metal AIR and
metallib. The generic compatibility builds do not advance frozen-platform
product status. No new live attempt has been made, so these results do not
complete Task 2.3.

## Exact-SHA Audio Receive Timeout Receipt

The host-state admission correction was committed and pushed as exact SHA
`5a4d1e650ef7cce87bb40b427037acf68c5f86fa`. Its fresh warnings-as-errors live
bundle build succeeded with zero structured errors, warnings, or analyzer
warnings. The only double-opt-in gate for that SHA returned XCTest exit `1`
after 6.472 seconds with `issue=stream_interrupted`,
`diagnostic=transport_failed`, and `subsystem=stream.transport`. The bounded
recorder isolated the failure as
`audio_receive:network_receive_timed_out`; it recorded no video receive
failure.

The production receipt was `launch=0`, `resume=1`, `cancel=0`, with control
events `launch_accepted,rtsp_ready,negotiated,channels_1,video_color_metadata`
and no control failure. Sunshine therefore accepted the concurrent `/resume`
and completed the RTSP, control, and negotiated-media path; free/busy state and
client-side admission are not the failure. All four local state files retained
identical `0600` mode, size, and SHA-256, and no xctest or xcodebuild process
remained. This exact attempt must not be repeated.

Upstream `moonlight-common-c` treats UDP receive timeouts as non-fatal poll
results and continues waiting until explicit stop or an actual socket error.
LuneX instead imposed a five-second deadline on each media receive and
cancelled the entire Network.framework channel when that deadline elapsed.
The deterministic repair removes the artificial receive deadline only
from the long-lived video/audio UDP loops. Connect and send deadlines, actual
transport failures, bounded packet limits, cancellation, and all TCP/RTSP
timeout and terminal semantics remain unchanged. This receipt does not prove
audible audio or complete Task 2.3.

Final deterministic evidence for the repair passed `26/26` focused tests, a
related session/media matrix at `231 total / 230 passed / 1 explicit live skip
/ 0 failed`, and the complete macOS suite at `1318 total / 1316 passed / 2
explicit opt-in skips / 0 failed`. Every xcresult had zero structured errors,
warnings, and analyzer warnings. macOS Debug/Release plus generic iOS/iPadOS,
tvOS, and visionOS builds all succeeded with Metal output; both macOS products
are universal `x86_64 arm64`. The generic builds do not advance frozen-platform
status. A new exact-SHA live attempt is still required to prove that audio
actually arrives and remains synchronized.

## Exact-SHA Control Readiness Loss Receipt

The media idle-receive repair was committed and pushed as exact SHA
`edb75bf26f02b54da51945a2d44b5742ed31d31b`. A fresh warnings-as-errors Debug
XCTest bundle at `/private/tmp/LuneX-M1-media-idle-live-build.2IhDz9` built as
`succeeded / 0 errors / 0 warnings / 0 analyzer warnings`. The only
double-opt-in gate for that SHA returned XCTest exit `1` after 13.355 test
seconds. It did not reproduce the prior media timeout: the bounded receipt was
`mediaFailures=none`.

The production path used `launch=0`, `resume=1`, and `cancel=0`. Control events
were
`launch_accepted,rtsp_ready,negotiated,channels_1,video_color_metadata,channels_0,reconnecting_1`
with no recorded control bootstrap failure. The terminal product receipt was
`issue=input_unavailable`, `diagnostic=input_stream_ended`, and
`subsystem=stream.input`. This narrows the next defect to the established ENet
control/input stream becoming unavailable after negotiated media startup; it
does not support a free/busy, client-capacity, catalog, RTSP, media receive, or
ordinary `/cancel` explanation.

All four local state files retained identical mode `0600`, size, and SHA-256,
and the post-run audit found zero `xctest` and `xcodebuild` processes. The live
wrapper correctly used `pipefail` and captured the XCTest failure, but its
reporting tail exited after the gate because `pgrep` returned no match under
`set -e`; an independent read-only post-check completed the state and process
receipt without rerunning the gate. This exact SHA must not be run again.
Task 2.3 remains pending: sustained decoded video, physically audible and
synchronized audio, visible host input feedback, real reconnect, remote
termination, repeated stop, and complete teardown still require acceptance.

## Offline Control Keepalive Repair Acceptance

Source comparison with Sunshine and `moonlight-common-c` identified the exact
10-second control loss: Sunshine extends its application-level control deadline
only after receiving client control data, while ENet protocol ping traffic does
not reach that receive path. LuneX now sends the reliable encrypted `0x0200`
periodic-ping message immediately after START A/B and then every 100 ms on the
generic control channel. Periodic ping, IDR, and remote input share the same
monotonic client sequence; stop clears the deadline and generation state.

Fresh retained evidence passed lifecycle focused `11/11`, related
`318 total / 317 passed / 1 live skip / 0 failed`, and macOS normal
`1321 total / 1319 passed / 2 exact opt-in skips / 0 failed`. All three builds
reported zero errors, warnings, and analyzer warnings. macOS Debug/Release plus
iOS+iPadOS, tvOS, and visionOS generic compatibility builds passed `5/5`, each
with Metal AIR/metallib output; both macOS executables are universal
`x86_64 arm64`. The generator was byte-stable and the final repository gate
reported OpenSpec `11/11`, current change `7/27 next 2.3 pending`, exact scope,
exact skip names, file-fallback `0700/0600`, and zero secret material, ordinary
remote cancel, enabled real opt-ins, or residual build/test process.

This is deterministic and generic-build evidence, not a live result for the
new code. Task 2.3 remains pending until a newly committed exact SHA receives
its single bounded live attempt and the remaining physical/live matrix is met.

## Exact-SHA Sustained Control Receipt

The control keepalive repair was committed and pushed as exact SHA
`9516a557de2ebe03ff32ecc5c74d42f49a3afeb9`. Its fresh warnings-as-errors Debug
XCTest bundle at `/private/tmp/LuneX-M1-control-keepalive-live-build.6klv5l`
built as `succeeded / 0 errors / 0 warnings / 0 analyzer warnings`. The only
double-opt-in gate for that SHA returned XCTest exit `1` after 45.829 seconds.

The production path used `launch=0`, `resume=1`, and `cancel=0`. Control events
remained
`launch_accepted,rtsp_ready,negotiated,channels_1,video_color_metadata` with no
control or typed media failure. Unlike exact SHA `edb75bf`, this run did not
fall to `channels_0`, enter reconnecting, or end the input stream after the
Sunshine 10-second control deadline. Sustained `channels_1` through the full
45-second gate is direct live evidence that the application-level periodic
control ping repair works.

The session still did not reach AppModel `streaming` because video and audio
readiness never arrived. The harness stopped the local session after its
bounded deadline, so the final cleanup projection `phase=idle, issue=none`
does not mean the session completed by itself. The current isolated problem is
the media UDP handshake/first-packet path or its readiness publication, not
Sunshine free/busy state, client capacity, control keepalive, or ordinary
remote cancellation.

All four local state files retained identical mode, size, and SHA-256; the
state diff was empty, no xctest or xcodebuild process remained, and the live
log SHA-256 was
`d237e828c4e582b27e79cca975e1e464eb82958af9ef21748ad95d07aa25aa73`.
The reporting wrapper again exited after the completed gate because a zero
match from `pgrep` ran under `set -e`; the independent read-only post-check
completed the receipt without rerunning the gate. This exact SHA must not be
run again. Task 2.3 remains pending because sustained decoded video, physically
audible synchronized audio, visible input feedback, real reconnect, remote
termination, repeated stop, and complete teardown are not yet accepted.

## Offline Media Activity Receipt Harness

The next exact-SHA live gate wraps each production `NetworkByteChannel` with a
test-only forwarding channel. It delegates the same connect, send, indefinite
UDP receive, and cancel operations while recording only the media stage,
endpoint kind, negotiated UDP port, custom-versus-legacy ping selection, and
saturated counts for successful connections, ping sends, received datagrams,
and parser-produced events. The receipt stores no host address, ping or media
payload, key, credential, certificate, identity material, arbitrary operation
name, or arbitrary error description.

The failure path also captures AppModel phase, published-frame count, and the
finite audio runtime stage before local stop changes the observable session
state. This distinguishes no ping, no datagram, parser rejection, and
processor/readiness stalls without replacing the production media providers or
changing their runtime behavior.

Fresh warnings-as-errors focused evidence at
`/private/tmp/LuneX-M1-media-activity-lock-focused.bIvyPn/Focused.xcresult`
passed `5/5`. The complete AppModel workflow class at
`/private/tmp/LuneX-M1-media-activity-lock-related.aKCHJ1/Related.xcresult` passed
`102 total / 101 passed / 1 explicit live skip / 0 failed`. The complete macOS
suite at `/private/tmp/LuneX-M1-media-activity-lock-normal.JR0eky/Normal.xcresult`
passed `1322 total / 1320 passed / 2 exact opt-in skips / 0 failed`. All three
structured builds report zero errors, warnings, and analyzer warnings. No live
Sunshine, real-Keychain, or Simulator operation occurred. Task 2.3 remains
pending, and no new live attempt is authorized until this change is committed
and pushed as a new exact SHA.

## Exact-SHA Pre-Decode Lifecycle Receipt

Exact pushed SHA `80055846be96b3f0ea7ddacf6a0cab5d6dbf52b7` consumed its
only double-opt-in live gate and must not be rerun. The session selected
`/resume` for the matching `Desktop` application and recorded
`launch=0`, `resume=1`, and `cancel=0`. Audio reached the running stage with
`13494` datagrams and `8996` parser events. Video received `309380` datagrams
and produced `251588` parser events; the bounded shadow assembler reconstructed
`4628` access units with every finite loss and discard count at zero, while
the production path submitted zero frames and published zero frames.

Coverage from the exact live executable and its retained profraw proves that
`NativeSessionVideoProcessor.consume()` ran for the production events while
`VideoDecodePipeline.consume()` and `MoonlightControlChannel.requestIDR()` were
never entered. The production processor had received an inactive lifecycle,
set `isDrainingTransport`, and returned before decode. The actual macOS UI
created this cycle by waiting for `session.isStreaming` before marking the
platform stream active, even though `session.isStreaming` itself requires
decoded video readiness.

The product lifecycle is now active while an AppModel stream session owns the
current media generation, rather than only after the first decoded frame.
Session stop and teardown still clear that ownership. Occlusion, minimize,
drawable loss, and focus continue to resolve through the existing production
window lifecycle policy and can still pause or reject rendering as designed.

The direct live XCTest has no AppKit window. It therefore installs an explicit
test-owned active, visible, focused, nonzero-drawable lifecycle before launch
through the same production resolver. This is a harness prerequisite, not
evidence that a real `NSWindow` correctly handles occlusion, minimization,
focus changes, resize, backing-scale changes, screen changes, or drawable loss.
Those rows remain separate AppKit and physical-hardware acceptance work.

The live receipt also exposes only the negotiated codec, finite decode-state
booleans, and saturated session, reset, format, color, IDR, drop, failure,
teardown, pause, and resume counts. It excludes decoder-generation values,
frame and sequence identifiers, RTP timestamps, OSStatus values, endpoints,
payloads, identity material, and arbitrary error text. Fresh focused evidence
at `/private/tmp/LuneX-lifecycle-decode-focused.t0Vl6g/Focused.xcresult` passed
`3/3` with zero structured errors, warnings, or analyzer warnings. This remains
deterministic evidence only; Task 2.3 stays pending until the full live matrix
passes on a new exact pushed SHA.

## Exact-SHA Lifecycle Decode Repair Receipt

Exact pushed SHA `df76fa58b994f4f8ad3f67bd85bcfd7e5e012d22` consumed its
only double-opt-in live gate and must not be rerun. The fresh arm64 Debug test
bundle at `/private/tmp/LuneX-live-df76fa5.ys7L6g` was bound to that Git SHA,
its executable SHA-256 was
`014bfbc3821c737b7351cede29edf4946c1adee00a961ceac6c8bf7bcd4e505a`,
and strict ad-hoc codesign verification passed. XCTest exited `0`: the
production session reached streaming, decoded video published a first frame
and at least 30 further frames, audio reached `running`, the bounded relative
pointer round trip and input release completed, the first local stop
succeeded, repeated stop remained idempotent, and the observable AppModel
session/audio/video owners returned to idle.

Coverage from the exact live executable proves the prior inactive-lifecycle
early return was removed from the active session path:
`NativeSessionVideoProcessor.consume()` ran `2109` times,
`VideoDecodePipeline.consume()` ran `38` times, and
`MoonlightControlChannel.requestIDR()` ran once. On exact SHA `8005584`, the
corresponding decode-pipeline and IDR counts were both zero. This closes the
specific decoded-readiness/lifecycle activation cycle and supplies live proof
that events now enter VideoToolbox-facing decode processing.

The four local LuneX state files retained identical mode, size, and SHA-256.
Sunshine retained PID `14640`, start time
`2026-08-27T04:21:28.2870310+08:00`, running service state, and the identical
bounded Event 1000/1001 list. Git remained clean, no xcodebuild or xctest
process remained, coverage stayed inside the evidence directory, and the live
log SHA-256 was
`44068b9d3478e035f798eda38b2760db297ee2fcb39ece4add49e2d4b33a3c28`.

This automated gate does not prove physical audibility or synchronization,
visible host input feedback, a real reconnect, host-side remote termination,
an actual AppKit window lifecycle, stable signed-App Local Network TCC, full
resource instrumentation, or a post-teardown relaunch. Those rows remain
pending, so Task 2.3 is not marked complete.
