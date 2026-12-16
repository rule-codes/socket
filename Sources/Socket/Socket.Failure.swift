#if !os(Windows)
    public import Kernel
    public import Kernel_Event
    public import Thread_Event

    extension Socket {

        public typealias Failure = Kernel.Event.Failure
    }
#endif
