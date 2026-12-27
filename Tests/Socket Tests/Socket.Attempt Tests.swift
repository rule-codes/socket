#if Event && !os(Windows)
    import Byte
    import Kernel
    @testable import Socket
    import Testing

    @Suite
    struct `Socket.Attempt Tests` {

        static let address = Socket.Address.ipv4(.loopback(port: 1))

        @Test
        func `a connection that has begun and has no peer yet is still on its way`() throws {
            let descriptor = try Socket.open(.inet, .stream)
            var started = true
            #expect(try Socket.Attempt.connect(descriptor, to: Self.address, started: &started) == nil)
        }

        @Test
        func `a read of a descriptor that is only written fails with the system's error`() throws {
            let pipe = try ISO.`9945`.Kernel.Pipe.pipe()
            let buffer = UnsafeMutableBufferPointer<Byte>.allocate(capacity: 1)
            defer { unsafe buffer.deallocate() }
            #expect(throws: Socket.Failure.right(.platform(.EBADF))) {
                var output = unsafe OutputSpan(buffer: buffer, initializedCount: 0)
                _ = try Socket.Attempt.read(pipe.write, into: &output)
            }
        }

        @Test
        func `an accept with nobody waiting gives nothing`() throws {
            let descriptor = try Socket.open(.inet, .stream)
            try Socket.bind(descriptor, to: .ipv4(.loopback(port: 0)))
            try Kernel.Socket.Listen.listen(descriptor, backlog: .max)
            try Socket.Attempt.prepare(descriptor)
            if let accepted = try Socket.Attempt.accept(descriptor) {
                Issue.record("accepted \(accepted.length)")
            }
        }

        @Test
        func `a family the system does not know is refused`() {
            #expect(throws: Socket.Failure.right(.platform(.EAFNOSUPPORT))) {
                _ = try Socket.open(Socket.Family(rawValue: 255), .stream)
            }
        }
    }
#endif
