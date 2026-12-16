public enum Socket {}

#if !os(Windows)
    public import Kernel
    public import Kernel_Event
    public import Pair
    public import Thread_Event

    extension Socket {

        public static func pair(on events: Kernel.Event.Actor) async throws(Failure) -> Pair<Connection, Connection> {
            let ends: ISO.`9945`.Kernel.Socket.Pair.Descriptors
            do throws(Kernel.Socket.Error) {
                ends = try ISO.`9945`.Kernel.Socket.Pair.create()
            } catch {
                throw .right(Kernel.Event.Error(error))
            }
            let first = try await events.register(ends.first, for: [.read, .write])
            let second = try await events.register(ends.second, for: [.read, .write])
            return Pair(Connection(first), Connection(second))
        }
    }
#endif
