#if Blocking
    public import IO
    public import Socket
    public import Thread

    extension IO where Capabilities == Socket.Capabilities {

        public static func blocking() -> IO<Socket.Capabilities> {
            blocking(on: _sharedExecutors.next())
        }

        public static func blocking(on executor: Thread::Thread.Executor) -> IO<Socket.Capabilities> {
            let actor = Thread::Thread.Actor(executor: executor)
            let capabilities = Socket.Capabilities(
                read: { fd, buffer throws(Socket.Error) -> Cardinal in
                    try await actor.read(from: fd, into: &buffer)
                },
                write: { fd, buffer throws(Socket.Error) -> Cardinal in
                    try await actor.write(to: fd, from: buffer)
                },
                close: { fd in
                    await actor.close(consume fd)
                },
                accept: { fd throws(Socket.Error) in
                    try await actor.accept(on: fd)
                },
                connect: { fd, address, length throws(Socket.Error) in
                    try await actor.connect(fd, to: address, length: length)
                },
                send: { fd, buffer, address, length throws(Socket.Error) -> Cardinal in
                    try await actor.send(on: fd, from: buffer, to: address, length: length)
                },
                receive: { fd, buffer throws(Socket.Error) in
                    try await actor.receive(on: fd, into: &buffer)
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

    private let _sharedExecutors: Thread::Thread.Executor.Sharded = .init()
#endif
