#if Blocking
    internal import Kernel

    extension Socket.Blocking {

        internal final class Waiting {

            internal let wait: POSIX.Kernel.Event.Wait

            internal init() throws(POSIX.Kernel.Event.Driver.Error) {
                self.wait = try POSIX.Kernel.Event.Wait()
            }
        }
    }
#endif
