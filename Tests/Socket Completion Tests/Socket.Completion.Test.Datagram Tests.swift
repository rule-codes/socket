#if Completion && os(Linux)
    import IO
    import Kernel
    import Span
    import Testing
    import Thread_Completion

    @testable import Socket
    @testable import Socket_Completion

    extension Socket.Completion.Test {
        @Test
        func `completion UDP preserves payload and exact sender identity`() async {
            let io: IO<Socket.Capabilities>
            do throws(Socket.Error) {
                io = try await .completion()
            } catch {
                Issue.record("Owned completion factory unavailable: \(error)")
                return
            }

            do throws(Socket.Error) {
                let server = try await Socket.UDP.Endpoint.bound(
                    to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                    io: io
                )
                let client = try await Socket.UDP.Endpoint.bound(
                    to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                    io: io
                )
                let serverPort = try server.port()
                let clientPort = try client.port()
                let payload: [UInt8] = [0xd1, 0x5c, 0x0f, 0xfe]

                let send = UnsafeMutableRawBufferPointer.allocate(
                    byteCount: payload.count,
                    alignment: 1
                )
                defer { unsafe send.deallocate() }
                for (index, byte) in payload.enumerated() {
                    unsafe send[index] = byte
                }
                let sent = unsafe try await client.send(
                    UnsafeRawBufferPointer(send),
                    to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: serverPort)
                )
                #expect(sent == payload.count)

                let receive = UnsafeMutableRawBufferPointer.allocate(byteCount: 64, alignment: 1)
                defer { unsafe receive.deallocate() }
                let result = unsafe try await server.receive(into: receive)
                #expect(result.count == payload.count)
                #expect(result.peer.family == .inet)
                #expect(result.peer._port == clientPort)
                for index in (0..<result.count) {
                    #expect(unsafe receive[index] == payload[index])
                }

                await server.close()
                await client.close()
            } catch {
                Issue.record("Datagram fixture failed: \(error)")
            }

            await io.runner.shutdown()
        }
    }
#endif
