# socket

Use this package when you want TCP or UDP over IPv4 or IPv6 from async Swift code without picking the waiting strategy at every call site. By default, IO.platform() waits for readiness (kqueue, epoll): in a load test on Linux, io_uring was slower.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/socket", branch: "main")`
- `.product(name: "Socket", package: "socket")`
- `.product(name: "Socket Blocking", package: "socket")`, which needs `traits: ["Blocking"]` on the `.package` line
- `.product(name: "Socket Completion", package: "socket")`, which needs `traits: ["Completion"]` on the `.package` line
- `.product(name: "Socket Event", package: "socket")`, which needs `traits: ["Event"]` on the `.package` line
- `.product(name: "Socket IP Address", package: "socket")`

## Products

- `Socket` (library)
- `Socket Blocking` (library)
- `Socket Completion` (library)
- `Socket Event` (library)
- `Socket IP Address` (library)

## Traits

- `Blocking`
- `Completion`
- `Event`
- `IPAddress`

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
- `Socket.Unreachable` (struct)
- `Socket.Unreachable.Attempt` (struct)
- `Socket.Writer` (struct)
