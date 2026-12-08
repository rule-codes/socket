public import IO_Kernel
public import Kernel
public import Span
public import Thread

extension IO where Capabilities == Sockets.Capabilities {

    @inlinable
    public func read(
        from fd: borrowing Kernel::Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) async throws(Sockets.Error) -> Cardinal {
        try await capabilities.read(fd, &output)
    }

    @inlinable
    public func write(
        to fd: borrowing Kernel::Kernel.Descriptor,
        from bytes: Span<Byte>
    ) async throws(Sockets.Error) -> Cardinal {
        try await capabilities.write(fd, bytes)
    }

    @inlinable
    public func close(_ fd: consuming Kernel::Kernel.Descriptor) async {
        await capabilities.close(consume fd)
    }

    @inlinable
    public func accept(
        on fd: borrowing Kernel::Kernel.Descriptor
    ) async throws(Sockets.Error) -> ISO.`9945`.Kernel.Socket.Accept.Result {
        try await capabilities.accept(fd)
    }

    @inlinable
    public func connect(
        _ fd: borrowing Kernel::Kernel.Descriptor,
        to address: Kernel::Kernel.Socket.Address.Storage,
        length: Kernel::Kernel.Socket.Address.Length
    ) async throws(Sockets.Error) {
        try await capabilities.connect(fd, address, length)
    }

    @inlinable
    public func send(
        on fd: borrowing Kernel::Kernel.Descriptor,
        from bytes: Span<Byte>,
        to address: Kernel::Kernel.Socket.Address.Storage,
        length: Kernel::Kernel.Socket.Address.Length
    ) async throws(Sockets.Error) -> Cardinal {
        try await capabilities.send(fd, bytes, address, length)
    }

    @inlinable
    public func receive(
        on fd: borrowing Kernel::Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) async throws(Sockets.Error) -> (
        count: Cardinal, peer: Kernel::Kernel.Socket.Address.Storage, length: Kernel::Kernel.Socket.Address.Length
    ) {
        try await capabilities.receive(fd, &output)
    }
}

extension IO where Capabilities == Sockets.Capabilities {

    public static func blocking() -> IO<Sockets.Capabilities> {
        blocking(on: _sharedExecutors.next())
    }

