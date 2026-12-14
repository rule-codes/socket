#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import IO
    import Kernel
    import Socket_Completion
    import Span
    import Testing
    import Thread_Completion

    extension Allocations {

        @Test
        func `Connection.receive gives a lease of the kernel's buffer without an allocation`() async throws {
            let io = try await IO<Socket.Capabilities>.completion()
            let actor = try #require(io.runner.actor as? POSIX.Kernel.Completion.Actor)
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            let client = try await Socket.TCP.Connection.connect(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: try await listener.port()),
                io: io
            )
            let server = try await listener.accept()
            let bytes = UnsafeMutableRawBufferPointer.allocate(byteCount: 1, alignment: 1)
            defer { unsafe bytes.deallocate() }
            unsafe bytes.initializeMemory(as: UInt8.self, repeating: 7)
            for _ in 0..<2 {
                _ = try await client.write(from: unsafe Span<Byte>(_unsafeBytes: UnsafeRawBufferPointer(bytes)))
                _ = try await server.receive()
            }
            _ = try await client.write(from: unsafe Span<Byte>(_unsafeBytes: UnsafeRawBufferPointer(bytes)))
            await Self.record("Socket.TCP.Connection.receive()", expected: 0) {
                await withTaskExecutorPreference(actor.executor) {
                    do throws(Socket.Error) {
                        switch try await server.receive() {
                        case .some(let lease): Benchmark.consume(lease.count)
                        case .none: break
                        }
                    } catch {}
                }
            }
            await client.close()
            await server.close()
            await io.runner.shutdown()
        }
    }
#endif
