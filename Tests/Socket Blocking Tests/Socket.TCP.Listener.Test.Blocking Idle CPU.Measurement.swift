#if Blocking
    #if os(macOS)

        import IO
        import Kernel
        import Socket_Blocking
        import Synchronization

        extension Socket.TCP.Listener.Test.`Blocking Idle CPU` {
            final class Measurement: Sendable {
                fileprivate let samples = Mutex<
                    (
                        before: (instant: Clock.CPU.Thread.Instant, thread: POSIX.Kernel.Thread.ID)?,
                        after: (instant: Clock.CPU.Thread.Instant, thread: POSIX.Kernel.Thread.ID)?
                    )
                >((nil, nil))
            }
        }

        extension Socket.TCP.Listener.Test.`Blocking Idle CPU`.Measurement {

            var record: Record { Record(measurement: self) }

            var wrap: Wrap { Wrap(measurement: self) }

            func snapshot() -> (
                before: (instant: Clock.CPU.Thread.Instant, thread: POSIX.Kernel.Thread.ID)?,
                after: (instant: Clock.CPU.Thread.Instant, thread: POSIX.Kernel.Thread.ID)?
            ) {
                samples.withLock { $0 }
            }
        }

        extension Socket.TCP.Listener.Test.`Blocking Idle CPU`.Measurement {
            struct Record: Sendable {
                fileprivate let measurement: Socket.TCP.Listener.Test.`Blocking Idle CPU`.Measurement
            }

            struct Wrap: Sendable {
                fileprivate let measurement: Socket.TCP.Listener.Test.`Blocking Idle CPU`.Measurement
            }
        }

        extension Socket.TCP.Listener.Test.`Blocking Idle CPU`.Measurement.Record {

            func before() {
                measurement.samples.withLock { samples in
                    samples.before = (Clock.CPU.Thread.now(), POSIX.Kernel.Thread.ID.current)
                }
            }

            func after() {
                measurement.samples.withLock { samples in
                    samples.after = (Clock.CPU.Thread.now(), POSIX.Kernel.Thread.ID.current)
                }
            }
        }

        extension Socket.TCP.Listener.Test.`Blocking Idle CPU`.Measurement.Wrap {
            func listener(wrapping inner: IO<Socket.Capabilities>) -> IO<Socket.Capabilities> {
                let measurement = measurement
                let capabilities = Socket.Capabilities(
                    open: inner.capabilities.open,
                    read: inner.capabilities.read,
                    write: inner.capabilities.write,
                    close: inner.capabilities.close,
                    accept: { handle throws(Socket.Error) in
                        measurement.record.before()
                        let result = try await inner.accept(on: handle)
                        measurement.record.after()
                        return result
                    },
                    connect: inner.capabilities.connect,
                    send: inner.capabilities.send,
                    receive: inner.capabilities.receive
                )
                return IO(capabilities: capabilities, runner: inner.runner)
            }
        }

    #endif
#endif
