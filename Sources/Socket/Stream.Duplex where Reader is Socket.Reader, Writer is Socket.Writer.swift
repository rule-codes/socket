#if !os(Windows)
    import IO
    public import Stream

    extension Stream.Duplex where Reader == Socket.Reader, Writer == Socket.Writer {

        public var address: Socket.Address? {
            get throws(Socket.Failure) { try reader.address }
        }

        public var peer: Socket.Address? {
            get throws(Socket.Failure) { try reader.peer }
        }

        init(_ handle: Socket.Handle, io: IO<Socket.Capabilities>) {
            self.init(reader: Socket.Reader(handle, io: io), writer: Socket.Writer(handle, io: io))
        }
    }
#endif
