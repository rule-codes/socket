#if Blocking
    internal import Kernel
    internal import Socket
    internal import Span
    internal import Thread

    extension Socket {

        internal actor Blocking {

            nonisolated internal let executor: Thread::Thread.Executor

            internal var waiting: Waiting?

            internal var partner: Socket.Blocking?

            internal init(executor: Thread::Thread.Executor) {
                self.executor = executor
                self.waiting = nil
                self.partner = nil
            }
        }
    }

    extension Socket.Blocking {

        internal func writer() -> Socket.Blocking {
            if let partner { return partner }
            let created = Socket.Blocking(executor: Thread::Thread.Executor(mode: .serial))
            partner = created
            return created
        }
    }

    extension Socket.Blocking {

        nonisolated internal var unownedExecutor: UnownedSerialExecutor {
            unsafe executor.asUnownedSerialExecutor()
        }
    }

    extension Socket.Blocking {

        internal func read(
            from descriptor: borrowing POSIX.Kernel.Descriptor,
            into output: inout Span<Byte>.Output,
            until deadline: Clock.Continuous.Deadline?
        ) async throws(Socket.Error) -> Cardinal {
            while true {
                try await wait(on: descriptor, interest: .read, until: deadline)
                do throws(POSIX.Kernel.IO.Read.Error) {
                    return try POSIX.Kernel.IO.Read.read(descriptor, into: &output)
                } catch .blocking(.wouldBlock) {
                    continue
                } catch {
                    throw Socket.Error(error)
                }
            }
        }

        internal func write(
            to descriptor: borrowing POSIX.Kernel.Descriptor,
            from bytes: Span<Byte>,
            until deadline: Clock.Continuous.Deadline?
        ) async throws(Socket.Error) -> Cardinal {
            while true {
                try await wait(on: descriptor, interest: .write, until: deadline)
                do throws(POSIX.Kernel.IO.Write.Error) {
                    return try POSIX.Kernel.IO.Write.write(descriptor, from: bytes)
                } catch .blocking(.wouldBlock) {
                    continue
                } catch {
                    throw Socket.Error(error)
                }
            }
        }

        internal func close(_ handle: consuming Socket.Handle) {
            Socket.Event.close(handle.descriptor)
        }

        internal func accept(
            on descriptor: borrowing POSIX.Kernel.Descriptor,
            until deadline: Clock.Continuous.Deadline?
        ) async throws(Socket.Error) -> Socket.Accepted {
            while true {
                try await wait(on: descriptor, interest: .read, until: deadline)
                if let result = try Socket.Event.accept(descriptor) { return result }
            }
        }

        internal func connect(
            _ handle: borrowing Socket.Handle,
            to address: POSIX.Kernel.Socket.Address.Storage,
            length: POSIX.Kernel.Socket.Address.Length,
            until deadline: Clock.Continuous.Deadline?
        ) async throws(Socket.Error) {
            try await Socket.TCP.Connection.connect(
                handle,
                to: address,
                length: length,
                ready: { handle, interest throws(Socket.Error) in
                    try await self.wait(on: handle.descriptor, interest: interest, until: deadline)
                }
            )
        }

        internal func send(
            on descriptor: borrowing POSIX.Kernel.Descriptor,
            from bytes: Span<Byte>,
            to address: POSIX.Kernel.Socket.Address.Storage,
            length: POSIX.Kernel.Socket.Address.Length,
            until deadline: Clock.Continuous.Deadline?
        ) async throws(Socket.Error) -> Cardinal {
            while true {
                try await wait(on: descriptor, interest: .write, until: deadline)
                do throws(POSIX.Kernel.Socket.Error) {
                    return try POSIX.Kernel.Socket.Send.to(
                        descriptor,
                        from: bytes,
                        address: address,
                        addressLength: length
                    )
                } catch  where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                    continue
                } catch {
                    throw Socket.Error(error)
                }
            }
        }

        internal func receive(
            on descriptor: borrowing POSIX.Kernel.Descriptor,
            into output: inout Span<Byte>.Output,
            until deadline: Clock.Continuous.Deadline?
        ) async throws(Socket.Error) -> (
            count: Cardinal, peer: POSIX.Kernel.Socket.Address.Storage, length: POSIX.Kernel.Socket.Address.Length
        ) {
            while true {
                try await wait(on: descriptor, interest: .read, until: deadline)
                do throws(POSIX.Kernel.Socket.Error) {
                    let result = try POSIX.Kernel.Socket.Receive.from(descriptor, into: &output)
                    return (count: result.count, peer: result.address, length: result.addressLength)
                } catch  where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                    continue
                } catch {
                    throw Socket.Error(error)
                }
            }
        }
    }

    extension Socket.Blocking {

        internal func wait(
            on descriptor: borrowing POSIX.Kernel.Descriptor,
            interest: POSIX.Kernel.Event.Interest,
            until deadline: Clock.Continuous.Deadline?
        ) async throws(Socket.Error) {
            assert(
                executor.isIsolatingCurrentContext() != false,
                "Socket.Blocking waits on a thread that is not its executor's: the wait would hold a thread of the cooperative pool"
            )
            let wakeup = try channel()
            while true {
                if Task.isCancelled { throw .cancelled }
                let outcome = await withTaskCancellationHandler {
                    poll(descriptor, interest: interest, until: deadline)
                } onCancel: {
                    wakeup.wake()
                }
                switch outcome {
                case .success(.ready):
                    return

                case .success(.expired):
                    throw .timeout

                case .success(.woken):
                    continue

                case .failure(let error):
                    throw Socket.Error(error)
                }
            }
        }

        private func channel() throws(Socket.Error) -> POSIX.Kernel.Wakeup.Channel {
            if let waiting { return waiting.wait.wakeup }
            do throws(POSIX.Kernel.Event.Driver.Error) {
                let created = try Waiting()
                waiting = created
                return created.wait.wakeup
            } catch {
                throw Socket.Error(error)
            }
        }

        private func poll(
            _ descriptor: borrowing POSIX.Kernel.Descriptor,
            interest: POSIX.Kernel.Event.Interest,
            until deadline: Clock.Continuous.Deadline?
        ) -> Result<POSIX.Kernel.Event.Wait.Outcome, POSIX.Kernel.Event.Driver.Error> {
            guard let waiting else { return .failure(.notRegistered) }
            do throws(POSIX.Kernel.Event.Driver.Error) {
                return .success(try waiting.wait.wait(for: interest, on: descriptor, until: deadline))
            } catch {
                return .failure(error)
            }
        }
    }
#endif
