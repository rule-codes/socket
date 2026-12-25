#if Event && !os(Windows)
    import Kernel
    import Kernel_Event
    import Socket
    import Synchronization

    extension Socket {

        final class Counts: Sendable {
            let add = Atomic<Int>(0)
            let modify = Atomic<Int>(0)
            let remove = Atomic<Int>(0)
            let arm = Atomic<Int>(0)
        }
    }

    extension Socket.Counts {

        private final class Forward {
            var inner: Kernel.Event.Source?
            var inward: [Kernel.Event.ID: Kernel.Event.ID] = [:]
            var outward: [Kernel.Event.ID: Kernel.Event.ID] = [:]

            init(_ inner: consuming Kernel.Event.Source) {
                self.inner = consume inner
            }

            func with<Result>(
                _ body: (borrowing Kernel.Event.Source) throws(Kernel.Event.Driver.Error) -> Result
            ) throws(Kernel.Event.Driver.Error) -> Result {
                switch inner {
                case .some(let source): return try body(source)
                case .none: throw .notRegistered
                }
            }
        }

        func source() throws(Kernel.Event.Driver.Error) -> Kernel.Event.Source {
            let platform = try Kernel.Event.Source.platform()
            let wakeup = platform.wakeup
            let forward = Forward(consume platform)
            let driver = Kernel.Event.Driver(
                add: { descriptor, id, interest, trigger throws(Kernel.Event.Driver.Error) in
                    self.add.add(1, ordering: .relaxed)
                    guard trigger == .edge else { throw .unsupportedPlatform }
                    let inner = try forward.with { source throws(Kernel.Event.Driver.Error) in
                        try source.register(lent: descriptor, interest: interest)
                    }
                    forward.inward[id] = inner
                    forward.outward[inner] = id
                },
                modify: { _, id, _, new, _ throws(Kernel.Event.Driver.Error) in
                    self.modify.add(1, ordering: .relaxed)
                    guard let inner = forward.inward[id] else { throw .notRegistered }
                    try forward.with { source throws(Kernel.Event.Driver.Error) in
                        try source.modify(id: inner, interest: new)
                    }
                },
                remove: { descriptor, id, _ throws(Kernel.Event.Driver.Error) in
                    self.remove.add(1, ordering: .relaxed)
                    guard let inner = forward.inward.removeValue(forKey: id) else { return }
                    forward.outward[inner] = nil
                    try forward.with { source throws(Kernel.Event.Driver.Error) in
                        try source.deregister(id: inner, lent: descriptor)
                    }
                },
                arm: { _, id, interest throws(Kernel.Event.Driver.Error) in
                    self.arm.add(1, ordering: .relaxed)
                    guard let inner = forward.inward[id] else { throw .notRegistered }
                    try forward.with { source throws(Kernel.Event.Driver.Error) in
                        try source.arm(id: inner, interest: interest)
                    }
                },
                poll: { deadline, output throws(Kernel.Event.Driver.Error) -> Int in
                    let count = try forward.with { source throws(Kernel.Event.Driver.Error) in
                        Int(bitPattern: try source.poll(deadline: deadline, into: &output))
                    }
                    var kept = 0
                    for index in 0..<count {
                        let event = output[index]
                        guard let id = forward.outward[event.id] else { continue }
                        output[kept] = Kernel.Event(id: id, interest: event.interest, flags: event.flags)
                        kept += 1
                    }
                    return kept
                },
                close: {
                    forward.inner.take()?.close()
                }
            )
            return Kernel.Event.Source(driver: driver, wakeup: wakeup)
        }
    }
#endif
