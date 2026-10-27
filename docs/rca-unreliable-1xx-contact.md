# RCA: one Contact-less 180 exits VIB, and every other live call loses its client

Date: 2026-10-22
Status: the crash is fixed and lab-verified. The unanswered UPDATE is not.
Commit: `6a3411861c` on `fork/feature/early-dialog-update-routing`
Image verified: `drachtio-server-fixed:0.9.3-contactfix`

## What happened

One call crashed VIB. Every other call that process owned was left with no one to answer it.

The crash call is `+14707917642` to `+19547160130`, Call-ID `b5bfeba240ab0c62911c2a98b1927b1f@10.189.5.107`. At 21:59:30 VIB asked drachtio to send the INVITE `200 OK`. drachtio told VIB it had sent that 200, but the message it attached was the earlier `180 Ringing`, and that 180 had no Contact. `new Dialog` reads Contact, throws, and the throw is not caught, so the Node process exits.

drachtio does not exit. It keeps the dialogs. The new VIB process connects a second later and owns none of them. From then on a request for any of those calls finds no client. BYE is answered `481`. UPDATE is not answered at all.

The TELUS call is one of those other calls. It did not crash anything. Its session refresh arrived nine minutes after the restart and got no reply.

## The crash call

`+14707917642` calling `+19547160130`. Times are 2026-10-21 UTC.

The call has two INVITEs. Only the one facing the carrier crashes.

- Carrier INVITE: `CSeq: 866035`, Call-ID `b5bfeba240ab0c62911c2a98b1927b1f@10.189.5.107`, irq `0x55f27a17e3c0`. This is the leg below.
- Internal INVITE: `CSeq: 121756179`. A PRACK does arrive for this one, at 21:59:03.867 (`RAck: 1180127877`). It acknowledges a different 183. It does not release the carrier 200.

| UTC | carrier leg |
| --- | --- |
| 21:59:02.259 | INVITE arrives. drachtio answers `100 Trying`. |
| 21:59:03.902 | drachtio sends a reliable `183` (`RSeq: 1331138159`, with SDP and Contact). A reliable 183 that carries SDP must be PRACKed before the final answer can leave. |
| 21:59:04.102 | drachtio sends `180 Ringing` on the same INVITE. It has a To-tag and no Contact. The carrier has not PRACKed the 183, and it never does. |
| 21:59:30.925 | the far end answers. VIB asks drachtio to send the INVITE `200`. |
| 21:59:30.927 | sipengine logs `Sending 200 response (not reliably)`. Nothing is written to the wire. Sofia is still waiting for that PRACK. The message handed back to VIB is the 180 from 26 seconds earlier. |
| 21:59:30.927 | that 180 has no Contact. `new Dialog` throws. The throw is not caught, so VIB exits. |
| 21:59:31.201 | sipengine: `bouncing client due to error reading: asio.misc:2`. Connected clients: 0. The 94 dialogs stay. |
| 21:59:32.384 | a new VIB connects from `127.0.0.1:41570`. It does not take over those dialogs. |
| 22:00:02.928 | the 32-second timer for the 200 expires. No ACK came, because the 200 was never sent. drachtio sends BYE and drops the dialog. |

The 180 that went out, and the same 180 handed back as if it were the 200:

```
SIP/2.0 180 Ringing
From: <sip:+14707917642@172.57.119.145;user=phone>;tag=10.189.5.107+3+555c78f0+89775ce6
To: <sip:+19547160130@66.94.1.213;user=phone>;tag=gHavg9e84rBmQ
Call-ID: b5bfeba240ab0c62911c2a98b1927b1f@10.189.5.107
CSeq: 866035 INVITE
Content-Length: 0
```

```
Error: header 'Contact' not available in SIP message with Call-ID: b5bfeba240ab0c62911c2a98b1927b1f@10.189.5.107
    at new Dialog (drachtio-srf/lib/dialog.js:72:39)
    at drachtio-srf/lib/srf.js:313:24
    at WireProtocol._onData (drachtio-srf/lib/wire-protocol.js:307:14)
```

`wire-protocol.js:314` rethrows that error on the client socket, so Node exits the process.

## Why

Two things had to line up.

The 180 had no Contact. drachtio adds Contact only on the first 1xx of an INVITE, and the 183 already took it. The 180 still has a To-tag, so it creates the early dialog, and RFC 3261 section 12.1.1 requires Contact on that response.

The 200 never left. Sofia holds a final response while a reliable provisional with SDP is waiting for its PRACK (RFC 3262 section 3). The only PRACK in this second is for the internal INVITE. The carrier 183, `RSeq: 1331138159`, is never PRACKed: that RSeq never appears in a RAck, and there is no `CSeq: 866035 PRACK`. drachtio still reports success, and the message it attaches is the last one it actually sent, the Contact-less 180. VIB builds the dialog from that message and throws.

