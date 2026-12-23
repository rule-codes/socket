#if !os(Windows)
    import IO
    import Kernel

    extension Socket {

        @usableFromInline
        struct Half: ~Copyable, Sendable {
            let handle: Handle
            let io: IO<Capabilities>
            let how: Kernel.Socket.Shutdown.How

            @usableFromInline
            deinit {
                io.capabilities.end(handle, how)
            }
        }
    }

    extension Socket.Half {

        var address: Socket.Address? {
            get throws(Socket.Failure) { try io.capabilities.address(handle) }
        }

        var peer: Socket.Address? {
            get throws(Socket.Failure) { try io.capabilities.peer(handle) }
        }

        consuming func close() async {
            let (last, io) = (handle, io)
            _ = consume self
            await io.capabilities.close(last)
        }
    }
#endif
