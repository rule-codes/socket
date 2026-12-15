#if Blocking
    internal import Kernel

    extension Socket.Blocking {

        internal final class Waiting {

            internal let wait: Kernel.Event.Wait

            internal init() throws(Kernel.Event.Driver.Error) {
                self.wait = try Kernel.Event.Wait()
            }
        }
    }
#endif