The TELUS call has the same Contact-less 180 and does not crash. There the PRACK finished 3.4 seconds before the INVITE 200, so the message handed back was a real 200, with Contact. VIB never saw the 180.

## What the restart did to other calls

At 21:59:31 the connected-client count goes to 0. The dialogs stay. The new process owns none of them, so the next request on any of those dialogs logs `client managing dialog has disconnected`.

What drachtio does next depends on the method:

- BYE is answered `481` immediately, and the dialog is removed.
- UPDATE is stored in `m_mapTransactionId2Irq` and left there. No response is sent. The carrier retransmits until its own timer fires.

That is `processRequestInsideDialog`. It forwards the request, and it only generates a response when the client is gone for BYE:

```c
bool routed = route_request_inside_dialog(...);
if (!routed && dlg->getSipStatus() < 200) {
    // early dialog only
}
addIncomingRequestTransaction(irq, transactionId);   // stores it, sends nothing
if (method == BYE && !routed)
    nta_incoming_treply(irq, SIP_481_NO_TRANSACTION);
```

A confirmed dialog is already status 200, so the early-dialog branch does not run and the UPDATE is not given the RFC 3311 500 either.

The TELUS call is the clear example. `+14169930894` to `+12898854661`, Call-ID `90d49434-483a-1240-20ba-00505693f978`, from-tag `0U31FZ7eK7c7a`. It was set up at 21:38:16, twenty minutes before the crash, and it was healthy.

| UTC | what |
| --- | --- |
| 21:38:17 | dialog created. PRACK completes, then the INVITE `200`. |
| 21:53:21.251 | session refresh `UPDATE CSeq: 238582420` is answered `200` in 9 ms. The client is still there. |
| 21:59:31 | the crash above drops that client. This call is now one of the 94 dialogs with no owner. |
| 22:08:21.430 | the next refresh, `UPDATE CSeq: 238582421`, `Session-Expires: 1800`. Sofia still has the leg. `findClientByCallId` returns not found. The request is stored. Nothing is sent. |
| 22:08:21 to 22:08:52 | the carrier retransmits the same CSeq. Each one is absorbed as `going to existing UPDATE transaction`. |
| 22:08:54 | the edge `169.60.125.137` gives up and sends `408 Request Timeout` for `CSeq: 121755558` back to the carrier. That 408 is the edge's timer, not a response from drachtio. |
| 22:08:53.489 | the carrier BYE (`CSeq: 238582422`) hits the disconnected-client path, so drachtio answers `481` and destroys the dialog. Destroying it calls `clearDanglingIncomingRequests`, which destroys the parked UPDATE. Sofia then emits `500` for `CSeq: 238582421`, 32 seconds late. The edge has already sent the 408, so the 500 is not the answer the carrier sees. |
| 22:09:28 | VIB sends BYE on its own two legs of this call. Both get `481`. |

Same pattern on a second call the same evening: `a6546f9f-482b-1240-20ba-00505693f978`, dialog up since 19:51:31, UPDATE at 20:06:34 stored and not answered.

In this log, 53 requests hit `client managing dialog has disconnected`. 44 were BYE and got a 481. 2 were UPDATE and got nothing until the dialog was destroyed for another reason.

## How often the process exits

`vib_proxy_app.log`, 2026-10-20 14:29Z through 2026-10-22 05:52Z, has 29 exits. Each one orphans every dialog the dead process owned, the same way this one did.

21 are this Contact throw. Each is a different Call-ID, listed below. The first is 2026-10-20 14:52:41Z. The last in the window is 2026-10-22 02:18:29Z.

8 are not this bug. The image that produced these logs has no listener for the agent `error` event, and `Srf` forwards it with `setImmediate` (`srf.js:120`), so Node treats it as unhandled. Six are `connect ECONNREFUSED 127.0.0.2:9022`. Two are `read ECONNRESET`. The Contact fix does not stop these.

## Calls that failed on the missing Contact

Every row is one VIB process exit. The line is the same in each case: `Error: header 'Contact' not available in SIP message`, thrown from `new Dialog` and rethrown at `wire-protocol.js:314`. The message drachtio attached to the `200 OK` it reported sending was a `180 Ringing` with a To-tag, `Content-Length: 0`, and no Contact. Times are UTC, from `vib_proxy_app.log`.

