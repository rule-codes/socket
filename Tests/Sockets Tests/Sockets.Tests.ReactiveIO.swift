import Thread_Executor
import IO_Kernel
import Kernel
import POSIX_Kernel_Poll
import Sockets
import Span
import Thread_Actor

private let _reactiveTestExecutors: Kernel.Thread.Executor.Sharded = .init()

func makeReactiveIO() -> IO<Sockets.Capabilities> {
    let actor = Kernel.Thread.Actor(executor: _reactiveTestExecutors.next())
    let capabilities = Sockets.Capabilities(
        prepare: { fd throws(Sockets.Error) in
            do throws(Kernel.File.Control.Error) {
                try Kernel.File.Control.set(fd, blocking: .disabled)
            } catch {
                switch error {
                case .platform(let value): throw .platform(value.code)
                case .handle(let value): throw .platform(value.code)
                }
            }
        },
        read: { fd, buffer throws(Sockets.Error) -> Cardinal in
            try await actor.testReactiveRead(from: fd, into: &buffer)
        },
        write: { fd, buffer throws(Sockets.Error) -> Cardinal in
            try await actor.testReactiveWrite(to: fd, from: buffer)
        },
        close: { fd in
            await actor.testClose(consume fd)
        },
        ready: { fd, interest throws(Sockets.Error) in
            try await actor.testPollReady(fd, interest: interest)
        },
        connect: { fd, address, length throws(Sockets.Error) in
            try await Sockets.TCP.Connection.connect(
                fd,
                to: address,
                length: length,
                ready: { descriptor, interest throws(Sockets.Error) in
                    try await actor.testPollReady(descriptor, interest: interest)
                }
            )
        },
        send: { fd, buffer, address, length throws(Sockets.Error) -> Cardinal in
            try await actor.testReactiveSend(on: fd, from: buffer, to: address, length: length)
        },
        receive: {
            fd,
            buffer throws(Sockets.Error) -> (
                count: Cardinal, peer: Kernel.Socket.Address.Storage,
                length: Kernel.Socket.Address.Length
            ) in
            try await actor.testReactiveReceive(on: fd, into: &buffer)
        }
    )
    let runner = unsafe IO<Sockets.Capabilities>.Runner(
        executor: { unsafe actor.unownedExecutor },
        shutdown: {

        }
    )
    return IO(capabilities: capabilities, runner: runner)
}

extension Kernel.Thread.Actor {

    func testReactiveRead(
        from descriptor: borrowing Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) throws(Sockets.Error) -> Cardinal {
        while true {
            do throws(Kernel.IO.Read.Error) {
                return try Cardinal(UInt(Kernel.IO.Read.read(descriptor, into: &output)))
            } catch {
                guard error.code == .EAGAIN || error.code == .EWOULDBLOCK else {
                    throw .platform(error.code)
                }
            }
            try testPollReady(descriptor, interest: .read)
        }
    }

    func testReactiveWrite(
        to descriptor: borrowing Kernel.Descriptor,
        from bytes: Span<Byte>
    ) throws(Sockets.Error) -> Cardinal {
        while true {
            do throws(Kernel.IO.Write.Error) {
                return try Cardinal(UInt(Kernel.IO.Write.write(descriptor, from: bytes)))
            } catch {
                guard error.code == .EAGAIN || error.code == .EWOULDBLOCK else {
                    throw .platform(error.code)
                }
            }
            try testPollReady(descriptor, interest: .write)
        }
    }

    func testReactiveSend(
        on descriptor: borrowing Kernel.Descriptor,
        from bytes: Span<Byte>,
        to address: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) throws(Sockets.Error) -> Cardinal {
        while true {
            do throws(Kernel.Socket.Error) {
                let count = try POSIX.Kernel.Socket.Send.to(
                    descriptor,
                    from: bytes,
                    address: address,
                    addressLength: length
                )
                return Cardinal(UInt(count))
            } catch {
                guard error.code == .EAGAIN || error.code == .EWOULDBLOCK else {
                    throw .platform(error.code)
                }
            }
            try testPollReady(descriptor, interest: .write)
        }
    }

