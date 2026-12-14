public import Kernel
public import Thread_Event

extension Socket {

    @frozen
    public struct Handle: ~Copyable, Sendable {

        public let descriptor: POSIX.Kernel.Descriptor

        public let registration: POSIX.Kernel.Event.Actor.Registration?

        public init(
            descriptor: consuming POSIX.Kernel.Descriptor,
            registration: consuming POSIX.Kernel.Event.Actor.Registration? = nil
        ) {
            self.descriptor = descriptor
            self.registration = registration
        }
    }
}