| UTC | From | To | CSeq | Call-ID |
| --- | --- | --- | --- | --- |
| 2026-10-20 14:52:41 | +19178176540 | +19342332505 | 121409 | `41ad08ea148e878a37321499ea144675@10.189.5.107` |
| 2026-10-20 18:12:31 | +15597373187 | +19547164523 | 755390 | `96c1a0cabe87ef25e47ce66de3b9cd21@10.189.5.107` |
| 2026-10-20 18:12:59 | +15597373187 | +19547164523 | 93658 | `fef7d6ccacfb6dafe4996d2f255d9f40@10.189.5.107` |
| 2026-10-20 19:49:35 | +19177331429 | +19175414615 | 552835 | `78a8c14a47ff60d9a25b776c0c6d7aed@10.189.5.107` |
| 2026-10-20 20:08:20 | +17276447108 | +19547161009 | 260534 | `97a8f1df5a3c1910aa066ddb7ea62767@10.189.5.107` |
| 2026-10-21 03:32:32 | +15164176034 | +16465546011 | 115827 | `d9c0005d9b24e28cb1bf3c51a420656b@10.189.5.107` |
| 2026-10-21 13:27:40 | +15616480267 | +16467395908 | 692578 | `bf3f3f67c04040438a0d9d4f80cd2ec3@10.189.5.107` |
| 2026-10-21 13:28:08 | +15616480267 | +16467395908 | 928625 | `a8cf0e4d0c23a84cf58da5c1ac172d19@10.189.5.107` |
| 2026-10-21 14:51:54 | +14707917642 | +19547160130 | 842431 | `87f3f7fbf4a6995e4bcb10678cebaf33@10.189.5.107` |
| 2026-10-21 15:22:00 | +14696882125 | +16317031383 | 330958 | `22caed14e559d0cdf3f6485a0a4f722d@10.189.5.107` |
| 2026-10-21 15:48:22 | +16463152618 | +19175542748 | 907612 | `a9d93b7bc4f06f890e47b86ad815d593@10.189.5.107` |
| 2026-10-21 15:58:13 | +16303352787 | +16467395908 | 780898 | `e14a4e625f7db00390365e9183502ebb@10.189.5.107` |
| 2026-10-21 17:23:22 | +15757473916 | +19547164523 | 367494 | `acd3920d783d07f60859b780beb36948@10.189.5.107` |
| 2026-10-21 18:38:15 | +17042999442 | +19547164523 | 487134 | `f102a2982bcb326e7477715f54d66a30@10.189.5.107` |
| 2026-10-21 19:12:40 | +13128022834 | +16466371062 | 37373 | `7b8701f016b3bf6d3de2ac7bc50e1ac0@10.189.5.107` |
| 2026-10-21 19:57:28 | +17867795144 | +16467395908 | 63296 | `f2add7eac8d5f7e89ee1e31da49537a4@10.189.5.107` |
| 2026-10-21 20:07:53 | +14408217634 | +16464042791 | 909275 | `d80a1eb2f0b5284738f3ab2633df69a5@10.189.5.107` |
| 2026-10-21 21:59:30 | +14707917642 | +19547160130 | 866035 | `b5bfeba240ab0c62911c2a98b1927b1f@10.189.5.107` |
| 2026-10-21 22:12:09 | +15854897731 | +13479679651 | 251012 | `2cb435d701b2e349626e2067f3534823@10.189.5.107` |
| 2026-10-21 22:12:31 | +15854897731 | +13479679651 | 737163 | `4a30da5b6c9108ab5473f147663d39e9@10.189.5.107` |
| 2026-10-22 02:18:29 | +16466399814 | +13476015524 | 72877 | `bae15fc72cf136d455902b3872eed298@10.189.5.107` |

21 calls, 21 Call-IDs, no repeats. Four callers hit it twice, each time as a new call a few minutes later: `+15597373187`, `+15616480267`, `+14707917642`, and `+15854897731`. The 21:59:30 row is the crash call in the timeline above.

## Fix, and what it does not fix

`doRespondToSipRequest` now adds Contact on every unreliable INVITE 1xx (`code > 100 && code < 200`), not only the first. The 180 is the response that was missing it. `100 Trying` is unchanged.

On the client, `dialog.js` throws `Dialog: Contact header missing` before `getParsedHeader`, and `createUAS` rejects an echoed response that is not a 2xx with Contact. A bad response now fails that call instead of exiting the process.

Lab call `1-226605@172.31.240.211` on `drachtio-server-fixed:0.9.3-contactfix`: the 180 carried `Contact: <sip:172.31.240.211:5060>`, and `session_refresh` passed.

`createB2BUA` no longer sends the 200 after a 500 ms sleep. It holds the 200 until `countOfOutstandingPracks` is 0, the same hold Sofia already does, and fails the call if the PRACK has not arrived in 32 seconds. The 200 is then a real 200, so the echo cannot be the earlier 180.

Not fixed:

- Sofia still holds the 2xx until the reliable 183 with SDP is PRACKed, if the app sends the 200 anyway. The hold above is what stops that send.
- A dead client still orphans every confirmed dialog. The 8 reconnect exits, a deploy, or an OOM leave the same state, and UPDATE on those dialogs is still stored and not answered.
- The timer H stall that filled the UDP 5060 receive queue was cleared by restarting sipengine. It is not fixed in this commit.
