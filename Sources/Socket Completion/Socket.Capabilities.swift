#if Completion && os(Linux)
    import Kernel
    import Kernel_Event
    import Memory
    import Socket
    import Thread_Completion
    import Thread_Lease

    extension Socket.Capabilities {

        static func completion(_ actor: Kernel.Completion.Actor, threshold: Memory.Address.Count) -> Socket.Capabilities {
            let waiting = Socket.Capabilities(
                waiting: Socket.Completion.self,
                open: { descriptor, _ throws(Socket.Failure) in
                    Socket.Handle(try Socket.Completion(descriptor, actor: actor))
                },
                close: { handle in
                    do throws(Socket.Failure) {
                        let socket = try handle.resource(as: Socket.Completion.self)
                        _ = consume handle
                        await Socket.Completion.close(socket)
                    } catch {}
                }
            )
            return Socket.Capabilities(
                open: waiting.open,
                connect: waiting.connect,
                accept: { handle throws(Socket.Failure) in
                    let socket = try handle.resource(as: Socket.Completion.self)
                    return try await socket.actor.accept(on: socket)
                },
                read: { handle, output throws(Socket.Failure) in
                    let socket = try handle.resource(as: Socket.Completion.self)
                    return try await socket.actor.read(from: socket, into: &output)
                },
                write: waiting.write,
                receive: waiting.receive,
                send: waiting.send,
                address: waiting.address,
                peer: waiting.peer,
                end: { handle, how in
                    do throws(Socket.Failure) { try handle.resource(as: Socket.Completion.self).end(how) } catch {}
                },
                reset: waiting.reset,
                close: waiting.close,
                lease: { handle throws(Socket.Failure) in
                    let socket = try handle.resource(as: Socket.Completion.self)
                    return try await socket.actor.lease(from: socket)
                },
                lend: { handle, lease throws(Socket.Failure) in
                    guard Memory.Address.Count(UInt(lease.count)) >= threshold else {
                        return try await waiting.write(handle, lease.span)
                    }
                    let socket = try handle.resource(as: Socket.Completion.self)
                    return try await socket.actor.lend(&lease, to: socket)
                }
            )
        }
    }
#endif
