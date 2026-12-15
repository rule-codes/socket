#if Event
    @_spi(Syscall) import Kernel
    import Synchronization

    @testable import Socket_Event

    extension Socket.Event.Test {

        final class Counts: Sendable {
            let add = Atomic<Int>(0)
            let modify = Atomic<Int>(0)
            let remove = Atomic<Int>(0)
            let arm = Atomic<Int>(0)
            let poll = Atomic<Int>(0)
        }

        final class Forward {
            var inner: Kernel.Event.Source?
            var inward: [Kernel.Event.ID: (id: Kernel.Event.ID, lent: Bool)] = [:]
            var outward: [Kernel.Event.ID: Kernel.Event.ID] = [:]

            init(_ inner: consuming Kernel.Event.Source) {
                self.inner = consume inner
            }

            func with<R>(
                _ body: (borrowing Kernel.Event.Source) throws(Kernel.Event.Driver.Error) -> R
            ) throws(Kernel.Event.Driver.Error) -> R {
                switch inner {
                case .some(let source): return try body(source)
                case .none: throw .notRegistered
                }
            }
        }

        static func counting(_ counts: Counts) throws(Kernel.Event.Driver.Error) -> Kernel.Event.Source {
            let platform = try Kernel.Event.Source.platform()
            let wakeup = platform.wakeup
            let forward = Forward(consume platform)
            let driver = Kernel.Event.Driver(
                add: { fd, id, interest, trigger throws(Kernel.Event.Driver.Error) in
                    counts.add.add(1, ordering: .relaxed)
                    let inner: Kernel.Event.ID
                    switch trigger {
                    case .edge:
                        inner = try forward.with { source throws(Kernel.Event.Driver.Error) in
                            try source.register(lent: fd, interest: interest)
                        }

                    case .oneShot:
                        let duplicate: Kernel.Descriptor
                        do throws(Kernel.Descriptor.Duplicate.Error) {
                            duplicate = try Kernel.Descriptor.Duplicate.duplicate(fd)
                        } catch {
                            throw .invalidDescriptor
                        }
                        switch forward.inner {
                        case .some(let source):
                            inner = try source.register(descriptor: duplicate, interest: interest, trigger: .oneShot)

                        case .none:
                            throw .notRegistered
                        }
                    }
                    forward.inward[id] = (inner, trigger == .edge)
                    forward.outward[inner] = id
                },
                modify: { _, id, _, new, _ throws(Kernel.Event.Driver.Error) in
                    counts.modify.add(1, ordering: .relaxed)
                    guard let inner = forward.inward[id] else { throw .notRegistered }
                    try forward.with { source throws(Kernel.Event.Driver.Error) in
                        try source.modify(id: inner.id, interest: new)
                    }
                },
                remove: { fd, id, _ throws(Kernel.Event.Driver.Error) in
                    counts.remove.add(1, ordering: .relaxed)
                    guard let inner = forward.inward.removeValue(forKey: id) else { return }
                    forward.outward[inner.id] = nil
                    try forward.with { source throws(Kernel.Event.Driver.Error) in
                        if inner.lent {
                            try source.deregister(id: inner.id, lent: fd)
                        } else {
                            try source.deregister(id: inner.id)
                        }
                    }
                },
                arm: { _, id, interest throws(Kernel.Event.Driver.Error) in
                    counts.arm.add(1, ordering: .relaxed)
                    guard let inner = forward.inward[id] else { throw .notRegistered }
                    try forward.with { source throws(Kernel.Event.Driver.Error) in
                        try source.arm(id: inner.id, interest: interest)
                    }
                },
                poll: { deadline, output throws(Kernel.Event.Driver.Error) -> Int in
                    counts.poll.add(1, ordering: .relaxed)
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
