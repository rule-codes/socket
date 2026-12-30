# socket

Use this package when you want TCP or UDP over IPv4 or IPv6 from async Swift code without picking the waiting strategy at every call site. By default, IO.platform() waits for readiness (kqueue, epoll): in a load test on Linux, io_uring was slower.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €2,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/socket", branch: "main")`
- `.product(name: "Socket", package: "socket")`
- `.product(name: "Socket Blocking", package: "socket")`, which needs `traits: ["Blocking"]` on the `.package` line
- `.product(name: "Socket Completion", package: "socket")`, which needs `traits: ["Completion"]` on the `.package` line
- `.product(name: "Socket Event", package: "socket")`, which needs `traits: ["Event"]` on the `.package` line
- `.product(name: "Socket IP Address", package: "socket")`, which needs `traits: ["IPAddress"]` on the `.package` line

Module `Socket` here has the same name as the one of Kitura/BlueSocket, and no alias is known to build both into one app.

Module `Async` here has the same name as the one of vapor/core; to use both, write:

`.product(name: "Async", package: "core", moduleAliases: ["Async": "VaporAsync"])`

Module `Either` here has the same name as the one of pointfreeco/swift-prelude; to use both, write:

`.product(name: "Either", package: "swift-prelude", moduleAliases: ["Either": "PointFreeEither"])`

Module `IO` here has the same name as the one of Zewo/zewo, and no alias is known to build both into one app.

Module `Path` here has the same name as the one of mxcl/path.swift; to use both, write:

`.product(name: "Path", package: "path.swift", moduleAliases: ["Path": "MXPath"])`

Module `Path` here has the same name as the one of mxcl/swift-sh, and no alias is known to build both into one app.

Module `Storage` here has the same name as the one of supabase/supabase-swift; to use both, write:

`.product(name: "Storage", package: "supabase-swift", moduleAliases: ["Storage": "SupabaseStorage"])`

Module `Tagged` here has the same name as the one of pointfreeco/swift-tagged; to use both, write:

`.product(name: "Tagged", package: "swift-tagged", moduleAliases: ["Tagged": "PointFreeTagged"])`

Module `XML` here has the same name as the one of apple/swift-mmio, and no alias is known to build both into one app.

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
- `Socket.Accept` (enum)
- `Socket.Accept.Result` (typealias)
- `Socket.Accepted` (struct)
- `Socket.Address` (enum)
- `Socket.Capabilities` (struct)
- `Socket.Connection` (typealias)
- `Socket.Datagram` (struct)
- `Socket.Endpoint` (struct)
- `Socket.Error` (typealias)
- `Socket.Failure` (typealias)
- `Socket.Family` (typealias)
- `Socket.Handle` (struct)
- `Socket.Interest` (typealias)
- `Socket.Listener` (struct)
- `Socket.Reader` (struct)
- `Socket.Unreachable` (struct)
- `Socket.Unreachable.Attempt` (struct)
- `Socket.Writer` (struct)
