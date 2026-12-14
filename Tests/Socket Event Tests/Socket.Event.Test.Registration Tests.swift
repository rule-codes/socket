#if Event
    import IO
    import Kernel
    import Testing
    import Thread_Event

    @testable import Socket_Event

    extension Socket.Event.Test {
        @Test
        func `an echo registers each connection once and waits without a driver call`() async throws {
            let counts = Counts()
            let actor = POSIX.Kernel.Event.Actor(source: try Self.counting(counts))
            let io = IO<Socket.Capabilities>.events(on: actor)
            let listener = try await Socket.TCP.Listener.bound(
                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                io: io
            )
            let port = try await listener.port()
            let connections = 4
            let rounds = 16

            for _ in 0..<connections {
                try await withThrowingTaskGroup(of: Void.self) { group in
                    group.addTask {
                        let connection = try await listener.accept()
                        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 64, alignment: 1)
                        defer { unsafe buffer.deallocate() }
                        for _ in 0..<rounds {
                            let read = unsafe try await connection.read(into: buffer)
                            _ = unsafe try await connection.write(
                                from: UnsafeRawBufferPointer(rebasing: buffer[0..<read])
                            )
                        }
                        await connection.close()
                    }
                    group.addTask {
                        let connection = try await Socket.TCP.Connection.connect(
                            to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port),
                            io: io
                        )
                        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 64, alignment: 1)
                        defer { unsafe buffer.deallocate() }
                        for round in 0..<rounds {
                            unsafe buffer[0] = UInt8(truncatingIfNeeded: round)
                            _ = unsafe try await connection.write(
                                from: UnsafeRawBufferPointer(rebasing: buffer[0..<1])
                            )
                            let read = unsafe try await connection.read(into: buffer)
                            #expect(read == 1)
                            #expect(unsafe buffer[0] == UInt8(truncatingIfNeeded: round))
                        }
                        await connection.close()
                    }
                    try await group.waitForAll()
                }
            }

            let handles = 1 + 2 * connections
            #expect(counts.add.load(ordering: .relaxed) == handles, "One registration per handle.")
            #expect(counts.remove.load(ordering: .relaxed) == 2 * connections, "Close ends each registration.")
            #expect(counts.arm.load(ordering: .relaxed) == 0, "A wait arms nothing.")
            #expect(counts.modify.load(ordering: .relaxed) == 0, "A wait modifies nothing.")
            #expect(counts.poll.load(ordering: .relaxed) > 0, "The connections waited on the actor.")

            await actor.shutdown()
        }
    }
#endif
