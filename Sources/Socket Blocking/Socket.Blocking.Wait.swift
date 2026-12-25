#if Blocking && os(Windows)
    import Byte
    import Kernel
    import Socket

    extension Socket.Blocking {

        // SOURCE: Microsoft Win32 API, winsock2.h, WSAPoll: it sees sockets alone, so a wakeup is a datagram to a socket connected to itself.
        final class Wait: Sendable {
            private let own: Kernel.Socket.Descriptor

            init() throws(Socket.Failure) {
                let own = try Socket.open(.inet, .datagram)
                try Socket.Attempt.prepare(own)
                try Self.connect(own)
                self.own = own
            }
        }
    }

    extension Socket.Blocking.Wait {

        private static func connect(_ own: borrowing Kernel.Socket.Descriptor) throws(Socket.Failure) {
            do throws(Kernel.Socket.Error) {
                try Kernel.Socket.bind(own, address: .loopback())
                _ = try Kernel.Socket.Connect.start(own, address: try Kernel.Socket.Name.local(own))
            } catch {
                throw .right(.platform(error.code))
            }
        }

        func wake() {
            do throws(Socket.Failure) {
                _ = try Socket.Attempt.write(own, [Byte(0)].span)
            } catch {
            }
        }

        func wait(
            for interest: Socket.Interest,
            on descriptor: borrowing Kernel.Socket.Descriptor,
            until deadline: Clock.Continuous.Deadline?
        ) throws(Socket.Failure) -> Outcome {
            typealias Poll = Microsoft.Windows32.Kernel.Socket.Poll
            var events: Poll.Events = []
            if interest.contains(.read) { events.insert(.readable) }
            if interest.contains(.write) { events.insert(.writable) }
            while true {
                let remaining = deadline.flatMap { $0.remaining(at: Clock.Continuous.now) }
                let found: (socket: Poll.Events, other: Poll.Events)
                do throws(Kernel.Socket.Error) {
                    found = try Poll.wait(for: events, on: descriptor, orReadable: own, timeout: remaining)
                } catch {
                    throw .right(.platform(error.code))
                }
                guard !found.socket.contains(.invalid) else { throw .right(.invalidDescriptor) }
                if !found.socket.isEmpty { return .ready }
                if !found.other.isEmpty {
                    Socket.Attempt.end(own, .read)
                    return .woken
                }
                if remaining == .zero { return .expired }
            }
        }
    }
#endif
