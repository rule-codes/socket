#if !os(Windows)
    import IO
    import Stream

    extension Stream.Duplex where Reader == Socket.Reader, Writer == Socket.Writer {

        init(_ handle: Socket.Handle, io: IO<Socket.Capabilities>) {
            self.init(reader: Socket.Reader(handle, io: io), writer: Socket.Writer(handle, io: io))
        }
    }
#endif
