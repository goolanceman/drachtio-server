# Core Line Crashes

Recounted from the nine logs below. A crash is a `Node.js v20.20.0` banner: the process printed a fatal error and exited. Counts are of those banners, not of the error string. The string is written more than once per exit.

## Log coverage

First and last timestamp present in each file. Node logs write `YYYY-MM-DDTHH:MM:SS.mmmZ`. sipengine logs write `YYYY-MM-DD HH:MM:SS.ffffff` with no zone.

| Log | First timestamp in file | Last timestamp in file | Bytes |
| --- | --- | --- | --- |
| `vib_proxy_app.log` | 2026-10-20T14:29:39.186Z | 2026-10-22T05:52:14.087Z | 419,971,026 |
| `sipengine.log` | 2026-10-21 18:15:35.784174 | 2026-10-22 05:47:42.193573 | 471,253,783 |
| `dal12-clvoice-002_cl_voice_app.log` | 2026-10-21T14:21:49.264Z | 2026-10-26T17:26:05.339Z | 395,698,357 |
| `wdc06-cl-voice-001_cl_voice_app.log` | 2026-10-21T21:08:56.538Z | 2026-10-26T17:06:49.375Z | 402,383,623 |
| `wdc06-cl-voice-002_cl_voice_app.log` | 2026-10-21T21:26:02.589Z | 2026-10-26T17:09:13.352Z | 399,756,576 |
| `dal12-vib-001_vib_proxy_app.log` | 2026-10-23T22:43:45.641Z | 2026-10-26T17:23:28.501Z | 388,765,497 |
| `wdc06-vib-001_vib_proxy_app.log` | 2026-10-23T23:23:43.048Z | 2026-10-26T17:11:49.011Z | 421,284,516 |
| `dal12-vib-001_sipengine.log` | 2026-10-25 21:20:45.079305 | 2026-10-26 17:22:15.474116 | 480,919,989 |
| `wdc06-vib-001_sipengine.log` | 2026-10-25 23:15:24.628180 | 2026-10-26 17:12:46.550864 | 468,693,765 |

`sipengine.log` starts 2026-10-21 18:15:35, about 27 hours after `vib_proxy_app.log`. The two named-host sipengine files start 2026-10-25, about two days after the matching VIB files.

| Log | Exits |
| --- | --- |
| `vib_proxy_app.log` | 29 |
| `wdc06-vib-001_vib_proxy_app.log` | 1 |
| `dal12-vib-001_vib_proxy_app.log` | 1 |
| `wdc06-cl-voice-001_cl_voice_app.log` | 1 |
| `wdc06-cl-voice-002_cl_voice_app.log` | 2 |
| `dal12-clvoice-002_cl_voice_app.log` | 2 |
| `sipengine.log` | 0 |
| `wdc06-vib-001_sipengine.log` | 0 |
| `dal12-vib-001_sipengine.log` | 0 |

36 Node exits. 31 VIB, 5 CLV, 0 sipengine.

| Section | Kind | Exits | Logs |
| --- | --- | --- | --- |
| VIB | Contact missing | 21 | `vib_proxy_app.log` only |
| VIB | `connect ECONNREFUSED 127.0.0.2:9022` | 8 | 6 + 1 wdc06 + 1 dal12 |
| VIB | `read ECONNRESET` | 2 | `vib_proxy_app.log` only |
| CLV | `callback is not a function` | 5 | the three CLV logs |
| sipengine | none | 0 | three sipengine logs |

Searched in every Node log and not present: `uncaughtException`, `unhandledRejection`, `FATAL ERROR`, `JavaScript heap`, `EPIPE`, `ETIMEDOUT`, `ECONNABORTED`, `EHOSTUNREACH`, `ENOTFOUND`, `RangeError`, `ReferenceError`, `SyntaxError`, `SIGTERM`, `SIGKILL`, `SIGABRT`, `SIGSEGV`. `WARNING: NODE` is `NODE_ENV=production` matching no deployment config. It is logged once per process start, not a crash.

