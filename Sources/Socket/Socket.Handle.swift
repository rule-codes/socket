public import Kernel
public import Thread_Event

extension Socket {

    @frozen
    public struct Handle: ~Copyable, Sendable {

        public let descriptor: POSIX.Kernel.Descriptor

        public let registration: POSIX.Kernel.Event.Actor.Registration?

        #if Completion && os(Linux)
            public let completion: Socket.Handle.Completion?

            public init(
                descriptor: consuming POSIX.Kernel.Descriptor,
                registration: consuming POSIX.Kernel.Event.Actor.Registration? = nil,
                completion: Socket.Handle.Completion? = nil
            ) {
                self.descriptor = descriptor
                self.registration = registration
                self.completion = completion
            }
        #else
            public init(
                descriptor: consuming POSIX.Kernel.Descriptor,
                registration: consuming POSIX.Kernel.Event.Actor.Registration? = nil
            ) {
                self.descriptor = descriptor
                self.registration = registration
            }
        #endif
    }
}
