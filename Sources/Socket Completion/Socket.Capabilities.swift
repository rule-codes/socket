#if Completion && os(Linux)
    internal import Kernel
    internal import Socket
    internal import Thread_Completion

    extension Socket.Capabilities {

        internal static func completion(
            _ actor: POSIX.Kernel.Completion.Actor,
            group: POSIX.Kernel.Completion.Buffer.Group,
            threshold: Memory.Address.Count,
            stop: Stop = Stop()
        ) -> Socket.Capabilities {
            Socket.Capabilities(
                open: { descriptor throws(Socket.Error) -> Socket.Handle in
                    do throws(Socket.Error) {
                        try stop.check()
                    } catch {
                        Socket.Event.close(consume descriptor)
                        throw error
                    }
                    return await actor.open(consume descriptor)
                },
                read: { handle, buffer throws(Socket.Error) -> Cardinal in
                    try stop.check()
                    return try await actor.read(from: handle, into: &buffer, group: group)
                },
                write: { handle, buffer throws(Socket.Error) -> Cardinal in
                    try stop.check()
                    return try await actor.write(to: handle, from: buffer)
                },
                close: { handle in
                    await actor.close(consume handle)
                },
                accept: { handle throws(Socket.Error) in
                    try stop.check()
                    return try await actor.accept(on: handle)
                },
                connect: { handle, address, length throws(Socket.Error) in
                    try stop.check()
                    try await actor.connect(handle, to: address, length: length)
                },
                send: { handle, buffer, address, length throws(Socket.Error) -> Cardinal in
                    try stop.check()
                    return try await actor.send(on: handle, from: buffer, to: address, length: length)
                },
                receive: { handle, buffer throws(Socket.Error) in
                    try stop.check()
                    return try await actor.receive(on: handle, into: &buffer)
                },
                lease: { handle throws(Socket.Error) in
                    try stop.check()
                    return try await actor.lease(from: handle, group: group)
                },
                lend: { handle, lease throws(Socket.Error) -> Cardinal in
                    try stop.check()
                    return try await actor.write(to: handle, from: &lease, threshold: threshold)
                }
            )
        }
    }
#endif
