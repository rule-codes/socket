#if !os(Windows)
    import Byte
    import Kernel
    import Kernel_Event
    import Thread_Event

    extension Socket {

        struct Half: ~Copyable, Sendable {
            let registration: Kernel.Event.Registration
            let how: Kernel.Socket.Shutdown.How

            deinit {
                if how == .read { Socket.drain(registration.descriptor) }
                do throws(Kernel.Socket.Shutdown.Error) {
                    try Kernel.Socket.Shutdown.shutdown(registration.descriptor, how: how)
                } catch {
                }
                if how == .read { Socket.drain(registration.descriptor) }
            }
        }

        private static func drain(_ descriptor: borrowing Kernel.Descriptor) {
            withUnsafeTemporaryAllocation(of: Byte.self, capacity: 1 << 14) { buffer in
                unsafe buffer.initialize(repeating: Byte(0))
                var span = unsafe buffer.mutableSpan
                for _ in 0..<64 {
                    do throws(Kernel.Socket.Error) {
                        guard try Kernel.Socket.Receive.receive(descriptor, into: &span, options: .dontWait) > 0 else { return }
                    } catch { return }
                }
            }
        }
    }
#endif
