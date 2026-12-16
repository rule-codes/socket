#if !os(Windows)
    public import Byte
    import Cardinal
    public import Kernel
    public import Kernel_Event
    public import Thread_Event

    extension Socket {

        public struct Endpoint: ~Copyable, Sendable {
            let registration: Kernel.Event.Registration

            public init(on address: Address, events: Kernel.Event.Actor) async throws(Failure) {
                let descriptor = try Socket.open(address.family, .datagram)
                do throws(Kernel.Socket.Error) {
                    try Kernel.Socket.Bind.bind(descriptor, address: address.storage, length: address.length)
                } catch {
                    throw .right(Kernel.Event.Error(error))
                }
                self.registration = try await events.register(descriptor, for: [.read, .write])
            }
        }
    }

    extension Socket.Endpoint {

        public var address: Socket.Address? {
            get throws(Socket.Failure) { try Socket.local(registration.descriptor) }
        }

        public func send(_ bytes: Span<Byte>, to address: Socket.Address) async throws(Socket.Failure) {
            _ = try await registration.perform(for: .write) { descriptor throws(Socket.Failure) -> Cardinal? in
                do throws(Kernel.Socket.Error) {
                    return try Kernel.Socket.Send.to(
                        descriptor,
                        from: bytes,
                        address: address.storage,
                        addressLength: address.length
                    )
                } catch  where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                    return nil
                } catch {
                    throw .right(Kernel.Event.Error(error))
                }
            }
        }

        public func receive(into output: inout OutputSpan<Byte>) async throws(Socket.Failure) -> Socket.Datagram {
            precondition(!output.isFull, "a datagram needs free capacity")
            return try await registration.perform(for: .read) { descriptor throws(Socket.Failure) -> Socket.Datagram? in
                do throws(Kernel.Socket.Error) {
                    let received = try ISO.`9945`.Kernel.Socket.Receive.datagram(descriptor, into: &output)
                    return Socket.Datagram(peer: Socket.Address(received.address), isTruncated: received.isTruncated)
                } catch  where error.code == .EAGAIN || error.code == .EWOULDBLOCK {
                    return nil
                } catch {
                    throw .right(Kernel.Event.Error(error))
                }
            }
        }

        public consuming func close() async {
            let last = registration
            _ = consume self
            await Kernel.Event.Registration.close(last)
        }
    }
#endif
