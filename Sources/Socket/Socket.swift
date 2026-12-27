public enum Socket {}

#if !os(Windows)
    public import IO
    import Kernel
    import Kernel_Event
    public import Pair

    extension Socket {

        public static func pair(io: IO<Capabilities>) async throws(Failure) -> Pair<Connection, Connection> {
            let ends: ISO.`9945`.Kernel.Socket.Pair.Descriptors
            do throws(Kernel.Socket.Error) {
                ends = try ISO.`9945`.Kernel.Socket.Pair.create()
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
            #if canImport(Darwin)
                do throws(Kernel.Socket.Error) {
                    try prepare(ends.first, nil)
                    try prepare(ends.second, nil)
                } catch {
                    throw .right(Kernel.Event.Error(error))
                }
            #endif
            let first = try await io.capabilities.open(ends.first, [.read, .write])
            let second = try await io.capabilities.open(ends.second, [.read, .write])
            return Pair(Connection(first, io: io), Connection(second, io: io))
        }
    }
#endif
