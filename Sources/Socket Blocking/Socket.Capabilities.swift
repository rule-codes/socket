#if Blocking
    internal import Kernel
    internal import Socket
    internal import Span

    extension Socket.Capabilities {

        internal static func blocking(
            _ actor: Socket.Blocking,
            deadline: @escaping @Sendable () -> Clock.Continuous.Deadline?,
            splits: Bool
        ) -> Socket.Capabilities {
            Socket.Capabilities(
                open: { descriptor throws(Socket.Error) -> Socket.Handle in
                    Socket.Handle(descriptor: consume descriptor)
                },
                read: { handle, buffer throws(Socket.Error) -> Cardinal in
                    try await actor.read(from: handle.descriptor, into: &buffer, until: deadline())
                },
                write: { handle, buffer throws(Socket.Error) -> Cardinal in
                    try await actor.write(to: handle.descriptor, from: buffer, until: deadline())
                },
                close: { handle in
                    await actor.close(consume handle)
                },
                accept: { handle throws(Socket.Error) in
                    try await actor.accept(on: handle.descriptor, until: deadline())
                },
                connect: { handle, address, length throws(Socket.Error) in
                    try await actor.connect(handle, to: address, length: length, until: deadline())
                },
                send: { handle, buffer, address, length throws(Socket.Error) -> Cardinal in
                    try await actor.send(
                        on: handle.descriptor,
                        from: buffer,
                        to: address,
                        length: length,
                        until: deadline()
                    )
                },
                receive: { handle, buffer throws(Socket.Error) in
                    try await actor.receive(on: handle.descriptor, into: &buffer, until: deadline())
                },
                writing: splits
                    ? { @Sendable in await Socket.Capabilities.blocking(actor.writer(), deadline: deadline, splits: false) }
                    : nil
            )
        }
    }
#endif