    public static func blocking(on executor: Thread::Thread.Executor) -> IO<Sockets.Capabilities> {
        let actor = Thread::Thread.Actor(executor: executor)
        let capabilities = Sockets.Capabilities(
            read: { fd, buffer throws(Sockets.Error) -> Cardinal in
                try await actor.read(from: fd, into: &buffer)
            },
            write: { fd, buffer throws(Sockets.Error) -> Cardinal in
                try await actor.write(to: fd, from: buffer)
            },
            close: { fd in
                await actor.close(consume fd)
            },
            accept: { fd throws(Sockets.Error) in
                try await actor.accept(on: fd)
            },
            connect: { fd, address, length throws(Sockets.Error) in
                try await actor.connect(fd, to: address, length: length)
            },
            send: { fd, buffer, address, length throws(Sockets.Error) -> Cardinal in
                try await actor.send(on: fd, from: buffer, to: address, length: length)
            },
            receive: { fd, buffer throws(Sockets.Error) in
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

extension IO where Capabilities == Sockets.Capabilities {

    public static func events(
        on actor: Kernel::Kernel.Event.Actor
    ) -> IO<Sockets.Capabilities> {
        let capabilities = Sockets.Capabilities(
            read: { descriptor, buffer throws(Sockets.Error) -> Cardinal in
                do throws(Kernel::Kernel.Event.Failure) {
                    return try await actor.read(from: descriptor, into: &buffer)
                } catch {
                    throw Sockets.Error(error)
                }
            },
            write: { descriptor, buffer throws(Sockets.Error) -> Cardinal in
                do throws(Kernel::Kernel.Event.Failure) {
                    return try await actor.write(to: descriptor, from: buffer)
                } catch {
                    throw Sockets.Error(error)
                }
            },
            close: { descriptor in
                await actor.close(consume descriptor)
            },
            accept: { descriptor throws(Sockets.Error) in
                try await actor.accept(on: descriptor)
            },
            connect: { descriptor, address, length throws(Sockets.Error) in
                try await Sockets.TCP.Connection.connect(
                    descriptor,
                    to: address,
                    length: length,
                    ready: { descriptor, interest throws(Sockets.Error) in
                        do throws(Kernel::Kernel.Event.Failure) {
                            try await actor.wait(on: descriptor, interest: interest)
                        } catch {
                            throw Sockets.Error(error)
                        }
                    }
                )
            },
            send: { descriptor, buffer, address, length throws(Sockets.Error) -> Cardinal in
                do throws(Kernel::Kernel.Event.Failure) {
                    return try await actor.send(
                        on: descriptor,
                        from: buffer,
                        to: address,
                        length: length
                    )
                } catch {
                    throw Sockets.Error(error)
                }
            },
            receive: { descriptor, buffer throws(Sockets.Error) in
                do throws(Kernel::Kernel.Event.Failure) {
                    return try await actor.receive(on: descriptor, into: &buffer)
                } catch {
                    throw Sockets.Error(error)
                }
            }
        )
        let runner = Self.Runner(
            actor: actor,
            shutdown: {

            }
        )
        return IO(capabilities: capabilities, runner: runner)
    }

    public static func events() throws(Kernel::Kernel.Event.Failure) -> IO<Sockets.Capabilities> {
        let actor = try Kernel::Kernel.Event.Actor()
        let owner = Sockets.Event.Owner(actor)
        let capabilities = Sockets.Capabilities(
            read: { descriptor, buffer throws(Sockets.Error) -> Cardinal in
                let actor = try owner.snapshot()
                do throws(Kernel::Kernel.Event.Failure) {
                    return try await actor.read(from: descriptor, into: &buffer)
                } catch {
                    throw Sockets.Error(error)
                }
            },
            write: { descriptor, buffer throws(Sockets.Error) -> Cardinal in
                let actor = try owner.snapshot()
                do throws(Kernel::Kernel.Event.Failure) {
                    return try await actor.write(to: descriptor, from: buffer)
                } catch {
                    throw Sockets.Error(error)
                }
            },
            close: { descriptor in
                if let actor = owner.optional() {
                    await actor.close(consume descriptor)
                } else {
                    Sockets.Event.close(consume descriptor)
                }
            },
            accept: { descriptor throws(Sockets.Error) in
                let actor = try owner.snapshot()
                return try await actor.accept(on: descriptor)
            },
            connect: { descriptor, address, length throws(Sockets.Error) in
                let actor = try owner.snapshot()
                try await Sockets.TCP.Connection.connect(
                    descriptor,
                    to: address,
                    length: length,
                    ready: { descriptor, interest throws(Sockets.Error) in
                        do throws(Kernel::Kernel.Event.Failure) {
                            try await actor.wait(on: descriptor, interest: interest)
                        } catch {
                            throw Sockets.Error(error)
                        }
                    }
                )
            },
            send: { descriptor, buffer, address, length throws(Sockets.Error) -> Cardinal in
                let actor = try owner.snapshot()
                do throws(Kernel::Kernel.Event.Failure) {
                    return try await actor.send(
                        on: descriptor,
                        from: buffer,
                        to: address,
                        length: length
                    )
                } catch {
                    throw Sockets.Error(error)
                }
            },
            receive: { descriptor, buffer throws(Sockets.Error) in
                let actor = try owner.snapshot()
                do throws(Kernel::Kernel.Event.Failure) {
                    return try await actor.receive(on: descriptor, into: &buffer)
                } catch {
                    throw Sockets.Error(error)
                }
            }
        )
        let runner = Self.Runner(
            actor: owner.actor,
            shutdown: {
                await owner.shutdown()
            }
        )
        return IO(capabilities: capabilities, runner: runner)
    }
}

private let _sharedExecutors: Thread::Thread.Executor.Sharded = .init()
