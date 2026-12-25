public import Kernel

extension Socket {

    public enum Accept {}
}

extension Socket.Accept {

    #if os(Windows)
        public typealias Result = Kernel.Socket.Accept.Result
    #else
        public typealias Result = ISO.`9945`.Kernel.Socket.Accept.Result
    #endif
}
