#if Blocking
    import Kernel
    import Kernel_Event
    import Socket
    import Async_Lifecycle
    import Either
    import Thread

    extension Socket.Blocking {

        actor Waiter {
            #if os(Windows)
                nonisolated let wakeup: Wait
                private let kernel: Wait
            #else
                nonisolated let wakeup: Kernel.Wakeup.Channel
                private let kernel: Kernel.Event.Wait
            #endif
            nonisolated private let executor = Thread::Thread.Executor(mode: .serial)

            init() throws(Socket.Failure) {
                #if os(Windows)
                    let kernel = try Wait()
                    self.wakeup = kernel
                    self.kernel = kernel
                #else
                    do throws(Kernel.Event.Driver.Error) {
                        let kernel = try Kernel.Event.Wait()
                        self.wakeup = kernel.wakeup
                        self.kernel = kernel
                    } catch {
                        throw Socket.Failure(error)
                    }
                #endif
            }
        }
    }

    extension Socket.Blocking.Waiter {

        nonisolated var unownedExecutor: UnownedSerialExecutor {
            unsafe executor.asUnownedSerialExecutor()
        }

        func wait(
            for interest: Socket.Interest,
            on resource: Socket.Blocking,
            until deadline: Clock.Continuous.Deadline?,
            while waiters: Socket.Blocking.Waiters
        ) async throws(Socket.Failure) {
            while true {
                guard !Task.isCancelled else { throw .left(.cancelled) }
                guard waiters.isOpen else { throw .left(.shutdown) }
                let outcome = await withTaskCancellationHandler {
                    poll(for: interest, on: resource.descriptor, until: deadline)
                } onCancel: {
                    wakeup.wake()
                }
                switch outcome {
                case .success(.ready): return
                case .success(.expired): throw .left(.timeout)
                case .success(.woken): continue
                case .failure(let error): throw error
                }
            }
        }

        #if os(Windows)
            private func poll(
                for interest: Socket.Interest,
                on descriptor: borrowing Kernel.Socket.Descriptor,
                until deadline: Clock.Continuous.Deadline?
            ) -> Result<Socket.Blocking.Wait.Outcome, Socket.Failure> {
                do throws(Socket.Failure) {
                    return .success(try kernel.wait(for: interest, on: descriptor, until: deadline))
                } catch {
                    return .failure(error)
                }
            }
        #else
            private func poll(
                for interest: Socket.Interest,
                on descriptor: borrowing Kernel.Socket.Descriptor,
                until deadline: Clock.Continuous.Deadline?
            ) -> Result<Kernel.Event.Wait.Outcome, Socket.Failure> {
                do throws(Kernel.Event.Driver.Error) {
                    return .success(try kernel.wait(for: interest, on: descriptor, until: deadline))
                } catch {
                    return .failure(Socket.Failure(error))
                }
            }
        #endif
    }

    #if !os(Windows)
        extension Either where Left == Async.Lifecycle.Error, Right == Kernel.Event.Error {

            fileprivate init(_ error: Kernel.Event.Driver.Error) {
                self =
                    switch error {
                    case .platform(let code): .right(.platform(code))
                    case .invalidDescriptor: .right(.invalidDescriptor)
                    case .notRegistered: .right(.notRegistered)
                    case .unsupportedPlatform: .right(.platform(.ENOTSUP))
                    }
            }
        }
    #endif
#endif
