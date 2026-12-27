#if Completion && os(Windows)
    import Kernel
    import Socket
    import Thread_Completion

    extension Socket.Capabilities {

        static func completion(_ actor: Kernel.Completion.Actor) -> Socket.Capabilities {
            let incoming = Socket.Completion.Incoming()
            let waiting = Socket.Capabilities(
                waiting: Socket.Completion.self,
                open: { descriptor, _ throws(Socket.Failure) in
                    let socket = try Socket.Completion(descriptor, actor: actor)
                    try await socket.attach(incoming)
                    return Socket.Handle(socket)
                },
                close: { handle in _ = consume handle }
            )
            return Socket.Capabilities(
                open: waiting.open,
                connect: { handle, address throws(Socket.Failure) in
                    try await handle.resource(as: Socket.Completion.self).connect(to: address)
                },
                accept: { handle throws(Socket.Failure) in
                    try await handle.resource(as: Socket.Completion.self).accept(incoming)
                },
                read: waiting.read,
                write: { handle, bytes throws(Socket.Failure) in
                    try await handle.resource(as: Socket.Completion.self).write(bytes)
                },
                receive: waiting.receive,
                send: waiting.send,
                address: waiting.address,
                peer: waiting.peer,
                end: waiting.end,
                reset: waiting.reset,
                close: waiting.close
            )
        }
    }
#endif
