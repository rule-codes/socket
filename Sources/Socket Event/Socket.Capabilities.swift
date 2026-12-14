#if Event
    internal import Kernel
    internal import Socket
    internal import Thread_Event

    extension Socket.Capabilities {

        internal static func events(_ actor: POSIX.Kernel.Event.Actor) -> Socket.Capabilities {
            Socket.Capabilities(
                open: { descriptor throws(Socket.Error) -> Socket.Handle in
                    try await actor.open(consume descriptor)
                },
                read: { handle, buffer throws(Socket.Error) -> Cardinal in
                    do throws(POSIX.Kernel.Event.Failure) {
                        return try await actor.read(from: handle, into: &buffer)
                    } catch {
                        throw Socket.Error(error)
                    }
                },
                write: { handle, buffer throws(Socket.Error) -> Cardinal in
                    do throws(POSIX.Kernel.Event.Failure) {
                        return try await actor.write(to: handle, from: buffer)
                    } catch {
                        throw Socket.Error(error)
                    }
                },
                close: { handle in
                    await actor.close(consume handle)
                },
                accept: { handle throws(Socket.Error) in
                    try await actor.accept(on: handle)
                },
                connect: { handle, address, length throws(Socket.Error) in
                    try await actor.connect(handle, to: address, length: length)
                },
                send: { handle, buffer, address, length throws(Socket.Error) -> Cardinal in
                    do throws(POSIX.Kernel.Event.Failure) {
                        return try await actor.send(on: handle, from: buffer, to: address, length: length)
                    } catch {
                        throw Socket.Error(error)
                    }
                },
                receive: { handle, buffer throws(Socket.Error) in
                    do throws(POSIX.Kernel.Event.Failure) {
                        return try await actor.receive(on: handle, into: &buffer)
                    } catch {
                        throw Socket.Error(error)
                    }
                }
            )
        }
    }
#endif
