#if Completion && (os(Linux) || os(Windows))
    @_exported public import Socket
    @_exported public import Thread_Completion
    @_exported public import Thread_Lease
#endif
