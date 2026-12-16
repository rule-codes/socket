# socket

Use this package when you want TCP, UDP or Unix sockets from async Swift code on Darwin or Linux. `Socket.connect(to:io:)` dials out, `Socket.Listener` accepts connections, `Socket.Endpoint` sends and receives datagrams, and `Socket.pair(io:)` gives two connected ends. A connection is a `Stream.Duplex` of rule-codes/stream, so everything written over a stream, such as rule-codes/tls, runs over it. Use `Thread Event Stream` of rule-codes/thread for a descriptor that is not a socket.

## Layers

A stream says in what order bytes come and how they end. An `IO<Socket.Capabilities>` says how they move: it holds each system operation as a closure, and the actor of its back end. `Socket` names no back end; each is a product of its own.

- `Socket Event`, trait `Event`: `IO.events(on:)` and `IO.events()` wait for readiness on `Kernel.Event.Actor` of rule-codes/thread (kqueue, epoll). `IO.platform()` gives `.events(on: .shared())`: use it when you have no reason to choose. On Linux, events beat io_uring in every form of `Socket Load Tests` (one connection from a task of its own, lent through `io.run`, an echo in which each read waits, and 64 connections at once), so the platform's choice is events there too.
- `Socket Blocking`, trait `Blocking`: `IO.blocking()` uses one thread per waiting call and keeps the thread for the next call. It suits a program with few sockets. Its `timeout` limits each wait.
- `Socket Completion`, trait `Completion`, Linux: `IO.completion(buffers:size:threshold:)` and `IO.completion(on:threshold:)` work through io_uring on `Kernel.Completion.Actor` of rule-codes/thread. Reads and accepts come from multishot series, into buffers that the kernel picks from the actor's own; an actor without such buffers waits for readiness through the ring instead. Writes, sends, connects and datagrams try the call on the caller's thread and wait for readiness through the ring.

A back end of your own is a `Socket.Capabilities` with your closures; a test replaces one operation in the same way. A `Socket.Handle` holds whatever the back end opened, and goes back only to the `IO` that opened it.

## Laws

- A connection is a reader and a writer that two tasks may hold. It keeps every law of `Stream.Laws`, over TCP and over a Unix pair, and the tests run them. Two differences belong to the platform. A TCP or Unix connection cannot tell a cut from an end: a peer that closes without finishing reads as an end, so a protocol above must mark its own end. And when the other side closes only its reader, a write fails over TCP on Darwin and over a Unix pair on Linux; in the other two cases it does not.
- Closing or dropping a half shuts that direction down; the descriptor closes when both halves are gone. A reader that closes drops the bytes that wait, at most 1 MiB, so that a writer at the other side that waits for room fails, where the platform reports a closed reader at all. `finish` sends its bytes and then ends the direction.
- `Socket.connect(toFirstOf:)` connects to the first address that answers (RFC 8305, Happy Eyeballs): IPv4 and IPv6 addresses take turns, the next attempt begins when the last one failed or after 250 milliseconds, and the other attempts end when one connects. `Socket.Unreachable` holds each attempt with its address and its failure; a cancelled call throws it too. It takes addresses, not names, so a caller can check them first; domain-name-system finds them.
- Every wait is cancelled with its task and then throws `cancelled`. A cancelled accept loses no connection. Apart from the blocking back end the package has no timeouts: a deadline is `within` of rule-codes/clock.
- `Socket.Failure` says that the `IO` shut down, that the call was cancelled or timed out, or what the platform refused, with its code. It is the same for every back end. A connection that nobody accepts fails with `ECONNREFUSED`. A write to a peer that is gone fails and never ends the process.
- `Socket.Endpoint(to:io:)` connects a datagram socket: it sends without an address and hears only its peer. `accept(io:)` gives a connection another `IO` than its listener's.
- `Socket.Listener` is an async sequence of `Socket.Accepted`, and several tasks may accept on one listener. `accept` skips a connection that its peer gave up before it was accepted; every other error is thrown, such as too many open files. A listener on an IP address may take an address that a closed listener used a moment before. A Unix path stays in the file system until it is removed, and a second listener on it fails with `EADDRINUSE`.
- A TCP connection sends small writes at once (`TCP_NODELAY`) and probes an idle peer (`SO_KEEPALIVE`).
- A datagram arrives whole. When the room given is too small, the rest is lost and `Socket.Datagram.isTruncated` says so.
- No socket reaches a program that a child process executes.
- An operation tries its system call on the caller's thread and goes to the back end only to wait, so a ready socket costs no switch of thread. `io.run` lends the back end's actor to a body.
- An `IO` that made its own actor or threads (`IO.events()`, `IO.blocking()`) ends them with `io.runner.shutdown()`: its waits throw `shutdown`, it opens nothing more, and its sockets still close. `IO.events(on:)` leaves the actor to its owner.
- `Socket.Reader.lease()` gives the buffer that the kernel wrote, without a copy, and nil at the end; the buffer goes back to the ring when the lease is dropped. `Socket.Writer.write(_: inout Kernel.Lease)` sends a lease from its own memory, without a copy, from `threshold` bytes on (16 KiB by default); when it returns, the kernel no longer reads the lease. Only `IO.completion` lends buffers: on another back end `lease()` throws `ENOTSUP`, and `write` copies.
- On the completion back end a cancelled read is safe, since the caller's memory is never lent to the kernel. When the kernel's buffers run out, a read takes its bytes from the socket itself, in order. Closing the reader gives its buffers back at once, also while the writer still writes. Every socket keeps its actor alive.
- On Windows the package is empty.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/socket", branch: "main")`
- `.product(name: "Socket", package: "socket")` and `.product(name: "Socket Event", package: "socket")`, with the trait `Event`

## Products

- `Socket` (library)
- `Socket Blocking` (library)
- `Socket Completion` (library)
- `Socket Event` (library)
- `Socket IP Address` (library)

## Traits

- `Blocking`: Socket Blocking: IO.blocking(), sockets that wait on a thread per waiting call
- `Completion`: Socket Completion: IO.completion(), sockets over io_uring on Linux, with leases of the kernel's own buffers
- `Event`: Socket Event: IO.events(), sockets that wait for readiness on Kernel.Event.Actor (kqueue, epoll)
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
- `Socket.Capabilities` (struct)
- `Socket.Connection` (typealias)
- `Socket.Datagram` (struct)
- `Socket.Endpoint` (struct)
- `Socket.Failure` (typealias)
- `Socket.Handle` (struct)
- `Socket.Listener` (struct)
- `Socket.Reader` (struct)
- `Socket.Writer` (struct)