## VIB

31 exits. Three kinds.

### Contact missing — 21

All in `vib_proxy_app.log`. The string `header 'Contact' not available` occurs 21 times, once per exit. Not present in `wdc06-vib-001_vib_proxy_app.log` or `dal12-vib-001_vib_proxy_app.log`.

```
Error: header 'Contact' not available in SIP message with Call-ID: <id>
    at SipMessage.getParsedHeader (.../sip-parser/message.js:102:13)
    at new Dialog
```

Rethrown at `wire-protocol.js:314`. The message on the wire immediately before the throw is a `180 Ringing` for an INVITE, echoed back where the `200 OK` was reported sent. `wire-protocol.js:314` occurs 21 times in this file, matching these 21 exits.

| UTC | Call-ID | CSeq |
| --- | --- | --- |
| 2026-10-20 14:52:41.826 | `41ad08ea148e878a37321499ea144675@10.189.5.107` | 121409 INVITE |
| 2026-10-20 18:12:31.676 | `96c1a0cabe87ef25e47ce66de3b9cd21@10.189.5.107` | 755390 INVITE |
| 2026-10-20 18:12:59.445 | `fef7d6ccacfb6dafe4996d2f255d9f40@10.189.5.107` | 93658 INVITE |
| 2026-10-20 19:49:35.947 | `78a8c14a47ff60d9a25b776c0c6d7aed@10.189.5.107` | 552835 INVITE |
| 2026-10-20 20:08:20.798 | `97a8f1df5a3c1910aa066ddb7ea62767@10.189.5.107` | 260534 INVITE |
| 2026-10-21 03:32:32.330 | `d9c0005d9b24e28cb1bf3c51a420656b@10.189.5.107` | 115827 INVITE |
| 2026-10-21 13:27:40.583 | `bf3f3f67c04040438a0d9d4f80cd2ec3@10.189.5.107` | 692578 INVITE |
| 2026-10-21 13:28:08.635 | `a8cf0e4d0c23a84cf58da5c1ac172d19@10.189.5.107` | 928625 INVITE |
| 2026-10-21 14:51:54.409 | `87f3f7fbf4a6995e4bcb10678cebaf33@10.189.5.107` | 842431 INVITE |
| 2026-10-21 15:22:00.158 | `22caed14e559d0cdf3f6485a0a4f722d@10.189.5.107` | 330958 INVITE |
| 2026-10-21 15:48:22.749 | `a9d93b7bc4f06f890e47b86ad815d593@10.189.5.107` | 907612 INVITE |
| 2026-10-21 15:58:13.672 | `e14a4e625f7db00390365e9183502ebb@10.189.5.107` | 780898 INVITE |
| 2026-10-21 17:23:22.290 | `acd3920d783d07f60859b780beb36948@10.189.5.107` | 367494 INVITE |
| 2026-10-21 18:38:15.550 | `f102a2982bcb326e7477715f54d66a30@10.189.5.107` | 487134 INVITE |
| 2026-10-21 19:12:40.011 | `7b8701f016b3bf6d3de2ac7bc50e1ac0@10.189.5.107` | 37373 INVITE |
| 2026-10-21 19:57:28.814 | `f2add7eac8d5f7e89ee1e31da49537a4@10.189.5.107` | 63296 INVITE |
| 2026-10-21 20:07:53.469 | `d80a1eb2f0b5284738f3ab2633df69a5@10.189.5.107` | 909275 INVITE |
| 2026-10-21 21:59:30.927 | `b5bfeba240ab0c62911c2a98b1927b1f@10.189.5.107` | 866035 INVITE |
| 2026-10-21 22:12:09.184 | `2cb435d701b2e349626e2067f3534823@10.189.5.107` | 251012 INVITE |
| 2026-10-21 22:12:31.429 | `4a30da5b6c9108ab5473f147663d39e9@10.189.5.107` | 737163 INVITE |
| 2026-10-22 02:18:29.137 | `bae15fc72cf136d455902b3872eed298@10.189.5.107` | 72877 INVITE |

