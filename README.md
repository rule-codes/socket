# socket

Use this package when you want TCP, UDP or Unix sockets from async Swift code on Darwin or Linux. `Socket.connect(to:on:)` dials out, `Socket.Listener` accepts connections, `Socket.Endpoint` sends and receives datagrams, and `Socket.pair(on:)` gives two connected ends. A connection is a `Stream.Duplex` of rule-codes/stream, so everything written over a stream, such as rule-codes/tls, runs over it. Use `Thread Event Stream` of rule-codes/thread for a descriptor that is not a socket.

## Laws

- A connection is a reader and a writer that two tasks may hold. It keeps every law of `Stream.Laws`, over TCP and over a Unix pair, and the tests run them. Two differences belong to the platform. A TCP or Unix connection cannot tell a cut from an end: a peer that closes without finishing reads as an end, so a protocol above must mark its own end. And when the other side closes only its reader, a write fails over TCP on Darwin and over a Unix pair on Linux; in the other two cases it does not.
- Closing or dropping a half shuts that direction down; the descriptor closes when both halves are gone. A reader that closes drops the bytes that wait, at most 1 MiB, so that a writer at the other side that waits for room fails, where the platform reports a closed reader at all. `finish` sends its bytes and then ends the direction.
- `Socket.connect(toFirstOf:)` connects to the first address that answers (RFC 8305, Happy Eyeballs): IPv4 and IPv6 addresses take turns, the next attempt begins when the last one failed or after 250 milliseconds, and the other attempts end when one connects. `Socket.Unreachable` holds each attempt with its address and its failure; a cancelled call throws it too. It takes addresses, not names, so a caller can check them first; domain-name-system finds them.
- Every wait is cancelled with its task and then throws `cancelled`. A cancelled accept loses no connection. The package has no timeouts: a deadline is `within` of rule-codes/clock.
- `Socket.Failure` is the failure of the event actor (shut down, cancelled, timed out) or of the platform, with its code. A connection that nobody accepts fails with `ECONNREFUSED`. A write to a peer that is gone fails and never ends the process.
- `Socket.Listener` is an async sequence of `Socket.Accepted`, and several tasks may accept on one listener. `accept` skips a connection that its peer gave up before it was accepted; every other error is thrown, such as too many open files. A listener on an IP address may take an address that a closed listener used a moment before. A Unix path stays in the file system until it is removed, and a second listener on it fails with `EADDRINUSE`.
- A TCP connection sends small writes at once (`TCP_NODELAY`) and probes an idle peer (`SO_KEEPALIVE`).
- A datagram arrives whole. When the room given is too small, the rest is lost and `Socket.Datagram.isTruncated` says so.
- No socket reaches a program that a child process executes.
- The kernel waits through `Kernel.Event.Actor` of rule-codes/thread (kqueue, epoll); pass `Kernel.Event.Actor.shared()` or your own. On Windows the package is empty.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/socket", branch: "main")`
- `.product(name: "Socket", package: "socket")`

## Products

- `Socket` (library)
- `Socket IP Address` (library)

## Traits

- `IPAddress`: Socket IP Address: a socket address from an IP address and a port, and back

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Socket

- `Socket` (enum)
- `Socket.Accepted` (struct)
- `Socket.Address` (enum)
- `Socket.Connection` (typealias)
- `Socket.Datagram` (struct)
- `Socket.Endpoint` (struct)
- `Socket.Failure` (typealias)
- `Socket.Listener` (struct)
- `Socket.Reader` (struct)
- `Socket.Writer` (struct)