    func testReactiveReceive(
        on descriptor: borrowing Kernel.Descriptor,
        into output: inout Span<Byte>.Output
    ) throws(Sockets.Error) -> (
        count: Cardinal, peer: Kernel.Socket.Address.Storage, length: Kernel.Socket.Address.Length
    ) {
        while true {
            do throws(Kernel.Socket.Error) {
                let result = try POSIX.Kernel.Socket.Receive.from(descriptor, into: &output)
                return (count: Cardinal(UInt(result.count)), peer: result.address, length: result.addressLength)
            } catch {
                guard error.code == .EAGAIN || error.code == .EWOULDBLOCK else {
                    throw .platform(error.code)
                }
            }
            try testPollReady(descriptor, interest: .read)
        }
    }

    func testPollReady(
        _ descriptor: borrowing Kernel.Descriptor,
        interest: Kernel.Event.Interest
    ) throws(Sockets.Error) {
        let events: POSIX.Kernel.Poll.Events = interest.contains(.write) ? .output : .input
        var entries = [POSIX.Kernel.Poll.Entry(descriptor, requested: events)]
        do throws(Error::Error) {
            _ = try POSIX.Kernel.Poll.poll(&entries, timeout: -1)
        } catch {
            throw .platform(error.code)
        }
    }

    func testClose(_ descriptor: consuming Kernel.Descriptor) {
        do throws(Kernel.Close.Error) {
            try Kernel.Close.close(consume descriptor)
        } catch {

        }
    }
}

extension Sockets.TCP.Connection {

    borrowing func read(into buffer: UnsafeMutableRawBufferPointer) async throws(Sockets.Error) -> Int {
        var output = unsafe Span<Byte>.Output(
            buffer: buffer.assumingMemoryBound(to: Byte.self),
            initializedCount: 0
        )
        return try await Int(bitPattern: read(into: &output))
    }

    borrowing func write(from buffer: UnsafeRawBufferPointer) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: write(from: unsafe Span<Byte>(_unsafeBytes: buffer)))
    }

    borrowing func write(from buffer: UnsafeMutableRawBufferPointer) async throws(Sockets.Error) -> Int {
        unsafe try await write(from: UnsafeRawBufferPointer(buffer))
    }
}

extension Sockets.UDP.Endpoint {

    borrowing func send(
        _ buffer: UnsafeRawBufferPointer,
        to peer: Kernel.Socket.Address.Storage,
        length: Kernel.Socket.Address.Length
    ) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: send(unsafe Span<Byte>(_unsafeBytes: buffer), to: peer, length: length))
    }

    borrowing func send(
        _ buffer: UnsafeRawBufferPointer,
        to address: Kernel.Socket.Address.IPv4
    ) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: send(unsafe Span<Byte>(_unsafeBytes: buffer), to: address))
    }

    borrowing func send(
        _ buffer: UnsafeRawBufferPointer,
        to address: Kernel.Socket.Address.IPv6
    ) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: send(unsafe Span<Byte>(_unsafeBytes: buffer), to: address))
    }

    borrowing func receive(
        into buffer: UnsafeMutableRawBufferPointer
    ) async throws(Sockets.Error) -> (
        count: Int, peer: Kernel.Socket.Address.Storage, length: Kernel.Socket.Address.Length
    ) {
        var output = unsafe Span<Byte>.Output(
            buffer: buffer.assumingMemoryBound(to: Byte.self),
            initializedCount: 0
        )
        let result = try await receive(into: &output)
        return (count: Int(bitPattern: result.count), peer: result.peer, length: result.length)
    }
}

extension IO where Capabilities == Sockets.Capabilities {

    func read(
        from fd: borrowing Kernel::Kernel.Descriptor,
        into buffer: UnsafeMutableRawBufferPointer
    ) async throws(Sockets.Error) -> Int {
        var output = unsafe Span<Byte>.Output(
            buffer: buffer.assumingMemoryBound(to: Byte.self),
            initializedCount: 0
        )
        return try await Int(bitPattern: read(from: fd, into: &output))
    }

    func write(
        to fd: borrowing Kernel::Kernel.Descriptor,
        from buffer: UnsafeRawBufferPointer
    ) async throws(Sockets.Error) -> Int {
        try await Int(bitPattern: write(to: fd, from: unsafe Span<Byte>(_unsafeBytes: buffer)))
    }
}