21 Call-IDs, no repeats.

### `connect ECONNREFUSED 127.0.0.2:9022` — 8

The string `ECONNREFUSED` occurs 18 times in `vib_proxy_app.log` (6 `wp#on error` lines, 6 thrown `Error:` lines, 6 `code:` lines), 3 times in `wdc06-vib-001_vib_proxy_app.log`, and 3 times in `dal12-vib-001_vib_proxy_app.log`. That is one exit per three hits. `throw er; // Unhandled 'error' event` occurs 8 times across the three files, matching the 8 exits.

```
drachtio:agent wp#on close 127.0.0.2:9022
drachtio:agent wp#on error - Error: connect ECONNREFUSED 127.0.0.2:9022
node:events:502
      throw er; // Unhandled 'error' event
Error: connect ECONNREFUSED 127.0.0.2:9022
    at TCPConnectWrap.afterConnect [as oncomplete] (node:net:1611:16)
Emitted 'error' event on Srf instance at:
    at Immediate.<anonymous> (.../drachtio-srf/lib/srf.js:120:64)
```

| Close UTC | Error UTC | Log |
| --- | --- | --- |
| 2026-10-20 17:32:14.567 | 17:32:14.826 | `vib_proxy_app.log` |
| 2026-10-20 19:44:46.525 | 19:44:46.784 | `vib_proxy_app.log` |
| 2026-10-20 19:49:59.703 | 19:49:59.962 | `vib_proxy_app.log` |
| 2026-10-21 15:22:15.931 | 15:22:16.187 | `vib_proxy_app.log` |
| 2026-10-21 15:44:50.885 | 15:44:51.142 | `vib_proxy_app.log` |
| 2026-10-21 17:32:27.704 | 17:32:27.962 | `vib_proxy_app.log` |
| 2026-10-24 14:59:31.450 | 14:59:31.711 | `dal12-vib-001_vib_proxy_app.log` |
| 2026-10-26 11:47:31.949 | 11:47:32.233 | `wdc06-vib-001_vib_proxy_app.log` |

Each exit is preceded by `wp#on close 127.0.0.2:9022`, then a refused reconnect to that address. No Call-ID is on the close or the error. The throw is the unhandled `error` event from `srf.js:120`.

### `read ECONNRESET` — 2

Both in `vib_proxy_app.log`. The string `ECONNRESET` occurs 6 times there (2 `wp#on error`, 2 thrown `Error:`, 2 `code:`). Not present in the wdc06 or dal12 VIB logs.

```
drachtio:agent wp#on error - Error: read ECONNRESET 127.0.0.2:9022
node:events:502
      throw er; // Unhandled 'error' event
Error: read ECONNRESET
    at TCP.onStreamRead (node:internal/stream_base_commons:218:20)
Emitted 'error' event on Srf instance at:
    at Immediate.<anonymous> (.../drachtio-srf/lib/srf.js:120:64)
  code: 'ECONNRESET', syscall: 'read'
```

| Error UTC | Log |
| --- | --- |
| 2026-10-21 14:59:18.758 | `vib_proxy_app.log` |
| 2026-10-21 19:13:06.745 | `vib_proxy_app.log` |

Same unhandled `error` event as the refusal. No `wp#on close` before these two. No Call-ID on the error line.

## CLV

5 exits. One kind. `header 'Contact' not available`, `ECONNREFUSED`, and `ECONNRESET` are not in these three logs.

### `callback is not a function` — 5

The string occurs once per exit. `wire-protocol.js:314` occurs once per exit (1 + 2 + 2).

