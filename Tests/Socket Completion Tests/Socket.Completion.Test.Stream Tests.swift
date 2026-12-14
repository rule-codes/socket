#if Completion && os(Linux)
    import IO
    import Kernel
    import Span
    import Testing
    import Thread_Completion

    @testable import Socket_Completion

    extension Socket.Completion.Test {
        @Test
        func `IPv4 completion connect preserves partial write counts and all bytes through EOF`() async {
            let io: IO<Socket.Capabilities>
            do throws(Socket.Error) {
                io = try await .completion()
            } catch {
                Issue.record("Owned completion factory unavailable: \(error)")
                return
            }

            let listener: Socket.TCP.Listener
            let port: UInt16
            do throws(Socket.Error) {
                listener = try await Socket.TCP.Listener.bound(
                    to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                    io: io
                )
                port = try await listener.port()
            } catch {
                Issue.record("Reactive listener setup failed: \(error)")
                await io.runner.shutdown()
                return
            }
            let gate = Gate()
            let count = 8 * 1_024 * 1_024

            let failures = await withTaskGroup(of: Socket.Error?.self, returning: [Socket.Error].self) { group in
                group.addTask {
                    do throws(Socket.Error) {
                        let connection = try await listener.accept(io: io)
                        await gate.wait()

                        let buffer = UnsafeMutableRawBufferPointer.allocate(
                            byteCount: 64 * 1_024,
                            alignment: 1
                        )
                        defer { unsafe buffer.deallocate() }

                        var received = 0
                        while received < count {
                            let read = unsafe try await connection.read(into: buffer)
                            #expect(read > 0)
                            for index in (0..<read) {
                                #expect(
                                    unsafe buffer[index] == UInt8(truncatingIfNeeded: received + index)
                                )
                            }
                            received += read
                        }

                        let eof = unsafe try await connection.read(into: buffer)
                        #expect(eof == 0)
                        #expect(received == count)
                        await connection.close()
                        return nil
                    } catch {
                        return error
                    }
                }

                group.addTask {
                    do throws(Socket.Error) {
                        let connection = try await Socket.TCP.Connection.connect(
                            to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port),
                            io: io
                        )
                        do throws(POSIX.Kernel.Socket.Error) {
                            try ISO.`9945`.Kernel.Socket.Option.set(
                                connection.handle.descriptor,
                                level: .socket,
                                name: .sendBuffer,
                                value: 4_096
                            )
                        } catch {
                            throw Socket.Error(error)
                        }

                        let buffer = UnsafeMutableRawBufferPointer.allocate(
                            byteCount: count,
                            alignment: 1
                        )
                        defer { unsafe buffer.deallocate() }
                        for index in (0..<count) {
                            unsafe buffer[index] = UInt8(truncatingIfNeeded: index)
                        }

                        let first = unsafe try await connection.write(
                            from: UnsafeRawBufferPointer(buffer)
                        )
                        #expect(first > 0)
                        #expect(
                            first < count,
                            "A constrained non-blocking send buffer must expose a partial write."
                        )

                        await gate.open()
                        var written = first
                        while written < count {
                            let remaining = unsafe UnsafeRawBufferPointer(
                                start: buffer.baseAddress!.advanced(by: written),
                                count: count - written
                            )
                            let next = unsafe try await connection.write(from: remaining)
                            #expect(next > 0)
                            written += next
                        }
                        #expect(written == count)

                        try connection.shutdown(how: .write)
                        await connection.close()
                        return nil
                    } catch {
                        await gate.open()
                        return error
                    }
                }

                var failures: [Socket.Error] = []
                for await failure in group {
                    if let failure {
                        failures.append(failure)
                        group.cancelAll()
                    }
                }
                return failures
            }
            for element in failures { Issue.record("IPv4 event stream fixture failed: \(element)") }

            await io.runner.shutdown()
        }

        @Test
        func `IPv6 completion connect reads writes and observes peer EOF`() async {
            let io: IO<Socket.Capabilities>
            do throws(Socket.Error) {
                io = try await .completion()
            } catch {
                Issue.record("Owned completion factory unavailable: \(error)")
                return
            }

            let listener: Socket.TCP.Listener
            let port: UInt16
            do throws(Socket.Error) {
                listener = try await Socket.TCP.Listener.bound(
                    to: POSIX.Kernel.Socket.Address.IPv6.loopback(port: 0),
                    io: io
                )
                port = try await listener.port()
            } catch {
                Issue.record("Reactive listener setup failed: \(error)")
                await io.runner.shutdown()
                return
            }
            let payload: [UInt8] = [0x20, 0x01, 0x0d, 0xb8, 0x06]

            let failures = await withTaskGroup(of: Socket.Error?.self, returning: [Socket.Error].self) { group in
                group.addTask {
                    do throws(Socket.Error) {
                        let connection = try await listener.accept(io: io)
                        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 64, alignment: 1)
                        defer { unsafe buffer.deallocate() }

                        var read = 0
                        while read < payload.count {
                            let remaining = unsafe UnsafeMutableRawBufferPointer(
                                start: buffer.baseAddress!.advanced(by: read),
                                count: payload.count - read
                            )
                            let next = unsafe try await connection.read(into: remaining)
                            #expect(next > 0)
                            read += next
                        }
                        let eof = unsafe try await connection.read(into: buffer)
                        #expect(eof == 0)

                        let echoed = unsafe try await connection.write(
                            from: UnsafeRawBufferPointer(start: buffer.baseAddress, count: read)
                        )
                        #expect(echoed == read)
                        try connection.shutdown(how: .write)
                        await connection.close()
                        return nil
                    } catch {
                        return error
                    }
                }

                group.addTask {
                    do throws(Socket.Error) {
                        let connection = try await Socket.TCP.Connection.connect(
                            to: POSIX.Kernel.Socket.Address.IPv6.loopback(port: port),
                            io: io
                        )
                        let write = UnsafeMutableRawBufferPointer.allocate(
                            byteCount: payload.count,
                            alignment: 1
                        )
                        defer { unsafe write.deallocate() }
                        for (index, byte) in payload.enumerated() {
                            unsafe write[index] = byte
                        }
                        let written = unsafe try await connection.write(
                            from: UnsafeRawBufferPointer(write)
                        )
                        #expect(written == payload.count)
                        try connection.shutdown(how: .write)

                        let read = UnsafeMutableRawBufferPointer.allocate(byteCount: 64, alignment: 1)
                        defer { unsafe read.deallocate() }
                        var echoed = 0
                        while echoed < payload.count {
                            let remaining = unsafe UnsafeMutableRawBufferPointer(
                                start: read.baseAddress!.advanced(by: echoed),
                                count: payload.count - echoed
                            )
                            let next = unsafe try await connection.read(into: remaining)
                            #expect(next > 0)
                            echoed += next
                        }
                        for index in payload.indices {
                            #expect(unsafe read[index] == payload[index])
                        }
                        let eof = unsafe try await connection.read(into: read)
                        #expect(eof == 0)
                        await connection.close()
                        return nil
                    } catch {
                        return error
                    }
                }

                var failures: [Socket.Error] = []
                for await failure in group {
                    if let failure {
                        failures.append(failure)
                        group.cancelAll()
                    }
                }
                return failures
            }
            for element in failures { Issue.record("IPv6 event stream fixture failed: \(element)") }

            await io.runner.shutdown()
        }
    }
#endif
