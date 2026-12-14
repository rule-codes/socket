#if Completion && os(Linux)
    import IO
    import Kernel
    import Span
    import Testing
    import Thread_Completion

    @testable import Socket_Completion

    extension Socket.Completion.Test {
        @Test
        func `refused completion connect completes readiness through typed SO_ERROR`() async {
            let io: IO<Socket.Capabilities>
            do throws(Socket.Error) {
                io = try await .completion()
            } catch {
                Issue.record("Owned completion factory unavailable: \(error)")
                return
            }

            let port: UInt16
            do throws(Socket.Error) {
                let listener = try await Socket.TCP.Listener.bound(
                    to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: 0),
                    io: io
                )
                port = try await listener.port()
            } catch {
                Issue.record("Reactive listener setup failed: \(error)")
                await io.runner.shutdown()
                return
            }

            let descriptor: POSIX.Kernel.Socket.Descriptor
            do throws(POSIX.Kernel.Socket.Error) {
                descriptor = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
            } catch {
                Issue.record("Socket creation failed: \(error)")
                await io.runner.shutdown()
                return
            }
            do throws(Socket.Error) {
                try Socket.Event.prepare(descriptor)
            } catch {
                Issue.record("Preparation failed: \(error)")
                await io.runner.shutdown()
                return
            }
            let address = POSIX.Kernel.Socket.Address.IPv4.loopback(port: port)

            do throws(POSIX.Kernel.Socket.Error) {
                try ISO.`9945`.Kernel.Socket.Connect.connect(
                    descriptor,
                    address: address.storage,
                    length: POSIX.Kernel.Socket.Address.IPv4.size
                )
                Issue.record(
                    "A non-blocking connection to the closed local port completed without refusal."
                )
            } catch {
                #expect(error.code.isInProgress || error.code.isInterrupted)
                do throws(POSIX.Kernel.Completion.Failure) {
                    guard let actor = io.runner.actor as? POSIX.Kernel.Completion.Actor else {
                        Issue.record("The completion factory runs no completion actor.")
                        await io.runner.shutdown()
                        return
                    }
                    let event = try await actor.submit(.readiness(events: .write), on: descriptor) {
                        event throws(POSIX.Kernel.Completion.Failure) in event
                    }
                    #expect(event.result.isSuccess)
                } catch {
                    Issue.record("Write-readiness completion failed: \(error)")
                }
                do throws(POSIX.Kernel.Socket.Error) {
                    let pending = try ISO.`9945`.Kernel.Socket.getError(descriptor)
                    #expect(
                        pending != .posix(0),
                        "Write readiness alone is not connection success; SO_ERROR must carry the refusal."
                    )
                } catch {
                    Issue.record("SO_ERROR retrieval failed: \(error)")
                }
            }
            Socket.Event.close(consume descriptor)

            do throws(Socket.Error) {
                let connection = try await Socket.TCP.Connection.connect(
                    to: address,
                    io: io
                )
                await connection.close()
                Issue.record(
                    "The public completion-backed connect factory must surface the refused SO_ERROR."
                )
            } catch {
                guard case .platform(let code) = error else {
                    Issue.record("Expected a typed platform refusal, got \(error).")
                    await io.runner.shutdown()
                    return
                }
                #expect(code != .posix(0))
            }

            await io.runner.shutdown()
        }

        @Test
        func `completion read cancellation ends in the kernel before close and peer observes EOF`() async {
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

            let failures = await withTaskGroup(of: Socket.Error?.self, returning: [Socket.Error].self) { group in
                group.addTask {
                    do throws(Socket.Error) {
                        let connection = try await listener.accept(io: io)
                        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1, alignment: 1)
                        defer { unsafe buffer.deallocate() }
                        let eof = unsafe try await connection.read(into: buffer)
                        #expect(eof == 0, "Closing after cancelled read must deliver EOF to the peer.")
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
                        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1, alignment: 1)
                        defer { unsafe buffer.deallocate() }

                        unsafe withUnsafeCurrentTask { task in unsafe task?.cancel() }
                        do throws(Socket.Error) {
                            _ = unsafe try await connection.read(into: buffer)
                            Issue.record("Cancelled completion read must not remain enlisted.")
                        } catch {
                            #expect(error == .cancelled)
                        }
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
            for element in failures { Issue.record("Cancellation fixture failed: \(element)") }

            await io.runner.shutdown()
        }

        @Test
        func `deadline task drives completion read cancellation without adding timeout policy`() async {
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
            let started = Gate()

            let failures = await withTaskGroup(of: Socket.Error?.self, returning: [Socket.Error].self) { group in
                group.addTask {
                    do throws(Socket.Error) {
                        let connection = try await listener.accept(io: io)
                        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1, alignment: 1)
                        defer { unsafe buffer.deallocate() }
                        let eof = unsafe try await connection.read(into: buffer)
                        #expect(eof == 0)
                        await connection.close()
                        return nil
                    } catch {
                        return error
                    }
                }

                group.addTask {
                    let operation = Task { () -> Socket.Error? in
                        do throws(Socket.Error) {
                            let connection = try await Socket.TCP.Connection.connect(
                                to: POSIX.Kernel.Socket.Address.IPv4.loopback(port: port),
                                io: io
                            )
                            let buffer = UnsafeMutableRawBufferPointer.allocate(
                                byteCount: 1,
                                alignment: 1
                            )
                            defer { unsafe buffer.deallocate() }
                            await started.open()
                            do throws(Socket.Error) {
                                _ = unsafe try await connection.read(into: buffer)
                                await connection.close()
                                return nil
                            } catch {
                                await connection.close()
                                return error
                            }
                        } catch {
                            return error
                        }
                    }

                    await started.wait()
                    let deadline = Task { try await Task.sleep(for: .milliseconds(20)) }
                    _ = await deadline.result
                    operation.cancel()
                    let error = await operation.value
                    #expect(error == .cancelled)
                    return nil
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
            for element in failures { Issue.record("Deadline fixture failed: \(element)") }

            await io.runner.shutdown()
        }
    }
#endif
