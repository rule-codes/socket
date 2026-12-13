#if Blocking
    public import IO
    public import Socket
    public import Thread
    internal import Synchronization

    extension IO where Capabilities == Socket.Capabilities {

        public static func blocking(timeout: Duration? = nil) -> IO<Socket.Capabilities> {
            blocking(actor: _shared.next(), timeout: timeout)
        }

        public static func blocking(
            on executor: Thread::Thread.Executor,
            timeout: Duration? = nil
        ) -> IO<Socket.Capabilities> {
            blocking(actor: Socket.Blocking(executor: executor), timeout: timeout)
        }

        private static func blocking(
            actor: Socket.Blocking,
            timeout: Duration?
        ) -> IO<Socket.Capabilities> {
            let deadline: @Sendable () -> Clock.Continuous.Deadline? = {
                timeout.map { .after($0, from: Clock.Continuous.now) }
            }
            let capabilities = Socket.Capabilities(
                read: { fd, buffer throws(Socket.Error) -> Cardinal in
                    try await actor.read(from: fd, into: &buffer, until: deadline())
                },
                write: { fd, buffer throws(Socket.Error) -> Cardinal in
                    try await actor.write(to: fd, from: buffer, until: deadline())
                },
                close: { fd in
                    await actor.close(consume fd)
                },
                accept: { fd throws(Socket.Error) in
                    try await actor.accept(on: fd, until: deadline())
                },
                connect: { fd, address, length throws(Socket.Error) in
                    try await actor.connect(fd, to: address, length: length, until: deadline())
                },
                send: { fd, buffer, address, length throws(Socket.Error) -> Cardinal in
                    try await actor.send(on: fd, from: buffer, to: address, length: length, until: deadline())
                },
                receive: { fd, buffer throws(Socket.Error) in
                    try await actor.receive(on: fd, into: &buffer, until: deadline())
                }
            )
            let runner = Self.Runner(
                actor: actor,
                shutdown: {

                }
            )
            return IO(capabilities: capabilities, runner: runner)
        }
    }

    extension Socket.Blocking {

        fileprivate final class Shared: Sendable {

            let executors: Thread::Thread.Executor.Sharded

            // swift-linter:disable:next lock without reason
            // REASON: the shared pool makes one actor per executor thread on first use, from any task; the map is read and filled once per IO.blocking(), never while a wait runs.
            let actors: Mutex<[ObjectIdentifier: Socket.Blocking]>

            init() {
                self.executors = .init()
                self.actors = Mutex([:])
            }
        }
    }

    extension Socket.Blocking.Shared {

        func next() -> Socket.Blocking {
            let executor = executors.next()
            return actors.withLock { actors in
                let key = ObjectIdentifier(executor)
                if let actor = actors[key] { return actor }
                let actor = Socket.Blocking(executor: executor)
                actors[key] = actor
                return actor
            }
        }
    }

    private let _shared = Socket.Blocking.Shared()
#endif
