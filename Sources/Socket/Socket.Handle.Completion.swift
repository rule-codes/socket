#if Completion && os(Linux)
    package import Thread_Completion

    extension Socket.Handle {

        // swift-linter:disable:next unchecked sendable without reason
        // REASON: the completion backend touches it only on the completion actor, whose executor is the one loop thread.
        public final class Completion: @unchecked Sendable {

            package var accept: POSIX.Kernel.Completion.Actor.Series?

            package var receive: POSIX.Kernel.Completion.Actor.Series?

            package var rest: POSIX.Kernel.Lease?

            package var offset = 0

            package init() {}
        }
    }
#endif