```
<=== ...|response|<id>|NOK|Response not sent due to unknown transaction
/app/node_modules/drachtio-srf/lib/wire-protocol.js:314
        else throw err;
TypeError: callback is not a function
    at DrachtioAgent.<anonymous> (.../drachtio-agent.js:358:41)
    at DrachtioAgent._onMsg (.../drachtio-agent.js:799:11)
    at WireProtocol._onData (.../wire-protocol.js:307:14)
```

`drachtio-agent.js:358` is `if ('OK' !== token[0]) { return callback(token[1]); }` in `sendResponse`. The line immediately before the throw is the `NOK` in every case.

| Exit UTC | Log | Call-ID on the message before the NOK | CSeq on that message |
| --- | --- | --- | --- |
| 2026-10-21 21:13:12.446 | `dal12-clvoice-002_cl_voice_app.log` | none; the NOK has no SIP message after it | none |
| 2026-10-21 22:34:13.038 | `dal12-clvoice-002_cl_voice_app.log` | none; the NOK has no SIP message after it | none |
| 2026-10-23 15:14:06.583 | `wdc06-cl-voice-002_cl_voice_app.log` | `3a42d3cb-4997-1240-2f98-00505693c50f` | 121830431 PRACK |
| 2026-10-25 18:22:57.435 | `wdc06-cl-voice-002_cl_voice_app.log` | `f142300e-4b43-1240-2f98-00505693c50f` | 121922497 PRACK |
| 2026-10-26 14:19:57.426 | `wdc06-cl-voice-001_cl_voice_app.log` | `2922a342-4beb-1240-fc80-00505693e27d` | 121958407 PRACK |

The three wdc06 rows have a `SIP/2.0 200 OK` for a PRACK between the `NOK` line and the throw. The two dal12 rows do not: the `NOK` line is the last log line, and the throw follows it with no message attached. No Call-ID is recorded for those two.

## sipengine

No process exit in the three files. Searched and not present: `FATAL`, `std::exception`, `what():`, `bad_alloc`, `failed to bind`, `SIGSEGV`, `SIGABRT`, `SIGTERM`, `core dump`, `Address already`, `assertion failed`, `terminate called`, `segmentation`, `panic`, `exiting`, `shutdown`.

What is present:

| Log | `bouncing client` | `client managing dialog has disconnected` | `No connected clients` |
| --- | --- | --- | --- |
| `sipengine.log` | 8 | 201 | 13,801 |
| `wdc06-vib-001_sipengine.log` | 0 | 35 | 5,453 |
| `dal12-vib-001_sipengine.log` | 0 | 17 | 3,966 |

`bouncing client` is one line, repeated 8 times, all in `sipengine.log`:

```
Client::read_handler - bouncing client due to error reading: asio.misc:2
```

| sipengine timestamp |
| --- |
| 2026-10-21 18:38:15.796519 |
| 2026-10-21 19:12:40.273464 |
| 2026-10-21 19:57:28.864549 |
| 2026-10-21 20:07:53.977823 |
| 2026-10-21 21:59:31.201401 |
| 2026-10-21 22:12:09.362407 |
| 2026-10-21 22:12:31.504618 |
| 2026-10-22 02:18:29.260632 |

Each of those 8 is under a second after a Contact exit in `vib_proxy_app.log` (18:38:15.550, 19:12:40.011, 19:57:28.814, 20:07:53.469, 21:59:30.927, 22:12:09.184, 22:12:31.429, 02:18:29.137). `sipengine.log` starts at 18:15:35, so the 13 earlier VIB exits in that file have no sipengine coverage. wdc06 and dal12 sipengine logs have no `bouncing client` and no `asio.` line. Their windows start after the VIB exits on those hosts.

`client managing dialog has disconnected` is `ClientController::route_ack_request_inside_dialog`. First one in `sipengine.log` is 2026-10-21 18:16:05.723301, 30 seconds after that file starts.

`No connected clients` is `No connected clients found to handle incoming cdr:start request`. First one in `sipengine.log` is 2026-10-21 18:15:38.379276.
