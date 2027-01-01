#if Event && Blocking && !os(Windows)
    import Byte
    #if canImport(Glibc)
        import Glibc
    #endif
    import IO
    import Kernel
    import Socket
    import Socket_Blocking
    import Socket_Event
    import Stream
    import Stream_Test_Support
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Testing

    @Suite(.hang)
    struct `Socket.Listener Tests` {
        typealias Option = ISO.`9945`.Kernel.Socket.Option

        @Test
        func `a connection has no delay and is kept alive at both ends, and a peer that fails is passed over`() async throws {
            let live = try IO<Socket.Capabilities>.platform().capabilities
            let log = Socket.Capabilities.Log()
            let passed = Atomic(false)
            let io = try Socket.Capabilities.events(
                open: { descriptor, interest throws(Socket.Failure) in
                    do throws(Kernel.Socket.Error) {
                        let quick: Bool = try Option.get(descriptor, level: .tcp, name: .tcpNoDelay)
                        let kept: Bool = try Option.get(descriptor, level: .socket, name: .keepAlive)
                        log("\(quick) \(kept)")
                    } catch {
                        throw .right(.platform(error.code))
                    }
                    return try await live.open(descriptor, interest)
                },
                accept: { handle throws(Socket.Failure) in
                    let accepted = try await live.accept(handle)
                    guard passed.exchange(true, ordering: .relaxed) else {
                        return Socket.Accept.Result(descriptor: .invalid, address: accepted.address, length: accepted.length)
                    }
                    do throws(Kernel.Socket.Error) {
                        try Option.set(accepted.descriptor, level: .tcp, name: .tcpNoDelay, to: .disabled)
                        try Option.set(accepted.descriptor, level: .socket, name: .keepAlive, to: .disabled)
                    } catch {
                        throw .right(.platform(error.code))
                    }
                    return accepted
                }
            )
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let address = try #require(try listener.address)
            let lost = try await Socket.connect(to: address, io: io)
            let client = try await Socket.connect(to: address, io: io)
            let accepted = try await listener.accept()
            #expect(Array(log.entries.dropFirst()) == ["true true", "true true", "true true"])
            await accepted.connection.close()
            await lost.close()
            await client.close()
            await listener.close()
        }

        @Test(arguments: `Socket Tests`.Backend.allCases)
        func `an address is free again once its listener has closed, also after connections it ended first`(
            on backend: `Socket Tests`.Backend
        ) async throws {
            let io = try await backend.io
            for attempt in 1...5 {
                do {
                    try await `Socket.Listener Tests`.reopen(times: 20, io: io)
                    return
                } catch Socket.Failure.right(.platform(.EADDRINUSE)) where attempt < 5 {}
            }
        }

        static func reopen(times: Int, io: IO<Socket.Capabilities>) async throws {
            var address = Socket.Address.ipv4(.loopback(port: 0))
            for _ in 0..<times {
                let listener = try await Socket.Listener(on: address, io: io)
                address = try #require(try listener.address)
                var client = try await Socket.connect(to: address, io: io)
                let accepted = try await listener.accept()
                await accepted.connection.close()
                #expect(try await Stream.Laws.read(once: &client.reader, maximum: 1).bytes.isEmpty)
                await client.close()
                await listener.close()
            }
        }

        @Test(arguments: `Socket Tests`.Backend.allCases)
        func `a listener that is dropped lets go of its address`(on backend: `Socket Tests`.Backend) async throws {
            let io = try await backend.io
            func dropped() async throws -> Socket.Address {
                let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
                let address = try #require(try listener.address)
                let client = try await Socket.connect(to: address, io: io)
                let accepted = try await listener.accept()
                await client.close()
                await accepted.connection.close()
                return address
            }
            let address = try await dropped()
            while true {
                do throws(Socket.Failure) {
                    let next = try await Socket.Listener(on: address, io: io)
                    await next.close()
                    break
                } catch .right(.platform(.EADDRINUSE)) {
                    await Task {}.value
                }
            }
        }

        @Test(arguments: `Socket Tests`.Backend.allCases)
        func `a closed endpoint frees its address`(on backend: `Socket Tests`.Backend) async throws {
            let io = try await backend.io
            let one = try await Socket.Endpoint(on: .ipv4(.loopback(port: 0)), io: io)
            let address = try #require(try one.address)
            await one.close()
            let two = try await Socket.Endpoint(on: address, io: io)
            #expect(try two.address != nil)
        }

        #if canImport(Glibc)
            @Test
            func `a blocking wait with no descriptor left fails with the system's error`() async {
                await #expect(processExitsWith: .success) {
                    let failure = try await `Socket.Listener Tests`.readingWithNoDescriptorLeft()
                    precondition(failure == .right(.platform(.EMFILE)), "\(Swift.String(describing: failure))")
                }
            }

            @Test
            func `a second blocking wait needs no new descriptor, and a pair that gets none fails with the system's error`() async {
                await #expect(processExitsWith: .success) {
                    let io = IO<Socket.Capabilities>.blocking(timeout: .milliseconds(20))
                    var pair = try await Socket.pair(io: io)
                    await `Socket.Listener Tests`.expire(&pair.second.reader)
                    var limit = rlimit(rlim_cur: 0, rlim_max: 0)
                    let resource = __rlimit_resource_t(RLIMIT_NOFILE.rawValue)
                    precondition(unsafe getrlimit(resource, &limit) == 0)
                    limit.rlim_cur = 0
                    precondition(unsafe setrlimit(resource, &limit) == 0)
                    await `Socket.Listener Tests`.expire(&pair.second.reader)
                    do throws(Socket.Failure) {
                        _ = try await Socket.pair(io: io)
                        preconditionFailure("a pair needs descriptors")
                    } catch {
                        precondition(error == .right(.platform(.EMFILE)))
                    }
                }
            }

            static func expire(_ reader: inout Socket.Reader) async {
                do throws(Socket.Failure) {
                    _ = try await Stream.Laws.read(once: &reader, maximum: 1)
                    preconditionFailure("nothing was written")
                } catch {
                    precondition(error == .left(.timeout), "\(error)")
                }
            }

            static func readingWithNoDescriptorLeft() async throws(Socket.Failure) -> Socket.Failure? {
                var pair = try await Socket.pair(io: .blocking())
                var limit = rlimit(rlim_cur: 0, rlim_max: 0)
                let resource = __rlimit_resource_t(RLIMIT_NOFILE.rawValue)
                precondition(unsafe getrlimit(resource, &limit) == 0)
                var none = limit
                none.rlim_cur = 0
                precondition(unsafe setrlimit(resource, &none) == 0)
                defer { precondition(unsafe setrlimit(resource, &limit) == 0) }
                let buffer = UnsafeMutableBufferPointer<Byte>.allocate(capacity: 1)
                defer { unsafe buffer.deallocate() }
                var output = unsafe OutputSpan(buffer: buffer, initializedCount: 0)
                do throws(Socket.Failure) {
                    _ = try await pair.second.reader.read(into: &output)
                    return nil
                } catch {
                    return error
                }
            }
        #endif
    }
#endif
