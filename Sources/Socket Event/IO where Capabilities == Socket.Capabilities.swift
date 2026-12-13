#if Event
    public import IO
    public import Kernel
    public import Socket
    public import Thread_Event

    extension IO where Capabilities == Socket.Capabilities {

        public static func events(
            on actor: Kernel::Kernel.Event.Actor
        ) -> IO<Socket.Capabilities> {
            let capabilities = Socket.Capabilities(
                read: { descriptor, buffer throws(Socket.Error) -> Cardinal in
                    do throws(Kernel::Kernel.Event.Failure) {
                        return try await actor.read(from: descriptor, into: &buffer)
                    } catch {
                        throw Socket.Error(error)
                    }
                },
                write: { descriptor, buffer throws(Socket.Error) -> Cardinal in
                    do throws(Kernel::Kernel.Event.Failure) {
                        return try await actor.write(to: descriptor, from: buffer)
                    } catch {
                        throw Socket.Error(error)
                    }
                },
                close: { descriptor in
                    await actor.close(consume descriptor)
                },
                accept: { descriptor throws(Socket.Error) in
                    try await actor.accept(on: descriptor)
                },
                connect: { descriptor, address, length throws(Socket.Error) in
                    try await Socket.TCP.Connection.connect(
                        descriptor,
                        to: address,
                        length: length,
                        ready: { descriptor, interest throws(Socket.Error) in
                            do throws(Kernel::Kernel.Event.Failure) {
                                try await actor.wait(on: descriptor, interest: interest)
                            } catch {
                                throw Socket.Error(error)
                            }
                        }
                    )
                },
                send: { descriptor, buffer, address, length throws(Socket.Error) -> Cardinal in
                    do throws(Kernel::Kernel.Event.Failure) {
                        return try await actor.send(
                            on: descriptor,
                            from: buffer,
                            to: address,
                            length: length
                        )
                    } catch {
                        throw Socket.Error(error)
                    }
                },
                receive: { descriptor, buffer throws(Socket.Error) in
                    do throws(Kernel::Kernel.Event.Failure) {
                        return try await actor.receive(on: descriptor, into: &buffer)
                    } catch {
                        throw Socket.Error(error)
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

        public static func events() throws(Kernel::Kernel.Event.Failure) -> IO<Socket.Capabilities> {
            let actor = try Kernel::Kernel.Event.Actor()
            let owner = Socket.Event.Owner(actor)
            let capabilities = Socket.Capabilities(
                read: { descriptor, buffer throws(Socket.Error) -> Cardinal in
                    let actor = try owner.snapshot()
                    do throws(Kernel::Kernel.Event.Failure) {
                        return try await actor.read(from: descriptor, into: &buffer)
                    } catch {
                        throw Socket.Error(error)
                    }
                },
                write: { descriptor, buffer throws(Socket.Error) -> Cardinal in
                    let actor = try owner.snapshot()
                    do throws(Kernel::Kernel.Event.Failure) {
                        return try await actor.write(to: descriptor, from: buffer)
                    } catch {
                        throw Socket.Error(error)
                    }
                },
                close: { descriptor in
                    if let actor = owner.optional() {
                        await actor.close(consume descriptor)
                    } else {
                        Socket.Event.close(consume descriptor)
                    }
                },
                accept: { descriptor throws(Socket.Error) in
                    let actor = try owner.snapshot()
                    return try await actor.accept(on: descriptor)
                },
                connect: { descriptor, address, length throws(Socket.Error) in
                    let actor = try owner.snapshot()
                    try await Socket.TCP.Connection.connect(
                        descriptor,
                        to: address,
                        length: length,
                        ready: { descriptor, interest throws(Socket.Error) in
                            do throws(Kernel::Kernel.Event.Failure) {
                                try await actor.wait(on: descriptor, interest: interest)
                            } catch {
                                throw Socket.Error(error)
                            }
                        }
                    )
                },
                send: { descriptor, buffer, address, length throws(Socket.Error) -> Cardinal in
                    let actor = try owner.snapshot()
                    do throws(Kernel::Kernel.Event.Failure) {
                        return try await actor.send(
                            on: descriptor,
                            from: buffer,
                            to: address,
                            length: length
                        )
                    } catch {
                        throw Socket.Error(error)
                    }
                },
                receive: { descriptor, buffer throws(Socket.Error) in
                    let actor = try owner.snapshot()
                    do throws(Kernel::Kernel.Event.Failure) {
                        return try await actor.receive(on: descriptor, into: &buffer)
                    } catch {
                        throw Socket.Error(error)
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
#endif
