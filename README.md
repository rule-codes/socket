# socket

Use this package when you want TCP or UDP over IPv4 or IPv6 from async Swift code without picking the waiting strategy at every call site. Build an `IO<Socket.Capabilities>` once, then open sockets on it: `Socket.TCP.Listener` to accept connections, `Socket.TCP.Connection.connect(to:io:)` to dial out, and `Socket.UDP.Endpoint` for datagrams. If you want readiness or completion I/O for descriptors that aren't sockets, use the `Thread Event` and `Thread Completion` products of thread, which this package builds on.

## Laws

- Every socket the package opens or accepts is non-blocking. `io.open(_:)` makes a `Socket.Handle` of it: the descriptor together with the backend's state for it. Every operation takes the handle, and `io.close(_:)` consumes it. Use a handle only with the `IO` that opened it.
- The product `Socket Blocking`, under the trait `Blocking`, gives `IO.blocking()` and `IO.blocking(on:)`. The product `Socket Event`, under the trait `Event`, gives `IO.events()` and `IO.events(on:)`. The product `Socket` holds the socket types and takes neither backend.
- `IO.blocking()` runs every operation on one thread of a shared pool. `IO.blocking(on:)` uses the executor you give it. An operation that would block waits in `poll` on that thread, so a thread waiting in accept sleeps in the kernel instead of spinning.
- With `IO.events()` and `IO.events(on:)`, an operation that would block waits for readiness on the event actor and then tries again. Readiness itself is the event actor's own `wait(on:interest:)`. A connect that is in progress waits until the socket is writable and then reports the socket's pending error, if any.
- With an events `IO`, a cancelled task's read fails with `Socket.Error.cancelled`. A socket is registered with the event actor once, when its handle is opened, and a wait arms nothing. Close ends the registration and then closes the descriptor, so the peer sees end of file. The package adds no timeouts. A deadline is a task that cancels the operation.
- An `IO` made by `IO.events()` owns its event actor. Shutting it down can be repeated, makes every later open and every later wait fail with `Socket.Error.ioShutdown`, and still lets close release a handle. An `IO` made by `IO.events(on:)` leaves the actor to its owner, and its shutdown does nothing.
- `Socket.TCP.Listener.bound(to:io:backlog:)` opens a listener. Its handle lives as long as the listener. The `IO` decides how it waits. The backlog defaults to the system maximum.
- `Socket.TCP.Listener.accept(io:)` accepts through the listener's own `IO` and gives the connection the `IO` you pass, which may differ. A spurious wake-up with nothing to accept is retried.
- `io.run { actor in … }` lends the backend's actor to one body, so a loop of operations inside it runs on the backend's thread without a hop per operation. A body holds that thread: heavy work inside it stalls every other socket on the same `IO`.
- A connection reset by the peer is reported as `Socket.Error.connectionReset`. Every other system error keeps its code. Errors from closing a socket are ignored.
- Reads and writes return as soon as the kernel transfers anything, so a short count is normal and a read of 0 is end of file.
