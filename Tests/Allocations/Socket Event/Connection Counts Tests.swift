#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import IO
    import Kernel
    import Socket_Event
    import Span
    import Testing

    extension Allocations {

        static func pair(
            _ body: (borrowing Socket.TCP.Connection, borrowing Socket.TCP.Connection) async throws(Socket.Error) -> Void
        ) async throws(Socket.Error) {
            let io: IO<Socket.Capabilities>
            do throws(POSIX.Kernel.Event.Failure) {
                io = try IO<Socket.Capabilities>.events()
            } catch {
                throw .ioShutdown
            }
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            let client = try await Socket.TCP.Connection.connect(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: try await listener.port()),
                io: io
            )
            let server = try await listener.accept()
            try await body(client, server)
            await client.close()
            await server.close()
            await io.runner.shutdown()
        }

        @Test
        func `Connection.read reads ready bytes without an allocation`() async throws {
            let bytes = UnsafeMutableRawBufferPointer.allocate(byteCount: 256, alignment: 1)
            defer { unsafe bytes.deallocate() }
            unsafe bytes.initializeMemory(as: UInt8.self, repeating: 7)
            try await Self.pair { client, server throws(Socket.Error) in
                _ = try await client.write(from: unsafe Span<Byte>(_unsafeBytes: UnsafeRawBufferPointer(bytes)))
                let one = unsafe UnsafeMutableBufferPointer<Byte>(
                    start: bytes.baseAddress!.assumingMemoryBound(to: Byte.self),
                    count: 1
                )
                await Self.record("Socket.TCP.Connection.read(into:)", expected: 0) {
                    var output = unsafe Span<Byte>.Output(buffer: one, initializedCount: 0)
                    do throws(Socket.Error) {
                        Benchmark.consume(try await server.read(into: &output))
                    } catch {}
                }
            }
        }

        @Test
        func `Connection.write writes into free buffer space without an allocation`() async throws {
            let bytes = UnsafeMutableRawBufferPointer.allocate(byteCount: 1, alignment: 1)
            defer { unsafe bytes.deallocate() }
            unsafe bytes.initializeMemory(as: UInt8.self, repeating: 7)
            try await Self.pair { client, _ throws(Socket.Error) in
                await Self.record("Socket.TCP.Connection.write(from:)", expected: 0) {
                    do throws(Socket.Error) {
                        Benchmark.consume(
                            try await client.write(from: unsafe Span<Byte>(_unsafeBytes: UnsafeRawBufferPointer(bytes)))
                        )
                    } catch {}
                }
            }
        }
    }
#endif
