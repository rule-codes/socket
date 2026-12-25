#if Blocking && os(Windows)
    extension Socket.Blocking.Wait {

        enum Outcome {
            case ready
            case expired
            case woken
        }
    }
#endif
